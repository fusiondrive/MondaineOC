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

#pragma mark - 单元放大 / 缩回 全屏转场

+ (NSView *)veilFor:(NSView *)incoming color:(NSColor *)color startAlpha:(CGFloat)a {
    if (!color) return nil;
    NSView *veil = [[NSView alloc] initWithFrame:incoming.bounds];
    veil.wantsLayer = YES;
    veil.layer.backgroundColor = color.CGColor;
    veil.alphaValue = a;
    veil.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;   // 随放大/缩回一起变形
    [incoming addSubview:veil positioned:NSWindowAbove relativeTo:nil];
    return veil;
}

+ (void)zoomExpandView:(NSView *)incoming
                toRect:(NSRect)targetRect
              fromRect:(NSRect)fromRect
             veilColor:(NSColor *)veilColor
            completion:(void (^)(void))completion {
    incoming.wantsLayer = YES;
    incoming.frame = fromRect;                                   // 起始 = 被点单元位置/大小
    NSView *veil = [self veilFor:incoming color:veilColor startAlpha:1.0];

    if ([self reduceMotion]) {
        incoming.frame = targetRect;
        [veil removeFromSuperview];
        if (completion) completion();
        return;
    }
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.42;
        ctx.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        ctx.allowsImplicitAnimation = YES;
        incoming.animator.frame = targetRect;                   // 放大铺满
        veil.animator.alphaValue = 0.0;                         // 浅色面纱前段快速淡出（露出表盘/真实底色）
    } completionHandler:^{
        [veil removeFromSuperview];
        if (completion) completion();
    }];
}

+ (void)zoomCollapseView:(NSView *)incoming
                  toRect:(NSRect)targetRect
               veilColor:(NSColor *)veilColor
              completion:(void (^)(void))completion {
    incoming.wantsLayer = YES;
    NSView *veil = [self veilFor:incoming color:veilColor startAlpha:0.0];

    if ([self reduceMotion]) {
        incoming.frame = targetRect;
        [veil removeFromSuperview];
        if (completion) completion();
        return;
    }
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.34;
        ctx.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
        ctx.allowsImplicitAnimation = YES;
        incoming.animator.frame = targetRect;                   // 缩回单元位置
        veil.animator.alphaValue = 1.0;                         // 浅色面纱淡入（黑→白反向）
    } completionHandler:^{
        [veil removeFromSuperview];
        if (completion) completion();
    }];
}

#pragma mark - 卡片放大 / 缩回（快照图层：GPU 动画，不逐帧重排）

static const CFTimeInterval kWCCardZoomOpen = 0.52;
static const CFTimeInterval kWCCardZoomClose = 0.44;

+ (NSTimeInterval)cardZoomOpenDuration { return kWCCardZoomOpen; }
+ (NSTimeInterval)cardZoomCloseDuration { return kWCCardZoomClose; }

/// 平滑减速曲线（无回弹）：起步快、收尾长，接近系统“smooth”弹簧观感。
+ (CAMediaTimingFunction *)cardZoomCurve {
    return [CAMediaTimingFunction functionWithControlPoints:0.32 :0.72 :0.0 :1.0];
}

/// 把已布局好的视图渲染成位图（含 CALayer 内容）。
+ (NSImage *)snapshotOfView:(NSView *)view {
    NSRect b = view.bounds;
    if (NSIsEmptyRect(b)) return nil;
    NSBitmapImageRep *rep = [view bitmapImageRepForCachingDisplayInRect:b];
    if (!rep) return nil;
    [view cacheDisplayInRect:b toBitmapImageRep:rep];
    NSImage *img = [[NSImage alloc] initWithSize:b.size];
    [img addRepresentation:rep];
    return img;
}

