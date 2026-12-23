# EVE Legion 部署说明（GitHub Pages 前端 + 你自己的服务器后端）

## 架构

```
浏览器
  ├─ 前端页面：https://<owner>.github.io/eve-legion/   （GitHub Pages，走 GitHub 的域名/IP）
  │     └─ 读取同目录 config.json：apiBaseUrl / eveClientId / eveRedirectUri
  ├─ EVE 登录：login.eveonline.com（浏览器 PKCE，回调到 Pages）
  └─ API 请求：https://<服务器公网IP>/v1/...（HTTPS，Nginx 反向代理 + CORS）
                    └─ 服务器 127.0.0.1:17321 主机内核（SQLite 同步）
```

- 前端是纯静态 Flutter Web，部署在 **GitHub Pages**：仓库推送 `main` 后由 `.github/workflows/pages.yml` 自动构建，`base-href` 是 `/eve-legion/`。不经过你的服务器。
- 后端仍跑在你的服务器：`deploy.sh` 安装主机、Nginx HTTPS 网关（只代理 `/v1/`）、Let's Encrypt **IP 地址短期证书**（160 小时，cron 每天自动续期）、CORS 允许 `https://<owner>.github.io`。
- GitHub Pages 页面通过 HTTPS 调用 `https://<服务器IP>/v1/`；主机端口 `17321` 不暴露公网。
- 服务器根路径 `/` 会 302 到 Pages 前端地址。

## 你的值（部署前核对）

- 前端：`https://mc5lan.github.io/eve-legion/`
- 后端：`https://124.220.41.40/`
- EVE Callback URL：`https://mc5lan.github.io/eve-legion/`（已从服务器 IP 改成这个！）
- EVE Client ID：`6506410ecf52404da3de9102d49a4b72`（公开值，已写入 Pages 运行期配置和服务器 host.env；EVE 客户端 ID 区分大小写，必须全小写）
- 客户端秘钥（Client Secret）**不需要**；不要写进任何地方，建议到 EVE 开发者后台重置一次。

Pages 构建时 `config.json` 的默认值来自 `.github/workflows/pages.yml`：
`apiBaseUrl=https://124.220.41.40`、`eveClientId` 如上、`eveRedirectUri=https://mc5lan.github.io/eve-legion/`。
如需改服务器地址/Client ID，可在仓库 **Settings → Secrets and variables → Actions → Variables** 设置 `WEB_API_BASE`、`WEB_EVE_CLIENT_ID`、`WEB_EVE_REDIRECT_URI`，或改 workflow 里的默认值后重新推送。

## 前提条件

1. **GitHub Pages**：仓库 Settings → Pages → Build and deployment → Source 选 **GitHub Actions**（workflow 里也传了 `enablement: true` 尝试自动启用；如果部署仍失败，请手动选一次再重跑 `pages` workflow）。
2. **腾讯云轻量防火墙/安全组**放行：
   - `TCP 22` SSH
   - `TCP 80` Let's Encrypt IP 证书申请/续期
   - `TCP 443` 后端 API
3. EVE 开发者后台（`https://developers.eveonline.com/applications`）：
   - Callback URL 改成 `https://mc5lan.github.io/eve-legion/`（若允许多个回调，保留旧 IP 回调也可以，但 Web 登录只用 Pages 这个）；
   - 启用以下 Scopes：
     - `esi-characters.read_corporation_roles.v1`
     - `esi-corporations.read_corporation_membership.v1`
     - `esi-corporations.read_titles.v1`
     - `esi-corporations.read_divisions.v1`
     - `esi-assets.read_corporation_assets.v1`
     - `esi-wallet.read_corporation_wallets.v1`
     - `esi-corporations.read_structures.v1`
4. 服务器：Ubuntu 22.04/24.04 或 Debian，`x86_64`。

## 部署步骤

### 1. 部署前端（GitHub Pages）

把包含 `.github/workflows/pages.yml` 与 `apps/mobile/web/` 的代码推到 `main` 后，GitHub Actions 会自动运行 `pages` workflow。
成功后打开：`https://mc5lan.github.io/eve-legion/`。
（第一次运行前最好先在仓库 Settings → Pages 把 Source 设为 GitHub Actions。）

### 2. 部署后端（你的服务器）

1. 从本次 GitHub Actions 的 `ci` workflow 下载 artifact `eve-legion-server`（或在服务器/电脑上用 nightly.link 下载 `eve-legion-server.zip`），解压出 `eve-legion-server-0.4.1.tar.gz`。
2. 上传到服务器并执行：

