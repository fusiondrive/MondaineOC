# Mondaine Widgets · iOS / iPadOS

独立 SwiftUI + WidgetKit 工程，最低 iOS 17。不是 macOS 悬浮窗，也不包含 Alarm、Stopwatch、Timer。主屏幕小、中、大三种尺寸；每个实例可独立搜索 IANA 城市/时区、选择跟随系统/日间/夜间外观。点击组件打开宿主 App。

## 运行

1. 用 Xcode 打开本目录的 `MondaineWidgets.xcodeproj`，选择 `MondaineWidgets` Scheme 和 iPhone/iPad 模拟器，运行。
2. 真机：为 App 和 Extension 两个 Target 选择自己的 Signing Team，并将两个 Bundle ID 改为自己可用的唯一前缀；扩展 ID 须以 App ID 加点号开头。
3. 返回主屏幕，长按空白处 → 编辑 → 添加小组件 → Mondaine 时钟。
4. 长按组件 → 编辑小组件，设置城市和外观。App 内城市选择只影响预览，不会覆盖任何组件的独立配置。

工程已生成，无需安装依赖。如需修改工程结构，编辑 `project.yml` 后用 XcodeGen 执行 `xcodegen generate`。不要只改生成的 pbxproj，否则再生成会覆盖。

## 走时的明确边界

- App 内预览**没有 stop2go**：前台以 SwiftUI TimelineView 每秒重新按真实时间计算普通秒针；恢复前台不累加计时。
- **Widget 1.1 起为 stop2go**，依赖私有 API，见文末一节。私有 API 不可用时回退：无秒针（保留中心红轴及铆钉），时/分针用未来 120 分钟的逐分钟条目，最后一条后请求新时间线。
- WidgetKit 由系统渲染并调度，逐分钟条目是请求，不是精度保证；低电量、后台预算、设备状态可造成显示延迟。没有 Timer 后台保活或秒级刷新承诺。它不适合需要秒级精确读时的用途。
- 本地模式使用设备时区；命名时区使用系统 IANA 数据，支持夏令时。用户更改设备时区后，小组件可能等待系统刷新；选择固定城市可避免旅行时歧义。
- 外观按系统或手动选择；本轮未移植天文昼夜/天气/定位，不申请位置或网络权限。

Apple 文档：[Keeping a widget up to date](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date/)。

## 结构

- `Shared/AnalogClock.swift`：纯 SwiftUI 表盘，App 和 Extension 共同编译，无 AppKit/UIKit bridge。
- `Shared/ClockModel.swift`：时区、指针角度、分钟时间线纯逻辑。
- `Shared/Assets.xcassets`：复制自当前 macOS 工作区 `fs_*` 资源，包含浅/深变体。
- `Shared/ClockConfiguration.swift`：AppIntent 城市实体搜索与外观选择，不需要 App Group。
- `Widget/MondaineClockWidget.swift`：Provider 和响应尺寸布局。
- `App/`：独立宿主 App、城市搜索和添加说明。
- `Tests/`：角度、时区、夏令时跨越及回退测试。

几何来自 `ClockView.m` 的 `layoutLayers`：768pt 参考、734×742 表盘、时针 pivot=0.373、分针 pivot=0.258；AppKit 向上 Y 坐标转换为 SwiftUI 向下 Y 坐标，转角改为顺时针正值。没有编译或修改 macOS 原工程。

## 验证清单

- [ ] 真机添加三种尺寸、多个城市，分别编辑后重启设备验证持久化。
- [ ] 日/夜、系统着色模式、iPad 横竖屏、辅助功能大字体、VoiceOver。
- [ ] 午夜跨日、夏令时切换、旅行时区更改。
- [ ] 锁屏/低电量/隔夜情况下与系统时间比较，确认 WidgetKit 实际刷新行为。

## 许可证与素材

代码延续仓库 AGPL-3.0，见 `LICENSE.txt`。表盘与图标来自现有工程，其中 `fs_*` 是工作区标注的 iOS 6 提取素材；代码许可证不代表这些素材或 Mondaine/SBB 商标的使用许可。公开分发/App Store 发布前需确认素材与品牌授权或替换为有许可的重绘资源。本工程未移植苹果私有代码或旧二进制。

