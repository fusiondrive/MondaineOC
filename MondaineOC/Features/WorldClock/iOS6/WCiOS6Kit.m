//
//  WCiOS6Kit.m
//  MondaineOC
//

#import "WCiOS6Kit.h"
#import "WCMotion.h"
#import <QuartzCore/QuartzCore.h>

#pragma mark - 工具

/// 由资源自身尺寸 + capInsets 计算 CALayer.contentsCenter（归一化）。
static CGRect WCContentsCenter(NSImage *image, NSEdgeInsets ins) {
    NSSize s = image.size;
    if (s.width <= 0 || s.height <= 0) return CGRectMake(0, 0, 1, 1);
    CGFloat cx = ins.left / s.width;
    CGFloat cw = MAX(0.0001, (s.width - ins.left - ins.right) / s.width);
    // CALayer contents 的 y 原点在底部；capInsets.top 指资源顶部，故转换。
    CGFloat cy = ins.bottom / s.height;
    CGFloat ch = MAX(0.0001, (s.height - ins.top - ins.bottom) / s.height);
    return CGRectMake(cx, cy, cw, ch);
}

#pragma mark - WCLayerView

@implementation WCLayerView

- (instancetype)initWithAsset:(NSString *)name capInsets:(NSEdgeInsets)insets {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        self.wantsLayer = YES;
        self.layer.contentsScale = [[NSScreen mainScreen] backingScaleFactor] ?: 2.0;
        _capInsets = insets;
        self.assetName = name;
    }
    return self;
}

- (void)setAssetName:(NSString *)assetName {
    _assetName = [assetName copy];
    [self applyContents];
}

- (void)setCapInsets:(NSEdgeInsets)capInsets {
    _capInsets = capInsets;
    [self applyContents];
}

- (void)setFlipVertically:(BOOL)flipVertically {
    _flipVertically = flipVertically;
    self.layer.affineTransform = flipVertically ? CGAffineTransformMakeScale(1, -1) : CGAffineTransformIdentity;
}

- (void)applyContents {
    if (self.assetName.length == 0) { self.layer.contents = nil; return; }
    NSImage *img = [NSImage imageNamed:self.assetName];
    if (!img) { NSLog(@"WCLayerView: missing asset %@", self.assetName); return; }
    self.layer.contents = img;
    if (self.capInsets.top || self.capInsets.left || self.capInsets.right || self.capInsets.bottom) {
        self.layer.contentsCenter = WCContentsCenter(img, self.capInsets);
        self.layer.contentsGravity = kCAGravityResize;
    } else {
        self.layer.contentsGravity = kCAGravityResize;
    }
}

- (BOOL)isFlipped { return YES; }

@end

#pragma mark - WCBarButton

// Liquid Glass 按钮（macOS 26 NSGlassEffectView；旧系统回退 NSVisualEffectView）。
// 旧的 iOS6 银色九宫格资源已弃用。
@interface WCBarButton ()
@property (nonatomic, strong) NSView *bg;                 // glass 或回退视图
@property (nonatomic, strong) NSGlassEffectView *glass;   // 仅 macOS 26+
@property (nonatomic, strong) NSView *content;            // 承载文字（glass.contentView / 回退子视图）
@property (nonatomic, strong) NSTextField *titleField;
@property (nonatomic, assign) BOOL pressed;
@end

@implementation WCBarButton

- (instancetype)initWithTitle:(NSString *)title normalAsset:(NSString *)n pressedAsset:(NSString *)p {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        _normalAsset = [n copy];   // 保留签名，不再使用旧资源
        _pressedAsset = [p copy];
        self.wantsLayer = YES;

        _content = [[NSView alloc] initWithFrame:NSZeroRect];
        _titleField = [NSTextField labelWithString:title ?: @""];
        _titleField.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
        _titleField.textColor = [NSColor labelColor];   // 玻璃上的自适应文字
        _titleField.alignment = NSTextAlignmentCenter;
        [_content addSubview:_titleField];

        if (@available(macOS 26.0, *)) {
            NSGlassEffectView *g = [[NSGlassEffectView alloc] initWithFrame:NSZeroRect];
            g.cornerRadius = 15.0;
            g.contentView = _content;                    // 仅 contentView 保证在玻璃效果内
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
        self.title = title;
    }
    return self;
}

