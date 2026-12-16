//
//  WCFullScreenClockController.m
//  MondaineOC
//
//  全屏城市时钟：直接铺满一个原始 ClockView（其自身负责表盘大小/位置/横竖屏布局/
//  城市名/日期/温度/天气/背景/stop2go —— 全部不改），仅在左上角新增一个原版风格的
//  "World Clock" 返回箭头：进入即显示，3 秒后渐隐，点击返回主页面。
//

#import "WCFullScreenClockController.h"
#import "WCiOS6Kit.h"
#import "WCMotion.h"
#import "ClockView.h"
#import "WCCity.h"
#import "AppState.h"
#import "WCGlass.h"
#import "WCWorldClockMetrics.h"
#import <QuartzCore/QuartzCore.h>

#pragma mark - Liquid Glass 返回控件（macOS 26 NSGlassEffectView；旧系统回退 NSVisualEffectView）

@interface WCBackTab : NSControl
@property (nonatomic, strong) NSView *bg;                 // glass 或回退视图
@property (nonatomic, strong) NSGlassEffectView *glass;   // 仅 macOS 26+
@property (nonatomic, strong) NSView *content;
@property (nonatomic, strong) NSImageView *chevron;
@property (nonatomic, strong) NSTextField *label;
@end

@implementation WCBackTab
- (instancetype)initWithTitle:(NSString *)title {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        self.wantsLayer = YES;

        _content = [[NSView alloc] initWithFrame:NSZeroRect];

        NSImage *chev = [NSImage imageWithSystemSymbolName:@"chevron.backward" accessibilityDescription:@"Back"];
        _chevron = [NSImageView imageViewWithImage:(chev ?: [[NSImage alloc] init])];
        _chevron.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:13 weight:NSFontWeightSemibold];
        _chevron.contentTintColor = [NSColor labelColor];
        [_content addSubview:_chevron];

        _label = [NSTextField labelWithString:title];
        _label.font = [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold];
        _label.textColor = [NSColor labelColor];
        [_content addSubview:_label];

        if (@available(macOS 26.0, *)) {
            NSGlassEffectView *g = [[NSGlassEffectView alloc] initWithFrame:NSZeroRect];
            g.cornerRadius = 17.0;
            g.contentView = _content;
            _glass = g; _bg = g;
        } else {
            NSVisualEffectView *v = [[NSVisualEffectView alloc] initWithFrame:NSZeroRect];
            v.material = NSVisualEffectMaterialHUDWindow;
            v.blendingMode = NSVisualEffectBlendingModeWithinWindow;
            v.state = NSVisualEffectStateActive;
            v.wantsLayer = YES; v.layer.masksToBounds = YES;
            [v addSubview:_content];
            _bg = v;
        }
        _bg.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [self addSubview:_bg];
    }
    return self;
}
- (BOOL)isFlipped { return YES; }
- (void)layout {
    [super layout];
    self.bg.frame = self.bounds;
    CGFloat r = self.bounds.size.height / 2.0;      // 胶囊
    if (self.glass) self.glass.cornerRadius = r; else self.bg.layer.cornerRadius = r;
    self.content.frame = self.bg.bounds;
    CGFloat h = self.bounds.size.height;
    self.chevron.frame = CGRectMake(13.0, (h - 15.0)/2.0, 11.0, 15.0);
    NSSize ts = [self.label.stringValue sizeWithAttributes:@{NSFontAttributeName:self.label.font}];
    self.label.frame = CGRectMake(28.0, (h - ts.height)/2.0, ts.width + 6.0, ts.height);
}
+ (CGSize)sizeForTitle:(NSString *)t {
    NSSize ts = [(t ?: @"") sizeWithAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:14 weight:NSFontWeightSemibold]}];
    return CGSizeMake(ceil(ts.width) + 44.0, 34.0);
}
- (void)mouseDown:(NSEvent *)e {
    [WCMotion pressDown:self];
    if (self.glass) [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.12; self.glass.animator.tintColor = [[NSColor controlAccentColor] colorWithAlphaComponent:0.22];
    }];
    else self.bg.alphaValue = 0.7;
}
- (void)mouseUp:(NSEvent *)e {
    [WCMotion pressUp:self];
    if (self.glass) [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.2; self.glass.animator.tintColor = nil;
    }];
    else self.bg.alphaValue = 1.0;
    if (NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds) && self.target && self.action)
        [NSApp sendAction:self.action to:self.target from:self];
}
@end