## WidgetKit 素材尺寸

扩展单独编译 `Widget/Assets.xcassets`（最长边 960px），不编译 App 使用的原尺寸共享素材。原背景为 1536×2048，iOS 26.5 WidgetKit 实测报 `WidgetArchiver.ArchivingError.imageTooLarge`，会导致图库/桌面停留在灰色占位图。更新共享原图后执行 `python3 Scripts/prepare-widget-assets.py` 重新生成扩展素材，再构建。

本轮补充：组件包提供「Mondaine 当地时钟」（StaticConfiguration，无 Siri 配置服务依赖）和「Mondaine 时钟」（AppIntent 可配置城市）两种组件。26.5 模拟器的 VoiceShortcuts XPC 服务出现通信中断，可配置组件仍需继续验证；当地组件不经过这条链路。宿主 App 打开时会请求刷新组件。

AppIcon 比例修正：保留 `SourceAssets/AppIcon-iOS6-original.png`；从旧图裁出 (24,10,976,976) 正方形区域，等比放大约 4.9% 至 1024×1024，导出不透明 RGB 图像，由 iOS 统一裁圆角，避免透明外边距造成图标缩小。重建：`swift Scripts/prepare-app-icon.swift .`。只影响新构建/新导出的 IPA，历史 IPA 不会自动变更。

## macOS

`Widget/` 与 `Shared/` 也被 `../MondaineOC.xcodeproj` 的 `MondaineClockWidget` 扩展直接编译（嵌入 MondaineOC.app，macOS 14+）。改这两处代码时请同时构建两个工程。Mac 桌面在非全彩模式下使用 `VectorClock` 矢量表盘。

### 小组件秒针与 Stop2Go（私有 API）

小组件的指针由系统驱动，秒针为 58.5 秒扫针 + 十二点停留 1.5 秒。macOS 已实测；iPhone 真机由作者确认秒针正常走（2026-12-26，1.1 版），iPad 未验证。iOS 27.0 模拟器能接收时间线并画出指针，但主屏幕上连公开的 `Text(style: .timer)` 也不走，所以指针是否会转只能在真机上看。

- 私有部分只在 `Widget/SystemClockMotion.swift`，只编译进小组件扩展，不进主 App。运行时按名字查找 `WidgetKit._ClockHandRotationEffect`，不链接私有符号；找不到时回退到原来的逐分钟时间线（无秒针）。**含私有 API，不要用于 App Store 构建。**
- 已在 macOS 27.4 (26D5036l) 桌面小尺寸小组件实测：约 20 次/秒更新。`DatePublisher`、`ticksPerRotation`、`rotationPeriod` 在归档时会丢失，所以无法指定 30/60 FPS。
- 桌面非活动时系统会隐藏周期 ≤ 60 秒的指针，因此用两层双倍周期的旋转叠加。
- 时间线每 3 分钟一条，每条含 5 分钟的动作；归档过大（约 11 MB）会被系统静默拒收，改动后请检查大小。
- macOS 时序（`Stop2Go.minuteLead` = 0.5）：58.5 秒秒针停在十二点 → 59.5–59.75 秒只有分针走一格 → 两针静止 0.25 秒 → 整分秒针出发。iPhone 仍为整分时分针与秒针同时动（`minuteLead` = 0）。
- 指针角度从固定日期（按 2001-01-01 计算吻合）起累计，不是每天零点归零。58.5 秒不能整除一天，所以秒针相位每天偏 27.7°、13 天一循环；macOS 已按日期补偿（`Stop2Go.phaseDay`），iPhone 尚未补偿、未验证。
- 分针分内静止，换分时用 0.25 秒匀速滑到下一格（时针仍连续）：静止段是每分钟一根固定指针，滑动段是一根快速指针短暂露出，由旋转遮罩切换。按约 20 次/秒更新，滑动约 5 帧。
- 夏令时切换当天改用普通 60 秒秒针和连续分针，因为当天的相位未验证。
