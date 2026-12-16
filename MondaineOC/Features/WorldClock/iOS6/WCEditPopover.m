//
//  WCEditPopover.m
//  MondaineOC
//
//  按 HIG 重做（macOS 语境）：
//   · 顶部分节标题 “Cities”；行间分隔线只画在行与行之间，并缩进到文字起点。
//   · 删除为两步：点红色减号 → 行尾出现红色 “Delete” 确认按钮；再点减号或点面板空白取消。
//   · 排序把手真正可用：按住 ≡ 拖动行，其他行让位动画，松手写入 WCCityStore。
//   · 温度单位为带标签的设置行：左 “Temperature”，右侧紧凑 °F/°C 分段。
//   · 空列表显示 “No Cities”；所有控件带辅助功能标签。
//

#import "WCEditPopover.h"
#import "WCiOS6Kit.h"
#import "WCMotion.h"
#import "WCCity.h"
#import "WCCityStore.h"
#import "WCWeatherService.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kWCEditRowH      = 36.0;
static const CGFloat kWCEditHeaderH   = 30.0;
static const CGFloat kWCEditSettingsH = 44.0;
static const CGFloat kWCEditInset     = 8.0;    // 行容器左右内边距
static const CGFloat kWCEditTextX     = 38.0;   // 行内文字起点（分隔线也从这里开始）

#pragma mark - 删除按钮（SF Symbol minus.circle.fill）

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
        _iv.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:17 weight:NSFontWeightRegular];
        _iv.contentTintColor = [NSColor systemRedColor];
        [self addSubview:_iv];
        [self setAccessibilityRole:NSAccessibilityButtonRole];
    }
    return self;
}
- (BOOL)isFlipped { return YES; }
- (BOOL)isAccessibilityElement { return YES; }
- (BOOL)accessibilityPerformPress { [NSApp sendAction:self.action to:self.target from:self]; return YES; }
- (void)layout {
    [super layout];
    const CGFloat side = 18.0;
    self.iv.frame = CGRectMake((NSWidth(self.bounds) - side) * 0.5, (NSHeight(self.bounds) - side) * 0.5, side, side);
}
- (void)mouseDown:(NSEvent *)e { self.alphaValue = 0.55; [WCMotion pressDown:self]; }
- (void)mouseUp:(NSEvent *)e {
    self.alphaValue = 1.0;
    [WCMotion pressUp:self];
    if (NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds) && self.target && self.action)
        [NSApp sendAction:self.action to:self.target from:self];
}
@end

#pragma mark - 排序把手（可拖动）

@interface WCGrabView : NSView
@property (nonatomic, strong) NSImageView *iv;
@property (nonatomic, copy) void (^onBegin)(void);
@property (nonatomic, copy) void (^onMove)(CGFloat dy);     // 相对按下点的位移（向下为正）
@property (nonatomic, copy) void (^onEnd)(void);
@property (nonatomic, assign) CGFloat startY;
@end
@implementation WCGrabView
- (instancetype)initWithFrame:(NSRect)f {
    self = [super initWithFrame:f];
    if (self) {
        NSImage *grab = [NSImage imageWithSystemSymbolName:@"line.3.horizontal" accessibilityDescription:@"Reorder"];
        _iv = [NSImageView imageViewWithImage:(grab ?: [NSImage imageNamed:@"ui_grabber"])];
        _iv.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:13 weight:NSFontWeightRegular];
        _iv.contentTintColor = [NSColor tertiaryLabelColor];
        [self addSubview:_iv];
    }
    return self;
}
- (BOOL)isFlipped { return YES; }
- (void)layout { [super layout]; self.iv.frame = NSInsetRect(self.bounds, (NSWidth(self.bounds) - 16) / 2, (NSHeight(self.bounds) - 14) / 2); }
- (void)resetCursorRects { [self addCursorRect:self.bounds cursor:[NSCursor openHandCursor]]; }
- (void)mouseDown:(NSEvent *)e {
    // 本地跟踪循环：拖动期间行会移动/重排，不依赖视图层级收到后续事件。
    self.startY = e.locationInWindow.y;
    [[NSCursor closedHandCursor] push];
    if (self.onBegin) self.onBegin();
    NSWindow *w = self.window;
    while (w) {
        NSEvent *ev = [w nextEventMatchingMask:(NSEventMaskLeftMouseDragged | NSEventMaskLeftMouseUp)];
        if (ev.type == NSEventTypeLeftMouseUp) break;
        if (self.onMove) self.onMove(self.startY - ev.locationInWindow.y);   // 窗口 y 向上 → 向下为正
    }
    [NSCursor pop];
    if (self.onEnd) self.onEnd();
}
@end

