#!/usr/bin/env bash
set -euo pipefail

# One-command installer/upgrader for an EVE Legion server with the web client.
#
# Usage (on the server, as root, from an extracted eve-legion-server/ folder):
#   EVE_CLIENT_ID=... PUBLIC_IP=124.220.41.40 bash deploy.sh
#
# It installs/keeps:
#   /opt/eve-legion/eve-legion-host   host API (loopback 127.0.0.1:17321)
#   /opt/eve-legion/web/              Flutter Web build + config.json
#   /etc/eve-legion/host.env          host env (existing encryption key is kept)
#   /etc/eve-legion/tls/              Let's Encrypt IP certificate (acme.sh)
#   /etc/eve-legion/acme/             acme.sh account + certificate state
#   /etc/nginx/sites-available/eve-legion
#   /etc/cron.d/eve-legion-acme       daily short-lived certificate renewal
#
# Requirements: Ubuntu/Debian x86_64, root, public IP with TCP 80 and 443 open.
# The host API stays bound to 127.0.0.1 and is reverse-proxied by Nginx.

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="/opt/eve-legion"
WEB_DIR="/opt/eve-legion/web"
CONFIG_DIR="/etc/eve-legion"
ENV_FILE="$CONFIG_DIR/host.env"
ACME_HOME="$CONFIG_DIR/acme"
TLS_DIR="$CONFIG_DIR/tls"
ACME_BIN="$INSTALL_DIR/acme.sh"
HOST_PORT="${EVE_HOST_PORT:-17321}"

die() { echo "错误: $*" >&2; exit 1; }
info() { echo "==> $*"; }

[[ "${EUID}" -eq 0 ]] || die "请使用 root 运行（例如 sudo bash deploy.sh）。"
[[ "$(uname -s)" == "Linux" ]] || die "只支持 Linux 服务器。"
[[ "$(uname -m)" == "x86_64" ]] || die "当前部署包仅支持 x86_64；检测到 $(uname -m)。"
command -v systemctl >/dev/null || die "需要 systemd 的 Ubuntu/Debian 服务器。"
if ! command -v apt-get >/dev/null; then
  die "需要 apt-get（Ubuntu/Debian）。"
fi
[[ -x "$DIR/host/eve-legion-host" ]] || die "部署包缺少 host/eve-legion-host。"
[[ -d "$DIR/web" && -f "$DIR/web/index.html" ]] || die "部署包缺少 web/ 静态文件。"
[[ -f "$DIR/host/acme.sh" ]] || die "部署包缺少 host/acme.sh。"

# ---------- EVE client id & public IP ----------
if [[ -z "${EVE_CLIENT_ID:-}" && -f "$ENV_FILE" ]]; then
  EVE_CLIENT_ID="$(grep -E '^EVE_CLIENT_ID=' "$ENV_FILE" | head -n1 | cut -d= -f2- || true)"
fi
[[ -n "${EVE_CLIENT_ID:-}" ]] || die "请传入 EVE_CLIENT_ID，例如：EVE_CLIENT_ID=5fd... PUBLIC_IP=124.220.41.40 bash deploy.sh"
if [[ -z "${PUBLIC_IP:-}" ]]; then
  PUBLIC_IP="$(curl -4 -fsS --max-time 12 https://api.ipify.org 2>/dev/null || true)"