- (void)setTitle:(NSString *)title {
    _title = [title copy];
    self.titleField.stringValue = _title ?: @"";
    [self setNeedsLayout:YES];
}

- (BOOL)isFlipped { return YES; }

- (void)layout {
    [super layout];
    self.bg.frame = self.bounds;
    CGFloat r = self.bounds.size.height / 2.0;   // 胶囊
    if (self.glass) self.glass.cornerRadius = r; else self.bg.layer.cornerRadius = r;
    self.content.frame = self.bg.bounds;
    NSSize ts = [self.titleField.stringValue sizeWithAttributes:@{NSFontAttributeName:self.titleField.font}];
    self.titleField.frame = CGRectMake(0, (self.bounds.size.height - ts.height)/2.0, self.bounds.size.width, ts.height);
}

- (void)mouseDown:(NSEvent *)event {
    self.pressed = YES;
    [WCMotion pressDown:self];                  // 按下即响应：缩放微反馈
    if (self.glass) [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.12;
        self.glass.animator.tintColor = [[NSColor controlAccentColor] colorWithAlphaComponent:0.22];
    }];
    else self.bg.alphaValue = 0.7;
}
- (void)mouseUp:(NSEvent *)event {
    BOOL inside = NSPointInRect([self convertPoint:event.locationInWindow fromView:nil], self.bounds);
    self.pressed = NO;
    [WCMotion pressUp:self];                     // 弹簧回弹
    if (self.glass) [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
        ctx.duration = 0.2; self.glass.animator.tintColor = nil;
    }];
    else self.bg.alphaValue = 1.0;
    if (inside && self.target && self.action) [NSApp sendAction:self.action to:self.target from:self];
}

- (CGSize)intrinsicContentSize {
    NSSize s = [(self.title ?: @"") sizeWithAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:13 weight:NSFontWeightSemibold]}];
    return CGSizeMake(MAX(50, s.width + 28), 30);
}

@end

#pragma mark - ClockSegmentedControl

@interface WCSegment : NSObject
@property (nonatomic, strong) WCLayerView *bg;
@property (nonatomic, strong) CATextLayer *label;
@end
@implementation WCSegment
@end

@interface ClockSegmentedControl ()
@property (nonatomic, strong) NSMutableArray<WCSegment *> *segments;
@end

@implementation ClockSegmentedControl

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        _segments = [NSMutableArray array];
        _selectedIndex = 0;
    }
    return self;
}

- (BOOL)isFlipped { return YES; }

- (void)setTitles:(NSArray<NSString *> *)titles {
    _titles = [titles copy];
    for (WCSegment *s in self.segments) { [s.bg removeFromSuperview]; }
    [self.segments removeAllObjects];
    NSEdgeInsets caps = NSEdgeInsetsMake(6, 8, 6, 8); // tab_button 九宫格
    for (NSUInteger i = 0; i < titles.count; i++) {
        WCSegment *seg = [WCSegment new];
        seg.bg = [[WCLayerView alloc] initWithAsset:@"wc_tab_button" capInsets:caps];
        [self addSubview:seg.bg];
        seg.label = [CATextLayer layer];
        seg.label.alignmentMode = kCAAlignmentCenter;
        seg.label.contentsScale = [[NSScreen mainScreen] backingScaleFactor] ?: 2.0;
        seg.label.string = titles[i];
        NSFont *f = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
        seg.label.font = (__bridge CFTypeRef)f; seg.label.fontSize = 13;
        seg.label.foregroundColor = [NSColor colorWithWhite:0.28 alpha:1.0].CGColor;
        [seg.bg.layer addSublayer:seg.label];
        [self.segments addObject:seg];
    }
    [self updateSelectionAppearance];
    [self setNeedsLayout:YES];
}

