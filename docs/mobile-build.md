# 移动端构建说明

目标平台：Android 与 iOS。两端共用同一套 Flutter 代码与主机内核；本机嵌入主机和远程 SSH 隧道都只访问回环 HTTP API。

## 前置条件

- Flutter 3.50.x（本项目在 3.50.3 上开发），Dart 3.14。
- Android：Android SDK、Platform Tools 与 JDK 21（Gradle 运行 JDK；App 源码兼容级别为 Java 17）；Android 包名为 `com.evelegion.app`。
- iOS：macOS、Xcode（支持 iOS 15+）、CocoaPods 不是必需项；工程默认使用 Swift Package Manager。
- 不需要 Flutter 打包 Node、PRoot 或任何 JS 运行时。

工作区是 Dart pub workspace，根目录为：

```bash
cd eve-legion
flutter pub get
```

## EVE 开发者应用

1. 在 EVE 开发者后台创建 native App，客户端类型选择能使用 PKCE 的原生应用。
2. 登记回调：`eveauthlegion://sso/callback`。
3. 在后台允许所需数据 scope，通常包括：
   - `esi-characters.read_corporation_roles.v1`
   - `esi-corporations.read_corporation_membership.v1`
   - `esi-corporations.read_titles.v1`
   - `esi-corporations.read_divisions.v1`
   - `esi-assets.read_corporation_assets.v1`
   - `esi-wallet.read_corporation_wallets.v1`
   - `esi-corporations.read_structures.v1`
4. 仓库内置该应用当前的公开 client id 与回调地址（见 `apps/mobile/lib/core/config/app_config.dart`）；可在构建时用 `--dart-define=EVE_CLIENT_ID=<client id>` / `EVE_REDIRECT_URI=<callback>` 覆盖。不要提交 client secret；原生 PKCE 公共客户端不需要它。
5. 远程主机也必须配置同一个 `EVE_CLIENT_ID`。App 用该 client id 完成 EVE SSO，主机用它校验 JWT audience。主机侧同样不配置 client secret。

缺少 client id 时，登录页会显示构建提示并禁用 EVE 登录按钮。

## App 内 EVE 登录

- 登录和后续数据授权使用 `webview_flutter` 在 App 内加载 EVE 官方 SSO 页面；外层是 EVE Legion 的品牌壳，显示来源 host、进度和错误重试。
- 应用不向 EVE 官方页面注入 CSS/JavaScript，也不收集或保存 EVE 密码。PKCE verifier、state 和回调校验仍由 App 完成。
- 回调 `eveauthlegion://sso/callback` 在 WebView 导航尚未离开时被拦截；该 scheme 也仍需登记在 Android Intent Filter 与 iOS URL Types 中，作为页面加载失败时的系统浏览器备用入口。
- EVE 可能限制内置 WebView；若页面打不开，错误页会提供“使用系统浏览器（备用）”。系统浏览器不是默认流程。
- 必须在真实 Android 和 iOS 设备上验证：EVE 官方登录页可加载、登录后回调能拦截、数据授权页同样可在 App 内完成。本机没有可执行 Flutter 工具链，尚未完成此项验证。

## 本地验证与构建

需要 Flutter SDK 的机器上：

```bash
cd eve-legion
flutter pub get
flutter analyze apps/mobile packages/eve_client
dart analyze apps/host packages/eve_core packages/eve_host
dart test packages/eve_core packages/eve_host packages/eve_client apps/mobile/test   # 当前 71 个测试
dart run apps/mobile/tool/local_host_smoke.dart
dart run apps/mobile/tool/ssh_key_smoke.dart
dart run apps/mobile/tool/fuzzwork_smoke.dart
dart run apps/mobile/tool/eve_public_smoke.dart
```

`dart test` 需要能定位 Flutter SDK；若单独安装了 Dart，设置 `FLUTTER_ROOT=/path/to/flutter`。`local_host_smoke.dart` 只运行纯 Dart 主机 isolate，不依赖 Flutter 引擎。

`ssh_key_smoke.dart` 检查 App 生成的 Ed25519 密钥可以按 OpenSSH 格式往返。另一个半自动冒烟 `apps/mobile/tool/ssh_tunnel_smoke.dart <authorized_keys_path>` 需要先启动一个允许 root 公钥登录的临时 sshd（端口 2222）；它会验证首次指纹拦截、错误指纹拒绝以及经 SSH 转发访问主机 API。

构建：

```bash
cd apps/mobile
flutter build apk --release
flutter build ios --release --no-codesign
```

release APK 目前使用 Flutter 模板的 debug 签名，仅用于安装验证；上架/分发给其他用户前必须配置正式 keystore。iOS 需要 Apple Developer 签名/描述文件才能安装到真机。

## 原生工程配置要点

- Android：
  - 主 Manifest 声明 INTERNET；`android:networkSecurityConfig` 只允许 `localhost`/`127.0.0.1` 明文 HTTP（用于本机主机和 SSH 转发），其余域名必须 HTTPS。
  - `flutter_web_auth_2` 的 `CallbackActivity` 已登记 `eveauthlegion` scheme。
  - `allowBackup=false`，避免本机军团数据库与安全存储参与 Android 自动备份。
