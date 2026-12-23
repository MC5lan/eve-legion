# 进展记录

## 已完成

## 0.3.0 更新（随包物品数据与一屏布局）

- 随包物品目录：`apps/mobile/assets/eve_data/catalog.json.gz` 内置 54,147 个 typeID 的中英文名、分组/类别与描述，`thumbs.bin` 内置 20,424 张 WebP（icon 64px / render 128px / blueprint），由 `tooling/eve_data/build_catalog.py` 从 Fuzzwork SDE（2026-12-17）与 `images.evetech.net` 生成；`EveCatalog` 启动加载词典、首次需要时把缩略图二进制复制到应用支持目录并按偏移读取。31 个已发布类型在官方图片服务返回 404/400 或无图，不包含缩略图（目录中显示中性类别图标，不请求在线 CDN）。
- 中文/英文搜索：`packages/eve_host/lib/src/type_names.g.dart`（约 1.25MB）保存同样的名称/分组/类别，主机在资产与市场交易 SQL 中匹配中文名称/分组/类别；英文精确分组/类别名（Frigate/Mineral 等）也可匹配。本地名称只用于真实 typeID（避免与角色/空间站等 ID 冲突），缺失名称同步时也可先用本地英文名写入 `universe_names`。
- HTML 渲染：`EveHtmlText` 支持 EVE 字段中的 `a/url showinfo`、`font color/size`、`color`、`b/i/em/u`、`br/p/div/li/tr`、HTML 实体与未知标签剔除；浅色文字自动压暗；`ItemDetailScreen` 显示随包缩略图、中英文标题、类别/分组、描述、持仓/交易摘要，并支持点击 showinfo 链接跳转。
- 一屏布局：五个主 Tab 用 `FixedTabBody`（可自适应缩放但不滚动）改为固定一屏概览；原长列表改为二级分页窗口：`MembersListScreen`、`MemberEventsScreen`、`AssetSystemsScreen`、`AssetSystemScreen`、`AssetLocationScreen`、`AssetSearchScreen`、`AssetEventsScreen`、`DataSourcesScreen`；共享 `SecondaryHeader`、`PagerBar`、`PagedSwitcher`。资产/交易的二级列表与位置页只保留必要滚动列表或分页，主界面无需上下滑动即可看到全貌。
- 新增主机测试：`localized_catalog_test.dart`（2）与 `localized_search_test.dart`（2），覆盖中英文名称、分组/类别匹配与资产/交易中文 SQL 搜索；全仓 76 个测试通过（eve_core 30 + eve_host 29 + eve_client 10 + App 7）。

## 0.4.1 架构调整：GitHub Pages 前端 + 服务器后端

- 按用户要求改为前后端分离：`pages.yml` 构建 Flutter Web（`--base-href /eve-legion/`）→ 写入运行期 `config.json`（`apiBaseUrl`、`eveClientId`、`eveRedirectUri`）→ 上传/部署 GitHub Pages；前端地址走 GitHub（`https://<owner>.github.io/<repo>/`），后端 API 走自己的服务器 HTTPS IP。
- `app_services_web.dart` 读取 `config.apiBaseUrl` 作为 `HostApiClient.baseUri`；`web_base.dart` 从 `<base href>` 解析 `config.json`、`thumbs.bin` 资源地址与回调后 `history.replaceState` 路径，支持 Pages 子路径。
- 服务器部署包精简：`build-bundle.sh` 不再打包 Web；`deploy.sh` 不再安装静态文件；Nginx 模板只代理 `/v1/`，处理 OPTIONS 预检并返回 `Access-Control-Allow-Origin: https://mc5lan.github.io` 等 CORS 头，`/` 302 到 Pages；保留 Let's Encrypt IP 证书与每日续期。
- CI `server-bundle` 去掉 Web 构建，只编译主机并打后端包；新增 `pages` workflow（Pages 构建失败日志推 `ci-diag-pages`）。
- 版本 `0.4.1+6`；部署包 `eve-legion-server-0.4.1.tar.gz`。

## 0.4.0 更新（Web 端与服务器部署包）