#pragma mark - 行

@interface WCEditRow : NSView
@property (nonatomic, strong) WCCity *city;
@property (nonatomic, strong) WCDeleteButton *del;
@property (nonatomic, strong) NSTextField *name;
@property (nonatomic, strong) WCGrabView *grabber;
@property (nonatomic, strong) NSButton *confirm;          // 两步删除的 “Delete”
@property (nonatomic, assign) BOOL confirming;
@property (nonatomic, copy) void (^onToggleConfirm)(WCEditRow *row);
@property (nonatomic, copy) void (^onDelete)(WCCity *city);
@end
@implementation WCEditRow
- (instancetype)initWithFrame:(NSRect)f {
    self = [super initWithFrame:f];
    if (self) {
        self.wantsLayer = YES;
        self.layer.cornerRadius = 8.0;
        _del = [[WCDeleteButton alloc] initWithFrame:NSZeroRect];
        _del.target = self; _del.action = @selector(minusTapped);
        [self addSubview:_del];
        _name = [NSTextField labelWithString:@""];
        _name.font = [NSFont systemFontOfSize:14 weight:NSFontWeightRegular];
        _name.textColor = [NSColor labelColor];
        _name.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_name];
        _grabber = [[WCGrabView alloc] initWithFrame:NSZeroRect];
        [self addSubview:_grabber];
        _confirm = [NSButton buttonWithTitle:@"Delete" target:self action:@selector(confirmTapped)];
        _confirm.bezelStyle = NSBezelStylePush;
        _confirm.controlSize = NSControlSizeSmall;
        _confirm.font = [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];
        _confirm.bezelColor = [NSColor systemRedColor];
        _confirm.hasDestructiveAction = YES;
        _confirm.alphaValue = 0.0;
        _confirm.hidden = YES;
        [self addSubview:_confirm];
    }
    return self;
}
- (BOOL)isFlipped { return YES; }
- (void)setCity:(WCCity *)city {
    _city = city;
    NSString *n = city.displayName ?: @"";
    self.name.stringValue = n;
    [self.del setAccessibilityLabel:[NSString stringWithFormat:@"Delete %@", n]];
    [self.confirm setAccessibilityLabel:[NSString stringWithFormat:@"Confirm delete %@", n]];
    [self.grabber setAccessibilityLabel:[NSString stringWithFormat:@"Reorder %@", n]];
}
- (void)minusTapped { if (self.onToggleConfirm) self.onToggleConfirm(self); }
- (void)confirmTapped { if (self.onDelete) self.onDelete(self.city); }
- (void)setConfirming:(BOOL)confirming {
    if (_confirming == confirming) return;
    _confirming = confirming;
    if (confirming) self.confirm.hidden = NO;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.18;
        ctx.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        self.confirm.animator.alphaValue = confirming ? 1.0 : 0.0;
        self.grabber.animator.alphaValue = confirming ? 0.0 : 1.0;
    } completionHandler:^{ if (!self.confirming) self.confirm.hidden = YES; }];
}
- (void)layout {
    [super layout];
    CGFloat h = NSHeight(self.bounds), w = NSWidth(self.bounds);
    self.del.frame = CGRectMake(4, (h - 28) / 2.0, 28, 28);
    [self.confirm sizeToFit];
    CGFloat cw = MAX(58.0, NSWidth(self.confirm.frame));
    self.confirm.frame = CGRectMake(w - cw - 6, (h - NSHeight(self.confirm.frame)) / 2.0, cw, NSHeight(self.confirm.frame));
    self.grabber.frame = CGRectMake(w - 34, (h - 28) / 2.0, 30, 28);
    CGFloat nameRight = w - 34 - 6;
    self.name.frame = CGRectMake(kWCEditTextX, (h - 18) / 2.0, nameRight - kWCEditTextX, 18);
}
@end