/// 独立 CALayer（不归 AppKit 管）：放在 host 图层最上层，坐标用 host 图层坐标。
/// 整窗纯色底，透明度沿同一曲线动画（快照图层之下）。
+ (CALayer *)backdropLayerInHost:(NSView *)host color:(NSColor *)color from:(CGFloat)a to:(CGFloat)b
                        duration:(CFTimeInterval)d {
    CALayer *bd = [CALayer layer];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    bd.frame = host.layer.bounds;
    bd.backgroundColor = color.CGColor;
    bd.zPosition = 999;
    bd.opacity = b;
    [host.layer addSublayer:bd];
    [CATransaction commit];
    CABasicAnimation *op = [CABasicAnimation animationWithKeyPath:@"opacity"];
    op.fromValue = @(a); op.toValue = @(b); op.duration = d;
    op.timingFunction = [self cardZoomCurve];
    [bd addAnimation:op forKey:@"opacity"];
    return bd;
}

+ (CALayer *)zoomLayerWithImage:(NSImage *)img inHost:(NSView *)host background:(NSColor *)bg {
    CALayer *l = [CALayer layer];
    l.contents = img;
    l.backgroundColor = (bg ?: NSColor.blackColor).CGColor;
    l.contentsGravity = kCAGravityResizeAspectFill;   // 卡片比例下居中裁切：起点即“卡片里的大表盘”
    l.contentsScale = host.window.backingScaleFactor ?: 2.0;
    l.masksToBounds = YES;
    l.cornerCurve = kCACornerCurveContinuous;
    l.zPosition = 1000;
    l.anchorPoint = CGPointMake(0.5, 0.5);
    [host.layer addSublayer:l];
    return l;
}

+ (void)animateZoomLayer:(CALayer *)l from:(CGRect)a radius:(CGFloat)ra to:(CGRect)b radius:(CGFloat)rb
                 opacity:(NSArray<NSNumber *> *)ov keyTimes:(NSArray<NSNumber *> *)kt duration:(CFTimeInterval)d
              completion:(void (^)(void))completion {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    l.bounds = CGRectMake(0, 0, b.size.width, b.size.height);
    l.position = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
    l.cornerRadius = rb;
    l.opacity = ov.lastObject.floatValue;
    [CATransaction commit];

    [CATransaction begin];
    [CATransaction setCompletionBlock:completion];
    CABasicAnimation *bo = [CABasicAnimation animationWithKeyPath:@"bounds"];
    bo.fromValue = [NSValue valueWithRect:NSMakeRect(0, 0, a.size.width, a.size.height)];
    bo.toValue = [NSValue valueWithRect:NSMakeRect(0, 0, b.size.width, b.size.height)];
    CABasicAnimation *po = [CABasicAnimation animationWithKeyPath:@"position"];
    po.fromValue = [NSValue valueWithPoint:NSMakePoint(CGRectGetMidX(a), CGRectGetMidY(a))];
    po.toValue = [NSValue valueWithPoint:NSMakePoint(CGRectGetMidX(b), CGRectGetMidY(b))];
    CABasicAnimation *co = [CABasicAnimation animationWithKeyPath:@"cornerRadius"];
    co.fromValue = @(ra); co.toValue = @(rb);
    for (CABasicAnimation *an in @[bo, po, co]) {
        an.duration = d; an.timingFunction = [self cardZoomCurve];
        [l addAnimation:an forKey:an.keyPath];
    }
    CAKeyframeAnimation *op = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    op.values = ov; op.keyTimes = kt; op.duration = d;
    [l addAnimation:op forKey:@"opacity"];
    [CATransaction commit];
}

