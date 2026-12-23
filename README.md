# EVE Legion

[![CI](https://github.com/MC5lan/eve-legion/actions/workflows/ci.yml/badge.svg)](https://github.com/MC5lan/eve-legion/actions/workflows/ci.yml)

EVE Online 军团管理系统的第一版实现仓库：https://github.com/MC5lan/eve-legion

核心方向：**本地优先 + 可选 SSH 远程共享主机**。同一个 Dart 主机内核既可以在手机 App 内运行，也可以作为独立服务运行在可 SSH 登录的主机上；Flutter App 通过本机回环或 SSH 本地端口转发访问它。

当前状态（0.4.1+6）：核心 Dart 包、主机认证/工作区/同步 API 和本地嵌入模式已实现；Flutter 客户端已有登录、工作区、成员、钱包（含分栏名称、最近 30 天流水与市场交易）、系统告警、资产（名称/位置/星系/Jita 估值）、建筑与燃料预警及权限界面，支持真实 EVE 登录、主机同步和远程 SSH 主机。手机端已安装使用并同步真实军团数据。

0.4.1 部署架构（前端 GitHub Pages + 后端自己的服务器）：

- 前端 Flutter Web 由 `.github/workflows/pages.yml` 构建并部署到 GitHub Pages（`https://<owner>.github.io/<repo>/`），地址走 GitHub 而不是服务器 IP；构建时按仓库路径 `--base-href /eve-legion/`，并生成运行期 `config.json`（`apiBaseUrl`、`eveClientId`、`eveRedirectUri`）。
- 后端仍部署在自己的服务器：`eve-legion-server-<版本>.tar.gz` 只包含主机二进制、HTTPS 网关（Nginx 仅代理 `/v1/` 并允许 GitHub Pages 源 CORS）、acme.sh 与 `deploy.sh`，不再包含 Web 静态文件。服务器 `https://<公网IP>/` 会 302 到 Pages 前端；浏览器通过 HTTPS 直接调用服务器 `/v1/`。
- EVE 开发者应用的 Callback URL 需改为 Pages 地址（如 `https://mc5lan.github.io/eve-legion/`），而不是服务器 IP；其余 PKCE 流程不变。GitHub 仓库需启用 Pages（Source: GitHub Actions）。
- Web 代码支持子路径部署：`config.json`、随包 `thumbs.bin` 与回调后 URL 清理都基于 `<base href>`；API 基址来自 `config.json`。
- 版本升到 `0.4.1+6`；（测试仍为 76 个）。

0.4.0 更新（Flutter Web 与服务器 SSH 部署包）：

- 新增浏览器模式：`AppServices`、`EveCatalog`、`EveImage`、`SecretStore` 等按平台条件导入，Web 版复用同一套白底 iPhone 风格界面、固定一屏主布局与二级分页窗口；浏览器直接走同源 HTTPS API，不再需要本地 SQLite 主机或 SSH 隧道。
- 浏览器 EVE 登录：PKCE verifier/state 存浏览器 localStorage，跳转 EVE 官方登录并回到 `https://<服务器IP>/auth/callback`；页面加载时自动完成 code→token 交换、主机登录/数据授权与工作区恢复。运行期配置由同源 `/config.json` 提供（部署脚本根据 `EVE_CLIENT_ID` 与公网 IP 生成），因此同一份 Web 构建可部署到不同 IP。
- 随包数据 Web 读取：`catalog.json.gz` 用 `archive` 在浏览器解压，`thumbs.bin` 用 HTTP Range 按需读取单张 WebP，不整包下载 37MB；角色头像/军团徽标走官方 CDN（已确认 CORS `*`），物品图仍全部来自随包数据。
- 服务器一键部署包：CI 新增 `server-bundle` 任务，产出 `eve-legion-server-<版本>.tar.gz`，内含主机 x86_64 二进制、Flutter Web 静态文件、Nginx 反代模板、`acme.sh` 与幂等 `deploy.sh`。在只有公网 IP 的 Ubuntu/Debian 服务器上可申请 Let's Encrypt 短期 IP 证书（约 160 小时，cron 每日自动续期）；Nginx 对公网只开放 80（证书续期）与 443，主机仍只监听 `127.0.0.1:17321`。完整步骤见部署包内 `README-DEPLOY.md`。

0.3.0 更新（随包物品数据、中文搜索、HTML 字段与一屏布局）：

- 随包物品数据：APK 内置 54,147 个 EVE 物品类型的中英文名称与描述（`catalog.json.gz`，约 4.8MB），以及 20,424 张 WebP 缩略图（`thumbs.bin`，约 37MB）：已发布物品的官方 64px 图标、128px 舰船/建筑/无人机渲染图与蓝图图片。运行时不请求物品图片 CDN，彻底避免物品图 503；仅角色头像与军团徽标仍从官方图片服务加载并本机缓存。
- 中文搜索：资产（全量搜索与位置内搜索）与市场交易的主机查询接入随包中英文词典，可按中文/英文物品名、分组名、类别名搜索（如“三钛合金”“护卫舰”“Mineral”“Frigate”）；建筑页同时匹配中英文物品名。主机只对真实物品 typeID 使用本地名称，避免与角色/空间站 ID 冲突；同步时物品英文名也可离线回退。
- HTML 字段渲染：新增 `EveHtmlText`，渲染物品标题与游戏描述中的 `<a href=showinfo:…>` / `<url=showinfo:…>` 链接、`<font color/size>`、`<color>`、`<b>/<i>/<u>`、`<br>/<p>`、实体等；浅色颜色会自动压暗以适配白底卡片。点击物品进入详情二级窗口，可看大图、中英文名、分组/类别、持仓/交易信息与描述，并可点 showinfo 链接继续查看关联物品。
- 一屏布局：指挥舱、成员、资产、财务、我的五个主界面全部改为固定一屏概览，不再需要上下滑动才能看到不同信息；列表与明细放入二级窗口。成员名单、按星系浏览、星系内位置列表、位置资产、全量物品搜索、资产变动、成员变动、数据源授权均为固定高度分页窗口（带上一页/下一页与翻页淡入动效）。大厅资产入口为汇总卡 + “按星系浏览” + 搜索/最近变动入口；成员大厅为人数/角色分布/最近变动 + 成员名单入口；财务大厅为余额卡 + 流水/交易入口 + 全部分栏余额网格；我的页面为身份卡 + 语言 + 菜单入口。
- 构建数据工具：`tooling/eve_data/build_catalog.py`（说明见 [docs/eve-data.md](docs/eve-data.md)）可从 EVE SDE 与官方图片服务重新生成上述资源。

0.2.0 更新（白底黑字 iPhone 风格重构）：

- 视觉与动效：纯白背景、黑色文字、黑色主按钮与 iOS 大标题层级、白色圆角卡片与细边框；底部悬浮毛玻璃胶囊标签栏（不提供左右滑动切页，点击即切换并淡入）；入场错峰淡入上移、按压缩放与轻触反馈、数字滚动计数、分段滑块、折叠系统卡片高度/箭头动画、加载闪动骨架、iOS 横向页面推入转场。
- 资产分类：按星系 → 持有位置（办公室、建筑、太空、舰船/容器）分层展示；`/assets/groups` 汇总接口与 `location_id` 过滤，新增空间站元数据缓存（schema v10）解析真实所属星系与空间站类型；位置内可继续分页与搜索。
- 真实图片：角色头像、军团徽标、物品图标与舰船/建筑渲染图全部来自 EVE 官方图片服务，按类型实际可用变体选择 `render`/`icon`/`bpc`/`bp` 并缓存本机；不再用字母头像、占位图标或占位图（加载中显示骨架，失败显示可点重试的刷新按钮）。
- 双语与搜索：中文/English 即时切换并记住选择；成员、资产、钱包流水、市场交易、建筑、告警、军团资料、工作区成员、位置内资产均支持搜索（资产/钱包为服务端分页搜索）。
- 主机修复：资产名称批量解析会过滤超出 int32 的位置 ID，避免整批名称缓存丢失。

详细见 [docs/progress.md](docs/progress.md)，真机验收见 [docs/acceptance.md](docs/acceptance.md)。

## 目标

- Android + iOS Flutter 客户端，真实 EVE SSO（PKCE）和 ESI 数据。
- 本地模式不依赖任何自有服务器。
- 远程模式通过 SSH 隧道连接主机，支持多管理员、角色、邀请和共享军团工作区。
- 本地/远程共用同一套核心、API 契约、数据库模型和界面。
- 主机可 24 小时同步 ESI，移动端不直接接触 ESI。

## 工作区约定

- 产品名暂用“EVE军团管理系统”，代码与仓库名用 `eve-legion`。
- 密钥、EVE client secret、SSH 私钥、数据库加密密钥均不入库。
- 参考 dsh-Go 的本地引擎/可选远程主机架构与发布方式，但不复制其代码、运行时或品牌素材（dsh-Go 为 AGPL-3.0）。

## EVE 开发者应用

仓库内置了“EVE Legion Management System”的公开 client id 与回调地址 `eveauthlegion://sso/callback`，因此本地构建默认即可发起真实 EVE SSO。可在构建时用 `--dart-define=EVE_CLIENT_ID=...` / `EVE_REDIRECT_URI=...` 覆盖。远程主机必须配置相同的 `EVE_CLIENT_ID`。**client secret 不会也不需要写入 App 或仓库**；本应用使用 PKCE 公共客户端流程。登录与数据授权默认在 App 内 WebView 中打开 EVE 官方页面，外层是 EVE Legion 品牌壳；系统浏览器仅在页面加载失败时作为备用。

## 快速验证

```bash
FLUTTER_ROOT=/path/to/flutter dart test packages/eve_core packages/eve_host packages/eve_client apps/mobile/test
FLUTTER_ROOT=/path/to/flutter dart run apps/mobile/tool/local_host_smoke.dart
FLUTTER_ROOT=/path/to/flutter dart run apps/mobile/tool/ssh_key_smoke.dart
FLUTTER_ROOT=/path/to/flutter dart run apps/mobile/tool/fuzzwork_smoke.dart
FLUTTER_ROOT=/path/to/flutter dart run apps/mobile/tool/eve_public_smoke.dart
```

移动端构建命令、EVE 开发者应用配置、Web 构建与原生工程说明见 [docs/mobile-build.md](docs/mobile-build.md)，服务器部署见 [docs/host-deployment.md](docs/host-deployment.md)。当前 76 个测试通过（eve_core 30 + eve_host 29 + eve_client 10 + App 纯 Dart 7）。

## Android 测试包

CI 每次成功构建 main 后，会把测试 APK、校验和与构建信息发布到 `ci-apk` 分支的 `.ci-apk/` 目录。可直接下载 [eve-legion.apk](https://github.com/MC5lan/eve-legion/raw/ci-apk/.ci-apk/eve-legion.apk)。这是使用仓库默认 debug 签名的 release 测试包，不是商店发布包。

## 真实图片与多语言

- 物品/建筑/舰船图片随 APP 分发（`thumbs.bin`：官方 icon / render / 蓝图 WebP 缩略图，生成时按 `/types/{id}` 可用变体选择），运行时只从本机读取；角色头像（`characters/{id}/portrait`）与军团徽标（`corporations/{id}/logo`）仍从 EVE 官方图片服务 `images.evetech.net` 加载并缓存到应用目录。EVE 官方文档允许客户端直接引用该服务。
- 语言切换入口位于“我的 → 语言”（登录页右上角也有快捷切换）；默认中文，英文词典随包内置，切换即时生效并保存在本机。