#pragma mark - Popover

@interface WCPanelView : NSView
@property (nonatomic, copy) void (^onBackgroundClick)(void);
@end
@implementation WCPanelView
- (BOOL)isFlipped { return YES; }
- (void)mouseDown:(NSEvent *)e { if (self.onBackgroundClick) self.onBackgroundClick(); }
@end

@interface WCOverlayView : NSView
@property (nonatomic, copy) void (^onClick)(void);
@property (nonatomic, weak) NSView *passthroughView;   // Edit/Done 按钮：点击直接交给按钮（否则遮罩先关、按钮再开）
@end
@implementation WCOverlayView
- (NSView *)hitTest:(NSPoint)p {
    NSView *v = self.passthroughView;
    if (v.window == self.window && self.superview) {
        NSRect r = [v convertRect:v.bounds toView:self.superview];
        if (NSPointInRect(p, r)) return nil;
    }
    return [super hitTest:p];
}
- (void)mouseDown:(NSEvent *)e { if (self.onClick) self.onClick(); }
@end

@interface WCEditPopover ()
@property (nonatomic, strong) WCOverlayView *overlay;
@property (nonatomic, strong) NSView *panel;                   // 背景（Liquid Glass 卡片）
@property (nonatomic, strong) NSGlassEffectView *glassPanel;   // 仅 macOS 26+
@property (nonatomic, strong) WCPanelView *content;            // 内容承载（flipped）
@property (nonatomic, strong) NSTextField *header;
@property (nonatomic, strong) NSTextField *emptyLabel;
@property (nonatomic, strong) NSMutableArray<WCEditRow *> *rows;
@property (nonatomic, strong) NSMutableArray<CALayer *> *separators;
@property (nonatomic, strong) CALayer *footerSeparator;
@property (nonatomic, strong) NSTextField *temperatureLabel;
@property (nonatomic, strong) NSSegmentedControl *temperatureControl;
@property (nonatomic, assign) CGFloat panelWidth;
// 拖动排序状态
@property (nonatomic, weak) WCEditRow *dragRow;
@property (nonatomic, assign) NSInteger dragFrom;
@property (nonatomic, assign) NSInteger dragTo;
@property (nonatomic, assign) CGFloat dragStartY;
@end

@implementation WCEditPopover

- (instancetype)init {
    self = [super init];
    if (self) { _rows = [NSMutableArray array]; _separators = [NSMutableArray array]; _panelWidth = 280; }
    return self;
}

