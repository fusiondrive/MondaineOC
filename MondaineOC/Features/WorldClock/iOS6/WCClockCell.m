//
//  WCClockCell.m
//  MondaineOC
//
//  顶部时钟条的单个槽位。真实城市（AM/PM + 原版小表盘 WCWorldClockFaceView + 城市名 +
//  Today/Tomorrow）或 Add 占位（原版 add_clock 灰表盘 + "Add"）。所有尺寸取自 WCWorldClockMetrics。
//  小表盘用独立的 WCWorldClockFaceView（原版 iOS6 137pt 资源，stop2go 走时），**不使用/不缩放全屏 ClockView**。
//

#import "WCClockCell.h"
#import "WCWorldClockMetrics.h"
#import "WCiOS6Kit.h"
#import "WCWorldClockFaceView.h"
#import "WCCity.h"
#import "WCSolarDayNight.h"
#import "WCGlass.h"
#import <QuartzCore/QuartzCore.h>

@interface WCClockCell ()
@property (nonatomic, strong) WCLayerView *background;
@property (nonatomic, strong) WCWorldClockFaceView *face;   // 原版小表盘（非全屏 ClockView）
@property (nonatomic, strong) WCLayerView *addImage;
@property (nonatomic, strong) NSTextField *ampmLabel;
@property (nonatomic, strong) NSTextField *cityLabel;
@property (nonatomic, strong) NSTextField *relLabel;
@property (nonatomic, strong) NSView *divider;
@property (nonatomic, strong) NSDateFormatter *ampmFormatter;
@property (nonatomic, assign) BOOL glass;                    // Liquid Glass 外壳
@property (nonatomic, strong, nullable) WCGlassPanel *card;  // 圆角玻璃卡片（仅 glass）
@property (nonatomic, strong, nullable) NSImageView *addSymbol; // SF Symbol “+”（仅 glass）
@property (nonatomic, assign) NSInteger lastDayNight;
@end

@implementation WCClockCell

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        _ampmFormatter = [[NSDateFormatter alloc] init];
        _ampmFormatter.dateFormat = @"a";

        // z 序：底=噪底 → 表盘/Add图 → 文字(NSTextField 保证在最上) → 分隔线
        _background = [[WCLayerView alloc] initWithAsset:@"wc_cell_noise_l" capInsets:NSEdgeInsetsZero];
        [self addSubview:_background];

        _face = [[WCWorldClockFaceView alloc] initWithFrame:NSZeroRect];   // 原版 137pt 小表盘
        [self addSubview:_face];

        _addImage = [[WCLayerView alloc] initWithAsset:@"wc_add_clock" capInsets:NSEdgeInsetsZero];
        _addImage.layer.contentsGravity = kCAGravityResizeAspect;
        _addImage.hidden = YES;
        [self addSubview:_addImage];

        _ampmLabel = [self labelFont:WCHelv(kWCCellAmPmFontSize, NO) color:kWCColorAmPm];
        _cityLabel = [self labelFont:WCHelv(kWCCellNameFontSize, YES) color:kWCColorCityName];
        _relLabel  = [self labelFont:WCHelv(kWCCellRelFontSize, NO) color:kWCColorToday];
        [self addSubview:_ampmLabel];
        [self addSubview:_cityLabel];
        [self addSubview:_relLabel];

        _divider = [[NSView alloc] initWithFrame:NSZeroRect];
        _divider.wantsLayer = YES;
        _divider.layer.backgroundColor = kWCColorDivider.CGColor;   // #d6d6d6 更浅
        [self addSubview:_divider];

        _lastDayNight = -1;
        _glass = WCUseGlassStyle();
        if (_glass) [self setUpGlass];
    }
    return self;
}

