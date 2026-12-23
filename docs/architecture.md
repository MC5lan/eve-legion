# EVE Legion 架构

> 状态：第一版实现基线。目标平台 Android + iOS，主机端目标 Linux x86_64 / arm64。
>
> 实现现状（2026-12-21）：主机内核、本地嵌入模式、Flutter 基础界面、Android/iOS 工程以及 SSH 远程连接（主机配置、App 密钥、主机指纹固定、回环端口转发和主机管理页）已落地；成员/角色/头衔/分栏快照与主机角色权限刷新、资产名称/位置解析、分页资产明细、Fuzzwork Jita 资产估值、钱包流水分页、钱包交易明细、主机派生告警与客户端建筑燃料预警已实现；多角色账号绑定、数据库加密和 SSE/推送仍在后续阶段。本文其余部分描述第一版目标，当前进度以 [progress.md](progress.md) 为准。

## 1. 产品边界

第一版提供：

- EVE SSO 原生 PKCE 登录；一个 App 可管理多个军团工作区和多个 EVE 角色。
- 本地模式：主机内核运行在 App 内，不依赖自有服务器。
- 远程模式：主机内核作为 Linux 服务运行；App 通过 SSH 本地端口转发访问，不暴露公网 API。
- 远程主机支持多个管理员账号、工作区管理员、一次性邀请码和共享军团工作区；数据可见性默认跟随 EVE 游戏角色，App 只保留“例外授权”。
- 军团成员、资产、钱包、建筑/燃料的同步、缓存、快照差异和本地通知。
- 真实的 EVE ESI 同步；估值使用 Fuzzwork Jita 聚合价的独立价格源。

第一版不提供游戏内写操作、审批/SRP、Doctrine 库存、工业/蓝图、合同/市场、击杀/出勤、AI 简报、系统级推送。接口和数据模型为后续模块保留扩展空间。

## 2. 参考 dsh-Go 的部分