- (void)presentOverViewController:(NSViewController *)vc {
    NSView *host = self.anchorView.window.contentView ?: vc.view;

    self.overlay = [[WCOverlayView alloc] initWithFrame:host.bounds];
    self.overlay.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    __weak typeof(self) weakSelf = self;
    self.overlay.onClick = ^{ if (weakSelf.onRequestDismiss) weakSelf.onRequestDismiss(); };
    self.overlay.passthroughView = self.anchorView;
    [host addSubview:self.overlay];

    self.content = [[WCPanelView alloc] initWithFrame:NSZeroRect];
    self.content.wantsLayer = YES;
    self.content.onBackgroundClick = ^{ [weakSelf setConfirmRow:nil]; };   // 点空白取消待确认删除
    if (@available(macOS 26.0, *)) {
        NSGlassEffectView *g = [[NSGlassEffectView alloc] initWithFrame:NSZeroRect];
        g.cornerRadius = 16.0;
        g.style = NSGlassEffectViewStyleRegular;
        g.contentView = self.content;
        self.glassPanel = g; self.panel = g;
    } else {
        NSVisualEffectView *v = [[NSVisualEffectView alloc] initWithFrame:NSZeroRect];
        v.material = NSVisualEffectMaterialPopover;
        v.blendingMode = NSVisualEffectBlendingModeWithinWindow;
        v.state = NSVisualEffectStateActive;
        v.wantsLayer = YES; v.layer.cornerRadius = 16.0; v.layer.masksToBounds = YES;
        [v addSubview:self.content];
        self.panel = v;
    }
    [self.panel setAccessibilityLabel:@"Edit Cities"];
    [host addSubview:self.panel];

    self.header = [NSTextField labelWithString:@"Cities"];
    self.header.font = [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold];
    self.header.textColor = [NSColor secondaryLabelColor];
    [self.content addSubview:self.header];

    self.emptyLabel = [NSTextField labelWithString:@"No Cities"];
    self.emptyLabel.font = [NSFont systemFontOfSize:13];
    self.emptyLabel.textColor = [NSColor secondaryLabelColor];
    self.emptyLabel.alignment = NSTextAlignmentCenter;
    [self.content addSubview:self.emptyLabel];

    [self buildFooter];
    [self reloadCities];
    [self positionBelowAnchorInWindow];

    [WCMotion materializeIn:self.panel];
    self.overlay.alphaValue = 0.0;
    self.overlay.animator.alphaValue = 1.0;
}

- (void)buildFooter {
    self.footerSeparator = [CALayer layer];
    self.footerSeparator.backgroundColor = [NSColor separatorColor].CGColor;
    [self.content.layer addSublayer:self.footerSeparator];

    self.temperatureLabel = [NSTextField labelWithString:@"Temperature"];
    self.temperatureLabel.font = [NSFont systemFontOfSize:13];
    self.temperatureLabel.textColor = [NSColor labelColor];
    [self.content addSubview:self.temperatureLabel];

    WCWeatherService *weather = [WCWeatherService sharedService];
    self.temperatureControl = [NSSegmentedControl segmentedControlWithLabels:@[@"°F", @"°C"]
        trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(temperatureUnitChanged:)];
    self.temperatureControl.segmentStyle = NSSegmentStyleAutomatic;
    self.temperatureControl.segmentDistribution = NSSegmentDistributionFillEqually;
    self.temperatureControl.controlSize = NSControlSizeRegular;
    self.temperatureControl.selectedSegment = weather.usesCelsius ? 1 : 0;
    [self.temperatureControl setAccessibilityLabel:@"Temperature unit"];
    [self.content addSubview:self.temperatureControl];
}

- (void)temperatureUnitChanged:(NSSegmentedControl *)sender {
    [WCWeatherService sharedService].usesCelsius = (sender.selectedSegment == 1);
}

#pragma mark - 行

- (void)reloadCities {
    for (WCEditRow *r in self.rows) [r removeFromSuperview];
    [self.rows removeAllObjects];
    __weak typeof(self) weakSelf = self;
    for (WCCity *city in [WCCityStore sharedStore].cities) {
        if (city.isCurrentLocation) continue;   // 当前位置城市不可删除/排序
        WCEditRow *row = [[WCEditRow alloc] initWithFrame:NSZeroRect];
        row.city = city;
        row.onToggleConfirm = ^(WCEditRow *r) { [weakSelf setConfirmRow:(r.confirming ? nil : r)]; };
        row.onDelete = ^(WCCity *c) {
            [[WCCityStore sharedStore] removeCity:c];
            [weakSelf reloadCities];
        };
        __weak WCEditRow *wr = row;
        row.grabber.onBegin = ^{ [weakSelf beginDragRow:wr]; };
        row.grabber.onMove  = ^(CGFloat dy) { [weakSelf dragRowBy:dy]; };
        row.grabber.onEnd   = ^{ [weakSelf endDrag]; };
        [self.content addSubview:row];
        [self.rows addObject:row];
    }
    [self positionBelowAnchorInWindow];
}