- 平台分层：`app_services.dart`、`eve_catalog.dart`、`eve_image.dart`、`secret_store.dart` 改为 `dart.library.js_interop` 条件导入；IO 版保留原有 SQLite 本机主机/SSH 远程主机，Web 版 `AppServices` 以同源 `HostApiClient` + 浏览器 PKCE + localStorage/SecretStore 实现登录、数据授权、工作区恢复与退出。`language_controller` 改用跨平台 SecretStore。SSH 异常抽到 `ssh_errors.dart`；主机管理页面在 Web 用安全占位页替换。
- Web 登录回调：`EveOAuthClient.exchangeCode` 直接请求 EVE token 端点（确认返回 CORS `*`）。回调 `/auth/callback` 在 `AppServices.bootstrap()` 中读取 pending PKCE、交换 token、登录主机或提交数据授权，再 `history.replaceState` 回首页并自动恢复会话。Web 配置来自同源 `/config.json`（部署脚本写入），不需要为每个 IP 重新编译。
- Web 资源：`eve_catalog_web.dart` 用 `archive` 解压随包 gzip 词典，`EveCatalog.thumbBytes` 通过 HTTP `Range` 按需读取 `thumbs.bin`（服务端 206；若返回 200 则内存切片），缩略图 LRU 缓存；`eve_image_web.dart` 用浏览器 `Image.network` 加载头像/徽标（带骨架与重试），类型图点仍优先随包目录。新增 `web/index.html`、manifest、图标与 PWA 入口；Web 依赖新增 `archive`、`web`。
- 服务器部署包：`tooling/server/deploy.sh` + `nginx-eve-legion.conf.template` + `README-DEPLOY.md`；`tooling/server/build-bundle.sh` 把主机 AOT 二进制、Flutter Web 构建、`tooling/host/`（含 `install.sh`、systemd、`acme.sh`）打为 `eve-legion-server-<版本>.tar.gz`。`.github/workflows/ci.yml` 新增 `server-bundle` job（构建 Web → 编译主机 → 打包并上传 artifact；Web 构建失败会把日志推到 `ci-diag-web` 分支）。
- 部署脚本：保留已有 `/etc/eve-legion/host.env`（含加密密钥）与 `/var/lib/eve-legion`；安装/更新 Nginx 站点（HTTPS 443、`/v1/` 反代 `127.0.0.1:17321`、SPA fallback、`/config.json` no-store）；用 `acme.sh --cert-profile shortlived --days -2` 为公网 IP 申请 Let's Encrypt 证书（80 端口 standalone HTTP-01），每日 03:17 cron 续期；写 `/opt/eve-legion/web/config.json`。
- 文档与版本：版本 `0.4.0+5`，App 版本 `0.4.0`；测试仍为 76 个（主机 29 + core 30 + client 10 + App 7）；Web 构建与服务器包由 CI 实际构建验证。

- `eve_core`
  - EVE SSO 原生 PKCE（verifier/challenge、state、授权 URL、回调解析）。
  - EVE JWT 校验（RS256、JWKS 元数据加载/缓存、issuer、audience、expiry、sub、scp）。
  - ESI 客户端基础层：公共角色/军团/角色接口、Bearer 认证、ETag/304/分页/错误限额头。
  - EVE OAuth 公共客户端：PKCE 授权码兑换、refresh 轮换、错误映射（不包含 client secret）。
  - 游戏角色驱动的数据权限：资产/分栏/Title 要求 Director，钱包要求 Accountant/Junior_Accountant，建筑要求 Station_Manager；CEO 与 Director 等价；App 显式 `allow`/`deny` 覆盖优先级已实现。
