//
//  WCEditPopover.m
//  MondaineOC
//

#import "WCEditPopover.h"
#import "WCiOS6Kit.h"
#import "WCMotion.h"
#import "WCCity.h"
#import "WCCityStore.h"
#import "WCWeatherService.h"
#import <QuartzCore/QuartzCore.h>

#pragma mark - 删除按钮（SF Symbol minus.circle.fill；旧资源回退）

@interface WCDeleteButton : NSControl
@property (nonatomic, strong) NSImageView *iv;
@end
@implementation WCDeleteButton
- (instancetype)initWithFrame:(NSRect)f {
    self = [super initWithFrame:f];
    if (self) {
        self.wantsLayer = YES;
        NSImage *sym = [NSImage imageWithSystemSymbolName:@"minus.circle.fill" accessibilityDescription:@"Delete"];
        _iv = [NSImageView imageViewWithImage:(sym ?: [NSImage imageNamed:@"ui_delete"])];
        _iv.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:20 weight:NSFontWeightRegular];
        _iv.contentTintColor = [NSColor systemRedColor];
        [self addSubview:_iv];
    }
    return self;
}
- (BOOL)isFlipped { return YES; }
- (void)layout {
    [super layout];
    const CGFloat visualSide = 20.0;
    self.iv.frame = CGRectMake((NSWidth(self.bounds) - visualSide) * 0.5,
                               (NSHeight(self.bounds) - visualSide) * 0.5,
                               visualSide, visualSide);
}
- (void)mouseDown:(NSEvent *)e { self.alphaValue = 0.55; [WCMotion pressDown:self]; }
- (void)mouseUp:(NSEvent *)e {
    self.alphaValue = 1.0;
    [WCMotion pressUp:self];
    if (NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds) && self.target && self.action)
        [NSApp sendAction:self.action to:self.target from:self];
}
@end

#pragma mark - 行

@interface WCEditRow : NSView
@property (nonatomic, strong) WCCity *city;
@property (nonatomic, strong) WCDeleteButton *del;
@property (nonatomic, strong) NSTextField *name;
@property (nonatomic, strong) NSImageView *grabber;
@property (nonatomic, copy) void (^onDelete)(WCCity *);
@end
@implementation WCEditRow
- (instancetype)initWithFrame:(NSRect)f {
    self = [super initWithFrame:f];
    if (self) {
        self.wantsLayer = YES;
        self.layer.backgroundColor = [NSColor clearColor].CGColor;   // 让玻璃透出
        _del = [[WCDeleteButton alloc] initWithFrame:NSZeroRect];
        _del.target = self; _del.action = @selector(deleteTapped);
        [self addSubview:_del];
        _name = [NSTextField labelWithString:@""];
        _name.font = [NSFont systemFontOfSize:15 weight:NSFontWeightMedium];
        _name.textColor = [NSColor labelColor];
        [self addSubview:_name];
        NSImage *grab = [NSImage imageWithSystemSymbolName:@"line.3.horizontal" accessibilityDescription:@"Reorder"];
        _grabber = [NSImageView imageViewWithImage:(grab ?: [NSImage imageNamed:@"ui_grabber"])];
        _grabber.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:14 weight:NSFontWeightRegular];
        _grabber.contentTintColor = [NSColor tertiaryLabelColor];
        [self addSubview:_grabber];
        // 底部分隔线（细分隔材质）
        CALayer *sep = [CALayer layer];
        sep.backgroundColor = [NSColor separatorColor].CGColor;
        sep.frame = CGRectMake(0, 0, 10000, 1);
        sep.autoresizingMask = kCALayerWidthSizable;
        [self.layer addSublayer:sep];
    }
    return self;
}
- (BOOL)isFlipped { return YES; }
- (void)setCity:(WCCity *)city { _city = city; self.name.stringValue = city.displayName ?: @""; }
- (void)deleteTapped { if (self.onDelete) self.onDelete(self.city); }
- (void)layout {
    [super layout];
    CGFloat h = self.bounds.size.height, w = self.bounds.size.width;
    self.del.frame = CGRectMake(8, (h-30)/2.0, 30, 30); // 点按区不缩，只收紧可见符号
    self.name.frame = CGRectMake(46, (h-20)/2.0, w-88, 20);
    self.grabber.frame = CGRectMake(w-30, (h-20)/2.0, 18, 20);
}
@end

#pragma mark - Popover

@interface WCPanelView : NSView @end
@implementation WCPanelView - (BOOL)isFlipped { return YES; } @end

@interface WCOverlayView : NSView
@property (nonatomic, copy) void (^onClick)(void);
@end
@implementation WCOverlayView
- (void)mouseDown:(NSEvent *)e { if (self.onClick) self.onClick(); }
@end

@interface WCEditPopover ()
@property (nonatomic, strong) WCOverlayView *overlay;
@property (nonatomic, strong) NSView *panel;           // 背景（Liquid Glass 卡片）
@property (nonatomic, strong) NSGlassEffectView *glassPanel;   // 仅 macOS 26+
@property (nonatomic, strong) WCPanelView *content;    // 内容承载（flipped）
@property (nonatomic, strong) NSMutableArray<WCEditRow *> *rows;
@property (nonatomic, strong) NSSegmentedControl *temperatureControl;
@property (nonatomic, assign) CGFloat panelWidth;
@end

@implementation WCEditPopover

- (instancetype)init {
    self = [super init];
    if (self) { _rows = [NSMutableArray array]; _panelWidth = 300; }
    return self;
}

