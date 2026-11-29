# iOS 客户端架构

本文说明 iOS 客户端的模块边界、数据流和关键约束。功能清单、构建步骤和发布配置见 [`../README.md`](../README.md)，跨端接口约定见后端仓库的 [`docs/api-conventions.md`](https://github.com/GdeiAssistant/GdeiAssistant/blob/master/docs/api-conventions.md)。

## 1. 上下文

```mermaid
flowchart LR
    View[SwiftUI View] --> VM[ViewModel]
    VM --> Repo[Repository]
    Repo --> Remote[URLSession]
    Repo --> Mock[本地 Mock 数据源]
    Repo --> Store[Keychain / UserDefaults]
    Remote --> API[GdeiAssistant API]
```

客户端不直接访问学校系统，也不持有服务端密钥。校园数据、登录态和业务写操作都经由后端 API。

## 2. 模块结构

```text
GdeiAssistant-iOS/
├── App/                 入口、依赖装配
├── Core/
│   ├── Auth/            登录态、Token、401 处理
│   ├── Config/          环境配置
│   ├── DesignSystem/    颜色、字号、组件、生成令牌
│   ├── Networking/      请求构建、解码、错误归一化
│   ├── Storage/         Keychain、UserDefaults
│   └── Utils/
├── Features/            按业务域拆分：Models / DTOs / Mappers / Repositories / ViewModels / Views
└── Mock/                本地模拟数据
```

新增业务放在 `Features/<Domain>`，不要把网络调用直接写进 SwiftUI View。

## 3. 分层与数据流

1. View 只消费 ViewModel 暴露的状态，不直接发请求。
2. ViewModel 调用 Repository，不直接持有 URLSession。
3. Repository 根据环境在 remote 和 mock 之间切换，并把 DTO 映射为领域模型。
4. `NetworkError.contract` 承接后端稳定错误码；View 按错误码分支，不解析文案。

社交实时通道使用 WebSocket，`SocialRealtimeManager` 负责认证、重连和登出清理；服务端契约见 [`social-messaging.md`](https://github.com/GdeiAssistant/GdeiAssistant/blob/master/docs/social-messaging.md)。

## 4. 环境与登录态

- `Configs/Debug.xcconfig` → `dev`，`Staging.xcconfig` → `staging`，`Release.xcconfig` → `prod`。
- Debug 构建设置页可切换 `dev / staging / prod` 和 `mock / remote`；Staging / Release 固定远程，不读取 Debug 覆盖值。
- `AuthManager` 负责登录、登出、恢复登录态和 401 失效处理；`SessionState` 持有全局登录状态；`KeychainTokenStorage` 存 JWT。
- mock 数据只用于界面联调和主链路验证，不是真实校园业务数据。

## 5. 契约

- DTO 承接后端结构，Mapper 转领域模型，Repository 对 ViewModel 暴露稳定接口。
- `GdeiAssistant-iOSTests/Contract/` 下的测试校验 Mock、DTO 和关键流程的一致性。
- 后端字段变更时，先更新 `docs/openapi.yaml`，再更新 DTO、Mapper 和契约测试。
- 设计令牌由后端 `design/tokens.json` 生成 `GeneratedDesignTokens.swift`，不要手改生成产物。

## 6. 构建与发布

- 本地检查：`./Tools/check_style.sh`、`python3 Tools/check_localization.py`，以及 README 中的 `xcodebuild` 命令。
- 发布通过 `iOS TestFlight Release` 手动工作流，签名、导出 IPA、按需上传 TestFlight。
- 签名材料和 App Store Connect 密钥只放在仓库 secret 或 `ios-production` environment。

## 7. 已知约束

- Staging / Release 不允许运行时切换环境和数据源。
- 新增文案必须同步 `Resources/*.lproj/Localizable.strings` 并跑本地化检查。
- 新增页面优先复用 `Core/DesignSystem` 的组件和令牌，不要硬编码颜色和字号。