- `eve_host`
  - SQLite schema 与迁移；账号、EVE 角色、会话、军团工作区、邀请、权限覆盖、审计日志。
  - EVE 登录证明校验后建立主机账号与不透明会话；refresh 轮换、logout 撤销。
  - 多管理员共享工作区：Director/CEO 创建工作区、一次性邀请码、工作区管理员管理权限、游戏角色优先的可见模块。
  - HTTP API（shelf）：health、EVE 登录、refresh、logout、me、工作区、邀请、权限覆盖。
  - EVE 数据源授权：数据 scope 校验、AES-256-GCM 加密保存 access/refresh token、按工作区/角色归属校验、管理员列表/撤销。
  - 同步引擎：成员/资产（分页）/钱包余额/钱包流水/钱包交易/军团建筑的 ETag + 304 校验、分页拉取、完整快照原子替换、首次同步基线、成员加入/离开事件、资产新增/移除/变更事件、失败保留旧快照并记录同步状态。
  - 多数据源回退：同步按资源 scope 列出全部 active 授权；某源返回 403/401 或 token 刷新失败时切换到下一个，直到成功或全部失败。每个资源仍会生成独立同步状态；分页与单对象接口共用回退逻辑。
  - 成员角色：schema v5 新增 `member_roles`；资源 `member_roles` 从 `/corporations/{id}/roles/` 同步角色/可授予角色（合并 base/hq/other），并刷新主机 `characters` 中该军团成员的游戏角色快照。后续数据接口权限判断立即使用新角色；新增需 `memberRoles` 权限的 `/member-roles` 数据接口。
  - 系统告警：`/alerts` 按请求派生建筑燃料（24 小时内紧急、7 天内提醒）、同步失败（按可见模块过滤，管理员可见全部资源错误）和管理员无数据源提示；最多 50 条，按严重度与时间排序。不是推送通知，也不持久化。
  - 钱包流水：schema v8 新增 `wallet_journal_entries`；资源 `wallet_journal` 逐分栏（1–7）分页同步 `/corporations/{id}/wallets/{division}/journal/`，ETag 缓存与 30 天窗口快照，失败保留旧分栏快照；内部分栏状态不以 `wallet_journal:*` 暴露，API 汇总为 `wallet_journal` 状态。新增 `/wallet-journal` 分页接口（支持 `division` 1–7 过滤、ISK 金额字符串、签名原因）并通过 `wallets` 模块门禁。
  - 钱包交易：schema v9 新增 `wallet_transactions`；资源 `wallet_transactions` 逐分栏请求最新页并用 ETag 缓存，首次同步用 `from_id` 回填最近 30 天（单次最多 50 页），之后在 ETag 变化时从最新页增量回填到已有交易，保留最近 30 天并清理更早记录；失败保留旧快照。内部分栏状态不以 `wallet_transactions:*` 暴露。新增 `/wallet-transactions` 分页接口（支持分栏过滤）；`universe_names` 名称缓存扩展到交易物品/地点/交易对象，API 返回 `typeName`、`locationName`、`clientName` 与总价字符串。
  - 资产估值：schema v7 新增 `price_quotes`；新增独立 `prices` 同步资源，按 30 分钟价格缓存 TTL 从 Fuzzwork Jita 聚合价（region 10000002）补拉缺失/过期类型。资产 API 返回 `estimatedValue`、`valuedItems`、`unvaluedItems`、`unitValue`、`pricesFetchedAt`、`priceSource`、`priceMethod`；资产页显示 Jita 卖单最低价估值、覆盖率与更新时间。
  - 建筑与燃料：名称缓存扩展到建筑类型和星系名称；`/structures` 返回 `typeName`/`systemName`。移动端新增“建筑与燃料”页面，显示建筑状态、燃料倒计时、到期时间、服务数量和预警级别；指挥舱提供燃料预警摘要卡，“我的”页提供入口。预警由客户端基于最近同步的燃料到期时间计算，尚不是主机持久化的告警/通知。
  - 军团资料：schema v6 新增 `corporation_titles`、`member_titles`、`corporation_divisions`；资源 `titles`、`member_titles`、`divisions` 分别同步 Title 定义（含角色）、成员 Title 分配和机库/钱包分栏名称。新增 `/titles`、`/member-titles`、`/divisions` 数据接口及对应权限门禁。分栏对象端点使用 ETag/Expires 单对象缓存。
  - 成员身份与权限刷新：首次成功成员同步后，主机用 active 成员快照优先于登录时保存的军团 id 判断 `isCorpMember`；成员离开军团后即使没有重新登录，数据可见性也会被收回。首次成员同步之前回退到登录快照。
  - 资产名称缓存：schema v4 新增 `universe_names`，通过公开 ESI `/universe/names/` 批量解析资产类型与位置名称；成功响应的未命中 id 会负缓存，查询失败不破坏资产快照。数据 API 返回 `typeName`、`locationName` 及类别，资产变动包含物品名称。
  - 数据 API：`/members`、`/member-events`、`/assets`、`/asset-events`、`/wallets`、`/wallet-journal`、`/wallet-transactions`、`/structures`、`/alerts`、`/sync-status`、手动 `/sync`；读写接口按当前角色的有效模块门禁，非管理员不能手动触发同步。
  - schema v10：新增 `universe_stations` 缓存空间站所属星系与类型；`/assets` 支持 `location_id` 和星系/位置类型字段；新增 `/assets/groups`（按星系 → 位置聚合，包含条目数、类型数、数量、估值、估值缺失数）。
  - 主机可执行程序：`apps/host` 读取环境变量、监听 `127.0.0.1`、定时 worker 调用 `syncAllDue`、优雅退出；已编译为 AOT 并实际启动验证 `/v1/health` 返回 200。
  - 部署预设：`build-linux.sh`、`install.sh`、systemd 单元、`add-manager-key.sh`（将 SSH 公钥限制为仅转发到主机 API）。
  - 服务端测试：覆盖登录、工作区、邀请、角色可见性、App 例外、会话轮换、本地主机 secret、Token 加密和授权管理。
