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

/// 卡片放大 / 缩回时长（调用方据此预测转场结束时刻，例如快照里秒针的角度）。
+ (NSTimeInterval)cardZoomOpenDuration;
+ (NSTimeInterval)cardZoomCloseDuration;

#pragma mark - 卡片放大 / 缩回（快照图层版，取代上面按 frame 逐帧重排的版本）

/// incoming（已加入 host）先按 targetRect 一次性布局到最终尺寸，然后渲染成快照，
/// 用一个不归 AppKit 管理的 CALayer 从 card 的位置/圆角长成整窗（bounds/position/cornerRadius
/// 同一条平滑曲线；前 22% 淡入盖住原卡片）。结束后真视图无缝接管。reduce motion 时退化为淡入。
+ (void)cardZoomOpenView:(NSView *)incoming
                  toRect:(NSRect)targetRect
                fromCard:(NSView *)card
               smallDial:(nullable NSRect (^)(void))smallDial
                 bigDial:(NSRect)bigDial
            cornerRadius:(CGFloat)cornerRadius
         backgroundColor:(nullable NSColor *)backgroundColor
        separateBackdrop:(BOOL)separateBackdrop
              completion:(nullable void (^)(void))completion;

/// 表盘对齐：bigDial = 全屏页里大表盘圆盘（incoming 视图坐标，自上而下）；smallDial 返回小表盘圆盘
/// 在 host 视图坐标中的矩形（返回时按当时布局取值）。过程中圆盘的圆心/直径从小到大线性插值，
/// 内容始终等比缩放，所以大表盘正好从小表盘处长出、并精确缩回与之重合。smallDial 为 nil 时按卡片居中裁切。
/// separateBackdrop：快照不含底色（调用方取快照前已隐藏页面底），backgroundColor 改为一层整窗纯色，
/// 与表盘缩放同曲线整窗淡入（返回时淡出），背景不再跟着卡片框一起“长出来”。
/// backgroundColor：快照图层的不透明底色（缓存渲染不含页面自绘底图，需补底，否则过程中透出主页）。
/// 反向：快照从整窗收回到 card（最后 28% 淡出露出真实卡片）；完成后回调（由调用方移除视图）。
+ (void)cardZoomCloseView:(NSView *)incoming
                   toCard:(NSView *)card
                smallDial:(nullable NSRect (^)(void))smallDial
                  bigDial:(NSRect)bigDial
             cornerRadius:(CGFloat)cornerRadius
          backgroundColor:(nullable NSColor *)backgroundColor
         separateBackdrop:(BOOL)separateBackdrop
               completion:(nullable void (^)(void))completion;

@end

NS_ASSUME_NONNULL_END