/// 逐帧（关键帧）计算：遮罩框 F 从卡片插值到整窗；表盘圆盘中心/直径从小盘插值到大盘；
/// 由此反推 contentsRect，保证内容等比缩放且大表盘圆盘始终落在插值圆盘上。
/// 坐标：host 图层坐标（host 为 flipped，自上而下）；页面坐标同为自上而下。
+ (void)animateDialZoomLayer:(CALayer *)l pageSize:(CGSize)page
                        card:(CGRect)card cardRadius:(CGFloat)cr full:(CGRect)full
                   smallDial:(CGRect)small bigDial:(CGRect)big   // small: host 图层坐标；big: 页面坐标
                     reverse:(BOOL)reverse opacity:(NSArray<NSNumber *> *)ov keyTimes:(NSArray<NSNumber *> *)kt
                    duration:(CFTimeInterval)d completion:(void (^)(void))completion {
    const NSInteger N = 30;
    NSMutableArray *bounds = [NSMutableArray array], *pos = [NSMutableArray array],
                   *rad = [NSMutableArray array], *crect = [NSMutableArray array];
    CGPoint bigC = CGPointMake(CGRectGetMidX(big), CGRectGetMidY(big));
    CGFloat bigD = MAX(1, big.size.width), smallD = MAX(1, small.size.width);
    for (NSInteger n = 0; n <= N; n++) {
        CGFloat p = (CGFloat)n / N;
        if (reverse) p = 1.0 - p;
        CGRect F = CGRectMake(card.origin.x + (full.origin.x - card.origin.x) * p,
                              card.origin.y + (full.origin.y - card.origin.y) * p,
                              card.size.width + (full.size.width - card.size.width) * p,
                              card.size.height + (full.size.height - card.size.height) * p);
        CGPoint dc = CGPointMake(CGRectGetMidX(small) + (full.origin.x + bigC.x - CGRectGetMidX(small)) * p,
                                 CGRectGetMidY(small) + (full.origin.y + bigC.y - CGRectGetMidY(small)) * p);
        CGFloat k = (smallD + (bigD - smallD) * p) / bigD;          // 页面 → 屏幕的等比缩放
        CGRect R = CGRectMake(bigC.x - (dc.x - F.origin.x) / k, bigC.y - (dc.y - F.origin.y) / k,
                              F.size.width / k, F.size.height / k);   // 可见的页面区域
        [bounds addObject:[NSValue valueWithRect:NSMakeRect(0, 0, F.size.width, F.size.height)]];
        [pos addObject:[NSValue valueWithPoint:NSMakePoint(CGRectGetMidX(F), CGRectGetMidY(F))]];
        [rad addObject:@(cr * (1.0 - p))];
        [crect addObject:[NSValue valueWithRect:NSMakeRect(R.origin.x / page.width, R.origin.y / page.height,
                                                           R.size.width / page.width, R.size.height / page.height)]];
    }
    l.contentsGravity = kCAGravityResize;   // 由 contentsRect 精确控制裁切与缩放

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    l.bounds = [bounds.lastObject rectValue];
    l.position = [pos.lastObject pointValue];
    l.cornerRadius = [rad.lastObject doubleValue];
    l.contentsRect = [crect.lastObject rectValue];
    l.opacity = ov.lastObject.floatValue;
    [CATransaction commit];

    [CATransaction begin];
    [CATransaction setCompletionBlock:completion];
    NSDictionary *tracks = @{@"bounds": bounds, @"position": pos, @"cornerRadius": rad, @"contentsRect": crect};
    for (NSString *key in tracks) {
        CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:key];
        a.values = tracks[key];
        a.duration = d;
        a.timingFunction = [self cardZoomCurve];   // 关键帧按 p 线性采样，整体再套平滑曲线
        a.calculationMode = kCAAnimationLinear;
        [l addAnimation:a forKey:key];
    }
    CAKeyframeAnimation *op = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    op.values = ov; op.keyTimes = kt; op.duration = d;
    [l addAnimation:op forKey:@"opacity"];
    [CATransaction commit];
}