- `eve_client`
  - 类型化 `HostApiClient`：登录/会话刷新、工作区、邀请、权限例外、数据授权、同步状态、成员/资产/钱包/建筑接口；支持本地主机 secret、401 后自动 refresh 并重试一次。
  - 新增 10 个 Mock HTTP 客户端测试（登录、401 refresh 重试、错误码、健康检查、工作区管理调用、资产名称字段解析、Title/分栏解析、钱包流水分栏/分页解析、钱包交易解析、告警解析）。
- Flutter 客户端（`apps/mobile`）
  - 启动时由 `AppServices` 启动本地嵌入主机 isolate（SQLite + 加密的 EVE token），读取会话并进入应用；启动失败有独立错误页。
  - 视觉（0.2.0）：白底黑字 iPhone 风格（iOS 大标题字号层、白色圆角卡片/细边框、黑色主按钮、圆形浅灰图标按钮、悬浮毛玻璃胶囊 Tab 栏）；不提供左右滑动切页，点击 Tab 淡入切换并保持各页状态。
  - 登录页（EVE PKCE，client id 缺失时给出构建提示）、工作区引导页（创建/邀请码）、底部 5 个 Tab：指挥舱、人员、物资、财务、我的。
  - EVE 登录与数据授权默认在 App 内 WebView 中打开 EVE 官方页面，外层为品牌外壳（顶栏、来源 host、加载进度、错误重试）；不向官方页面注入 CSS/JS，不读取或保存 EVE 密码。加载失败时错误页提供系统浏览器备用入口。
  - 指挥舱：角色/工作区、数据授权、管理员手动同步、同步状态、可见模块与例外摘要。存在告警时显示摘要卡和“查看系统告警”入口；告警页显示主机派生的紧急/提醒告警、燃油与同步失败详情，并可下拉刷新。
  - 人员：成员列表、加入/离开变动、按游戏角色门禁；有 `memberRoles` 权限时显示成员的游戏角色标签，有 `memberTitles` 权限时显示头衔标签（头衔名称按 `titles` 权限解析）。财务：钱包余额与合计，有 `divisions` 权限时显示钱包分栏名称；“钱包流水”页面支持分栏筛选、分页、金额方向/余额/签名原因；“市场交易”页面显示买卖方向、物品/地点/交易对象名称、数量、单价、总价与时间，同样支持分栏筛选和分页；两者按 `wallets` 权限门禁。物资：资产名称/位置/数量/分栏列表、分页加载、最近资产变动、按游戏角色门禁，机库分栏名称来自分栏数据。我的：身份、数据源列表/撤销、主机信息、刷新权限与退出。
  - 军团资料页：展示军团头衔定义及机库/钱包分栏名称，按 `titles`/`divisions` 权限显示。
  - 会话控制器覆盖登录、创建工作区、邀请码、切换工作区、单独 EVE 数据授权、手动同步、刷新与退出，以及中文错误映射。
  - 多语言：全界面中文/English 可即时切换并持久化（`lib/l10n/`，486+ 条中文模板与英文词典，变量占位符保持不变）；切换入口在“我的 → 语言”和登录页顶部。切换语言时重建根页面并保留当前 Tab。
  - 真实图片：新增 `EveImage`/`EvePortrait`/`EveTypeIcon`，使用 EVE 官方图片 CDN（军团徽标、角色头像、物品/建筑图标，蓝图副本用 bpc），首次加载后缓存到应用目录，失败时回退到字母/图标占位；资产、成员、建筑、市场交易、资料、数据源与顶栏均已接入。
  - 搜索：成员、建筑、告警、军团资料、工作区成员为即输即筛；资产、钱包流水、市场交易使用主机端 `q` 查询并支持分页搜索与 350ms 防抖。主机 `/assets`、`/wallet-journal`、`/wallet-transactions` 新增 `q` 参数（名称/描述/原因/交易对象/ID 模糊匹配，LIKE 特殊字符转义）。
  - 指挥舱重做：真实钱包合计、资产估值、成员数、建筑数与燃料摘要、告警卡、同步状态、可见范围与快捷入口；成员页加头像/搜索/活跃筛选；资产页加真实图标、整合统计与估值卡；财务/我的页收紧层级，“我的”加入语言切换、真实头像与军团徽标。
  - 资产名称解析修复：ESI `/universe/names/` 只接受 int32 ID；主机现在过滤超出范围的玩家建筑位置 ID（并缓存为未命中）后再分批请求，避免整批名称解析失败。
  - 动效：品牌标持续轻浮动、内容错峰淡入上移（`Reveal`）、按压缩放 + 轻触反馈（`PressableScale`）、数值滚动计数（`AnimatedNumber`）、分段控件滑块（`AppSegmented`）、星系折叠卡片 AnimatedSize/AnimatedRotation、骨架闪动（`SkeletonBox`/`ListSkeleton`）、Tab 切换淡入、iOS 风格页面推入转场；遵循“一屏看全貌、不同入口分别查看”。
  - 真实图片：0.2.0 移除全部字母头像/图标占位图；角色头像、军团徽标、物品与建筑图片来自 EVE 图片服务，按 `/types/{id}` 变体选择 `render`（舰船/建筑）/`icon`/`bpc`/`bp`，首次加载后磁盘缓存；加载中为闪动骨架，失败显示刷新按钮（点击重试）。
  - 资产分组：schema v10 新增 `universe_stations`，同步时用公共 `/universe/stations/{id}/` 缓存空间站所属星系与类型；资产 API 增加 `systemId`/`systemName`/`locationTypeId` 与 `location_id` 过滤，新增 `/assets/groups` 按星系与位置聚合；移动端资产页默认显示汇总 + 星系卡片（可展开为办公室/建筑/太空/舰船容器位置行并显示真实位置图片），点位置进入分页、可搜索的位置资产页；搜索框对全部资产服务端搜索。
  - App 纯 Dart 测试 7 个：3 个认证测试（登录回调驱动 PKCE 换取 token、关闭登录取消、state 不匹配拒绝）、2 个告警文案测试和 2 个中英文词典/切换测试。
  - 客户端源文件已通过 `dart analyze`；本机嵌入式主机 isolate 通过 Linux pure-Dart 冒烟启动，`/v1/health` 与本地 secret 校验通过。