- (void)presentOverViewController:(NSViewController *)vc {
    NSView *host = self.anchorView.window.contentView ?: vc.view;

    self.overlay = [[WCOverlayView alloc] initWithFrame:host.bounds];
    self.overlay.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    __weak typeof(self) weakSelf = self;
    self.overlay.onClick = ^{ if (weakSelf.onRequestDismiss) weakSelf.onRequestDismiss(); };
    [host addSubview:self.overlay];

    // 背景：Liquid Glass 卡片（macOS 26 NSGlassEffectView；旧系统回退 NSVisualEffectView）
    self.content = [[WCPanelView alloc] initWithFrame:NSZeroRect];
    if (@available(macOS 26.0, *)) {
        NSGlassEffectView *g = [[NSGlassEffectView alloc] initWithFrame:NSZeroRect];
        g.cornerRadius = 14.0;
        g.style = NSGlassEffectViewStyleRegular;
        g.contentView = self.content;   // 圆角会裁剪内部行的方角
        self.glassPanel = g; self.panel = g;
    } else {
        NSVisualEffectView *v = [[NSVisualEffectView alloc] initWithFrame:NSZeroRect];
        v.material = NSVisualEffectMaterialPopover;
        v.blendingMode = NSVisualEffectBlendingModeWithinWindow;
        v.state = NSVisualEffectStateActive;
        v.wantsLayer = YES; v.layer.cornerRadius = 14.0; v.layer.masksToBounds = YES;
        [v addSubview:self.content];
        self.panel = v;
    }
    [host addSubview:self.panel];

    [self buildFooter];
    [self reloadCities];
    [self positionBelowAnchorInWindow];

    // 从 Edit 按钮下方“成形”：缩放 + 透明度一起（reduce motion 时退化为淡入）。
    [WCMotion materializeIn:self.panel];
    self.overlay.alphaValue = 0.0;
    self.overlay.animator.alphaValue = 1.0;
}

- (void)buildFooter {
    WCWeatherService *weather = [WCWeatherService sharedService];
    self.temperatureControl = [NSSegmentedControl segmentedControlWithLabels:@[@"°F", @"°C"]
        trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(temperatureUnitChanged:)];
    self.temperatureControl.segmentStyle = NSSegmentStyleAutomatic;
    self.temperatureControl.segmentDistribution = NSSegmentDistributionFillEqually;
    self.temperatureControl.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
    self.temperatureControl.selectedSegment = weather.usesCelsius ? 1 : 0;
    [self.content addSubview:self.temperatureControl];
}

- (void)temperatureUnitChanged:(NSSegmentedControl *)sender {
    [WCWeatherService sharedService].usesCelsius = (sender.selectedSegment == 1);
}

- (void)reloadCities {
    for (WCEditRow *r in self.rows) [r removeFromSuperview];
    [self.rows removeAllObjects];
    __weak typeof(self) weakSelf = self;
    for (WCCity *city in [WCCityStore sharedStore].cities) {
        if (city.isCurrentLocation) continue; // 当前位置不可删/不列（可选，与原版一致度后续再定）
        WCEditRow *row = [[WCEditRow alloc] initWithFrame:NSZeroRect];
        row.city = city;
        row.onDelete = ^(WCCity *c) {
            [[WCCityStore sharedStore] removeCity:c];
            [weakSelf reloadCities];
        };
        [self.content addSubview:row];
        [self.rows addObject:row];
    }
    [self positionBelowAnchorInWindow];
}

- (void)positionBelowAnchorInWindow {
    if (!self.panel || !self.anchorView.window) return;
    NSView *host = self.panel.superview;
    self.overlay.frame = host.bounds;

    CGFloat rowH = 42;
    CGFloat topInset = 10;
    CGFloat listH = self.rows.count * rowH;
    CGFloat footerH = 38;
    CGFloat sideInset = 12;
    CGFloat bottomInset = 10;
    CGFloat panelH = topInset + listH + footerH + bottomInset;
    CGFloat panelW = self.panelWidth;

    NSRect a = [self.anchorView convertRect:self.anchorView.bounds toView:host];
    CGFloat x = a.origin.x - 6;
    CGFloat gap = 2;
    // host（窗口 contentView）是 flipped：y 向下增大，面板在按钮下方。
    CGFloat y = host.isFlipped ? (a.origin.y + a.size.height + gap)
                               : (a.origin.y - gap - panelH);
    self.panel.frame = NSMakeRect(x, y, panelW, panelH);

    // content 充满 panel（内部 flipped，自上而下）
    self.content.frame = self.panel.bounds;
    CGFloat innerW = panelW - 2 * sideInset;
    CGFloat cy = topInset;
    for (WCEditRow *row in self.rows) {
        row.frame = CGRectMake(sideInset, cy, innerW, rowH);
        cy += rowH;
    }
    // footer：仅 °F/°C 分段（品牌区已移除）
    CGFloat segY = cy + 5;
    self.temperatureControl.frame = CGRectMake(sideInset, segY, innerW, 28);
}

- (void)dismiss {
    NSView *panel = self.panel, *overlay = self.overlay;
    self.overlay = nil; self.panel = nil; self.glassPanel = nil;
    // 收回：缩放 + 透明度回收，完成后再移除（保持进出同一路径）。
    [WCMotion materializeOut:panel completion:^{ [panel removeFromSuperview]; }];
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.16; overlay.animator.alphaValue = 0.0;
    } completionHandler:^{ [overlay removeFromSuperview]; }];
}

@end
