# EVE Legion

[![CI](https://github.com/MC5lan/eve-legion/actions/workflows/ci.yml/badge.svg)](https://github.com/MC5lan/eve-legion/actions/workflows/ci.yml)

EVE Online 军团管理系统的第一版实现仓库：https://github.com/MC5lan/eve-legion

核心方向：**本地优先 + 可选 SSH 远程共享主机**。同一个 Dart 主机内核既可以在手机 App 内运行，也可以作为独立服务运行在可 SSH 登录的主机上；Flutter App 通过本机回环或 SSH 本地端口转发访问它。

当前状态（0.1.1+2）：核心 Dart 包、主机认证/工作区/同步 API 和本地嵌入模式已实现；Flutter 客户端已有登录、工作区、成员、钱包（含分栏名称、最近 30 天流水与市场交易）、系统告警、资产（名称/位置/Jita 估值）、建筑与燃料预警及权限界面，支持真实 EVE 登录、主机同步和远程 SSH 主机。手机端已安装实际使用并同步真实军团数据。

0.1.1 更新：全界面中文/English 即时切换并记住选择；重做主题与页面层级（移除星空、玻璃模糊和霓虹渐变），指挥舱改为真实数据仪表盘；成员、资产、钱包流水、市场交易、建筑、告警、军团资料和工作区成员加入搜索（资产与钱包为服务端分页搜索）；接入 EVE 官方图片 CDN 的真实军团徽标、角色头像、物品/建筑图标并缓存到本机；修复资产名称批量解析因超 int32 位置 ID 整批失败的问题。详细见 [docs/progress.md](docs/progress.md)，真机验收见 [docs/acceptance.md](docs/acceptance.md)。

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

移动端构建命令、EVE 开发者应用配置和原生工程说明见 [docs/mobile-build.md](docs/mobile-build.md)。当前 71 个测试通过（eve_core 30 + eve_host 24 + eve_client 10 + App 纯 Dart 7）。

## Android 测试包

CI 每次成功构建 main 后，会把测试 APK、校验和与构建信息发布到 `ci-apk` 分支的 `.ci-apk/` 目录。可直接下载 [eve-legion.apk](https://github.com/MC5lan/eve-legion/raw/ci-apk/.ci-apk/eve-legion.apk)。这是使用仓库默认 debug 签名的 release 测试包，不是商店发布包。

## 真实图片与多语言

- 客户端通过 EVE 官方图片服务 `images.evetech.net` 加载军团徽标（`corporations/{id}/logo`）、角色头像（`characters/{id}/portrait`）与物品/建筑图标（`types/{id}/icon`，蓝图副本使用 `bpc`）。EVE 官方文档允许客户端直接引用该服务；App 会把图片缓存到应用目录，之后离线可用。
- 语言切换入口位于“我的 → 语言”（登录页右上角也有快捷切换）；默认中文，英文词典随包内置，切换即时生效并保存在本机。