- (void)setConfirmRow:(WCEditRow *)target {
    for (WCEditRow *r in self.rows) r.confirming = (r == target);
}

- (CGFloat)listTop { return kWCEditHeaderH; }
- (CGFloat)slotY:(NSInteger)i { return self.listTop + i * kWCEditRowH; }

#pragma mark - 拖动排序

- (void)beginDragRow:(WCEditRow *)row {
    if (!row) return;
    [self setConfirmRow:nil];
    self.dragRow = row;
    self.dragFrom = self.dragTo = [self.rows indexOfObject:row];
    self.dragStartY = NSMinY(row.frame);
    // 拿起：浮起一层（轻微底色 + 阴影），置顶。
    row.layer.backgroundColor = [[NSColor labelColor] colorWithAlphaComponent:0.08].CGColor;
    row.layer.shadowColor = NSColor.blackColor.CGColor;
    row.layer.shadowOpacity = 0.25;
    row.layer.shadowRadius = 6.0;
    row.layer.shadowOffset = CGSizeMake(0, -2);
    row.layer.zPosition = 10;                    // 置顶（不重挂视图，避免打断鼠标事件）
    [self layoutSeparatorsHidden:YES];
}

- (void)dragRowBy:(CGFloat)dy {
    WCEditRow *row = self.dragRow;
    if (!row) return;
    NSInteger n = self.rows.count;
    CGFloat y = MAX([self slotY:0], MIN(self.dragStartY + dy, [self slotY:n - 1]));
    [row setFrameOrigin:NSMakePoint(NSMinX(row.frame), y)];
    NSInteger to = (NSInteger)llround((y - self.listTop) / kWCEditRowH);
    to = MAX(0, MIN(n - 1, to));
    if (to == self.dragTo) return;
    self.dragTo = to;
    // 其余行按“拖动行移到 to”后的顺序让位。
    NSMutableArray *order = [self.rows mutableCopy];
    [order removeObject:row];
    [order insertObject:row atIndex:to];
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.18;
        ctx.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [order enumerateObjectsUsingBlock:^(WCEditRow *r, NSUInteger i, BOOL *stop) {
            if (r == row) return;
            [r.animator setFrameOrigin:NSMakePoint(NSMinX(r.frame), [self slotY:i])];
        }];
    }];
}

- (void)endDrag {
    WCEditRow *row = self.dragRow;
    if (!row) return;
    self.dragRow = nil;
    NSInteger from = self.dragFrom, to = self.dragTo;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.18;
        [row.animator setFrameOrigin:NSMakePoint(NSMinX(row.frame), [self slotY:to])];
    } completionHandler:^{
        row.layer.backgroundColor = NSColor.clearColor.CGColor;
        row.layer.shadowOpacity = 0.0;
        row.layer.zPosition = 0;
        if (from != to) {
            // 可见行不含当前位置城市：换算回 WCCityStore 的真实下标。
            NSArray<WCCity *> *all = [WCCityStore sharedStore].cities;
            NSInteger sFrom = [all indexOfObject:self.rows[from].city];
            NSInteger sTo = [all indexOfObject:self.rows[to].city];
            // moveCityFromIndex:toIndex: 为“插到该位置之前”的语义（同 NSTableView 拖放）：下移需 +1。
            if (sFrom != NSNotFound && sTo != NSNotFound)
                [[WCCityStore sharedStore] moveCityFromIndex:sFrom toIndex:(sTo > sFrom ? sTo + 1 : sTo)];
            [self reloadCities];
        } else {
            [self layoutSeparatorsHidden:NO];
        }
    }];
}

