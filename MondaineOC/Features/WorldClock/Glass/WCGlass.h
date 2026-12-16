//
//  WCGlass.h
//  MondaineOC
//
//  Liquid Glass 版外壳的公共部件（liquid-glass 分支）。
//  - WCUseGlassStyle()：全局风格开关。默认 Glass；`defaults write com.fusiondrive.MondaineOC WCUseClassicStyle -bool YES`
//    可切回 iOS 6 原版复刻外观（同一引擎，两套外壳）。
//  - WCGlassPanel：圆角玻璃面板。macOS 26+ 用 NSGlassEffectView；macOS 12–25 回退 NSVisualEffectView。
//  设计约束：只给浮动层/控件用玻璃；表盘、地图等内容层保持不透明；不做玻璃套玻璃。
//

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// YES = Liquid Glass 外壳（默认）；NO = iOS 6 原版复刻外壳。启动时读取一次。
BOOL WCUseGlassStyle(void);

@interface WCGlassPanel : NSView
/// 圆角半径（连续曲率）。默认 24。
@property (nonatomic, assign) CGFloat cornerRadius;
/// 玻璃着色；nil = 不着色。旧系统回退时以半透明色层近似。
@property (nonatomic, copy, nullable) NSColor *tintColor;
/// YES = 更通透的 Clear 玻璃（用于“添加”这类次要卡片）。
@property (nonatomic, assign) BOOL clear;
/// 是否对指针悬停/按压给出玻璃交互反馈（macOS 27+ 生效）。
@property (nonatomic, assign) BOOL interactive;
@end

NS_ASSUME_NONNULL_END
