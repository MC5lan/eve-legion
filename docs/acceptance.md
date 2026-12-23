# 第一版验收清单

这份清单区分“本机已经验证”的内容和“必须在真实 Android/iOS 与真实 EVE 数据上验证”的内容。当前开发环境是 Android ARM64 proot，Flutter SDK 只有 Linux x64 包，无法在本机执行 Flutter 构建或安装 App。

## 已在本机验证

- `dart analyze`：`apps/mobile`、`apps/host`、`packages/eve_client`、`packages/eve_core`、`packages/eve_host` 无问题。
- 76 个 Dart 测试通过：eve_core 30 + eve_host 29 + eve_client 10 + App 纯 Dart 7。
- 本地嵌入主机 isolate 冒烟：`/v1/health` 与本地 secret 校验通过。
- SSH 密钥往返冒烟通过；本机 sshd 上已验证主机指纹拦截、错误指纹拒绝与转发后的主机 API 访问。
- 主机可执行文件 AOT 编译成功；最新 AOT 主机以临时 SQLite 实际启动，`/v1/health` 返回 200，SIGTERM 优雅退出，数据库 `user_version = 9`（26 张表，含钱包余额/流水/交易表）。
- 真实 EVE 授权端点：当前公开 client id 与 `eveauthlegion://sso/callback` 被接受，login scope 与数据 scope 的授权请求均跳转到 EVE 登录页。
- 真实 ESI 公共名称接口和真实 EVE JWKS 可访问；Fuzzwork Jita 价格源可访问。
- 钱包流水/交易、资产、成员、头衔、分栏、建筑、同步状态与系统告警均有主机或客户端测试覆盖。

## 手机实测（0.1.0 测试包）

- 用户已在 Android 真机安装并正常使用，真实 EVE 授权与军团数据已同步（成员、资产、钱包、流水、交易、建筑等页面可打开）。
- 实测发现并已在 0.1.1 修复：界面中英混杂、排版/视觉廉价感、缺少搜索、图片为占位图标、部分资产名称显示 `类型 #20` / 位置 ID。
- 0.2.0 白底黑字 iPhone 风格重构、真实图片（含舰船/建筑 `render` 缩略图）、按星系/办公室/建筑/舰船容器分组的资产页需要在手机安装后复验；确认无字母头像/占位图、无横向滑动切页、底部悬浮 Tab 与动效流畅。
- 0.3.0 需复验：随包中英文物品名与缩略图（飞行模式/断网仍能显示物品图，不请求 CDN）、中文搜索（如“三钛合金”“护卫舰”）及英文分组搜索（Frigate/Mineral）、物品详情 HTML 描述与 showinfo 跳转、五个主界面一屏显示无需上下滚动、二级分页窗口翻页。

## GitHub Actions 已验证

- Run `50789757721`（commit `1fdf16d`）三个 job 全部成功：`core-and-host`、`android`、`ios`。
- `core-and-host`：`flutter analyze`、全部 68 个测试、本地主机与 SSH 密钥冒烟、主机 AOT 编译通过。
- `android`：`flutter build apk --release` 成功，APK 上传为 artifact，并发布到 `ci-apk` 分支的 `.ci-apk/eve-legion.apk`（约 67 MB；该测试包使用仓库默认 debug 签名）。
- `ios`：`flutter build ios --release --no-codesign` 成功。
- Android CI 使用 JDK 21；JDK 17 会导致 AGP 9.3 的 release lint 失败（`List.removeLast()` 方法缺失）。

## 构建前

1. 安装 Flutter 3.50.x（开发时 3.50.3）与 Dart 3.14。
2. Android：Android SDK、Platform Tools、JDK 21（Gradle 运行 JDK；App 源码兼容级别仍为 Java 17）。
3. iOS：macOS、Xcode（iOS 15+）；工程使用 Swift Package Manager，不需要 CocoaPods。
4. 在仓库根目录执行：

```bash
flutter pub get
FLUTTER_ROOT=/path/to/flutter dart test packages/eve_core packages/eve_host packages/eve_client apps/mobile/test
flutter analyze apps/mobile packages/eve_client
```

5. 构建 App：

```bash
flutter build apk --release
flutter build ios --release --no-codesign
```

App 默认内置当前 EVE 开发者应用的公开 client id 与回调；如需覆盖，使用 `--dart-define=EVE_CLIENT_ID=...`、`--dart-define=EVE_REDIRECT_URI=...`。不要把 client secret 写进源码、构建参数或仓库。

