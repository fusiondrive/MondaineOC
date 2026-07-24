//
//  WCMotion.h
//  MondaineOC
//
//  统一的交互动效工具（遵循 Apple「Designing Fluid Interfaces」原则）：
//    · 按下即响应（respond on press）
//    · 弹簧驱动、可打断（从当前 presentation 值起步）
//    · 临界阻尼默认无过冲；只有带动量的手势才加回弹
//    · 尊重「减弱动态效果」辅助功能（reduce motion → 用淡入淡出替代位移/弹簧）
//
//  注意：不触碰冻结的 ClockView / stop2go 引擎，只用于外壳控件与转场。
//

#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>

NS_ASSUME_NONNULL_BEGIN

@interface WCMotion : NSObject

/// 系统「减弱动态效果」开关。
+ (BOOL)reduceMotion;

/// 由 Apple 的 response(秒) + dampingRatio(1.0=临界阻尼) 生成 CASpringAnimation。
+ (CASpringAnimation *)springForKeyPath:(NSString *)keyPath
                               response:(CGFloat)response
                           dampingRatio:(CGFloat)dampingRatio;

/// 按下/抬起的缩放微反馈（从 presentation 值起步，可打断）。
+ (void)pressDown:(NSView *)view;
+ (void)pressUp:(NSView *)view;

/// 材质化出现：缩放 + 透明度一起（弹出面板从锚点附近“成形”，而非单纯淡入）。
+ (void)materializeIn:(NSView *)view;
/// 材质化消失：缩放 + 透明度收回，完成后回调（用于移除视图）。
+ (void)materializeOut:(NSView *)view completion:(nullable void (^)(void))completion;

/// 纯透明度淡入/淡出（用于不透明容器的转场，避免缩放暴露窗口背板）。
+ (void)crossfadeIn:(NSView *)view;
+ (void)crossfadeOut:(NSView *)view completion:(nullable void (^)(void))completion;

/// 单个 CALayer 的“弹一下”（当前页圆点切换）。
+ (void)popLayer:(CALayer *)layer;

#pragma mark - iOS 6 式“单元放大进入 / 缩回退出”全屏转场

/// 把 incoming 从 fromRect 放大铺满 host（模拟原版：小方块从原位放大至全屏）。
/// veilColor 为初始覆盖色（主页浅色），随放大淡出——目标为夜间(黑底)时即呈现白→黑渐变。
/// 动画期间 incoming 作为叠加层置于主页之上；完成回调里再做真正的 contentViewController 交换。
+ (void)zoomExpandView:(NSView *)incoming
                toRect:(NSRect)targetRect
             fromRect:(NSRect)fromRect
            veilColor:(nullable NSColor *)veilColor
           completion:(nullable void (^)(void))completion;

/// 反向：incoming 从满屏缩回 toRect（回到被点单元位置），并淡出，完成后回调移除。
+ (void)zoomCollapseView:(NSView *)incoming
                  toRect:(NSRect)targetRect
               veilColor:(nullable NSColor *)veilColor
              completion:(nullable void (^)(void))completion;

@end

NS_ASSUME_NONNULL_END