- 远程主机（SSH）
  - `RemoteHostProfile` 与安全存储：主机配置、App 生成的 Ed25519 私钥、每个远程主机的会话/上次工作区、当前主机选择。
  - `SshHostConnection`：`dartssh2` 公钥认证、主机密钥首次确认/指纹不匹配拒绝、只监听 `127.0.0.1` 的随机本地端口转发到主机 API。
  - AppServices 在启动时恢复上次主机；远程不可达时回退本机并保留提示。切换主机时按主机保存/恢复会话与工作区，关闭旧隧道。
  - 主机管理页：添加/删除主机、复制公钥和授权说明、首次连接指纹确认、远程连接、切回本机；登录页与“我的”显示当前本机和远程主机。
  - 工作区管理页（仅管理员）：创建管理员/成员邀请码并复制、成员列表、每个成员的模块级“跟随角色/允许/拒绝”例外授权。入口位于指挥舱和“我的”。
  - 验证：本机 `sshd` 上实测 App 生成的 Ed25519 密钥登录、未知主机指纹拦截、错误指纹拒绝、SSH 转发后的 `/v1/health` 访问均通过。
- 平台工程
  - 按 Flutter 3.50 模板生成 `apps/mobile/android` 与 `apps/mobile/ios`，应用 ID `com.evelegion.app`，iOS 使用 Swift Package Manager。
  - EVE 回调已登记为 `eveauthlegion://sso/callback`，Android Intent Filter 与 iOS URL Types 使用同一 scheme。AppConfig 默认内置已提供的公开 client id，可用 `EVE_CLIENT_ID`/`EVE_REDIRECT_URI` 覆盖；client secret 未写入仓库或客户端。
  - Android 添加 INTERNET、仅 localhost 允许明文；iOS 添加本地网络 ATS 例外与 Keychain entitlements（flutter_secure_storage）。
  - Android launcher 名称 `EVE军团`，版本号来自 `0.4.0+5`。
  - GitHub Actions（run 50789757721，0.1.0 版本）已实际运行通过：Ubuntu 的主机分析/68 个测试/主机 AOT 编译、JDK 21 的 Android release APK 构建与 artifact 上传、macOS 的 iOS 无签名 release 构建全部成功。Android 构建同时把 APK/校验和发布到 `ci-apk` 分支。
  - 部署构建：`tooling/host/build-linux.sh` 改为把主机所需的纯 Dart 包复制到临时 workspace 后独立编译，不要求 Flutter SDK；脚本已在本机无 Flutter 环境下验证并生成的 AOT 主机通过 `/v1/health`。