- iOS：
  - `Info.plist` 登记 `eveauthlegion` URL scheme，并设置 `NSAllowsLocalNetworking` 以允许回环 HTTP；`NSFaceIDUsageDescription` 已预留。
  - `Runner/DebugProfile.entitlements` 与 `Release.entitlements` 包含 keychain-access-groups，供 `flutter_secure_storage` 使用。
  - 工程使用 Swift Package Manager；不包含 Podfile。若某个未来插件不支持 SPM，需要重新启用 CocoaPods 并重新生成依赖。
- 应用 ID 为 `com.evelegion.app`；EVE 回调与开发者后台配置必须一致。

## CI

仓库包含 `.github/workflows/ci.yml`：

- Ubuntu：Dart/Flutter 静态分析、全部单元测试、嵌入式主机冒烟、主机可执行文件编译。
- Ubuntu + JDK 21：release APK 编译，产物作为 artifact 上传。
- macOS：release iOS 无签名编译。

CI 已实际运行通过（run `50789757721`）：主机 job、Android release APK 构建和 iOS 无签名 release 构建均成功。Android 构建成功后 APK 上传为 artifact，并发布到 `ci-apk` 分支的 `.ci-apk/eve-legion.apk`（默认 debug 签名的测试包）。

CI 默认使用仓库内置的公开 EVE client id；若设置了 GitHub variable `EVE_CLIENT_ID` 则覆盖它。CI 不进行真实 EVE 登录，也不使用 client secret。真实联调仍需要人工通过 EVE 登录完成授权。

## 本机环境限制

当前开发环境是 Android ARM64 proot，安装的 Flutter SDK 是 Linux x64，无法直接执行 `flutter`。因此本仓库中的 Flutter 源码、资源与平台工程通过 `dart analyze`、模板生成及 GitHub Actions 的 Android/iOS 构建验证；后续构建可在 CI 或带可用 Flutter 工具链的机器上完成。

## 真实图片与语言

- 物品/舰船/建筑/蓝图缩略图与中英文物品名、描述随 APK 分发（`apps/mobile/assets/eve_data/`，由 `tooling/eve_data/build_catalog.py` 生成）；缩略图在首次运行时从打包资源复制到应用支持目录 `eve_legion/eve_data/thumbs.bin` 并按偏移读取。应用只为角色头像与军团徽标访问 `images.evetech.net`（`characters/{id}/portrait`、`corporations/{id}/logo`）并缓存到 `eve_legion/eve_images/`。Android 清单已声明 INTERNET 权限。
- 中英文文案随包内置（`apps/mobile/lib/l10n/translations_en.dart`），无需 Flutter 生成步骤；新增中文界面字符串时需同时调用 `tr()`/`trf()` 并在英文词典补充对应条目，`apps/mobile/test/l10n_test.dart` 会校验占位符与空翻译。
- 本版本 App 版本为 `0.4.1+6`（Android versionCode 5）。

- 说明：App 没有手写 Android 原生代码；`apps/mobile/android/app/build.gradle.kts` 关闭 release lint（`checkReleaseBuilds = false`），避免 AGP lint 在 CI 上因 JavaDocParser 抛 `NoSuchMethodError` 而中断 APK 发布。


## Flutter Web（0.4.1）

```bash
cd apps/mobile
flutter build web --release --base-href /eve-legion/ --no-web-resources-cdn --pwa-strategy=none
```

- Web 入口页/图标在 `apps/mobile/web/`；`--no-web-resources-cdn` 把 CanvasKit 等资源打进本地包，避免运行时访问 gstatic。
- Web 使用条件导入：`app_services.dart`、`eve_catalog.dart`、`eve_image.dart`、`secret_store.dart` 在 Web 上分别指向 `*_web.dart`；IO 实现保留给 Android/iOS。
- Web 运行期从同源 `/config.json` 读取 `eveClientId` 与 `eveRedirectUri`；EVE 开发者应用需登记 `https://<公网IP>/auth/callback`。
- 服务端部署包由 CI 的 `server-bundle` 任务构建：`dart compile exe apps/host/bin/host.dart` + Flutter Web 构建 + `tooling/server/build-bundle.sh`，产物为 `dist/eve-legion-server-<版本>.tar.gz`。
- 浏览器证书：部署脚本用随包 `acme.sh` 申请 Let's Encrypt IP 地址短期证书（160 小时，`--cert-profile shortlived --days -2`），cron 每天续期；Nginx 只监听 443，80 留给 ACME HTTP-01 stand-alone 验证。

### GitHub Pages 部署（0.4.1）

- `.github/workflows/pages.yml` 在 `main` 推送时构建 Flutter Web 并部署 Pages；构建后写入 `config.json`（`apiBaseUrl`、`eveClientId`、`eveRedirectUri`）。
- Pages 地址：`https://<owner>.github.io/<repo>/`；仓库 Settings → Pages → Source 需设为 **GitHub Actions**（workflow 会尝试自动启用）。
- 后端服务器不托管前端；服务器部署包只安装主机 + HTTPS API 网关 + IP 证书，并给 Pages 源加 CORS。
- EVE 开发者后台 Callback URL 填 Pages 地址；服务器 `apiBaseUrl` 填 `https://<服务器公网IP>`。
