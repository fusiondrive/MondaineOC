//
//  WCWorldClockMetrics.h
//  MondaineOC
//
//  World Clock 主页的所有关键尺寸/颜色/字体集中定义（据参考图逐项校准）。
//  改视觉只改这里，不散落 magic number。**不实现 iOS 状态栏**。
//  参考画布：iPad 横屏 1024×768pt（内容区已扣除 20pt 状态栏）。
//

#import <Cocoa/Cocoa.h>

#pragma mark - 颜色 / 字体助手（iOS6 用 Helvetica Neue）

static inline NSColor *WCHex(uint32_t rgb) {
    return [NSColor colorWithSRGBRed:((rgb >> 16) & 0xFF)/255.0
                               green:((rgb >> 8) & 0xFF)/255.0
                                blue:(rgb & 0xFF)/255.0 alpha:1.0];
}
static inline NSFont *WCHelv(CGFloat size, BOOL bold) {
    NSFont *f = [NSFont fontWithName:(bold ? @"HelveticaNeue-Bold" : @"HelveticaNeue") size:size];
    return f ?: [NSFont systemFontOfSize:size weight:(bold ? NSFontWeightBold : NSFontWeightRegular)];
}

// —— 颜色（据参考图取值）——
#define kWCColorNavTitle    WCHex(0x5A5A5A)   // 导航标题（非纯黑）
#define kWCColorCityName    WCHex(0x333333)   // 城市名
#define kWCColorToday       WCHex(0x7A7A7A)   // Today/Tomorrow
#define kWCColorAmPm        WCHex(0x8A8A8A)   // AM/PM
#define kWCColorAdd         WCHex(0x8A8A8A)   // "Add"
#define kWCColorDivider     WCHex(0xD6D6D6)   // 单元竖分隔线（更浅）
#define kWCColorNavSeparator WCHex(0x8C8C8C)  // 导航栏底部深灰分隔线
#define kWCColorMapText     WCHex(0xFFFFFF)   // 地图时间/城市
#define kWCColorMapWeather  WCHex(0xE6E6E6)   // 地图天气
#define kWCColorMapBase     WCHex(0x3F454A)   // 世界地图基底

// —— 顶部导航栏 ——
static const CGFloat kWCNavBarHeight        = 44.0;
static const CGFloat kWCNavEditLeftInset    = 8.0;
static const CGFloat kWCNavEditWidth        = 64.0;
static const CGFloat kWCNavEditHeight       = 30.0;
static const CGFloat kWCNavTitleFontSize    = 17.0;   // Helvetica Neue Bold
static const CGFloat kWCNavBgCap            = 4.0;

// —— 顶部城市时钟条 ——
static const CGFloat kWCStripHeight         = 200.0;
static const CGFloat kWCCellPreferredWidth  = 170.0;
static const NSInteger kWCMaxCities         = 24;
static const CGFloat kWCCellTopPadding      = 8.0;   // AM/PM 下移，更贴近表盘
static const CGFloat kWCCellAmPmFontSize    = 12.0;
static const CGFloat kWCCellAmPmHeight      = 14.0;
static const CGFloat kWCCellAmPmGap         = 0.0;   // AM/PM 与表盘间距（贴近）
static const CGFloat kWCCellNameFontSize    = 13.0;  // Helvetica Neue Bold
static const CGFloat kWCCellNameHeight      = 20.0;
static const CGFloat kWCCellRelFontSize     = 11.0;  // Helvetica Neue Regular
static const CGFloat kWCCellRelHeight       = 15.0;
static const CGFloat kWCCellNameRelGap      = 0.0;   // Today 上移贴近城市名
static const CGFloat kWCCellFaceSidePadding = 13.0;
static const CGFloat kWCCellBottomPadding   = 6.0;