#pragma mark - Root（仅用于放置返回箭头 + 唤醒热区）

@interface WCFSRootView : NSView
@property (nonatomic, copy) void (^onHotzoneActivity)(void);
@property (nonatomic, copy) void (^onEscape)(void);
@property (nonatomic, assign) NSRect hotzone;
@property (nonatomic, strong) NSImage *backgroundImage;
@property (nonatomic, strong) NSColor *solidColor;     // 非 nil：纯色底（Glass）
@property (nonatomic, assign) BOOL backdropHidden;     // 转场快照期间不画底
@end
@implementation WCFSRootView
- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque { return !self.backdropHidden; }
- (void)drawRect:(NSRect)dirtyRect {
    if (self.backdropHidden) return;
    if (self.solidColor) { [self.solidColor setFill]; NSRectFill(dirtyRect); return; }
    // Draw synchronously during live resize.  A CALayer contents image is
    // committed a frame later and briefly exposed the window's white backing.
    NSAppearanceName appearanceName = [self.effectiveAppearance
        bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    BOOL dark = [appearanceName isEqualToString:NSAppearanceNameDarkAqua];
    [[NSColor colorWithWhite:(dark ? 0.10 : 0.86) alpha:1.0] setFill];
    NSRectFill(dirtyRect);
    if (!self.backgroundImage || NSIsEmptyRect(self.bounds)) return;

    NSSize imageSize = self.backgroundImage.size;
    CGFloat imageAspect = imageSize.width / MAX(imageSize.height, 1.0);
    CGFloat viewAspect = NSWidth(self.bounds) / MAX(NSHeight(self.bounds), 1.0);
    NSRect source = NSMakeRect(0, 0, imageSize.width, imageSize.height);
    if (imageAspect > viewAspect) {
        CGFloat sourceWidth = imageSize.height * viewAspect;
        source.origin.x = (imageSize.width - sourceWidth) * 0.5;
        source.size.width = sourceWidth;
    } else {
        CGFloat sourceHeight = imageSize.width / MAX(viewAspect, 0.001);
        source.origin.y = (imageSize.height - sourceHeight) * 0.5;
        source.size.height = sourceHeight;
    }
    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        [self.backgroundImage drawInRect:self.bounds
                                fromRect:source
                               operation:NSCompositingOperationCopy
                                fraction:1.0
                          respectFlipped:YES
                                   hints:@{NSImageHintInterpolation: @(NSImageInterpolationHigh)}];
    }];
}
- (BOOL)acceptsFirstResponder { return YES; }
- (void)mouseMoved:(NSEvent *)e {
    if (NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.hotzone) && self.onHotzoneActivity) self.onHotzoneActivity();
}
- (void)mouseDown:(NSEvent *)e {
    if (NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.hotzone) && self.onHotzoneActivity) self.onHotzoneActivity();
}
- (void)keyDown:(NSEvent *)e { if (e.keyCode == 53 && self.onEscape) { self.onEscape(); return; } [super keyDown:e]; }
@end

#pragma mark - Controller

@interface WCFullScreenClockController ()
@property (nonatomic, strong) WCCity *city;
@property (nonatomic, strong) ClockView *clock;
@property (nonatomic, strong) WCBackTab *backTab;
@property (nonatomic, strong) NSTrackingArea *tracking;
@property (nonatomic, strong) dispatch_block_t pendingFade;
@property (nonatomic, strong, readwrite) NSColor *resizeBackingColor;
@property (nonatomic, assign) NSUInteger visibilityGeneration;
@end

@implementation WCFullScreenClockController

- (instancetype)initWithCity:(WCCity *)city {
    self = [super init];
    if (self) { _city = city; }
    return self;
}