- (void)setSelectedIndex:(NSInteger)selectedIndex {
    _selectedIndex = selectedIndex;
    [self updateSelectionAppearance];
}

- (void)updateSelectionAppearance {
    for (NSUInteger i = 0; i < self.segments.count; i++) {
        WCSegment *seg = self.segments[i];
        BOOL sel = ((NSInteger)i == self.selectedIndex);
        seg.bg.assetName = sel ? @"wc_tab_button_pressed" : @"wc_tab_button";
        seg.label.foregroundColor = (sel ? [NSColor colorWithWhite:0.15 alpha:1.0]
                                          : [NSColor colorWithWhite:0.30 alpha:1.0]).CGColor;
    }
}

- (void)layout {
    [super layout];
    NSInteger n = self.segments.count;
    if (n == 0) return;
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    CGFloat segW = w / n;
    for (NSUInteger i = 0; i < n; i++) {
        WCSegment *seg = self.segments[i];
        seg.bg.frame = CGRectMake(i * segW, 0, segW, h);
        seg.label.frame = CGRectMake(0, (h - 16)/2.0 - 1, segW, 16);
    }
}

- (void)mouseDown:(NSEvent *)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    NSInteger n = self.segments.count; if (n == 0) return;
    NSInteger idx = (NSInteger)(p.x / (self.bounds.size.width / n));
    idx = MAX(0, MIN(n - 1, idx));
    self.selectedIndex = idx;
    if ([self.delegate respondsToSelector:@selector(clockSegmentedControl:didSelectIndex:)]) {
        [self.delegate clockSegmentedControl:self didSelectIndex:idx];
    }
}

@end

#pragma mark - WCPageControl

@implementation WCPageControl {
    NSMutableArray<CALayer *> *_dots;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) { self.wantsLayer = YES; _dots = [NSMutableArray array]; }
    return self;
}

- (BOOL)isFlipped { return YES; }

- (void)setNumberOfPages:(NSInteger)n { _numberOfPages = n; [self rebuild]; }
- (void)setCurrentPage:(NSInteger)c {
    BOOL changed = (_currentPage != c);
    _currentPage = c;
    [self rebuild];
    // 翻页时当前圆点弹一下（页面切换本身带轻微动量 → 允许小过冲）。
    if (changed && c >= 0 && c < (NSInteger)_dots.count) {
        [self layoutSubtreeIfNeeded];
        [WCMotion popLayer:_dots[c]];
    }
}

- (void)rebuild {
    for (CALayer *l in _dots) [l removeFromSuperlayer];
    [_dots removeAllObjects];
    for (NSInteger i = 0; i < self.numberOfPages; i++) {
        CALayer *dot = [CALayer layer];
        dot.contents = [NSImage imageNamed:(i == self.currentPage ? @"wc_page_white_current" : @"wc_page_white")];
        dot.contentsGravity = kCAGravityResizeAspect;
        dot.contentsScale = [[NSScreen mainScreen] backingScaleFactor] ?: 2.0;
        [self.layer addSublayer:dot];
        [_dots addObject:dot];
    }
    [self setNeedsLayout:YES];
}

- (void)layout {
    [super layout];
    CGFloat dotW = 11, gap = 9;
    CGFloat total = self.numberOfPages * dotW + MAX(0, self.numberOfPages - 1) * gap;
    CGFloat x = (self.bounds.size.width - total) / 2.0;
    CGFloat y = (self.bounds.size.height - dotW) / 2.0;
    for (CALayer *dot in _dots) { dot.frame = CGRectMake(x, y, dotW, dotW); x += dotW + gap; }
}

@end
