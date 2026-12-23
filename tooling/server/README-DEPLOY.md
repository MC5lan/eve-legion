# EVE Legion 服务器部署（公网 IP + HTTPS + Web 端）

这个包会在你的 Ubuntu/Debian x86_64 服务器上安装：

- **主机内核**：`/opt/eve-legion/eve-legion-host`，只监听 `127.0.0.1:17321`（SQLite 同步、EVE 授权、加密密钥，数据在 `/var/lib/eve-legion`）
- **Web 端**：`/opt/eve-legion/web/`（同一套 Flutter 白底 iPhone 风格 UI，固定一屏主界面 + 二级分页窗口，随包物品中英文名/描述/缩略图）
- **Nginx**：`https://<公网IP>/` 提供 Web 与 `/v1/` 反向代理；不暴露 17321
- **Let's Encrypt IP 证书**：通过随包 `acme.sh` 申请短期 IP 证书（约 160 小时），每天 cron 自动续期（证书到期前约 2 天）
- **systemd**：`eve-legion-host` 与 `nginx` 开机自启

## 前提条件（先做）

1. 服务器是 **Ubuntu 22.04/24.04 或 Debian**，架构 `x86_64`（`uname -m` 应为 `x86_64`）。
2. 腾讯云轻量 **防火墙/安全组** 放行：
   - `TCP 22`（SSH 部署）
   - `TCP 80`（Let's Encrypt IP 证书申请/续期必须）
   - `TCP 443`（Web 访问）
3. EVE 开发者应用（`https://developers.eveonline.com/applications`）：
   - **Callback URL**：`https://<你的公网IP>/auth/callback`
   - **Client ID**：`<你的EVE_CLIENT_ID>`（本部署使用；可在部署命令里替换）
   - 客户端秘钥（Client Secret）**不需要**，不要写进服务器或发给任何人。
   - 启用的 Scopes 至少包含以下 7 个：
     - `esi-characters.read_corporation_roles.v1`
     - `esi-corporations.read_corporation_membership.v1`
     - `esi-corporations.read_titles.v1`
     - `esi-corporations.read_divisions.v1`
     - `esi-assets.read_corporation_assets.v1`
     - `esi-wallet.read_corporation_wallets.v1`
     - `esi-corporations.read_structures.v1`
   - 若你的应用当前回调域名/IP 不是 `<你的公网IP>`，把上面的 IP 换成你的实际公网 IP。

## 部署步骤

在本机（能 SSH 登录服务器）上传并执行：

```bash
scp eve-legion-server-0.4.0.tar.gz root@<你的公网IP>:/tmp/
ssh root@<你的公网IP>
```

登录服务器后：

```bash
cd /tmp
tar xzf eve-legion-server-0.4.0.tar.gz
cd eve-legion-server
EVE_CLIENT_ID=<你的EVE_CLIENT_ID> PUBLIC_IP=<你的公网IP> bash deploy.sh
```

`PUBLIC_IP` 可以不填，脚本会尝试访问 `api.ipify.org` 自动检测；如果自动检测失败，请显式传入。  
脚本是幂等的；首次安装会生成 `/etc/eve-legion/host.env`（包含 Token 加密密钥），**升级时保留已有密钥和数据库**。

## 验证

部署脚本结束会打印：

- Web：`https://<你的公网IP>/`
- Callback：`https://<你的公网IP>/auth/callback`
- 主机服务：`systemctl status eve-legion-host`
- Nginx：`systemctl status nginx`
- 查看日志：`journalctl -u eve-legion-host -n 80 --no-pager`
- 证书：`openssl x509 -in /etc/eve-legion/tls/fullchain.pem -noout -dates -text | grep -E 'Not After|IP Address'`

浏览器打开 `https://<你的公网IP>/`：
1. 顶部页面/欢迎页会显示在线服务器；点击“使用 EVE 账号登录”会跳到 EVE 官方登录；
2. 登录后回到 `/auth/callback`，App 会自动完成主机登录并进入指挥舱；如果已加入工作区，直接进入主界面；
3. 在“我的 → 数据源”中授权一个拥有军团数据权限的 EVE 角色，点击“立即同步”后资产、成员、钱包等开始同步。

## 常见问题

- **证书申请失败**：确认公网 80 端口可达、未被其他服务占用、`PUBLIC_IP` 与服务器真实公网 IP 一致。日志：`/var/log/eve-legion-cert.log`。修复后重新运行 `bash deploy.sh`；强制重签：`FORCE_CERT=1 bash deploy.sh`。
- **IP 证书只有约 160 小时有效期**：`/etc/cron.d/eve-legion-acme` 每天凌晨 3:17 检查续期，到期前约 2 天自动续签并 reload Nginx。服务器公网 IP 变化后必须重新运行 `deploy.sh`（证书绑定旧 IP）。
- **浏览器显示证书错误**：先确认证书已成功签发（Not After 时间正确、SAN 含 IP）；浏览器仍报错时清除旧缓存或换无痕窗口。
- **需要改 EVE Client ID 或 IP**：重新执行 `EVE_CLIENT_ID=... PUBLIC_IP=... bash deploy.sh`。注意已有 `host.env` 的 EVE_CLIENT_ID 会保留；如需更换，先编辑 `/etc/eve-legion/host.env` 再运行。
- **手机 App 仍用 SSH 连接主机**：主机仍监听 `127.0.0.1:17321`，可继续用 `sudo bash /tmp/eve-legion-server/host/add-manager-key.sh '<公钥>'` 添加管理员 SSH 公钥。但手机 App 内置的 EVE client id 与服务器 `EVE_CLIENT_ID` 不一致时，登录 token 会校验失败；需要让 App 与服务器使用同一个 EVE 应用 client id 重新构建 App。
- **腾讯云控制台防火墙**：网页打不开先查安全组是否放行 TCP 80/443；主机 API 17321 不需要且不应该放行公网。
- **升级**：解压新包，重复运行上面的 `deploy.sh` 命令即可；会更新主机二进制、Web 与 Nginx 配置，保留 `/etc/eve-legion/host.env` 和 `/var/lib/eve-legion`。
- **不需要域名**：当前方案直接用公网 IP 的 Let's Encrypt 短期 IP 证书；浏览器和 EVE SSO 回调都使用 `https://<IP>/...`。

## 目录与卸载提示

- 程序：`/opt/eve-legion/`（`eve-legion-host`、`web/`、`acme.sh`）
- 配置：`/etc/eve-legion/`（`host.env`、`tls/`、`acme/`）
- 数据：`/var/lib/eve-legion/eve-legion.sqlite3`（删除前请备份；删除后 Token 加密密钥与数据全部丢失）
- systemd：`eve-legion-host.service`
- Nginx：`/etc/nginx/sites-available/eve-legion`（及 `sites-enabled/eve-legion`）
- 自动续期：`/etc/cron.d/eve-legion-acme`
