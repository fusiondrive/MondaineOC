//
//  WCClockCell.m
//  MondaineOC
//
//  顶部时钟条的单个槽位。真实城市（AM/PM + 原版小表盘 WCWorldClockFaceView + 城市名 +
//  Today/Tomorrow）或 Add 占位（原版 add_clock 灰表盘 + "Add"）。所有尺寸取自 WCWorldClockMetrics。
//  小表盘用独立的 WCWorldClockFaceView（原版 iOS6 137pt 资源，普通走时），**不使用/不缩放全屏 ClockView**。
//

#import "WCClockCell.h"
#import "WCWorldClockMetrics.h"
#import "WCiOS6Kit.h"
#import "WCWorldClockFaceView.h"
#import "WCCity.h"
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
    }
    return self;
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

- (void)setShowsRightDivider:(BOOL)s { _showsRightDivider = s; self.divider.hidden = !s; }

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
}

- (void)layout {
    [super layout];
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

- (void)mouseUp:(NSEvent *)event {
    if (NSPointInRect([self convertPoint:event.locationInWindow fromView:nil], self.bounds) && self.onTap) self.onTap();
}

@end