+ (void)cardZoomOpenView:(NSView *)incoming toRect:(NSRect)targetRect fromCard:(NSView *)card
               smallDial:(NSRect (^)(void))smallDial bigDial:(NSRect)bigDial
            cornerRadius:(CGFloat)cornerRadius backgroundColor:(NSColor *)backgroundColor
        separateBackdrop:(BOOL)separateBackdrop completion:(void (^)(void))completion {
    NSView *host = incoming.superview;
    incoming.frame = targetRect;                 // 只布局一次：最终尺寸
    [incoming layoutSubtreeIfNeeded];
    NSImage *snap = (host.layer && card.layer && ![self reduceMotion]) ? [self snapshotOfView:incoming] : nil;
    if (!snap) {                                 // reduce motion / 无法快照：淡入
        [self crossfadeIn:incoming];
        if (completion) completion();
        return;
    }
    incoming.alphaValue = 0.0;                   // 真视图先藏起来，由快照图层表演
    CGRect from = [card.layer convertRect:card.layer.bounds toLayer:host.layer];
    CGRect to = [host convertRect:targetRect toView:host];
    CALayer *bd = separateBackdrop
        ? [self backdropLayerInHost:host color:(backgroundColor ?: NSColor.blackColor) from:0.0 to:1.0
                           duration:kWCCardZoomOpen * 0.85]
        : nil;
    CALayer *l = [self zoomLayerWithImage:snap inHost:host
                               background:(separateBackdrop ? NSColor.clearColor : backgroundColor)];
    void (^done)(void) = ^{
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        incoming.alphaValue = 1.0;               // 真视图接管（与快照终态同位同尺寸）
        [l removeFromSuperlayer];
        [bd removeFromSuperlayer];
        [CATransaction commit];
        if (completion) completion();
    };
    NSArray *ov = @[@0.0, @1.0, @1.0], *kt = @[@0.0, @0.2, @1.0];
    if (smallDial) {
        [self animateDialZoomLayer:l pageSize:incoming.bounds.size card:from cardRadius:cornerRadius full:to
                         smallDial:smallDial() bigDial:bigDial reverse:NO opacity:ov keyTimes:kt
                          duration:kWCCardZoomOpen completion:done];
    } else {
        [self animateZoomLayer:l from:from radius:cornerRadius to:to radius:0.0
                       opacity:ov keyTimes:kt duration:kWCCardZoomOpen completion:done];
    }
}

+ (void)cardZoomCloseView:(NSView *)incoming toCard:(NSView *)card
                smallDial:(NSRect (^)(void))smallDial bigDial:(NSRect)bigDial
             cornerRadius:(CGFloat)cornerRadius backgroundColor:(NSColor *)backgroundColor
         separateBackdrop:(BOOL)separateBackdrop completion:(void (^)(void))completion {
    NSView *host = incoming.superview;
    NSImage *snap = (host.layer && card.layer && ![self reduceMotion]) ? [self snapshotOfView:incoming] : nil;
    if (!snap) {
        [self crossfadeOut:incoming completion:completion];
        return;
    }
    CGRect from = incoming.frame;
    CGRect to = [card.layer convertRect:card.layer.bounds toLayer:host.layer];
    CALayer *bd = separateBackdrop
        ? [self backdropLayerInHost:host color:(backgroundColor ?: NSColor.blackColor) from:1.0 to:0.0
                           duration:kWCCardZoomClose]
        : nil;
    CALayer *l = [self zoomLayerWithImage:snap inHost:host
                               background:(separateBackdrop ? NSColor.clearColor : backgroundColor)];
    incoming.alphaValue = 0.0;                   // 真视图立即让位给快照
    void (^done)(void) = ^{ [l removeFromSuperlayer]; [bd removeFromSuperlayer]; if (completion) completion(); };
    NSArray *ov = @[@1.0, @1.0, @0.0], *kt = @[@0.0, @0.75, @1.0];
    if (smallDial) {
        [self animateDialZoomLayer:l pageSize:incoming.bounds.size card:to cardRadius:cornerRadius full:from
                         smallDial:smallDial() bigDial:bigDial reverse:YES opacity:ov keyTimes:kt
                          duration:kWCCardZoomClose completion:done];
    } else {
        [self animateZoomLayer:l from:from radius:0.0 to:to radius:cornerRadius
                       opacity:ov keyTimes:kt duration:kWCCardZoomClose completion:done];
    }
}

@end