- (void)loadView {
    WCFSRootView *root = [[WCFSRootView alloc] initWithFrame:NSMakeRect(0,0,1024,768)];
    // Keep the underlay AppKit-drawn rather than layer-backed so live-resize
    // cannot reveal a white frame before Core Animation catches up.
    if (!WCUseGlassStyle()) root.backgroundImage = [NSImage imageNamed:@"fs_bg_land"];  // iOS6 原版全屏底（实时缩放兜底）
    self.view = root;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    // 原始 ClockView 铺满：不动它的任何布局/字体/城市名/日期/温度/天气/背景/stop2go。
    self.clock = [[ClockView alloc] initWithFrame:self.view.bounds];
    self.clock.wantsLayer = YES;
    self.clock.layer.backgroundColor = [NSColor colorWithWhite:0.86 alpha:1.0].CGColor;
    self.clock.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    self.clock.city = self.city;
    self.clock.dayNightMode = WCClockDayNightModeCity;   // 与点击的城市单元一致
    // Keep the synchronously drawn root and the window backing store in the
    // same forced city appearance as the clock's asset variants.
    self.view.appearance = self.clock.appearance;
    NSAppearanceName appearanceName = [self.view.effectiveAppearance
        bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    BOOL dark = [appearanceName isEqualToString:NSAppearanceNameDarkAqua];
    if (WCUseGlassStyle()) {
        // 纯色底：夜间与主页同色（转场无缝）；白天为同色系（地图蓝灰）的中灰 ≈#B2B5B7，
        // 比白色表盘明显低一档，表盘为主、背景退后（浅灰底会与白表盘混成一片）。
        self.resizeBackingColor = dark
            ? [kWCColorMapBase blendedColorWithFraction:kWCMapDimAlpha ofColor:NSColor.blackColor]
            : [kWCColorMapBase blendedColorWithFraction:0.58 ofColor:NSColor.whiteColor];
        self.clock.hidesBackground = YES;
        self.clock.flatTextStyle = YES;          // 纯色底不用 iOS 6 浮雕字高光
        ((WCFSRootView *)self.view).solidColor = self.resizeBackingColor;
    } else {
        self.resizeBackingColor = dark
            ? [NSColor colorWithWhite:0.10 alpha:1.0]
            : [NSColor colorWithWhite:0.86 alpha:1.0];
    }
    self.clock.layer.backgroundColor = self.resizeBackingColor.CGColor;
    [self.view addSubview:self.clock];

    // 唯一新增：左上角返回箭头。
    self.backTab = [[WCBackTab alloc] initWithTitle:@"World Clock"];
    self.backTab.target = self; self.backTab.action = @selector(backTapped);
    [self.view addSubview:self.backTab];

    WCFSRootView *root = (WCFSRootView *)self.view;
    __weak typeof(self) weakSelf = self;
    root.onHotzoneActivity = ^{ [weakSelf showBackAndScheduleFade]; };
    root.onEscape = ^{ [weakSelf showBackAndScheduleFade]; };

    // 进入/退出小组件模式时切换返回按钮可见性。
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(widgetModeDidChange:)
                                                 name:AppStateWidgetModeDidChangeNotification
                                               object:nil];
}

- (void)widgetModeDidChange:(NSNotification *)note {
    if ([AppState sharedState].isWidgetMode) {
        [self hideBackTabImmediately];      // 小组件模式：立即隐藏返回按钮
    } else {
        [self showBackAndScheduleFade];     // 退出小组件：恢复常规显示+3s淡出
    }
}

- (void)viewDidLayout {
    [super viewDidLayout];
    CGSize ts = [WCBackTab sizeForTitle:@"World Clock"];
    const CGFloat leftInset = 12.0;
    // 内容延伸到透明标题栏下时（Glass 外壳）safeAreaInsets.top > 0：返回控件让开红绿灯；原版外壳为 0，不变。
    const CGFloat topInset = 12.0 + self.view.safeAreaInsets.top;
    self.backTab.frame = CGRectMake(leftInset, topInset, ts.width, ts.height);
    ((WCFSRootView *)self.view).hotzone = CGRectMake(0.0, 0.0,
                                                     ts.width + leftInset + 30.0,
                                                     ts.height + topInset + 30.0);
}

