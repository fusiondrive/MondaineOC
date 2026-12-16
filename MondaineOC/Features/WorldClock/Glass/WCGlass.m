//
//  WCGlass.m
//  MondaineOC
//

#import "WCGlass.h"
#import <QuartzCore/QuartzCore.h>

BOOL WCUseGlassStyle(void) {
    static BOOL glass;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        glass = ![[NSUserDefaults standardUserDefaults] boolForKey:@"WCUseClassicStyle"];
    });
    return glass;
}

@interface WCGlassPanel ()
@property (nonatomic, strong) NSView *effect;          // NSGlassEffectView 或 NSVisualEffectView
@property (nonatomic, strong) CALayer *fallbackTint;   // 仅旧系统
@end

@implementation WCGlassPanel

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _cornerRadius = 24.0;
        self.wantsLayer = YES;
        if (@available(macOS 26.0, *)) {
            NSGlassEffectView *g = [[NSGlassEffectView alloc] initWithFrame:self.bounds];
            g.cornerRadius = _cornerRadius;
            _effect = g;
        } else {
            NSVisualEffectView *v = [[NSVisualEffectView alloc] initWithFrame:self.bounds];
            v.material = NSVisualEffectMaterialHUDWindow;
            v.blendingMode = NSVisualEffectBlendingModeWithinWindow;
            v.state = NSVisualEffectStateActive;
            v.wantsLayer = YES;
            v.layer.cornerRadius = _cornerRadius;
            v.layer.cornerCurve = kCACornerCurveContinuous;
            v.layer.masksToBounds = YES;
            _fallbackTint = [CALayer layer];
            [v.layer addSublayer:_fallbackTint];
            _effect = v;
        }
        _effect.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [self addSubview:_effect];
    }
    return self;
}

- (BOOL)isFlipped { return YES; }

- (void)setCornerRadius:(CGFloat)r {
    _cornerRadius = r;
    if (@available(macOS 26.0, *)) {
        ((NSGlassEffectView *)self.effect).cornerRadius = r;
    } else {
        self.effect.layer.cornerRadius = r;
    }
}

- (void)setTintColor:(NSColor *)c {
    _tintColor = [c copy];
    if (@available(macOS 26.0, *)) {
        ((NSGlassEffectView *)self.effect).tintColor = c;
    } else {
        self.fallbackTint.backgroundColor = c.CGColor;
    }
}

- (void)setClear:(BOOL)clear {
    _clear = clear;
    if (@available(macOS 26.0, *)) {
        ((NSGlassEffectView *)self.effect).style = clear ? NSGlassEffectViewStyleClear : NSGlassEffectViewStyleRegular;
    } else {
        ((NSVisualEffectView *)self.effect).material = clear ? NSVisualEffectMaterialUnderWindowBackground
                                                             : NSVisualEffectMaterialHUDWindow;
    }
}

- (void)setInteractive:(BOOL)interactive {
    _interactive = interactive;
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 270000   // effectIsInteractive 只在 macOS 27 SDK 中声明；旧 SDK（如 CI 的 Xcode 26）编译时跳过
    if (@available(macOS 27.0, *)) {
        ((NSGlassEffectView *)self.effect).effectIsInteractive = interactive;
    }
#endif
}

- (void)layout {
    [super layout];
    self.effect.frame = self.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.fallbackTint.frame = self.effect.bounds;
    [CATransaction commit];
}

/// 面板只做装饰：点击穿透给承载它的单元处理。
- (NSView *)hitTest:(NSPoint)point { return nil; }

@end