参考 [dsh-Go](https://github.com/ccch1mneyyy/dsh-Go) 的以下做法：

- Flutter 作为共享客户端，纯 Dart 包承载领域逻辑，原生宿主只处理平台能力。
- “本机引擎”与“远程主机”两种运行方式，HTTP/WS 仅在本机回环或隧道内使用。
- SSH 本地端口转发的远程主机连接方式，以及主机指纹/密钥登录。
- CI 构建 APK 与未签名 iOS IPA；不依赖常驻云端服务器即可运行本地模式。

不采用 dsh-Go 的 Node/PRoot/NodeMobile 运行时、手机操控、云端市场和品牌素材。EVE 应用的核心直接使用 Dart；本地模式不需要额外 JS/Node 运行时。dsh-Go 是 AGPL-3.0，本项目只参考公开架构，不复制其代码或脚本。

## 3. 运行拓扑

```text
Flutter App
  └─ HTTP client ──► 本地主机（App 内 Dart isolate，127.0.0.1:随机端口）
  OR
  └─ SSH 本地转发 ──► 远程主机（Linux 服务，127.0.0.1:17321）
                         │
                         ├─ SQLite（军团数据、缓存、同步状态、账号与权限）
                         ├─ ESI 客户端与同步 worker
                         └─ EVE SSO 校验、Token Vault、价格源
```

App 只通过主机 API 获取数据；本地和远程的主机端使用同一套服务代码。远程主机 API 只监听回环地址，SSH 是唯一入口；本地主机使用随机端口和每次启动生成的本地 Bearer Token。

### 包结构

- `apps/mobile/`：Flutter UI、平台接入、本机主机启动器、SSH 隧道客户端。
- `packages/eve_core/`：纯 Dart 领域模型、ESI 客户端、PKCE 辅助、同步与缓存算法。
- `packages/eve_host/`：纯 Dart 主机服务、认证/角色/邀请、REST API、worker、SQLite 迁移。
- `packages/eve_client/`：App 使用的主机 API 客户端和 DTO。
- `apps/host/`：Linux 主机可执行文件入口、部署和初始化命令。
- `tooling/`：主机安装、systemd、云初始化、发布和 CI 脚本。
- `docs/`：架构、接口和部署文档。

## 4. 登录与账号

### 4.1 EVE SSO

- App 默认在内置 WebView 中加载 EVE 官方 SSO 页面，并在外层提供 EVE Legion 品牌壳；仍使用 Authorization Code + PKCE，不携带 client secret。应用不向官方页面注入 CSS/JavaScript、不自行收集 EVE 密码。仅当内置页面加载失败时提供系统浏览器备用入口。该选择偏离 RFC 8252 对原生 OAuth 使用外部用户代理的建议，需要在真实 Android/iOS 上验证 EVE 页面兼容性、回调拦截与商店审核约束。
- 回调使用 EVE 开发者后台登记的 native 自定义 scheme；当前应用使用 `eveauthlegion://sso/callback`，Android/iOS 已登记同一 scheme。
- App 在本地生成 PKCE verifier、state 并验证回调；在 App 内换取 EVE access/refresh token，校验 EVE JWT 的 issuer、audience、expiry 和 scope。
- 登录时只申请身份/角色最小权限；启用数据同步再单独申请数据 scope。

第一版数据 scope：

`esi-characters.read_corporation_roles.v1`、`esi-corporations.read_corporation_membership.v1`、`esi-corporations.read_titles.v1`、`esi-corporations.read_divisions.v1`、`esi-assets.read_corporation_assets.v1`、`esi-wallet.read_corporation_wallets.v1`、`esi-corporations.read_structures.v1`。

### 4.2 两个 API 的认证

- **本地模式**：主机在 App 内启动，持有启动时生成的本地 Token；无需用户账号。EVE 数据授权由 App 完成 PKCE 后把 Token 交给本地主机。
- **远程模式**：App 登录远程主机时，把一次最小 scope 的 EVE access token 作为身份证明发给主机。主机校验 JWT 后签发自己的 access/refresh session；账号、邀请和工作区管理权限属于主机账号体系。EVE 后续数据同步所需的 refresh token 另行授权并单独上传，不与登录凭证混用。
- 主机不接受或保存 EVE 密码；不依赖公网 OAuth 回调。
- 主机离开公网也可工作：SSH 握手是隧道，API 认证仍在主机 API 层完成；拥有 SSH 访问权不等于拥有数据访问权。
- 数据源可以由 CEO/总监一次性授权：主机用其 EVE Token 持续同步，再按每个管理员当前的游戏角色（以及少量 App 例外授权）把筛选后的数据分发给其他管理员。其他管理员仍要用 EVE 登录证明身份，但不需要自己拥有数据 scope，也拿不到数据源 Token。

### 4.3 多用户、角色与邀请

- 主机账号以 EVE 身份（character）为入口；账号可通过再次 EVE 登录绑定多个角色。
- **不复制一套 `director` / `finance` 数据角色。** 数据可见性默认由 EVE 游戏角色决定：主机定期用有权限的数据源读取军团成员角色，并按 ESI 各端点声明的角色要求映射。例如：成员列表要求是军团成员；资产、成员 Title、分栏名称要求 Director；钱包要求 Accountant 或 Junior_Accountant；建筑要求 Station_Manager；查看全军团成员角色要求 Personnel_Manager 或可授予角色。映射以当前 ESI 的 `x-required-roles`/端点的角色说明为准，并用测试锁定。
- App 只保留最小的工作区管理身份：`workspace admin`（第一版可只有一个 owner）负责管理主机、邀请、SSH 公钥、数据源和例外授权。这个身份本身不自动带来 corp 数据查看权；管理操作写审计日志。
- 游戏角色是默认基线；工作区管理员可以按模块给某个用户设置显式例外：`allow`（例如让没有 Accountant 的管理员看钱包汇总）或 `deny`（临时屏蔽某模块）。优先级：显式例外 > 游戏角色映射 > 无访问权。没有设置例外时完全跟随游戏角色，界面和审计里标明权限来源。第一版数据接口仍为只读。
- 现实限制：ESI 能表达的是端点级角色要求，不能完整复刻游戏客户端内的细粒度权限（例如具体某个机库分栏、容器或钱包分栏的访问权）。因此“游戏角色优先”是尽量贴近，不代表与游戏内每个界面 100% 一致；这类差异通过 App 例外授权处理，并在界面上解释原因。
- 军团工作区以 `corporation_id` 为边界。创建者必须通过 ESI 校验当前角色属于该军团且具备 Director/CEO 权限；同一军团在主机内只有一个工作区。
- `workspace admin` 生成有期限的一次性邀请码；被邀请者用 EVE 登录并兑换邀请码后获得工作区成员资格。
- 数据源授权由工作区管理员用自己的 EVE 角色完成；主机记录每个授权角色能覆盖的 scope 和资源，不共享总监 Token。
- 每个管理员要使用远程主机，还需要通过 SSH 访问主机。App 生成 SSH 密钥，主机管理员在服务器上授权公钥；建议使用受限 SSH 用户和仅允许转发到主机 API 的 `permitopen` 规则。
- 主管道不能依赖 CEO 的 SSH 会话常驻：主机上的服务由 systemd 等进程管理器常驻，SSH 只负责管理、部署以及管理员客户端到主机的连接。CEO 断开 SSH 不会停止同步和分发。其他管理员需要对外的手机主动连主机（手机通常没有公网入站地址）；主机在已建立的连接上推送，离线客户端重连后补拉。

## 5. SSH 传输

- App 使用 `dartssh2` 连接主机，校验主机指纹后保存 profile；认证优先使用 App 内生成的 Ed25519 密钥，私钥存系统安全存储。
- 主机 API 绑定 `127.0.0.1:17321`。App 在本地打开随机端口，通过 SSH 转发到该地址；不开放任何公网 API 端口，也不需要域名或 TLS 证书。
- SSH 连接断开时，未完成的 API 请求失败并回到可重试状态；不在连接重建后自动重放已变更数据的写请求。
- 第一版提供主机的 SSH 连接配置和测试；自动从 App 安装主机可以后续加入，部署脚本本身支持通过 SSH 执行。
- 实时性：主机提供 SSE 事件流（经隧道）；连接中的管理员客户端可实时收到同步完成和告警。SSH 连接或 App 在后台断开时，事件保留在主机，恢复后按游标补拉；系统级推送仍需要后续的 APNs/FCM 凭据。

## 6. ESI 同步与缓存

- R1 资源：军团成员、成员角色、成员 Title、资产、资产名称/位置、钱包余额、钱包分栏名称、钱包 journal、钱包 transactions、军团建筑（`fuel_expires`）。
- 主机 worker 按“工作区 + 端点 + 参数”调度；遵守 ESI `Expires`/`ETag`，带 `If-None-Match`，304 时复用缓存，按 `X-Pages` 拉全。资源单飞锁、抖动和优先级；SSH 断开不影响远程主机同步。
- 401：刷新 EVE Token 后重试一次；403：记录为角色/scope 缺口，不频繁重试；420/429/5xx：指数退避。持久化每资源的最后成功、过期、错误和重试时间。
- 快照：资产、成员、角色/Title 先写 staging，只有全部分页成功才整体替换；部分失败保留旧快照，不产生假事件。首次成功快照只建立基线。
- 加工：资产沿 `location_id` 解析根位置；批量解析名称和位置并缓存；钱包条目按 ESI ID 幂等；journal 仅能回看 30 天，后续增量保存。
- 资产事件只表示与上次完整快照的“出现/消失/数量或位置变化”，不推断是否被盗。成员事件只在完整成员列表之间比较。
- 估值：价格源独立；默认 Fuzzwork Jita 聚合价，按 type_id 批量取并缓存；失败保留上次价格并标旧。总览显示“估计值”和来源时间；BPC 估值不精确。
- 本地模式的主机内核运行在 App 内，App 在前台/恢复/手动刷新时驱动同步；本地通知可基于最后一次同步结果安排，但不能保证后台持续同步。
- 远程模式的主机 24 小时运行 worker。移动端只读主机数据，并可在本地保留最近视图缓存；离线显示时标过期。

已知限制：ESI 不提供全军团精确最后上线时间；资产没有逐笔移动流水，变化靠快照 diff；钱包 journal 只有 30 天窗口。

## 7. 数据模型

主机使用 SQLite WAL。当前本地和远程模式都使用普通 SQLite；EVE access/refresh token 在应用层用 AES-256-GCM 加密，数据库文件本身尚未接入 SQLCipher（计划中）。实现使用 `sqlite3` 2.x。目标表分为：

- 认证/租户：`accounts`、`characters`、`account_characters`、`sessions`、`corporations`、`corp_memberships`、`corp_invitations`、`eve_authorizations`、`permission_overrides`、`workspace_admins`。
- 同步：`esi_sync_state`、`sync_runs`、`static_types`、`static_locations`、`price_quotes`。
- 军团数据：`members`、`member_roles`、`member_titles`、`member_events`、`assets_current`、`asset_events`、`asset_value_daily`、`wallet_balances`、`wallet_journal_entries`、`wallet_transactions`、`structures`。
- 运营：`alerts`、`notifications`、`audit_logs`、`corp_settings`。

规则：

- 所有租户表带 `corporation_id`；64 位 ID 与 ISK 金额在 API 边界使用字符串，数据库保存整数/精确数值。
- 变化事件只能由完整成功快照生成；唯一约束防重复。资产当前表使用 staging 表原子切换。
- EVE refresh token 在主机内用 AES-256-GCM 加密；系统日志脱敏，禁止记录 Token、密码、SSH 私钥。
- 主机 session 使用短寿命 access + 轮换 refresh，持久化只保存 refresh 的哈希；退出/撤销立即失效。
- 默认保留：当前状态和日估值长期保留；变化事件和通知 180 天；审计 1 年；可配置并按军团删除。

## 8. API 约定

主机 API 使用 `/v1` REST + OpenAPI，两个模式共用：

- 认证/账号：本地 bootstrap、远程 EVE 登录证明、session 刷新/退出、账号/工作区管理关系。
- 工作区：军团工作区、成员、邀请、数据授权健康、当前游戏角色和每个模块的有效权限（含例外来源）。
- 数据：`/members`、`/assets`、`/wallets`、`/wallet-journal`、`/wallet-transactions`、`/structures`、`/alerts`、`/titles`、`/divisions`、`/sync-status` 等已实现；资产、钱包流水、钱包交易分页接口支持 `q` 搜索参数（匹配名称、描述、原因、交易对象和 ID）。`/overview`、`/notifications` 与 SSE `/events` 仍为规划项。
- 写接口只做工作区/账号/邀请/通知状态；不执行任何游戏内操作。

当前成功响应使用 `{data: ...}`，错误为 `{error: {code, message}}`。后续目标是增加 `meta.freshness`（最后成功时间、stale、权限缺口）和结构化 `details/requestId`；没有成功同步的数据不能冒充为完整的空数组。

## 9. 客户端

- 底部 5 个 Tab：指挥舱、人员、物资、财务、我的；顶部为工作区切换、同步状态、通知。
- 本地/远程模式都用同一个 API 客户端；界面不区分数据来自哪种主机。
- 设计（0.2.0）：白底黑字 iPhone 风格（iOS 大标题字号、白色圆角卡片与细边框、黑色主按钮、圆形浅灰图标按钮、悬浮毛玻璃胶囊 Tab 栏），不使用星空、霓虹或深色背景；Tab 不提供左右滑动切页，点击淡入切换，各入口一屏显示全貌，详细内容通过可展开卡片/独立页面进入。
- 动效：品牌标浮动、错峰淡入上移、按压缩放与轻触反馈、数值滚动、分段滑块、折叠卡片高度/箭头动画、闪动骨架、iOS 推入转场。
- 图片（0.3.0）：物品名称/描述/缩略图随 App 包分发，运行时从 `EveCatalog` 的 `thumbs.bin` 偏移读取（官方 icon/render/蓝图 WebP）；角色头像与军团徽标仍来自 EVE 官方图片服务并缓存。加载中显示骨架，不使用占位内容。
- 布局（0.3.0）：五个主 Tab 固定一屏、无纵向滚动（`FixedTabBody`），长列表与详情为二级窗口；资产/成员/数据源列表使用分页栏（`PagerBar` + `PagedSwitcher`），并保留可滚动列表窗口（如钱包流水、交易、建筑、告警）。
- 文本（0.3.0）：`EveHtmlText` 渲染 EVE 游戏字段中的 HTML 标记与 showinfo 链接；`EveCatalog` 提供中英文物品名与描述；主机 `LocalizedCatalog` 支持中文资产/交易搜索与同步名称回退。
- 资产分类：数据库 schema v10 缓存空间站所属星系/类型；资产按星系 → 位置（办公室、建筑、太空、舰船/容器）聚合展示，位置内分页并可搜索；`/assets` 与 `/wallet-transactions` 的 `q` 支持中文物品名/分组/类别（主机随包词典）与英文精确分组/类别名。
- 多语言：`lib/l10n` 提供中文源文案键 + 英文词典；`tr()` 处理静态文案，`trf()` 处理带 `{0}` 参数的模板；语言保存在应用目录 `language.txt`，切换时重建根页面并保持所在 Tab。
- 图片：使用 EVE 官方图片 CDN（`images.evetech.net`）获取军团徽标、角色头像和物品/建筑图标；`EveImage` 下载后写入 `eve_legion/eve_images/` 缓存，离线仍可显示，失败回退为字符/图标占位。
- 文案使用自然语言，例如“燃料将在 23 小时后耗尽，建议今天补”“当前角色缺少会计权限：钱包暂时不可见”。
- 离线：本地模式完整读取；远程模式至少保留最近选中视图的缓存并标明离线/过期，写操作不排队。

## 10. 打包与部署

- App：标准 Flutter Android APK / iOS IPA；不包 Node/PRoot。Android 由 Linux x64 CI 构建，iOS 由 macOS CI 构建；未签名 iOS IPA 供自签，签名/TestFlight 需要 Apple Developer 账号。
- 主机：`dart compile exe` 生成 Linux x86_64/arm64 可执行文件，附 SQLite 数据库迁移；`tooling/host` 提供安装、systemd 单元、主机配置、SSH 权限说明和云初始化模板。
- 主机只用 SQLite（WAL），不依赖 Docker、Postgres 或 Redis；后续规模增长再抽象数据库层。
- 参数与密钥通过主机配置文件/环境变量提供：EVE client_id、主机监听地址、数据库路径、Token 加密密钥、SSH 授权说明。client secret 不进入 App。
- 远程主机部署可以完全通过 SSH 执行；App 是否提供自动安装功能后置，但部署脚本从第一版起可用。

## 11. 验证与验收

- 单元/集成测试：PKCE、EVE JWT 校验、ETag/304、分页、失败重试、快照 diff、幂等、游戏角色→模块映射（含 Station_Manager、Accountant、Director）、例外覆盖优先级、邀请、主机 session、SSH 转发、SQLite 迁移。
- Flutter：核心状态、离线、加载/空/过期/错误/无权限界面；关键页面 golden tests。
- 真机：真实 EVE SSO；本地模式不连接任何自有服务器；远程主机仅通过 SSH 获取 API；两个账号共享一个军团工作区并受角色限制；主机 worker 在 App 关闭后继续同步。
- 构建：Android APK 可安装；iOS CI 无签名构建通过，有签名条件时真机验证。
- 安全：日志无 Token/密钥；主机 API 不公网监听；SSH 主机指纹校验；跨工作区越权测试；撤销 session 后不可继续访问。

## 12. 实施顺序

1. 仓库/工具链/架构文档；Dart 包骨架与测试基线。
2. `eve_core`：PKCE/JWT 校验、ESI 客户端、ETag/分页/错误分类、模型与快照 diff。
3. `eve_host`：SQLite、账号/邀请、游戏角色同步与权限引擎、例外授权、EVE 登录证明、数据授权、同步 worker、REST API。
4. 本地模式：App 内主机启动器与统一客户端；真实数据页面、缓存和动效。
5. 远程模式：主机可执行文件、安装/systemd、SSH 隧道、主机 profile 和多用户联调。
6. Android/iOS 构建、假 ESI 自动化测试、真实 ESI 冒烟和发布说明。

## 13. 需要先验证/提供的前置条件

- EVE 开发者应用能否登记 native 自定义回调（或 loopback），以及 R1 数据 scopes。
- 有一台可 SSH 的 Linux 主机后，用于远程模式真实联调；本地模式可先完成。
- 一个带 Director/Accountant 角色的测试军团（真实数据验收）。
- 移动构建环境：CI（Linux x64 + macOS）或本地 Flutter/Android Studio + Mac；Apple Developer 账号用于 iOS 签名/分发。
- 参考文档：[EVE SSO](https://developers.eveonline.com/docs/services/sso/)、[EVE 原生应用 SSO 流程](https://docs.esi.evetech.net/docs/sso/native_sso_flow.html)、[当前 ESI OpenAPI](https://esi.evetech.net/meta/openapi.json)。

## Web 客户端（0.4.0）

- 同一 Flutter 工程通过条件导入构建 Android/iOS/Web：`AppServices`（IO：本机 SQLite 主机 + SSH；Web：同源 HTTPS 主机 API + 浏览器 PKCE/localStorage）、`EveCatalog`（IO：文件偏移；Web：gzip 词典 + HTTP Range 缩略图）、`EveImage`、`SecretStore`。
- Web 运行期配置 `config.json` 同源提供 EVE client id 与回调地址；EVE 登录为浏览器跳转 PKCE，回调 `/auth/callback` 在 bootstrap 中完成换 token、主机登录/数据授权与工作区恢复。
- 部署拓扑：客户端（浏览器）→ Nginx TLS 443（静态 Web + `/v1/` 反代）→ 主机 `127.0.0.1:17321` → SQLite；ACME 80 端口仅用于 IP 证书 HTTP-01 申请/续期，主机端口不暴露公网。