- (void)backTapped {
    // 点击返回：返回控件立即随画面缩小一起淡出消失（不再跟着视图缩成小胶囊）。
    [self hideBackTabImmediately];
    if (self.onBack) self.onBack();
}

- (void)hideBackTabImmediately {
    if (self.pendingFade) { dispatch_block_cancel(self.pendingFade); self.pendingFade = nil; }
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.16;
        ctx.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        self.backTab.animator.alphaValue = 0.0;
    } completionHandler:^{ self.backTab.hidden = YES; }];
}

#pragma mark - 转场底色分层

- (void)setSecondHandSnapshotDate:(NSDate *)date { [self.clock setSecondHandSnapshotDate:date]; }

- (BOOL)usesSolidBackdrop { return WCUseGlassStyle(); }

- (void)setBackdropHidden:(BOOL)hidden {
    _backdropHidden = hidden;
    WCFSRootView *root = (WCFSRootView *)self.view;
    root.backdropHidden = hidden;
    // 返回控件不进快照（否则会被一起缩放）；转场结束后由 viewDidAppear 的 showBackAndScheduleFade 淡入。
    if (hidden) self.backTab.alphaValue = 0.0;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.clock.layer.backgroundColor = hidden ? NSColor.clearColor.CGColor : self.resizeBackingColor.CGColor;
    [CATransaction commit];
    [root setNeedsDisplay:YES];
}

#pragma mark - 返回箭头 3 秒淡出（仅热区/点击/Esc 唤醒）

- (void)showBackAndScheduleFade {
    // 小组件模式下不显示 World Clock 返回按钮。
    if ([AppState sharedState].isWidgetMode) {
        if (self.pendingFade) { dispatch_block_cancel(self.pendingFade); self.pendingFade = nil; }
        self.backTab.hidden = YES;
        return;
    }
    if (self.pendingFade) { dispatch_block_cancel(self.pendingFade); self.pendingFade = nil; }
    NSUInteger generation = ++self.visibilityGeneration;
    BOOL wasHidden = self.backTab.hidden;
    self.backTab.hidden = NO;
    if (wasHidden) self.backTab.alphaValue = 0.0;
    __weak typeof(self) weakSelf = self;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.22;
        ctx.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        self.backTab.animator.alphaValue = 1.0;
    } completionHandler:nil];
    dispatch_block_t block = dispatch_block_create(0, ^{
        typeof(self) s = weakSelf; if (!s) return;
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
            ctx.duration = 0.32;
            ctx.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            s.backTab.animator.alphaValue = 0.0;
        } completionHandler:^{
            if (s.visibilityGeneration == generation && s.backTab.alphaValue < 0.05) {
                s.backTab.hidden = YES;
            }
        }];
        s.pendingFade = nil;
    });
    self.pendingFade = block;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), block);
}

#pragma mark - 生命周期（作为 window.contentViewController 承载）

- (void)viewDidAppear {
    [super viewDidAppear];
    [self installTracking];
    [self.view.window makeFirstResponder:self.view];
    [self showBackAndScheduleFade];   // 进入即显示，3 秒后淡出
}

- (void)viewDidDisappear {
    [super viewDidDisappear];
    if (self.pendingFade) { dispatch_block_cancel(self.pendingFade); self.pendingFade = nil; }
    if (self.tracking) { [self.view removeTrackingArea:self.tracking]; self.tracking = nil; }
}

- (void)installTracking {
    if (self.tracking) [self.view removeTrackingArea:self.tracking];
    self.tracking = [[NSTrackingArea alloc] initWithRect:self.view.bounds
        options:(NSTrackingActiveAlways | NSTrackingMouseMoved | NSTrackingInVisibleRect) owner:self.view userInfo:nil];
    [self.view addTrackingArea:self.tracking];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (self.pendingFade) dispatch_block_cancel(self.pendingFade);
}

@end
