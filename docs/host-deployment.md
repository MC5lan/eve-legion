# 主机端部署预设

主机端是 `apps/host` 的 Dart AOT 可执行文件，API 只监听 `127.0.0.1`。管理员 App 通过 SSH 本地端口转发访问它；SSH 是唯一网络入口，不需要域名、TLS 或公开 API 端口。

## 构建

在 Linux 构建机或 CI 上（只需要 Dart SDK 3.14+，不需要 Flutter）：

```bash
tooling/host/build-linux.sh
```

脚本会把主机需要的纯 Dart 包复制到临时 workspace，独立解析依赖并编译，不把 Flutter App 纳入主机依赖；产物：`build/eve-legion-host`（目标架构的 Linux 二进制）。

## 安装

把二进制和 `tooling/host/` 复制到服务器后：

```bash
sudo env EVE_CLIENT_ID=<EVE开发者应用 client_id> \
  bash tooling/host/install.sh /tmp/eve-legion-host
```

脚本会：

- 创建 `evelegion` 系统用户和 `/var/lib/eve-legion`；
- 安装 `/opt/eve-legion/eve-legion-host` 与 systemd 服务；
- 生成 32 字节随机 Token 加密密钥，写入 `/etc/eve-legion/host.env`；
- 启动并设置为开机自启。

App 仓库内的公开 EVE client id（`apps/mobile/lib/core/config/app_config.dart`）与主机安装使用的 `EVE_CLIENT_ID` 必须一致。client secret 不需要也不应写入 App 或主机环境。

`EVE_TOKEN_ENCRYPTION_KEY` 不在仓库中；丢失后已保存的 EVE 数据源 Token 无法解密，需要重新授权。主机启动/同步失败时查看：

```bash
journalctl -u eve-legion-host -f
```

## 管理员 SSH 公钥

每位管理员在 App 里生成自己的 SSH 密钥，把公钥交给主机管理员。主机管理员执行：

```bash
sudo bash tooling/host/add-manager-key.sh 'ssh-ed25519 AAAA... manager-name'
```

生成的 `authorized_keys` 行会禁用交互式 shell/PTY，只允许转发到 `127.0.0.1:17321` 的主机 API。管理员在 App 中保存主机地址、SSH 用户名 `evelegion`、自己的私钥和主机指纹。

App 内流程：

1. 在登录页或“我的 → 主机管理”中打开主机页，点击“添加远程主机”。
2. 填写 SSH 地址、SSH 用户名（默认 `evelegion`）、SSH 端口和主机 API 端口（默认 `17321`）。App 会生成 Ed25519 密钥，并在保存前不显示私钥；公钥可从主机卡片或“主机已添加”弹窗复制。
3. 把整行公钥交给主机管理员，执行上面的 `add-manager-key.sh`。
4. 回到主机页点击“连接这台主机”。首次连接会显示 SHA256 主机指纹；请与主机管理员通过可信渠道核对后选择“信任并继续”，App 会固定该指纹。之后若指纹变化，连接会被拒绝。
5. 连接成功后 App 通过 SSH 隧道访问主机；如远程主机有已保存会话会直接进入，否则进入 EVE 登录页。当前主机可以从登录页或“我的”切回本机。

远程主机不设置 `EVE_HOST_LOCAL_SECRET`（这是给 App 内本机嵌入主机用的）；同一套 `EVE_CLIENT_ID` 必须同时用于 App 构建和主机环境。远程主机 API 只监听回环地址，不能依赖 SSH 登录本身获得数据权限。

建议服务器防火墙只保留 SSH 端口；API 端口不对外开放。

## 主机与 App 的数据流

1. App 通过 SSH 转发访问主机 REST API。
2. App 用 EVE PKCE 取得最小身份 scope 的 access token，交给主机校验后换取主机会话。
3. 工作区管理员通过 App 把带数据 scope 的 EVE 授权交给主机；主机加密保存 refresh token，并在主机 worker 中 24 小时同步。
4. App 的数据接口请求会按主机端保存的游戏角色（Director/Accountant/Station_Manager 等）和显式 App 例外授权过滤。

## SSH 连接验证

```bash
ssh -N -L 17321:127.0.0.1:17321 evelegion@<server>
curl http://127.0.0.1:17321/v1/health
```

App 的 SSH 客户端会使用同一模式。主机指纹、API 监听地址和端口都以服务器 `/etc/eve-legion/host.env` 为准。

本仓库还提供 `apps/mobile/tool/ssh_tunnel_smoke.dart`，可在测试用的本地 sshd 上验证 App 生成的密钥、主机指纹固定和 HTTP 转发；它不会自动启动 sshd。

## 已保留但未在本次主机预设中启用的部分

- 自动从 App 上传二进制并安装主机的向导（部署脚本已可手动通过 SSH 执行）。
- 系统级推送（APNs/FCM）需要后续推送凭据。
- 公网 HTTPS 入口不是必须的；如果以后改用公网 API，再单独设计 TLS/网关和认证。


## 公网 IP + HTTPS Web 模式（0.4.0 旧方案，0.4.1 已改为前端 Pages）

> 0.4.1 起前端托管在 GitHub Pages，服务器部署包只提供 HTTPS API + CORS，不再托管 Web；EVE 回调地址改为 Pages 地址。以下旧说明仅保留历史参考。


如果使用 CI 的 `server-bundle` 产物 `eve-legion-server-<版本>.tar.gz`，可以直接在 Ubuntu/Debian x86_64 服务器上部署 Web 端和主机：

```bash
scp eve-legion-server-<版本>.tar.gz root@<公网IP>:/tmp/
ssh root@<公网IP>
cd /tmp && tar xzf eve-legion-server-<版本>.tar.gz && cd eve-legion-server
EVE_CLIENT_ID=<EVE client id> PUBLIC_IP=<公网IP> bash deploy.sh
```

- 主机仍只监听 `127.0.0.1:17321`；Nginx 对外提供 `https://<公网IP>/`（Flutter Web）与 `/v1/` 反向代理，SSH 隧道方式可以继续并存。
- 没有域名时使用 `acme.sh --cert-profile shortlived --days -2 -d <公网IP> --standalone` 申请 Let's Encrypt IP 短期证书（约 160 小时），cron 每天续期；需要公网 TCP 80 与 443 放行。
- EVE 开发者应用的 Callback URL 必须是 `https://<公网IP>/auth/callback`；Web 的 Client ID 来自 `/opt/eve-legion/web/config.json`（由 `host.env` 的 `EVE_CLIENT_ID` 生成）。
- 手机 App 仍连接旧主机时需保证 App 构建使用的 `EVE_CLIENT_ID` 与服务器主机一致，否则主机校验 token audience 会失败。
- 详细说明见部署包内 `README-DEPLOY.md`（仓库源文件 `tooling/server/README-DEPLOY.md`）。