/// Glass 外壳：去掉 iOS6 噪底/分隔线/灰色空表盘，换成圆角玻璃卡片 + 系统字体 + SF Symbol。
/// 表盘本身（WCWorldClockFaceView）不变，作为卡片里的不透明内容。
- (void)setUpGlass {
    self.background.hidden = YES;
    self.divider.hidden = YES;

    WCGlassPanel *card = [[WCGlassPanel alloc] initWithFrame:NSZeroRect];
    card.cornerRadius = 26.0;
    card.interactive = YES;
    [self addSubview:card positioned:NSWindowBelow relativeTo:nil];
    self.card = card;

    self.ampmLabel.font = [NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
    self.ampmLabel.textColor = [NSColor secondaryLabelColor];
    self.cityLabel.textColor = [NSColor labelColor];
    self.relLabel.font = [NSFont systemFontOfSize:11 weight:NSFontWeightRegular];
    self.relLabel.textColor = [NSColor secondaryLabelColor];

    NSImageSymbolConfiguration *cfg = [NSImageSymbolConfiguration configurationWithPointSize:34 weight:NSFontWeightLight];
    NSImage *plus = [[NSImage imageWithSystemSymbolName:@"plus" accessibilityDescription:@"Add City"] imageWithSymbolConfiguration:cfg];
    NSImageView *sym = [NSImageView imageViewWithImage:plus];
    sym.contentTintColor = [NSColor secondaryLabelColor];
    sym.hidden = YES;
    [self addSubview:sym];
    self.addSymbol = sym;
}

/// 卡片随城市当地昼夜着色：夜间深色玻璃 + 深色外观（文字转白），白天浅色磨砂。
- (void)applyGlassDayNight:(WCDayNight)dn {
    if (!self.glass || dn == self.lastDayNight) return;
    self.lastDayNight = dn;
    BOOL night = (dn == WCDayNightNight);
    self.appearance = [NSAppearance appearanceNamed:(night ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua)];
    self.card.tintColor = night ? [NSColor colorWithWhite:0.05 alpha:0.45] : [NSColor colorWithWhite:1.0 alpha:0.55];
}

- (NSTextField *)labelFont:(NSFont *)font color:(NSColor *)c {
    NSTextField *l = [NSTextField labelWithString:@""];
    l.font = font; l.textColor = c; l.alignment = NSTextAlignmentCenter; l.lineBreakMode = NSLineBreakByTruncatingTail;
    return l;
}

- (BOOL)isFlipped { return YES; }

- (void)setAddSlot:(BOOL)addSlot {
    _addSlot = addSlot;
    self.face.hidden = addSlot;
    self.ampmLabel.hidden = addSlot;
    self.relLabel.hidden = addSlot;
    self.addImage.hidden = !addSlot;
    self.cityLabel.stringValue = addSlot ? @"Add" : @"";
    self.cityLabel.textColor = addSlot ? kWCColorAdd : kWCColorCityName;
    self.cityLabel.font = WCHelv(kWCCellNameFontSize, !addSlot);   // Add 用 regular，城市名 bold
    if (self.glass) {
        self.addImage.hidden = YES;
        self.addSymbol.hidden = !addSlot;
        self.card.clear = addSlot;   // 添加卡片用更通透的 Clear 玻璃，弱于城市卡片
        self.card.tintColor = nil;
        self.lastDayNight = -1;
        self.appearance = addSlot ? [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua] : nil;
        self.cityLabel.stringValue = addSlot ? @"Add City" : @"";
        self.cityLabel.textColor = addSlot ? [NSColor secondaryLabelColor] : [NSColor labelColor];
        self.cityLabel.font = [NSFont systemFontOfSize:13 weight:(addSlot ? NSFontWeightMedium : NSFontWeightSemibold)];
    }
    [self setNeedsLayout:YES];
}

- (void)setCity:(WCCity *)city {
    _city = city;
    if (city) {
        self.face.city = city;   // 注入冻结引擎
        self.cityLabel.stringValue = city.displayName.length ? city.displayName : @"Local";
        [self refreshWithDate:[NSDate date]];
    }
}

- (void)setShowsRightDivider:(BOOL)s { _showsRightDivider = s; self.divider.hidden = !s || self.glass; }

- (void)updateFaceForDate:(NSDate *)date {   // 由 strip 的共享 60fps 驱动调用
    if (!self.addSlot) [self.face updateForDate:date];
}

- (void)refreshWithDate:(NSDate *)date {
    if (!self.city || self.addSlot) return;
    self.ampmFormatter.timeZone = self.city.timeZone;
    self.ampmLabel.stringValue = [[self.ampmFormatter stringFromDate:date] uppercaseString];

    NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone = self.city.timeZone;
    NSInteger cityDay = [cal ordinalityOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitEra forDate:date];
    cal.timeZone = [NSTimeZone systemTimeZone];
    NSInteger localDay = [cal ordinalityOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitEra forDate:date];
    NSInteger d = cityDay - localDay;
    self.relLabel.stringValue = (d > 0) ? @"Tomorrow" : (d < 0 ? @"Yesterday" : @"Today");

    if (self.glass) {
        WCDayNight dn = [self.city hasValidCoordinate]
            ? [WCSolarDayNight dayNightForLatitude:self.city.latitude longitude:self.city.longitude date:date]
            : [WCSolarDayNight fallbackDayNightForDate:date timeZone:self.city.timeZone];
        [self applyGlassDayNight:dn];
    }
}

- (void)layout {
    [super layout];
    if (self.glass) { [self layoutGlass]; return; }
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    self.background.frame = self.bounds;

    self.ampmLabel.frame = CGRectMake(2, kWCCellTopPadding, w - 4, kWCCellAmPmHeight);

    CGFloat textBlock = kWCCellNameHeight + kWCCellRelHeight;
    CGFloat faceTop = kWCCellTopPadding + kWCCellAmPmHeight + kWCCellAmPmGap;   // AM/PM 贴近表盘
    CGFloat faceAvail = h - faceTop - textBlock - kWCCellBottomPadding;
    CGFloat diameter = MIN(w - 2 * kWCCellFaceSidePadding, MAX(40, faceAvail));
    CGFloat faceX = (w - diameter) / 2.0;
    self.face.frame = CGRectMake(faceX, faceTop, diameter, diameter);

    CGFloat cityY = faceTop + diameter + 2;
    if (self.addSlot) {
        // 空表盘与真实表盘共用同一 frame：直径和垂直中心都不再单独放大/上移。
        self.addImage.frame = self.face.frame;
        cityY = faceTop + diameter + 2;
    }
    self.cityLabel.frame = CGRectMake(2, cityY, w - 4, kWCCellNameHeight);
    self.relLabel.frame  = CGRectMake(2, cityY + kWCCellNameHeight + kWCCellNameRelGap, w - 4, kWCCellRelHeight);

    self.divider.frame = CGRectMake(w - 1, 8, 1, h - 16);
}

/// Glass 布局：单元内缩出卡片，内容（AM/PM、表盘、城市、Today）在卡片内垂直排布。
- (void)layoutGlass {
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    NSRect card = NSInsetRect(self.bounds, 7, 8);
    self.card.frame = card;

    CGFloat top = NSMinY(card) + 10;
    self.ampmLabel.frame = CGRectMake(NSMinX(card), top, NSWidth(card), 14);
    CGFloat faceTop = top + 16;
    CGFloat textBlock = 18 + 15;
    CGFloat faceAvail = NSMaxY(card) - 10 - textBlock - faceTop;
    CGFloat diameter = MAX(40, MIN(NSWidth(card) - 24, faceAvail));
    self.face.frame = CGRectMake((w - diameter) / 2.0, faceTop, diameter, diameter);

    CGFloat cityY = faceTop + diameter + 4;
    self.cityLabel.frame = CGRectMake(NSMinX(card) + 6, cityY, NSWidth(card) - 12, 18);
    self.relLabel.frame = CGRectMake(NSMinX(card) + 6, cityY + 18, NSWidth(card) - 12, 15);

    NSSize ss = self.addSymbol.image.size;
    self.addSymbol.frame = CGRectMake((w - ss.width) / 2.0, NSMidY(card) - ss.height / 2.0 - 10, ss.width, ss.height);
    if (self.addSlot) self.cityLabel.frame = CGRectMake(NSMinX(card) + 6, NSMaxY(self.addSymbol.frame) + 8, NSWidth(card) - 12, 18);
    (void)h;
}

- (NSView *)zoomCardView { return self.card ?: self; }
- (NSView *)zoomFaceView { return self.face; }
- (CGFloat)zoomCornerRadius { return self.card ? self.card.cornerRadius : 0.0; }

- (void)mouseUp:(NSEvent *)event {
    if (NSPointInRect([self convertPoint:event.locationInWindow fromView:nil], self.bounds) && self.onTap) self.onTap();
}

@end
