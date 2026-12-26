# 广东二师助手 · iOS 客户端

广东第二师范学院校园助手的 iOS 客户端，SwiftUI 编写，支持 iOS 17 及以上。

这个仓库只有客户端。成绩、课表、校园卡这些数据来自 [GdeiAssistant 后端](https://github.com/GdeiAssistant/GdeiAssistant)，本仓库不包含服务端代码和部署配置。项目由学生维护，不是学校官方服务。

- [功能](#功能)
- [技术栈](#技术栈)
- [快速开始](#快速开始)
- [接口环境](#接口环境)
- [工程结构](#工程结构)
- [架构说明](#架构说明)
- [界面预览](#界面预览)
- [参与贡献](#参与贡献)

## 功能

| 模块 | 内容 |
| --- | --- |
| 教务 | 成绩、课表、四六级、考研、教室、图书馆、教学评价、体测 |
| 生活服务 | 校园卡、电费、黄页 |
| 社区 | 二手交易、全民快递、失物招领、校园树洞、卖室友、表白墙、校园话题、拍好校园 |
| 资讯 | 新闻通知、系统公告、互动消息、私信会话；公告与互动消息可以全部标为已读 |
| 社交 | 用户搜索与公开主页、关注与拉黑、举报内容和用户 |
| 个人中心 | 资料与头像、绑定手机/邮箱、隐私设置、登录记录、数据下载、主题与字体、反馈、设置 |

服务端开放多所学校登录时，登录页会显示学校选择器，默认选中广东第二师范学院。标有“实验性”的学校目前最多支持成绩和学生课表两项教务服务，实际范围以登录后显示的功能为准。

其他学校的学生可以不登录，从学校网站把课表导入到本机，仅保存在设备上，不上传。目前模拟器测试只覆盖到搜索学校，导入过程没有在真机或真实学校站点上验证过，发布前请先阅读 [课表导入说明](docs/schedule-import.md)。账号会话始终优先于本地模式。课表在服务端无法确定当前周时显示“全部周”，见 [架构说明](docs/architecture.md)。

社交实时通道走 WebSocket（`/api/social/realtime`），由 `SocialRealtimeManager` 管认证、重连和登出清理。

## 技术栈

Swift · SwiftUI · MVVM · Repository Pattern · URLSession · Keychain · JWT

## 快速开始

### 环境要求

- Xcode 26.3 及以上
- 模拟器或真机为 iOS 17 及以上
- 完整的 Xcode，不是只有 Command Line Tools

如果 `xcode-select` 指向的不是完整 Xcode：

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

### 打开工程

```bash
open GdeiAssistant-iOS.xcodeproj
```

### 命令行构建

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild -project GdeiAssistant-iOS.xcodeproj \
  -scheme GdeiAssistant-iOS \
  -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
```

### 本地检查

```bash
./Tools/check_style.sh
python3 Tools/check_localization.py
```

### 发布 TestFlight

仓库提供 `iOS TestFlight Release` 手动工作流：签名归档、导出 IPA，按需上传 TestFlight。即使跳过上传，也会保留导出的 IPA artifact，方便排查签名问题。

发布前在仓库或 `ios-production` environment 配置：

| 名称 | 内容 |
| --- | --- |
| `IOS_CERTIFICATE_P12_BASE64` | Apple Distribution 证书 p12 的 base64 |
| `IOS_CERTIFICATE_PASSWORD` | p12 密码 |
| `IOS_PROVISIONING_PROFILE_BASE64` | App Store provisioning profile 的 base64 |
| `IOS_DEVELOPMENT_TEAM` | Apple Developer Team ID |
| `APP_STORE_CONNECT_API_KEY_ID` | App Store Connect API Key ID |
| `APP_STORE_CONNECT_ISSUER_ID` | App Store Connect Issuer ID |
| `APP_STORE_CONNECT_API_KEY_BASE64` | App Store Connect `.p8` 私钥的 base64 |

可选：`IOS_APP_BUNDLE_ID` 覆盖默认 Bundle ID（默认 `cn.gdeiassistant.GdeiAssistant-iOS`）。工作流输入为 `version`、`build_number` 和是否上传 TestFlight，执行前会先跑 Swift 样式检查。

## 接口环境

通过 `Configs/*.xcconfig` 管理三套环境：

| 配置文件 | 环境 | 地址 |
| --- | --- | --- |
| `Configs/Debug.xcconfig` | `dev` | `http://localhost:8080/api` |
| `Configs/Staging.xcconfig` | `staging` | `https://gdeiassistant.azurewebsites.net/api` |
| `Configs/Release.xcconfig` | `prod` | `https://gdeiassistant.azurewebsites.net/api`（默认）；正式发布可通过 `GDEI_API_BASE_URL_PRODUCTION=https://gdeiassistant.cn/api` 覆盖 |

`Configs/app-info.plist` 会合并进 Debug 和 Release 的 Info.plist：允许对 `edu.cn` 及其子域的 HTTP 访问（课表导入用），并配置课表目录的镜像地址。

Debug 构建可以在设置页切换 `dev / staging / prod` 和 `mock / remote`；Staging / Release 构建固定走远程接口，不读 debug 期间留下的覆盖值。

命令行打测试环境包：

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild -project GdeiAssistant-iOS.xcodeproj \
  -scheme GdeiAssistant-iOS \
  -configuration Release \
  -xcconfig Configs/Staging.xcconfig \
  -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
```

## 工程结构

```text
GdeiAssistant-iOS/
├── App/
├── Core/
│   ├── Auth/           登录态与 Token
│   ├── Config/         环境配置
│   ├── DesignSystem/   颜色、字号、组件
│   ├── Networking/     请求构建与错误归一化
│   ├── Storage/        Keychain、UserDefaults
│   └── Utils/
├── Features/           按业务域拆分，每个域含 Models/DTOs/Mappers/Repositories/ViewModels/Views
│                       （ScheduleImport 为本机课表导入与本地模式）
└── Mock/
```

## 架构说明

### 数据源

`remote` 请求真实接口，`mock` 使用本地模拟数据。Debug 构建在设置页切换，即时生效；Staging / Release 固定远程。

mock 数据只用于界面联调和主链路验证，不是真实校园业务数据。测试账号密码不要写进公开发行说明。

### 登录态

`AuthManager` 负责登录、登出、恢复登录态和 401 失效处理；`SessionState` 持有全局登录状态和当前用户；`KeychainTokenStorage` 存 JWT；`AuthRepository` 按环境在 mock 和 remote 之间切换。

### 网络层

`URLSession` 统一处理请求构建（GET/POST/PUT/DELETE）、Header 与 `X-Client-Type: IOS` 注入、Bearer Token 注入、JSON 解码、错误归一化（契约 `errorCode` 映射到 `NetworkError.contract`），以及 401 与登录失效。

### DTO / Domain 分层

远端数据不直接进 View。`DTO` 承接后端结构，`Mapper` 转成领域模型，`Repository` 对 ViewModel 暴露稳定的数据接口。社交模块在 `Features/Social`，通过 `SocialAssembly` 注入，共享契约见 [GdeiAssistant 社交架构契约](https://github.com/GdeiAssistant/GdeiAssistant/blob/master/docs/social-messaging.md)。

### 主题

四端共用一套岭南风景与配色：首页是陈家祠、骑楼、五羊石像与广州塔，其他页面各有一座地标。提供浅色、深色和跟随系统三种外观、4 档字号并适配 Dynamic Type，以及 6 种语言，偏好保存在 `UserDefaults`。颜色来自 `GeneratedDesignTokens.swift`，由主仓的设计令牌生成。设计约定见 [docs/design.md](docs/design.md)，界面效果见下方 [界面预览](#界面预览)。

## 界面预览

演示数据模式下的实际界面，由 CI 的模拟器 UI 测试生成：首页、登录、成绩、校园话题和个人中心，含浅色与深色。

<p align="center">
  <img src="assets/screenshots/ios-home-light.png" alt="iOS 首页浅色" width="260" />
  <img src="assets/screenshots/ios-home-dark.png" alt="iOS 首页深色" width="260" />
  <img src="assets/screenshots/ios-login-light.png" alt="iOS 登录页" width="260" />
</p>

<p align="center">
  <img src="assets/screenshots/ios-grade-light.png" alt="iOS 成绩" width="260" />
  <img src="assets/screenshots/ios-topic-light.png" alt="iOS 校园话题" width="260" />
  <img src="assets/screenshots/ios-profile-dark.png" alt="iOS 个人中心深色" width="260" />
</p>

## 参与贡献

见 [CONTRIBUTING.md](CONTRIBUTING.md) 与组织行为准则 [CODE_OF_CONDUCT.md](https://github.com/GdeiAssistant/.github/blob/main/CODE_OF_CONDUCT.md)。安全问题请按 [SECURITY.md](SECURITY.md) 处理，不要在公开 Issue 里贴真实账号、验证码或密钥。

## 免责声明

本项目不代表学校官方服务。面向用户的协议、隐私政策、授权说明和功能限制，以 App 内对应页面展示的内容为准，本 README 不替代这些正文。发布衍生版本前，请自行确认隐私处理、校园凭证管理、iOS 权限说明、日志脱敏、密钥管理、Keychain 使用、签名配置和商标使用边界。

## 许可证

[Apache License 2.0](LICENSE) · [NOTICE](NOTICE) · [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) · [TRADEMARK.md](TRADEMARK.md)