fi
[[ -n "${PUBLIC_IP:-}" ]] || die "无法自动检测公网 IP，请传入 PUBLIC_IP=<服务器公网IPv4>。"
[[ "$PUBLIC_IP" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || die "PUBLIC_IP 不是 IPv4 地址: $PUBLIC_IP"
REDIRECT_URI="https://${PUBLIC_IP}/auth/callback"

info "EVE client id: $EVE_CLIENT_ID"
info "Public IP:     $PUBLIC_IP"
info "Web URL:       https://${PUBLIC_IP}/"
info "Callback URL:  ${REDIRECT_URI}"

# ---------- packages ----------
need=()
command -v nginx >/dev/null || need+=(nginx)
command -v curl >/dev/null || need+=(curl)
command -v openssl >/dev/null || need+=(openssl)
command -v socat >/dev/null || need+=(socat)
command -v crontab >/dev/null || need+=(cron)
command -v python3 >/dev/null || need+=(python3)
if ((${#need[@]})); then
  info "安装系统依赖: ${need[*]}"
  apt-get update -y
  DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${need[@]}"
fi

# ---------- host binary (reuse existing install.sh; preserves env/key/db) ----------
info "安装/升级 EVE Legion 主机"
EVE_CLIENT_ID="$EVE_CLIENT_ID" bash "$DIR/host/install.sh" "$DIR/host/eve-legion-host"

HOST_CLIENT_ID="$(grep -E '^EVE_CLIENT_ID=' "$ENV_FILE" | head -n1 | cut -d= -f2- || true)"
[[ -n "$HOST_CLIENT_ID" ]] || die "无法读取 $ENV_FILE 中的 EVE_CLIENT_ID。"
if [[ "$HOST_CLIENT_ID" != "$EVE_CLIENT_ID" ]]; then
  info "注意: 已存在的 host.env 中 EVE_CLIENT_ID 为 $HOST_CLIENT_ID，Web 将使用该值。"
fi

# ---------- web files + runtime config ----------
info "安装 Web 静态文件到 $WEB_DIR"
rm -rf "$WEB_DIR"
install -d -m 0755 "$WEB_DIR"
cp -a "$DIR/web/." "$WEB_DIR/"
find "$WEB_DIR" -type f -exec chmod 0644 {} +
find "$WEB_DIR" -type d -exec chmod 0755 {} +
python3 - "$HOST_CLIENT_ID" "$REDIRECT_URI" "$WEB_DIR/config.json" <<'PY'
import json, sys
client_id, redirect_uri, path = sys.argv[1], sys.argv[2], sys.argv[3]
with open(path, 'w', encoding='utf-8') as f:
    json.dump({'eveClientId': client_id, 'eveRedirectUri': redirect_uri}, f)
PY
chmod 0644 "$WEB_DIR/config.json"

# ---------- Let's Encrypt IP certificate via bundled acme.sh ----------
install -d -m 0755 "$ACME_HOME" "$TLS_DIR"
install -m 0755 "$DIR/host/acme.sh" "$ACME_BIN"
install -m 0644 "$DIR/host/ACME_LICENSE.md" "$INSTALL_DIR/ACME_LICENSE.md" 2>/dev/null || true

cert_ok() {
  [[ -s "$TLS_DIR/fullchain.pem" && -s "$TLS_DIR/key.pem" ]] || return 1
  openssl x509 -in "$TLS_DIR/fullchain.pem" -checkend 172800 -noout >/dev/null 2>&1 || return 1
  openssl x509 -in "$TLS_DIR/fullchain.pem" -noout -text 2>/dev/null | grep -q "IP Address:${PUBLIC_IP}" || return 1
}

if [[ -n "${FORCE_CERT:-}" ]] || ! cert_ok; then
  info "申请 Let's Encrypt IP 证书（$PUBLIC_IP，shortlived profile）"
  echo "    需要公网 TCP 80 可达（腾讯云轻量防火墙/安全组放行 80）；正在使用 acme.sh standalone..."
  # A freshly installed Nginx may listen on :80 with its default site; free the
  # port for acme.sh's HTTP-01 standalone server, then start Nginx after the
  # certificate is installed. Our final Nginx config only listens on 443.
  rm -f /etc/nginx/sites-enabled/default
  systemctl stop nginx >/dev/null 2>&1 || true
  ACME_LOG="/var/log/eve-legion-cert.log"
  if ! "$ACME_BIN" --home "$ACME_HOME" --config-home "$ACME_HOME" \
      --set-default-ca --server letsencrypt >>"$ACME_LOG" 2>&1; then
    info "设置默认 CA 失败，继续尝试 issue（详情 $ACME_LOG）"
  fi
  if ! "$ACME_BIN" --home "$ACME_HOME" --config-home "$ACME_HOME" \
      --issue --force --server letsencrypt --cert-profile shortlived --days -2 \
      --keylength 2048 --standalone --httpport 80 --listen-v4 \
      -d "$PUBLIC_IP" >>"$ACME_LOG" 2>&1; then
    echo "---- $ACME_LOG 最后 30 行 ----" >&2
    tail -n 30 "$ACME_LOG" >&2 || true
    die "IP 证书申请失败。请检查：1) 腾讯云防火墙是否放行公网 TCP 80；2) 80 端口是否被其他服务占用；3) 服务器公网 IP 是否为 $PUBLIC_IP。修复后重新运行 bash deploy.sh。"
  fi
  "$ACME_BIN" --home "$ACME_HOME" --config-home "$ACME_HOME" \
    --install-cert -d "$PUBLIC_IP" \
    --fullchain-file "$TLS_DIR/fullchain.pem" \
    --key-file "$TLS_DIR/key.pem" \
    --reloadcmd "systemctl reload nginx || systemctl restart nginx || true" >>"$ACME_LOG" 2>&1 || {
      tail -n 30 "$ACME_LOG" >&2 || true
      die "证书安装失败（详情 $ACME_LOG）。"
    }
  chmod 0600 "$TLS_DIR/key.pem"
  chmod 0644 "$TLS_DIR/fullchain.pem"
else
  info "现有 IP 证书有效，跳过申请（如需重签：FORCE_CERT=1 bash deploy.sh）"
fi

# daily renewal of the short-lived (160h) Let's Encrypt IP certificate
cat >/etc/cron.d/eve-legion-acme <<'CRON'
SHELL=/bin/sh
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
17 3 * * * root /opt/eve-legion/acme.sh --home /etc/eve-legion/acme --config-home /etc/eve-legion/acme --cron >>/var/log/eve-legion-acme.log 2>&1
CRON
chmod 0644 /etc/cron.d/eve-legion-acme
systemctl enable --now cron >/dev/null 2>&1 || service cron start >/dev/null 2>&1 || true

# ---------- Nginx reverse proxy + static web ----------
info "配置 Nginx"
if [[ -L /etc/nginx/sites-enabled/default ]]; then
  rm -f /etc/nginx/sites-enabled/default
fi
sed -e "s|__PUBLIC_IP__|${PUBLIC_IP}|g" \
    -e "s|__WEB_ROOT__|${WEB_DIR}|g" \
    "$DIR/nginx/eve-legion.conf.template" > /etc/nginx/sites-available/eve-legion
ln -sf /etc/nginx/sites-available/eve-legion /etc/nginx/sites-enabled/eve-legion
nginx -t
systemctl enable nginx >/dev/null 2>&1 || true
systemctl reload nginx 2>/dev/null || systemctl restart nginx

# ---------- verification ----------
info "验证服务"
sleep 1
systemctl is-active --quiet eve-legion-host || die "eve-legion-host 未运行；查看 journalctl -u eve-legion-host -n 80"
curl -fsS --max-time 10 "https://${PUBLIC_IP}/v1/health" >/dev/null || {
  echo "警告: https://${PUBLIC_IP}/v1/health 校验失败（可能是服务器本机无法回访公网 IP，或防火墙未放行 443）。" >&2
}
echo
echo "EVE Legion 服务器部署完成"
echo "  Web:       https://${PUBLIC_IP}/"
echo "  Callback:  ${REDIRECT_URI}"
echo "  Host API:  127.0.0.1:${HOST_PORT} (Nginx /v1/ 反向代理，仅回环监听)"
echo "  主机服务:  systemctl status eve-legion-host"
echo "  Nginx:     nginx -t && systemctl status nginx"
echo "  证书:      /etc/eve-legion/tls/fullchain.pem (每 4 天自动续期检查)"
echo
echo "请确认："
echo "  1) 腾讯云轻量防火墙/安全组已放行 TCP 80（申请/续期证书用）和 TCP 443（访问 Web）；"
echo "  2) EVE 开发者后台的 Callback URL 填的是 ${REDIRECT_URI}；"
echo "  3) 该 EVE 应用的 Client ID 与上面的 EVE client id 一致，且已勾选资产/钱包/成员/头衔/分栏/建筑等所需 scopes。"