// —— World Clock 小表盘（原版 ClockElegantUnnumbered137 资源，native 137pt）——
// 整套按 (cell表盘直径 / 137) 统一缩放；各件 pt 尺寸 = 资源 px/2。
static const CGFloat kWCFaceNativeDiameter  = 137.0;
static const CGFloat kWCFaceHourW           = 9.0;
static const CGFloat kWCFaceHourH           = 55.0;
static const CGFloat kWCFaceHourShadowW     = 12.0;
static const CGFloat kWCFaceHourShadowH     = 57.0;
static const CGFloat kWCFaceMinuteW         = 9.0;
static const CGFloat kWCFaceMinuteH         = 76.0;
static const CGFloat kWCFaceMinuteShadowW   = 12.0;
static const CGFloat kWCFaceMinuteShadowH   = 78.0;
static const CGFloat kWCFaceSecondW         = 6.0;
static const CGFloat kWCFaceSecondH         = 67.0;
static const CGFloat kWCFaceSecondShadowW   = 16.0;
static const CGFloat kWCFaceSecondShadowH   = 74.0;
static const CGFloat kWCFaceSecondEnd       = 14.0;   // 红色 lollipop 尖端
static const CGFloat kWCFaceSecondCenter    = 10.0;   // 中心红轴
// 指针枢轴 = 自图像底部起的比例（枢轴映射到表盘中心）。
// 据原版截图按表盘半径归一化：时针前伸缩短约 15%，分针约 5%。
static const CGFloat kWCFaceHourPivot       = 0.30;
static const CGFloat kWCFaceHourShadowPivot = (35.0 / 114.0); // hand 源点 y=77，shadow 透明画布上移 2px
static const CGFloat kWCFaceMinutePivot     = 0.18;
static const CGFloat kWCFaceMinuteShadowPivot = (29.36 / 156.0);
// second-bar 可见 bbox y=4..130；轴心 y=89px，前伸 85px=42.5pt，与原版投影几何一致。
static const CGFloat kWCFaceSecondPivot     = (45.0 / 134.0);
static const CGFloat kWCFaceSecondTipRadius = 42.5;
// second-shadow 是独立 32×148px 合成投影；机械轴心在源图 (16,100)px（顶边原点）。
// CALayer anchorPoint 以底边为 y=0，因此 y = (148-100)/148，不得复用 second-bar 的 0.12。
static const CGFloat kWCFaceSecondShadowPivot = (48.0 / 148.0);
// 小表盘连续走时刷新频率（共享，单一驱动，非每 cell）
static const CGFloat kWCFaceFrameInterval   = (1.0/60.0);

// —— page control ——
static const CGFloat kWCPageControlHeight   = 22.0;

// —— 世界地图 ——
static const CGFloat kWCMapMarkerTimeSize   = 12.0;  // Helvetica Neue Regular #fff
static const CGFloat kWCMapMarkerCitySize   = 13.0;  // 略强化层级
static const CGFloat kWCMapMarkerTempSize   = 11.0;  // #e6e6e6
static const CGFloat kWCMapMarkerLineH      = 18.0;
static const CGFloat kWCMapMarkerWidth      = 150.0;
static const CGFloat kWCMapCollisionMinWidth = 48.0; // 碰撞按真实文字宽度，文本层仍保留 150pt
static const CGFloat kWCMapCollisionTextGutter = 2.0;
static const CGFloat kWCMapCandStepX        = 16.0;   // 小步长候选，避免一次跳出地理区域
static const CGFloat kWCMapCandStepY        = 14.0;
static const CGFloat kWCMapCollisionPadX    = 5.0;    // 紧凑但仍有清晰视觉间隔
static const CGFloat kWCMapCollisionPadY    = 4.0;
static const NSInteger kWCMapMaxSearchRing  = 10;
static const CGFloat kWCMapSoftMaxDX        = 150.0;  // 超过一个标注宽度后显著加罚
static const CGFloat kWCMapSoftMaxDY        = 81.0;   // 1.5 个标注高度
static const CGFloat kWCMapExcessPenalty    = 12.0;
static const CGFloat kWCMapHorizontalWeight = 0.12;  // 同一纬度左右错开优先
static const CGFloat kWCMapDownWeight       = 1.0;   // 水平放不下时向下排
static const CGFloat kWCMapUpWeight         = 4.0;   // 尽量不往上推离地理投影点
static const CGFloat kWCMapDimAlpha         = 0.12;  // 整体压暗 ~10%
static const CGFloat kWCMapVignetteAlpha    = 0.10;  // 左右暗角

// —— 底部选单 ——
static const CGFloat kWCTabBarHeight        = 44.0;
static const CGFloat kWCSegmentHeight       = 30.0;
static const CGFloat kWCSegmentWidthRatio   = 0.62;
static const CGFloat kWCSegmentMinWidth     = 360.0;
static const CGFloat kWCSegmentMaxWidth     = 680.0;
static const CGFloat kWCSegmentFontSize     = 13.0;
static const CGFloat kWCSegmentTabCap       = 8.0;
