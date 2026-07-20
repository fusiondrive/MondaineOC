//
//  WCMotion.m
//  MondaineOC
//

#import "WCMotion.h"

@implementation WCMotion

+ (BOOL)reduceMotion {
    return [[NSWorkspace sharedWorkspace] accessibilityDisplayShouldReduceMotion];
}

+ (CASpringAnimation *)springForKeyPath:(NSString *)keyPath
                               response:(CGFloat)response
                           dampingRatio:(CGFloat)dampingRatio {
    CASpringAnimation *s = [CASpringAnimation animationWithKeyPath:keyPath];
    double m = 1.0;
    double w0 = (2.0 * M_PI) / MAX(response, 0.0001);   // 无阻尼自然角频率
    s.mass = m;
    s.stiffness = w0 * w0 * m;                          // k = ω₀²·m
    s.damping = 2.0 * dampingRatio * w0 * m;            // c = 2ζω₀·m
    s.initialVelocity = 0.0;
    s.duration = s.settlingDuration;                    // 由弹簧自身推导时长，非固定
    return s;
}

#pragma mark - 缩放读取（可打断：从屏幕上的当前值起步）

+ (CGFloat)currentScale:(NSView *)view {
    CALayer *pres = view.layer.presentationLayer ?: view.layer;
    NSNumber *sx = [pres valueForKeyPath:@"transform.scale.x"];
    CGFloat v = sx ? sx.doubleValue : 1.0;
    return (v <= 0.01) ? 1.0 : v;
}

+ (void)animateScale:(CGFloat)target on:(NSView *)view response:(CGFloat)response {
    view.wantsLayer = YES;
    if ([self reduceMotion]) {
        view.layer.transform = CATransform3DMakeScale(target, target, 1.0);
        return;
    }
    CGFloat from = [self currentScale:view];
    CASpringAnimation *a = [self springForKeyPath:@"transform.scale" response:response dampingRatio:1.0];
    a.fromValue = @(from);
    a.toValue = @(target);
    view.layer.transform = CATransform3DMakeScale(target, target, 1.0);   // 模型值落在终点
    [view.layer addAnimation:a forKey:@"wc.press"];
}

+ (void)pressDown:(NSView *)view { [self animateScale:0.96 on:view response:0.18]; }
+ (void)pressUp:(NSView *)view   { [self animateScale:1.00 on:view response:0.32]; }

#pragma mark - 材质化 出现/消失（缩放 + 透明度）

+ (void)materializeIn:(NSView *)view {
    view.wantsLayer = YES;
    if ([self reduceMotion]) { [self crossfadeIn:view]; return; }

    CASpringAnimation *scale = [self springForKeyPath:@"transform.scale" response:0.34 dampingRatio:1.0];
    scale.fromValue = @(0.94);
    scale.toValue = @(1.0);

    CABasicAnimation *op = [CABasicAnimation animationWithKeyPath:@"opacity"];
    op.fromValue = @(0.0);
    op.toValue = @(1.0);
    op.duration = 0.26;
    op.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];

    [view.layer addAnimation:scale forKey:@"wc.materializeScale"];
    [view.layer addAnimation:op forKey:@"wc.materializeOpacity"];
}

+ (void)materializeOut:(NSView *)view completion:(void (^)(void))completion {
    view.wantsLayer = YES;
    if ([self reduceMotion]) { [self crossfadeOut:view completion:completion]; return; }

    [CATransaction begin];
    [CATransaction setCompletionBlock:completion];

    CABasicAnimation *scale = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    scale.fromValue = @([self currentScale:view]);
    scale.toValue = @(0.96);
    scale.duration = 0.16;
    scale.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];

    CABasicAnimation *op = [CABasicAnimation animationWithKeyPath:@"opacity"];
    op.fromValue = @(1.0);
    op.toValue = @(0.0);
    op.duration = 0.16;
    op.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
    op.fillMode = kCAFillModeForwards;
    op.removedOnCompletion = NO;

    view.layer.opacity = 0.0;
    [view.layer addAnimation:scale forKey:@"wc.dismissScale"];
    [view.layer addAnimation:op forKey:@"wc.dismissOpacity"];
    [CATransaction commit];
}

#pragma mark - 纯透明度转场（不透明容器安全）

+ (void)crossfadeIn:(NSView *)view {
    view.wantsLayer = YES;
    CABasicAnimation *op = [CABasicAnimation animationWithKeyPath:@"opacity"];
    op.fromValue = @(0.0);
    op.toValue = @(1.0);
    op.duration = [self reduceMotion] ? 0.16 : 0.22;
    op.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [view.layer addAnimation:op forKey:@"wc.fadeIn"];
}

+ (void)crossfadeOut:(NSView *)view completion:(void (^)(void))completion {
    view.wantsLayer = YES;
    [CATransaction begin];
    [CATransaction setCompletionBlock:completion];
    CABasicAnimation *op = [CABasicAnimation animationWithKeyPath:@"opacity"];
    op.fromValue = @(1.0);
    op.toValue = @(0.0);
    op.duration = [self reduceMotion] ? 0.14 : 0.2;
    op.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
    op.fillMode = kCAFillModeForwards;
    op.removedOnCompletion = NO;
    view.layer.opacity = 0.0;
    [view.layer addAnimation:op forKey:@"wc.fadeOut"];
    [CATransaction commit];
}

#pragma mark - 圆点弹一下

+ (void)popLayer:(CALayer *)layer {
    if ([self reduceMotion]) return;
    CASpringAnimation *a = [self springForKeyPath:@"transform.scale" response:0.3 dampingRatio:0.7];
    a.fromValue = @(1.28);   // 略过冲：当前页“弹出”一下（页面切换本身带轻微动量）
    a.toValue = @(1.0);
    [layer addAnimation:a forKey:@"wc.pop"];
}

@end