- 工具链：Dart SDK 3.14.4 安装于本机并以测试验证。

## 当前验证

```bash
cd /root/workspace/eve-legion
FLUTTER_ROOT=/root/tools/flutter /root/tools/dart-sdk/bin/dart analyze apps/mobile apps/host packages/eve_client packages/eve_core packages/eve_host
FLUTTER_ROOT=/root/tools/flutter /root/tools/dart-sdk/bin/dart test packages/eve_core packages/eve_host packages/eve_client apps/mobile/test
FLUTTER_ROOT=/root/tools/flutter /root/tools/dart-sdk/bin/dart run apps/mobile/tool/local_host_smoke.dart
FLUTTER_ROOT=/root/tools/flutter /root/tools/dart-sdk/bin/dart run apps/mobile/tool/ssh_key_smoke.dart
FLUTTER_ROOT=/root/tools/flutter /root/tools/dart-sdk/bin/dart run apps/mobile/tool/fuzzwork_smoke.dart
FLUTTER_ROOT=/root/tools/flutter /root/tools/dart-sdk/bin/dart run apps/mobile/tool/eve_public_smoke.dart
```

当前 76 个测试通过（eve_core 30 + eve_host 29 + eve_client 10 + app 纯 Dart 7）；Flutter 客户端与所有 Dart 包 `dart analyze` 无问题；本地主机 isolate 冒烟、AOT 主机临时数据库实际启动（`/v1/health` 200、优雅退出、schema v9）与 SSH 密钥生成/OpenSSH 往返检查通过；本机 sshd 上的 SSH 隧道冒烟也通过（该冒烟需要临时启动 sshd，不随 `dart test` 自动运行）；Fuzzwork 真实价格源冒烟也通过；真实 EVE 授权端点、公共 ESI 名称接口与 JWKS 冒烟通过。GitHub Actions 已实际通过主机、Android release APK 和 iOS 无签名 release 构建；本机仍无法直接执行 Flutter。

## 尚未完成（下一阶段）

- 主机侧 SSH 部署的真实服务器联调；多管理员共享远程工作区的端到端验证；真实受限 SSH 用户上的 App 连接测试。
- 远程连接断线后的自动重连（当前请求失败后可重新连接/切换主机，未做后台自动重连）。
- SSE/推送通知：当前系统告警由主机按请求派生，需要手动刷新，没有后台推送或 SSE；客户端仍保留本地燃料倒计时提示。
- 容器/舰船位置的完整资产层级路径；更多军团资料与告警界面。
- 多数据源回退未缓存成功源偏好：首个失败源会在下次同步再次先尝试（功能正确，但可能多一次失败请求）。
- 多 EVE 角色账号绑定；Windows/macOS/Linux 客户端不在第一版范围。
- 真实 EVE 交互登录/军团数据授权联调：需要已安装的 App 或可捕获回调的浏览器会话，由用户本人完成 EVE 登录；之后还需真实军团权限验收。当前已验证真实授权端点接受 login 与全部数据 scope 并跳转 EVE 登录、真实 ESI 公共名称接口和真实 JWKS 可访问。
- App 内 EVE 登录 WebView 的真机验证：Android/iOS 上 EVE 官方登录页是否允许内置浏览器、custom scheme 回调拦截是否稳定、商店审核是否会接受该登录方式；本机没有可执行 Flutter 工具链，尚未实机测试。
- 真实设备安装与发布：CI 已通过 Android/iOS 编译，但当前尚未在真实手机安装 APK 进行登录验收，也未配置商店签名与发布流程。

## 已知环境限制

- 本机为 Android ARM64 proot。Flutter 官方 Linux SDK 下载的是 x64 包，本机无法直接运行 `flutter`；移动端构建/Flutter 测试需在 Linux x64 CI 或 macOS CI 上进行。后端与核心 Dart 代码可本机测试。
- 远程主机最终仍需要一台可 SSH 的常开机器；代码与部署脚本先准备好。