#pragma mark - 布局

- (void)layoutSeparatorsHidden:(BOOL)hidden {
    for (CALayer *l in self.separators) [l removeFromSuperlayer];
    [self.separators removeAllObjects];
    if (hidden || self.rows.count < 2) return;
    CGFloat px = 1.0 / (self.panel.window.backingScaleFactor ?: 2.0);
    CGFloat w = self.panelWidth - 2 * kWCEditInset;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (NSInteger i = 1; i < (NSInteger)self.rows.count; i++) {   // 只画在行与行之间，缩进到文字起点
        CALayer *l = [CALayer layer];
        l.backgroundColor = [NSColor separatorColor].CGColor;
        l.frame = CGRectMake(kWCEditInset + kWCEditTextX, [self slotY:i] - px / 2, w - kWCEditTextX - 4, px);
        [self.content.layer addSublayer:l];
        [self.separators addObject:l];
    }
    [CATransaction commit];
}

- (void)positionBelowAnchorInWindow {
    if (!self.panel || !self.anchorView.window) return;
    NSView *host = self.panel.superview;
    self.overlay.frame = host.bounds;

    NSInteger n = self.rows.count;
    CGFloat listH = MAX(1, n) * kWCEditRowH;            // 空列表留一行给 “No Cities”
    CGFloat panelW = self.panelWidth;
    CGFloat panelH = kWCEditHeaderH + listH + 8 + kWCEditSettingsH;

    NSRect a = [self.anchorView convertRect:self.anchorView.bounds toView:host];
    CGFloat x = (NSMidX(a) > NSMidX(host.bounds)) ? (NSMaxX(a) + 6 - panelW) : (a.origin.x - 6);
    x = MAX(8, MIN(x, NSWidth(host.bounds) - panelW - 8));
    CGFloat gap = 6;
    CGFloat y = host.isFlipped ? (NSMaxY(a) + gap) : (a.origin.y - gap - panelH);
    self.panel.frame = NSMakeRect(x, y, panelW, panelH);
    self.content.frame = self.panel.bounds;

    CGFloat innerW = panelW - 2 * kWCEditInset;
    self.header.frame = NSMakeRect(kWCEditInset + 8, 10, innerW - 16, 15);
    for (NSInteger i = 0; i < n; i++)
        self.rows[i].frame = NSMakeRect(kWCEditInset, [self slotY:i], innerW, kWCEditRowH);
    self.emptyLabel.hidden = (n > 0);
    self.emptyLabel.frame = NSMakeRect(kWCEditInset, self.listTop + (kWCEditRowH - 17) / 2, innerW, 17);
    [self layoutSeparatorsHidden:NO];

    // 设置行：整宽分隔 + 左标签 / 右紧凑分段。
    CGFloat fy = self.listTop + listH + 8;
    CGFloat px = 1.0 / (self.panel.window.backingScaleFactor ?: 2.0);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.footerSeparator.frame = CGRectMake(kWCEditInset + 8, fy - px / 2, innerW - 16, px);
    [CATransaction commit];
    self.temperatureLabel.frame = NSMakeRect(kWCEditInset + 8, fy + (kWCEditSettingsH - 17) / 2, 120, 17);
    CGFloat segW = 96;
    [self.temperatureControl sizeToFit];
    CGFloat segH = NSHeight(self.temperatureControl.frame);
    self.temperatureControl.frame = NSMakeRect(panelW - kWCEditInset - 8 - segW, fy + (kWCEditSettingsH - segH) / 2, segW, segH);
}

- (void)dismiss {
    NSView *panel = self.panel, *overlay = self.overlay;
    self.overlay = nil; self.panel = nil; self.glassPanel = nil;
    [WCMotion materializeOut:panel completion:^{ [panel removeFromSuperview]; }];
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.16; overlay.animator.alphaValue = 0.0;
    } completionHandler:^{ [overlay removeFromSuperview]; }];
}

@end
