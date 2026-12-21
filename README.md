# EVE Legion

[![CI](https://github.com/MC5lan/eve-legion/actions/workflows/ci.yml/badge.svg)](https://github.com/MC5lan/eve-legion/actions/workflows/ci.yml)

EVE Online 军团管理系统的第一版实现仓库：https://github.com/MC5lan/eve-legion

核心方向：**本地优先 + 可选 SSH 远程共享主机**。同一个 Dart 主机内核既可以在手机 App 内运行，也可以作为独立服务运行在可 SSH 登录的主机上；Flutter App 通过本机回环或 SSH 本地端口转发访问它。

当前状态：核心 Dart 包、主机认证/工作区/同步 API 和本地嵌入模式已实现；Flutter 客户端已有登录、工作区、成员（含游戏角色/头衔）、钱包（含分栏名称、最近 30 天流水与市场交易）、系统告警、带名称/位置与 Jita 估值的资产列表、建筑与燃料预警及权限界面，支持主机同步刷新成员资格与游戏角色快照、管理员创建邀请码和成员模块级例外授权，并可通过 App 生成 SSH 密钥、固定主机指纹、建立本地端口转发来连接远程主机。Android/iOS 原生工程已生成。GitHub Actions 已实际通过主机构建/测试、Android release APK 与 iOS 无签名 release 构建，Android 测试 APK 发布在 `ci-apk` 分支。真实 EVE 交互登录/军团数据联调、真实远程主机的多管理员验收和 App 内 WebView 真机验证尚未完成。详细设计见 [docs/architecture.md](docs/architecture.md)，进度见 [docs/progress.md](docs/progress.md)，移动端构建见 [docs/mobile-build.md](docs/mobile-build.md)，真机验收见 [docs/acceptance.md](docs/acceptance.md)。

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

移动端构建命令、EVE 开发者应用配置和原生工程说明见 [docs/mobile-build.md](docs/mobile-build.md)。

## Android 测试包

CI 每次成功构建 main 后，会把测试 APK、校验和与构建信息发布到 `ci-apk` 分支的 `.ci-apk/` 目录。可直接下载 [eve-legion.apk](https://github.com/MC5lan/eve-legion/raw/ci-apk/.ci-apk/eve-legion.apk)。这是使用仓库默认 debug 签名的 release 测试包，不是商店发布包。