6. 构建 Linux 主机：在目标 Linux 构建机安装 Dart SDK 3.14+，执行 `tooling/host/build-linux.sh`（不需要 Flutter）；部署见 [host-deployment.md](host-deployment.md)。

## 真机验收（必须人工执行）

### 1. EVE 登录与数据授权

- 在 Android 和 iOS 上分别用新构建的 App 登录。
- 正常情况下点击登录后，应直接在 App 内出现“EVE Legion 安全登录”外壳和 EVE 官方登录页；不应先打开系统浏览器。
- 确认 EVE 官方页面中能看到 `login.eveonline.com` 来源；应用不注入 CSS/JS，不要求用户把 EVE 密码输入到第三方表单。
- 完成 EVE 登录并返回 App；确认能进入工作区。
- 再执行“授权军团数据”，确认数据 scope 授权也在同一 App 内完成。
- 验证自定义 scheme 回调被拦截并完成换 token；如果内置页面无法加载，错误页会出现“使用系统浏览器（备用）”。
- 若 EVE 拒绝内置 WebView 或回调拦截失败，记录 Android/iOS 版本、WebView 版本、错误截图和具体步骤；这是当前最大的未验证项。

### 2. 数据与角色权限

- 用一个 Director/CEO 数据源完成同步，检查成员、角色、头衔、分栏、资产名称/位置与估值、钱包余额、钱包流水、市场交易、建筑与燃料。
- 用同一军团但不同游戏角色的成员登录，确认默认可见模块跟随游戏角色；管理员设置 `allow`/`deny` 例外后立即生效。
- 验证成员离开军团后，数据可见性被收回。
- 验证钱包流水/交易分栏筛选、分页、金额/总价与名称显示。

### 3. 多管理员与远程主机

- 在远程 Linux 主机安装主机二进制并配置与 App 相同的 `EVE_CLIENT_ID`。
- 用 SSH 公钥连接，确认首次指纹确认、错误主机指纹拒绝。
- 管理员 A 创建管理员邀请码和成员邀请码；管理员 B 通过 EVE 登录、SSH 连接并兑换邀请码。
- 确认非管理员不能手动同步、不能管理邀请/例外授权；只有拥有相应游戏角色的成员能看到对应模块。
- 验证告警 API/页面的权限过滤：普通成员只看到可见模块的告警，管理员可看到全部同步错误。

### 4. 发布前检查

- App 冷启动、登录、切换工作区、回退、网络断开/恢复。
- Android release APK 在真机安装；iOS 无签名构建至少完成编译。
- 远程主机进程重启后，App 可重新连接且无需重新授权数据源。
- 检查日志和本地存储不含 EVE access/refresh token 明文或 client secret（token 在主机应用层加密，SQLite 文件本身尚未加密）。

## 已知未完成项

- 真实 EVE 交互登录与真实军团数据授权已在手机端使用（0.1.0 数据同步正常）；0.1.1 新版仍需安装后复验。
- 远程 Linux 主机的多管理员共享工作区验收尚未完成。
- SSE/后台推送尚未实现；系统告警和同步状态需要手动刷新或重新进入页面。
- 钱包交易首次回填每个分栏最多 50 页，超过部分不会继续拉取；交易保留最近 30 天。
- SQLite 数据库文件本身未加密（EVE token 已应用层加密）。
- 本机无法执行 Flutter，0.2.0/0.3.0 界面的真机视觉、动效与随包资源加载需安装后复验；Android/iOS release 编译已由 GitHub Actions 实际通过。

## 0.4.0 Web 与服务器部署包待复验项

- GitHub Actions `server-bundle` 实际构建出 Flutter Web 与 `eve-legion-server-*.tar.gz` 后，在腾讯云 Ubuntu 24.04 x86_64 服务器执行部署脚本；
- 浏览器打开 `https://<公网IP>/`，检查与 App 一致的一屏主界面/分页二级窗口、随包物品图与中文搜索、HTML 描述、`/config.json` 生效；
- EVE 开发者应用登记 `https://<公网IP>/auth/callback` 且启用 7 个 scopes；验证 Web EVE PKCE 回调登录、数据授权、同步与退出；
- Let's Encrypt IP 证书签发与 cron 续期、Nginx 443/80 端口与腾讯云防火墙、证书到期时间、浏览器实际访问；
- 验证 Web 刷新后保持登录/工作区，以及手机端旧会话不互相影响。
