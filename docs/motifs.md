# 岭南插画资源

九张共享线稿 SVG 位于 `GdeiAssistant-iOS/Assets.xcassets/Motifs/`，保留矢量数据，按模板渲染，运行时用 `DSColor.illustration`（图案）和 `DSColor.kapok`（木棉）着色。代码入口在 `Core/DesignSystem/DSMotif.swift`。

| 资源 | 用途 |
| --- | --- |
| `motif-rams` | 学习类空状态（`DSEmptyCategory.study`） |
| `motif-qilou` | 生活类空状态（`life`）及首页镂空日期全年线稿（`DSKnockoutDate`，4 月 1 日至次年 1 月 31 日） |
| `motif-frangipani` | 社区类空状态（`community`） |
| `motif-tower` | 消息、通知、新闻空状态（`messages`） |
| `motif-chenjiaci` | 搜索无结果（`noResults`） |
| `motif-diaolou` | 加载或网络失败（`error`，`DSErrorStateView` 固定使用） |
| `motif-lion` | 操作完成（`done`） |
| `motif-kapok` | 首页镂空日期春季线稿，仅 2 月 1 日至 3 月 31 日（`DSKnockoutDate`） |
| `motif-skyline`、`motif-skyline-kapok` | 登录页背景天际线，线稿与木棉枝分成两层以分别着色（`DSLoginSkyline`） |

天际线原图用 `<defs>`/`<use>` 和 CSS 变量着色，资源目录不支持，所以把波浪 `<use>` 展开为 `<path>`，木棉枝拆成独立图层，路径数据未改动。

图案只用于空、错误和完成状态、登录页背景以及首页镂空日期，功能图标保持系统图标。
