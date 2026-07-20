//
//  WorldClockRowView.m
//  MondaineOC
//

#import "WorldClockRowView.h"
#import "WCCity.h"
#import "WCWeatherService.h"
#import "WCSolarDayNight.h"

@interface WorldClockRowView ()
@property (nonatomic, strong) NSTextField *relativeLabel;   // 顶部小字：Tomorrow +13HRS
@property (nonatomic, strong) NSTextField *nameLabel;       // 城市名
@property (nonatomic, strong) NSTextField *timeLabel;       // 数字时间
@property (nonatomic, strong) NSTextField *metaLabel;       // 昼夜 · 天气
@property (nonatomic, strong) NSDateFormatter *timeFormatter;
@end

@implementation WorldClockRowView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        [self buildUI];
    }
    return self;
}

- (void)buildUI {
    _timeFormatter = [[NSDateFormatter alloc] init];
    // 跟随系统 12/24 小时制与本地化。
    _timeFormatter.dateStyle = NSDateFormatterNoStyle;
    _timeFormatter.timeStyle = NSDateFormatterShortStyle;

    _relativeLabel = [self makeLabelSize:11 weight:NSFontWeightRegular color:[NSColor secondaryLabelColor]];
    _nameLabel     = [self makeLabelSize:20 weight:NSFontWeightMedium color:[NSColor labelColor]];
    _metaLabel     = [self makeLabelSize:11 weight:NSFontWeightRegular color:[NSColor secondaryLabelColor]];
    _timeLabel     = [self makeLabelSize:34 weight:NSFontWeightThin color:[NSColor labelColor]];
    _timeLabel.alignment = NSTextAlignmentRight;

    NSStackView *leftStack = [NSStackView stackViewWithViews:@[_relativeLabel, _nameLabel, _metaLabel]];
    leftStack.orientation = NSUserInterfaceLayoutOrientationVertical;
    leftStack.alignment = NSLayoutAttributeLeading;
    leftStack.spacing = 2.0;
    leftStack.translatesAutoresizingMaskIntoConstraints = NO;

    [self addSubview:leftStack];
    [self addSubview:_timeLabel];
    _timeLabel.translatesAutoresizingMaskIntoConstraints = NO;

    [NSLayoutConstraint activateConstraints:@[
        [leftStack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
        [leftStack.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [leftStack.trailingAnchor constraintLessThanOrEqualToAnchor:_timeLabel.leadingAnchor constant:-8],

        [_timeLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
        [_timeLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
    ]];
    [_timeLabel setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationHorizontal];
}

- (NSTextField *)makeLabelSize:(CGFloat)size weight:(NSFontWeight)weight color:(NSColor *)color {
    NSTextField *tf = [NSTextField labelWithString:@""];
    tf.font = [NSFont systemFontOfSize:size weight:weight];
    tf.textColor = color;
    tf.lineBreakMode = NSLineBreakByTruncatingTail;
    return tf;
}

#pragma mark - 配置

- (void)setCity:(WCCity *)city {
    _city = city;
    self.timeFormatter.timeZone = city.timeZone;
    self.nameLabel.stringValue = city.displayName.length ? city.displayName : @"Local";
    [self refreshWithDate:[NSDate date]];
}

- (void)refreshWithDate:(NSDate *)date {
    WCCity *city = self.city;
    if (!city) return;

    self.timeFormatter.timeZone = city.timeZone;
    self.timeLabel.stringValue = [self.timeFormatter stringFromDate:date];

    self.relativeLabel.stringValue = [self relativeLabelForCity:city date:date];
    self.metaLabel.stringValue = [self metaLabelForCity:city date:date];
}

/// 例如 "Today +0HRS" / "Tomorrow +13HRS" / "Yesterday -5HRS" / "Today +5:30HRS"
- (NSString *)relativeLabelForCity:(WCCity *)city date:(NSDate *)date {
    NSTimeZone *cityTZ = city.timeZone;
    NSTimeZone *localTZ = [NSTimeZone systemTimeZone];

    NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];

    cal.timeZone = cityTZ;
    NSInteger cityDay = [cal ordinalityOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitEra forDate:date];
    cal.timeZone = localTZ;
    NSInteger localDay = [cal ordinalityOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitEra forDate:date];
    NSInteger dayDelta = cityDay - localDay;

    NSString *dayWord;
    if (dayDelta > 0)      dayWord = @"Tomorrow";
    else if (dayDelta < 0) dayWord = @"Yesterday";
    else                   dayWord = @"Today";

    NSInteger cityOffset  = [cityTZ secondsFromGMTForDate:date];
    NSInteger localOffset = [localTZ secondsFromGMTForDate:date];
    NSInteger diffSeconds = cityOffset - localOffset;
    NSString *offsetText = [self offsetTextForSeconds:diffSeconds];

    return [NSString stringWithFormat:@"%@  %@", dayWord, offsetText];
}

- (NSString *)offsetTextForSeconds:(NSInteger)seconds {
    NSString *sign = (seconds < 0) ? @"-" : @"+";
    NSInteger abs = labs((long)seconds);
    NSInteger hours = abs / 3600;
    NSInteger minutes = (abs % 3600) / 60;
    if (minutes == 0) {
        return [NSString stringWithFormat:@"%@%ldHRS", sign, (long)hours];
    }
    return [NSString stringWithFormat:@"%@%ld:%02ldHRS", sign, (long)hours, (long)minutes];
}

- (NSString *)metaLabelForCity:(WCCity *)city date:(NSDate *)date {
    WCDayNight dn = [city hasValidCoordinate]
        ? [WCSolarDayNight dayNightForLatitude:city.latitude longitude:city.longitude date:date]
        : [WCSolarDayNight fallbackDayNightForDate:date timeZone:city.timeZone];
    NSString *dayNight = (dn == WCDayNightDay) ? @"☀︎ Day" : @"☾ Night";

    NSString *weather = [[WCWeatherService sharedService] cachedTemperatureTextForCity:city];
    if (weather.length > 0) {
        return [NSString stringWithFormat:@"%@   %@", dayNight, weather];
    }
    return dayNight;
}

@end