```bash
scp eve-legion-server-0.4.1.tar.gz root@124.220.41.40:/tmp/
ssh root@124.220.41.40
cd /tmp
tar xzf eve-legion-server-0.4.1.tar.gz
cd eve-legion-server
EVE_CLIENT_ID=6506410ecf52404da3de9102d49a4b72 PUBLIC_IP=124.220.41.40 bash deploy.sh
```

脚本会保留已有 `/etc/eve-legion/host.env`（含加密密钥）和 `/var/lib/eve-legion` 数据库，可重复执行升级。

## 验证

- 前端：浏览器打开 `https://mc5lan.github.io/eve-legion/`，点击 EVE 登录，应跳转 EVE 后回到 Pages 页面并进入主界面。
- 后端：
  ```bash
  curl -fsS http://127.0.0.1:17321/v1/health
  curl -i -H 'Origin: https://mc5lan.github.io' https://124.220.41.40/v1/health
  ```
  第二条响应应包含 `Access-Control-Allow-Origin: https://mc5lan.github.io`。
- 证书：
  ```bash
  openssl x509 -in /etc/eve-legion/tls/fullchain.pem -noout -dates -text | grep -E 'Not After|IP Address'
  ```
- 日志：`journalctl -u eve-legion-host -n 80 --no-pager`、`/var/log/eve-legion-cert.log`、`/var/log/eve-legion-acme.log`。

## 常见问题

- **Pages 打开 404 / 一直没部署**：检查仓库 Settings → Pages → Source 是否为 GitHub Actions；查看 Actions 里 `pages` workflow 是否成功。Pages 子路径必须是 `/eve-legion/`，与仓库名一致；如果改了仓库名，需同步改 `pages.yml` 的 `--base-href` 与默认回调。
- **登录报 redirect_uri 不匹配**：EVE 开发者后台 Callback URL 必须与 `config.json` 的 `eveRedirectUri` 完全一致：`https://mc5lan.github.io/eve-legion/`。
- **网页能打开但接口失败**：
  - 确认腾讯云防火墙放行 443，且 `curl https://124.220.41.40/v1/health` 有响应；
  - 确认 Nginx 返回 CORS 头（`Origin: https://mc5lan.github.io`）；
  - 确认 EVE Client ID 在 Pages `config.json`、`.github/workflows/pages.yml`、服务器 `host.env` 三处一致；
  - 确认 Pages 是通过 HTTPS 打开（GitHub Pages 默认 HTTPS）。
- **证书失败**：确认 80 端口公网可达且未被占用（脚本申请前会停掉 nginx；Nginx 最终只监听 443）。日志 `/var/log/eve-legion-cert.log`，修复后重跑 `bash deploy.sh`；强制重签 `FORCE_CERT=1 bash deploy.sh`。
- **IP 证书只有约 160 小时有效期**：`/etc/cron.d/eve-legion-acme` 每天 03:17 自动续期并 reload Nginx。服务器公网 IP 改变后需重新部署（证书绑定 IP）。
- **换服务器 IP / 换 GitHub 账号或仓库名**：更新 `.github/workflows/pages.yml` 里的默认 `apiBaseUrl`/`eveRedirectUri`（或 Settings 变量），重新跑 `pages`；同时用新 IP 重跑 `deploy.sh`。
- **手机 App 仍用 SSH 连接主机**：主机仍监听 `127.0.0.1:17321`，可用 `sudo bash host/add-manager-key.sh '<公钥>'` 添加管理员 SSH 公钥；但手机 App 内置的 EVE client id 必须与服务器 `EVE_CLIENT_ID` 一致，否则 token 校验失败，需用同一个 EVE 应用重新构建 App。
- **CORS 改为别的 Pages 源**：部署时可传 `PAGES_ORIGIN=https://<owner>.github.io PAGES_URL=https://<owner>.github.io/<repo>/ bash deploy.sh`（注意 EVE 回调、Pages 配置也要同步改）。

## 目录

- 程序：`/opt/eve-legion/eve-legion-host`、`/opt/eve-legion/acme.sh`
- 配置：`/etc/eve-legion/host.env`、`/etc/eve-legion/tls/`、`/etc/eve-legion/acme/`
- 数据：`/var/lib/eve-legion/eve-legion.sqlite3`
- systemd：`eve-legion-host.service`；Nginx：`/etc/nginx/sites-available/eve-legion`；续期：`/etc/cron.d/eve-legion-acme`
