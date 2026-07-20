//
//  ClockView.m
//  MondaineOC
//
//  Created by Steve on 2025/6/29.
//
//  第一阶段 World Clock 改造：
//    - 渲染引擎接受地点上下文 (self.city)，由共享时间源 WCTimeService 驱动；
//    - 定位/天气逻辑已移入 WCLocationService / WCWeatherService；
//    - 昼夜可选跟随系统外观（默认，视觉不变）或按城市本地日出日落；
//    - stop2go 铁路钟动画（扫掠 58.5s + 分针跳步）保持原样，未改动。
//

#import "ClockView.h"
#import "AppState.h"
#import "WCCity.h"
#import "WCCityStore.h"
#import "WCTimeService.h"
#import "WCWeatherService.h"
#import "WCSolarDayNight.h"
#import <QuartzCore/QuartzCore.h>

@interface ClockView ()

// Layer for clock animation
@property (nonatomic, strong) CALayer *backgroundLayer;
@property (nonatomic, strong) CALayer *clockFaceLayer;
@property (nonatomic, strong) CALayer *indicatorLayer;

@property (nonatomic, strong) CALayer *hourHandLayer;
@property (nonatomic, strong) CALayer *hourHandContainerLayer;
@property (nonatomic, strong) CALayer *minuteHandLayer;
@property (nonatomic, strong) CALayer *minuteHandContainerLayer;
@property (nonatomic, strong) CALayer *secondHandLayer;
@property (nonatomic, strong) CALayer *secondHandCapLayer;
@property (nonatomic, strong) CALayer *secondHandContainerLayer;

// Text layer for location label shown only in wide-window mode
@property (nonatomic, strong) CATextLayer *locationTextLayer;
@property (nonatomic, strong) CATextLayer *weatherTextLayer;

// Last computed layout scale, kept so appearance-only rebuilds can reuse it
@property (nonatomic, assign) CGFloat            layoutScale;

@property (nonatomic, assign) BOOL hasPerformedInitialLayout;

// 昼夜翻转检测：仅当昼夜真正变化时才重绘表盘/文字，避免每秒重栅格化。
@property (nonatomic, assign) NSInteger lastDayNight; // -1 未知

@end

@implementation ClockView

#pragma mark - initialize

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        [self setupView];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    self = [super initWithCoder:coder];
    if (self) {
        [self setupView];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - View Settings

/**
 * Set up the view and layers.
 * Configure this view as a layer-hosting view, create and configure all sublayers,
 * then subscribe to the shared time source instead of owning a private timer.
 */
- (void)setupView {
    self.wantsLayer = YES;
    _dayNightMode = WCClockDayNightModeSystemAppearance;
    _lastDayNight = -1;
    self.layoutScale = 0.0;

    [self setupLayers];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    // 共享时间源：全局唯一心跳，避免每个表盘各自建 Timer。
    [nc addObserver:self selector:@selector(timeDidTick:)
               name:WCTimeServiceTickNotification object:nil];
    // 天气与城市信息变化时刷新文字层。
    [nc addObserver:self selector:@selector(weatherDidUpdate:)
               name:WCWeatherServiceDidUpdateNotification object:nil];
    [nc addObserver:self selector:@selector(cityStoreDidChange:)
               name:WCCityStoreDidChangeNotification object:nil];

    // 确保时间源已启动，并立即渲染一次初始状态。
    [WCTimeService sharedService];
    [self updateHandsForDate:[WCTimeService sharedService].currentDate];
    // 为当前上下文城市拉一次天气（节流：已缓存则跳过）。
    [[WCWeatherService sharedService] refreshWeatherForCity:[self effectiveCity]];
}

/**
 * 创建并配置时钟的所有 CALayer 组件。（与原实现一致）
 */
- (void)setupLayers {
    self.backgroundLayer = [self createLayerWithImageNamed:@"BG"];
    self.backgroundLayer.contentsGravity = kCAGravityResizeAspectFill;

    self.clockFaceLayer = [self createLayerWithImageNamed:@"ClockFace"];
    self.clockFaceLayer.shadowColor = [NSColor blackColor].CGColor;
    self.clockFaceLayer.shadowOpacity = 0.5;
    self.clockFaceLayer.shadowOffset = CGSizeMake(0, -2);
    self.clockFaceLayer.shadowRadius = 5.0;

    self.indicatorLayer = [self createLayerWithImageNamed:@"ClockIndicator"];
    self.indicatorLayer.shadowColor = [NSColor blackColor].CGColor;
    self.indicatorLayer.shadowOpacity = 0.5;
    self.indicatorLayer.shadowOffset = CGSizeMake(0, -2);
    self.indicatorLayer.shadowRadius = 5.0;

    // 时针
    self.hourHandLayer = [self createLayerWithImageNamed:@"HOURBAR"];
    self.hourHandLayer.anchorPoint = CGPointMake(0.5, 0.5);
    self.hourHandLayer.shadowColor = [NSColor blackColor].CGColor;
    self.hourHandLayer.shadowRadius = 15.0;
    self.hourHandLayer.shadowOpacity = 0.6;
    self.hourHandLayer.shadowOffset = CGSizeMake(0, 5);

    // 分针
    self.minuteHandLayer = [self createLayerWithImageNamed:@"MINBAR"];
    self.minuteHandLayer.anchorPoint = CGPointMake(0.5, 0.5);
    self.minuteHandLayer.shadowColor = [NSColor blackColor].CGColor;
    self.minuteHandLayer.shadowRadius = 15.0;
    self.minuteHandLayer.shadowOpacity = 0.6;
    self.minuteHandLayer.shadowOffset = CGSizeMake(0, 5);

    // 秒针本体
    self.secondHandLayer = [self createLayerWithImageNamed:@"SECONDBAR_BASE"];
    self.secondHandLayer.anchorPoint = CGPointMake(0.5, 0.5);
    self.secondHandLayer.shadowColor = [NSColor blackColor].CGColor;
    self.secondHandLayer.shadowOpacity = 0.4;
    self.secondHandLayer.shadowRadius = 4.0;
    self.secondHandLayer.shadowOffset = CGSizeMake(0, -5);

    // 中心盖板（银色金属轴，静态，永不旋转）
    self.secondHandCapLayer = [self createLayerWithImageNamed:@"SECONDBAR_CAP"];
    self.secondHandCapLayer.shadowColor = [NSColor blackColor].CGColor;
    self.secondHandCapLayer.shadowOpacity = 0.3;
    self.secondHandCapLayer.shadowOffset = CGSizeMake(0, -1);
    self.secondHandCapLayer.shadowRadius = 1.0;

    // Location / weather text layers
    self.locationTextLayer = [CATextLayer layer];
    self.locationTextLayer.alignmentMode = kCAAlignmentCenter;
    // The explicit newline separates city and date. Never auto-wrap a long
    // city name: the whole information group is hidden unless it fits intact.
    self.locationTextLayer.wrapped = NO;
    // Never show an abbreviated city/date.  At compact intermediate sizes the
    // whole information group is hidden instead (see updateInformationVisibility).
    self.locationTextLayer.truncationMode = kCATruncationNone;
    self.locationTextLayer.contentsScale = [[NSScreen mainScreen] backingScaleFactor];
    self.locationTextLayer.allowsFontSubpixelQuantization = YES;
    self.locationTextLayer.hidden = YES;

    self.weatherTextLayer = [CATextLayer layer];
    self.weatherTextLayer.alignmentMode = kCAAlignmentRight;
    self.weatherTextLayer.wrapped = NO;
    self.weatherTextLayer.truncationMode = kCATruncationNone;
    self.weatherTextLayer.contentsScale = [[NSScreen mainScreen] backingScaleFactor];
    self.weatherTextLayer.allowsFontSubpixelQuantization = YES;
    self.weatherTextLayer.hidden = YES;

    [self.layer addSublayer:self.backgroundLayer];
    [self.layer addSublayer:self.locationTextLayer];
    [self.layer addSublayer:self.weatherTextLayer];
    [self.layer addSublayer:self.clockFaceLayer];
    [self.layer addSublayer:self.indicatorLayer];
    [self.layer addSublayer:self.hourHandLayer];
    [self.layer addSublayer:self.minuteHandLayer];
    [self.layer addSublayer:self.secondHandLayer];
    [self.layer insertSublayer:self.secondHandCapLayer above:self.secondHandLayer];
}

- (CALayer *)createLayerWithImageNamed:(NSString *)imageName {
    NSImage *image = [NSImage imageNamed:imageName];
    if (!image) {
        NSLog(@"警告: 无法加载图片 '%@'", imageName);
        return [CALayer layer];
    }
    CALayer *layer = [CALayer layer];
    layer.contentsGravity = kCAGravityResizeAspect;
    return layer;
}

#pragma mark - 地点上下文

/// 有效城市：显式注入的 city，否则回退当前位置城市（保留原单钟行为）。
- (WCCity *)effectiveCity {
    return self.city ?: [WCCityStore sharedStore].currentLocationCity;
}

- (void)setCity:(WCCity *)city {
    _city = city;
    self.lastDayNight = -1; // 强制下次刷新重算昼夜
    [self applyCityAppearance];
    [self updateLayerImages];
    [self updateLocationTextLayerAppearance];
    [self updateHandsForDate:[WCTimeService sharedService].currentDate];
    [[WCWeatherService sharedService] refreshWeatherForCity:[self effectiveCity]];
}

- (void)setDayNightMode:(WCClockDayNightMode)dayNightMode {
    _dayNightMode = dayNightMode;
    self.lastDayNight = -1;
    [self applyCityAppearance];
    [self updateLayerImages];
    [self updateLocationTextLayerAppearance];
}

/// 城市模式：把视图自身的 appearance 强制为该城市当地昼夜（白天=Aqua，夜晚=DarkAqua），
/// 使资产目录的浅/深表盘（ClockFace 及其 _Dark 变体）可靠地随城市当地时间切换，
/// 而不是跟随电脑系统深色模式。系统模式则不强制（跟随系统）。
- (void)applyCityAppearance {
    if (self.dayNightMode == WCClockDayNightModeCity) {
        NSAppearanceName name = ([self currentDayNight] == WCDayNightNight)
            ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua;
        NSAppearance *ap = [NSAppearance appearanceNamed:name];
        if (![self.appearance.name isEqualToString:name]) {
            self.appearance = ap;   // 触发 viewDidChangeEffectiveAppearance → 重绘正确变体
        }
    } else if (self.appearance != nil) {
        self.appearance = nil;      // 跟随系统外观
    }
}

- (void)setHidesBackground:(BOOL)hidesBackground {
    _hidesBackground = hidesBackground;
    self.backgroundLayer.hidden = hidesBackground;
}

/// 当前应使用的绘制外观：城市模式按本地昼夜，系统模式跟随系统外观。
- (NSAppearance *)clockDrawingAppearance {
    if (self.dayNightMode == WCClockDayNightModeCity) {
        return ([self currentDayNight] == WCDayNightDay)
            ? [NSAppearance appearanceNamed:NSAppearanceNameAqua]
            : [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    }
    return self.effectiveAppearance;
}

/// 归一化昼夜（两种模式统一为 WCDayNight，用于翻转检测与外观选择）。
- (WCDayNight)currentDayNight {
    if (self.dayNightMode == WCClockDayNightModeCity) {
        WCCity *c = [self effectiveCity];
        NSDate *now = [WCTimeService sharedService].currentDate;
        if ([c hasValidCoordinate]) {
            return [WCSolarDayNight dayNightForLatitude:c.latitude longitude:c.longitude date:now];
        }
        return [WCSolarDayNight fallbackDayNightForDate:now timeZone:c.timeZone];
    }
    NSAppearanceName best = [self.effectiveAppearance
        bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    return [best isEqualToString:NSAppearanceNameDarkAqua] ? WCDayNightNight : WCDayNightDay;
}

#pragma mark - layout & drawing

- (void)layout {
    [super layout];
    [self layoutLayers];

    [self updateLayerImages];
    [self updateLocationTextLayerAppearance];

    if (!self.hasPerformedInitialLayout) {
        [self updateHandsForDate:[WCTimeService sharedService].currentDate];
        self.hasPerformedInitialLayout = YES;
    }
}

- (void)layoutLayers {
    CGFloat size = MIN(NSWidth(self.bounds), NSHeight(self.bounds));
    CGFloat scale = size / 834.0;
    CGPoint center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));

    self.backgroundLayer.frame = self.bounds;

    self.clockFaceLayer.bounds = CGRectMake(0, 0, 785 * scale, 785 * scale);
    self.clockFaceLayer.position = CGPointMake(center.x, center.y + 6 * scale);

    self.indicatorLayer.bounds = CGRectMake(0, 0, 725 * scale, 725 * scale);
    self.indicatorLayer.position = CGPointMake(center.x, center.y - 2 * scale);

    self.hourHandLayer.bounds = CGRectMake(0, 0, 37 * scale, 454 * scale);
    self.hourHandLayer.position = center;

    self.minuteHandLayer.bounds = CGRectMake(0, 0, 37 * scale, 645 * scale);
    self.minuteHandLayer.position = center;

    NSImage *secImage = [NSImage imageNamed:@"SECONDBAR_BASE"];
    if (secImage && secImage.size.height > 0) {
        CGFloat designHeight = 501.0 * scale;
        CGFloat aspectRatio = secImage.size.width / secImage.size.height;
        self.secondHandLayer.bounds = CGRectMake(0, 0, designHeight * aspectRatio, designHeight);
    }
    self.secondHandLayer.position = center;
    self.secondHandLayer.shadowRadius = 4.0 * scale;

    CGFloat capSize = 9.0 * scale;
    self.secondHandCapLayer.bounds = CGRectMake(0, 0, capSize, capSize);
    self.secondHandCapLayer.position = center;
    self.secondHandCapLayer.shadowOffset = CGSizeMake(0, -1.0 * scale);
    self.secondHandCapLayer.shadowRadius = 1.0 * scale;

    CGFloat width = NSWidth(self.bounds);
    CGFloat height = NSHeight(self.bounds);
    CGFloat clockFaceDiameter = MIN(width, height);
    CGFloat cityFontSize = MAX(14.0, 32.0 * scale);
    CGFloat dateFontSize = MAX(10.0, 16.0 * scale);
    CGFloat lineGap = MAX(4.0, 8.0 * scale);
    CGFloat textHeight = cityFontSize * 1.2 + lineGap + dateFontSize * 1.4;
    CGFloat backingScale = self.window.backingScaleFactor > 0
        ? self.window.backingScaleFactor
        : [[NSScreen mainScreen] backingScaleFactor];

    if (width > height * 1.2) {
        self.locationTextLayer.hidden = NO;
        self.weatherTextLayer.hidden = NO;
        self.layoutScale = scale;

        CGFloat leftSpaceWidth = (width - clockFaceDiameter) / 2.0;
        CGFloat rightSpaceWidth = (width - clockFaceDiameter) / 2.0;
        CGFloat yPos = (height - textHeight) / 2.0;
        self.locationTextLayer.frame = CGRectMake(0, yPos, leftSpaceWidth, textHeight);
        self.locationTextLayer.contentsScale = backingScale;
        self.weatherTextLayer.alignmentMode = kCAAlignmentCenter;
        self.weatherTextLayer.frame = CGRectMake(width - rightSpaceWidth, yPos, rightSpaceWidth, textHeight);
        self.weatherTextLayer.contentsScale = backingScale;
        [self updateLocationTextLayerAppearance];
        [self updateInformationVisibility];
    } else if (height > width * 1.2) {
        self.locationTextLayer.hidden = NO;
        self.weatherTextLayer.hidden = NO;
        self.layoutScale = scale;

        CGFloat topSpaceHeight = (height - clockFaceDiameter) / 2.0;
        CGFloat yPos = height - (topSpaceHeight / 2.0) - (textHeight / 2.0);
        CGFloat weatherWidth = MIN(width * 0.4, MAX(120.0, 170.0 * scale));

        self.locationTextLayer.frame = CGRectMake(0, yPos, width, textHeight);
        self.locationTextLayer.contentsScale = backingScale;
        self.weatherTextLayer.alignmentMode = kCAAlignmentRight;
        self.weatherTextLayer.frame = CGRectMake(width - weatherWidth - (25.0 * scale), yPos, weatherWidth, textHeight);
        self.weatherTextLayer.contentsScale = backingScale;
        [self updateLocationTextLayerAppearance];
        [self updateInformationVisibility];
    } else {
        self.locationTextLayer.hidden = YES;
        self.weatherTextLayer.hidden = YES;
    }
}

/// Show city/date/temperature only when every string fits in full.  This keeps
/// compact and near-square windows clean: no "Columb…", shortened dates, or a
/// lone temperature detached from its city context.
- (void)updateInformationVisibility {
    NSAttributedString *location = [self.locationTextLayer.string isKindOfClass:NSAttributedString.class]
        ? (NSAttributedString *)self.locationTextLayer.string : nil;
    NSAttributedString *weather = [self.weatherTextLayer.string isKindOfClass:NSAttributedString.class]
        ? (NSAttributedString *)self.weatherTextLayer.string : nil;

    CGRect locationBounds = [location boundingRectWithSize:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)
                                                    options:(NSStringDrawingUsesLineFragmentOrigin |
                                                             NSStringDrawingUsesFontLeading)];
    CGRect weatherBounds = [weather boundingRectWithSize:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)
                                                  options:(NSStringDrawingUsesLineFragmentOrigin |
                                                           NSStringDrawingUsesFontLeading)];

    CGFloat locationWidth = CGRectGetWidth(self.locationTextLayer.frame);
    CGFloat locationHeight = CGRectGetHeight(self.locationTextLayer.frame);
    CGFloat weatherWidth = CGRectGetWidth(self.weatherTextLayer.frame);
    CGFloat weatherHeight = CGRectGetHeight(self.weatherTextLayer.frame);
    CGFloat padding = 8.0;

    // Check every logical line at its full intrinsic width. CATextLayer can
    // otherwise wrap or clip one line while the combined attributed string
    // still appears to fit. Any incomplete city/date hides the entire group.
    __block BOOL everyLocationLineFits = location.length > 0;
    [location.string enumerateSubstringsInRange:NSMakeRange(0, location.string.length)
                                         options:NSStringEnumerationByLines
                                      usingBlock:^(NSString *substring, NSRange substringRange,
                                                   NSRange enclosingRange, BOOL *stop) {
        if (substringRange.length == 0) return;
        NSAttributedString *line = [location attributedSubstringFromRange:substringRange];
        CGRect lineBounds = [line boundingRectWithSize:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)
                                                options:(NSStringDrawingUsesLineFragmentOrigin |
                                                         NSStringDrawingUsesFontLeading)];
        if (CGRectGetWidth(lineBounds) + padding > locationWidth) {
            everyLocationLineFits = NO;
            *stop = YES;
        }
    }];
    BOOL locationFits = everyLocationLineFits
        && CGRectGetHeight(locationBounds) <= locationHeight + 2.0;
    BOOL weatherFits = weather.length == 0 ||
        (CGRectGetWidth(weatherBounds) + padding <= weatherWidth
         && CGRectGetHeight(weatherBounds) <= weatherHeight + 2.0);

    // Portrait labels share the top band.  Require enough horizontal room for
    // both groups without overlap, even though their layer frames can overlap.
    BOOL portrait = NSHeight(self.bounds) > NSWidth(self.bounds) * 1.2;
    BOOL groupsDoNotOverlap = YES;
    if (portrait && weather.length > 0) {
        CGFloat required = CGRectGetWidth(locationBounds) + CGRectGetWidth(weatherBounds) + 48.0;
        groupsDoNotOverlap = required <= NSWidth(self.bounds);
    }

    BOOL show = locationFits && weatherFits && groupsDoNotOverlap;
    self.locationTextLayer.hidden = !show;
    self.weatherTextLayer.hidden = !show;
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateLayerImages];
    [self updateLocationTextLayerAppearance];
}

- (void)updateLayerImages {
    [[self clockDrawingAppearance] performAsCurrentDrawingAppearance:^{
        CGImageRef (^cgImageForLayer)(NSString *, CALayer *) = ^CGImageRef(NSString *imageName, CALayer *layer) {
            NSImage *image = [NSImage imageNamed:imageName];
            if (!image) return NULL;
            CGRect imageRect = layer.bounds;
            return [image CGImageForProposedRect:&imageRect context:nil hints:nil];
        };

        self.backgroundLayer.contents = (__bridge id)cgImageForLayer(@"BG", self.backgroundLayer);
        self.clockFaceLayer.contents = (__bridge id)cgImageForLayer(@"ClockFace", self.clockFaceLayer);
        self.indicatorLayer.contents = (__bridge id)cgImageForLayer(@"ClockIndicator", self.indicatorLayer);
        self.hourHandLayer.contents = (__bridge id)cgImageForLayer(@"HOURBAR", self.hourHandLayer);
        self.minuteHandLayer.contents = (__bridge id)cgImageForLayer(@"MINBAR", self.minuteHandLayer);
        self.secondHandLayer.contents = (__bridge id)cgImageForLayer(@"SECONDBAR_BASE", self.secondHandLayer);
        self.secondHandCapLayer.contents = (__bridge id)cgImageForLayer(@"SECONDBAR_CAP", self.secondHandCapLayer);
    }];
}

/**
 * Rebuilds the location + weather text layers to match the current drawing
 * appearance (system dark mode, or city day/night). Data now comes from the
 * effective city (name/date in that city's time zone) and the weather cache.
 */
- (void)updateLocationTextLayerAppearance {
    BOOL isDark = ([self currentDayNight] == WCDayNightNight);
    CGFloat effectiveScale = self.layoutScale > 0.0 ? self.layoutScale : (MIN(NSWidth(self.bounds), NSHeight(self.bounds)) / 834.0);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    [[self clockDrawingAppearance] performAsCurrentDrawingAppearance:^{
        self.locationTextLayer.string = [self buildLocationAttributedStringWithScale:effectiveScale isDark:isDark];

        NSMutableParagraphStyle *weatherParagraphStyle = [[NSMutableParagraphStyle alloc] init];
        BOOL landscapeWeather = self.weatherTextLayer.alignmentMode != nil
            && [self.weatherTextLayer.alignmentMode isEqualToString:kCAAlignmentCenter];
        weatherParagraphStyle.alignment = landscapeWeather ? NSTextAlignmentCenter : NSTextAlignmentRight;
        CGFloat weatherFontSize = landscapeWeather
            ? MAX(38.0, 46.0 * effectiveScale)
            : MAX(28.0, 54.0 * effectiveScale);
        NSFont *weatherFont = [NSFont systemFontOfSize:weatherFontSize weight:NSFontWeightLight];
        NSColor *primaryTextColor = isDark
            ? [NSColor colorWithWhite:0.9 alpha:1.0]
            : [NSColor colorWithWhite:0.25 alpha:1.0];
        NSString *weatherText = [self currentWeatherText];
        self.weatherTextLayer.string = [[NSAttributedString alloc] initWithString:weatherText
                                                                       attributes:@{
            NSFontAttributeName: weatherFont,
            NSForegroundColorAttributeName: primaryTextColor,
            NSParagraphStyleAttributeName: weatherParagraphStyle
        }];

        if (isDark) {
            self.locationTextLayer.shadowColor  = [NSColor blackColor].CGColor;
            self.locationTextLayer.shadowOffset = CGSizeMake(0, -1);
            self.locationTextLayer.shadowOpacity = 0.8f;
            self.locationTextLayer.shadowRadius  = 0.0;
            self.weatherTextLayer.shadowColor  = [NSColor blackColor].CGColor;
            self.weatherTextLayer.shadowOffset = CGSizeMake(0, -1);
            self.weatherTextLayer.shadowOpacity = 1.0f;
            self.weatherTextLayer.shadowRadius  = 0.0;
        } else {
            self.locationTextLayer.shadowColor  = [NSColor whiteColor].CGColor;
            self.locationTextLayer.shadowOffset = CGSizeMake(0, -1);
            self.locationTextLayer.shadowOpacity = 1.0f;
            self.locationTextLayer.shadowRadius  = 0.0;
            self.weatherTextLayer.shadowColor  = [NSColor whiteColor].CGColor;
            self.weatherTextLayer.shadowOffset = CGSizeMake(0, -1);
            self.weatherTextLayer.shadowOpacity = 1.0f;
            self.weatherTextLayer.shadowRadius  = 0.0;
        }
    }];

    [self updateInformationVisibility];

    [self.locationTextLayer setNeedsDisplay];
    [self.weatherTextLayer setNeedsDisplay];
    [CATransaction commit];
}

- (NSString *)currentWeatherText {
    NSString *t = [[WCWeatherService sharedService] cachedTemperatureTextForCity:[self effectiveCity]];
    return t.length > 0 ? t : @"";
}

/**
 * Builds the two-line NSAttributedString: city name over date. City name comes
 * from the effective city; the date is formatted in that city's time zone.
 */
- (NSAttributedString *)buildLocationAttributedStringWithScale:(CGFloat)scale isDark:(BOOL)isDark {
    CGFloat cityFontSize = MAX(14.0, floor(32.0 * scale));
    CGFloat dateFontSize = MAX(9.0,  floor(16.0 * scale));
    CGFloat lineGap = MAX(4.0, 8.0 * scale);

    NSFont *cityFont = [NSFont systemFontOfSize:cityFontSize weight:NSFontWeightMedium];
    NSFont *dateFont = [NSFont systemFontOfSize:dateFontSize weight:NSFontWeightRegular];

    NSColor *cityColor = isDark
        ? [NSColor colorWithWhite:0.9 alpha:1.0]
        : [NSColor colorWithWhite:0.25 alpha:1.0];
    NSColor *dateColor = isDark
        ? [NSColor colorWithWhite:0.65 alpha:1.0]
        : [NSColor colorWithWhite:0.55 alpha:1.0];

    NSMutableParagraphStyle *centered = [[NSMutableParagraphStyle alloc] init];
    centered.alignment = NSTextAlignmentCenter;
    centered.lineSpacing = lineGap;

    WCCity *city = [self effectiveCity];

    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateFormat = @"EEEE, MMMM d";
    formatter.timeZone = city.timeZone; // 日期按城市当地时区
    NSString *dateString = [formatter stringFromDate:[WCTimeService sharedService].currentDate];

    NSString *cityName = city.displayName.length > 0 ? city.displayName : @"Local";

    NSMutableAttributedString *result = [[NSMutableAttributedString alloc] init];
    [result appendAttributedString:[[NSAttributedString alloc]
        initWithString:[cityName stringByAppendingString:@"\n"]
            attributes:@{ NSFontAttributeName: cityFont,
                          NSForegroundColorAttributeName: cityColor,
                          NSParagraphStyleAttributeName: centered }]];
    [result appendAttributedString:[[NSAttributedString alloc]
        initWithString:dateString
            attributes:@{ NSFontAttributeName: dateFont,
                          NSForegroundColorAttributeName: dateColor,
                          NSParagraphStyleAttributeName: centered }]];
    [result addAttribute:NSParagraphStyleAttributeName value:centered range:NSMakeRange(0, result.length)];
    return result;
}

#pragma mark - 数据源通知

- (void)timeDidTick:(NSNotification *)note {
    NSDate *now = note.userInfo[WCTimeServiceTickDateKey] ?: [NSDate date];
    [self updateHandsForDate:now];

    // 昼夜翻转才重绘表盘/文字，避免每秒重栅格化。
    WCDayNight dn = [self currentDayNight];
    if (dn != self.lastDayNight) {
        self.lastDayNight = dn;
        [self applyCityAppearance];   // 城市当地昼夜翻转 → 切换浅/深表盘
        [self updateLayerImages];
        [self updateLocationTextLayerAppearance];
    }
}

- (void)weatherDidUpdate:(NSNotification *)note {
    NSString *cityID = note.userInfo[WCWeatherServiceCityIDKey];
    if (cityID && [cityID isEqualToString:[self effectiveCity].cityID]) {
        [self updateLocationTextLayerAppearance];
    }
}

- (void)cityStoreDidChange:(NSNotification *)note {
    // 当前位置城市名称/坐标可能已更新（例如定位解析完成）。
    [self updateLocationTextLayerAppearance];
}

#pragma mark - Clock logic and animation

/**
 * 根据给定绝对时间与「有效城市」的时区计算时/分/秒，并驱动指针。
 * 关键：时/分/秒从传入的绝对时间派生，绝不靠累加。
 */
- (void)updateHandsForDate:(NSDate *)date {
    if (!date) date = [NSDate date];

    NSCalendar *calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = [self effectiveCity].timeZone; // 按城市时区取当地时间
    NSDateComponents *components = [calendar components:NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond
                                              fromDate:date];

    NSInteger hour = components.hour;
    NSInteger minute = components.minute;
    NSInteger second = components.second;

    CGFloat hoursAngle = (hour % 12 + minute / 60.0) / 12.0 * 360.0;
    CGFloat minutesAngle = minute / 60.0 * 360.0;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.hourHandLayer.transform = CATransform3DMakeRotation(-(hoursAngle * M_PI / 180.0), 0, 0, 1);
    self.minuteHandLayer.transform = CATransform3DMakeRotation(-(minutesAngle * M_PI / 180.0), 0, 0, 1);
    [CATransaction commit];

    // process "stop2go" for second — 铁路钟动画，行为保持不变。
    [self updateSecondHandAnimationForSecond:second minute:minute];
}

/**
 * Manages "stop2go" animation of the second (unchanged behavior)
 */
- (void)updateSecondHandAnimationForSecond:(NSInteger)second minute:(NSInteger)minute {

    if (second == 0) {
        [self.secondHandLayer removeAllAnimations];
        self.secondHandLayer.transform = CATransform3DIdentity;
        [self animateMinuteHandJumpForMinute:minute];

        CABasicAnimation *sweepAnimation = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        sweepAnimation.fromValue = @(0);
        sweepAnimation.toValue = @(-2 * M_PI);
        sweepAnimation.duration = 58.5;
        sweepAnimation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
        sweepAnimation.removedOnCompletion = NO;
        sweepAnimation.fillMode = kCAFillModeForwards;

        [self.secondHandLayer addAnimation:sweepAnimation forKey:@"secondHandAnimation"];

    } else {
        if ([self.secondHandLayer animationForKey:@"secondHandAnimation"] == nil) {
            CABasicAnimation *sweepAnimation = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
            sweepAnimation.fromValue = @(0);
            sweepAnimation.toValue = @(-2 * M_PI);
            sweepAnimation.duration = 58.5;
            sweepAnimation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
            sweepAnimation.removedOnCompletion = NO;
            sweepAnimation.fillMode = kCAFillModeForwards;
            sweepAnimation.beginTime = [self.secondHandLayer convertTime:CACurrentMediaTime() fromLayer:nil] - second;

            [self.secondHandLayer addAnimation:sweepAnimation forKey:@"secondHandAnimation"];
        }
    }

    CGFloat viewSize = MIN(NSWidth(self.bounds), NSHeight(self.bounds));
    CGFloat scale = viewSize / 834.0;
    CGFloat shadowDist = 5.0 * scale;
    CGFloat currentAngle = second * (2.0 * M_PI / 60.0);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.secondHandLayer.shadowOffset = CGSizeMake(shadowDist * sin(currentAngle),
                                                   -shadowDist * cos(currentAngle));
    [CATransaction commit];
}

/**
 * animation for the minute to jump forward at the start of each minute (unchanged)
 */
- (void)animateMinuteHandJumpForMinute:(NSInteger)minute {
    [self.minuteHandLayer removeAllAnimations];

    CGFloat previousMinute = (minute == 0) ? 59 : minute - 1;
    CGFloat fromAngle = (previousMinute / 60.0) * 2.0 * M_PI;
    CGFloat toAngle   = (minute       / 60.0) * 2.0 * M_PI;

    CABasicAnimation *jumpAnimation = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    jumpAnimation.fromValue      = @(-fromAngle);
    jumpAnimation.duration       = 0.25;
    jumpAnimation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];

    if (minute == 0) {
        jumpAnimation.toValue = @(-M_PI * 2.0);
        self.minuteHandLayer.transform = CATransform3DMakeRotation(-M_PI * 2.0, 0, 0, 1);

        [CATransaction begin];
        [CATransaction setCompletionBlock:^{
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            self.minuteHandLayer.transform = CATransform3DMakeRotation(0, 0, 0, 1);
            [CATransaction commit];
        }];
        [self.minuteHandLayer addAnimation:jumpAnimation forKey:@"minuteHandJump"];
        [CATransaction commit];
    } else {
        jumpAnimation.toValue = @(-toAngle);
        self.minuteHandLayer.transform = CATransform3DMakeRotation(-toAngle, 0, 0, 1);
        [self.minuteHandLayer addAnimation:jumpAnimation forKey:@"minuteHandJump"];
    }
}

#pragma mark - Right-click Menu

- (NSMenu *)menuForEvent:(NSEvent *)event {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];

    BOOL isWidgetMode = [AppState sharedState].isWidgetMode;
    NSString *toggleTitle = isWidgetMode ? @"退出悬浮小组件模式" : @"切换悬浮小组件模式";
    NSMenuItem *toggleItem = [[NSMenuItem alloc]
        initWithTitle:toggleTitle
               action:@selector(toggleWidgetMode:)
        keyEquivalent:@""];
    toggleItem.target = self;
    [menu addItem:toggleItem];

    if (isWidgetMode) {
        NSMenuItem *sizeParentItem = [[NSMenuItem alloc]
            initWithTitle:@"小组件尺寸"
                   action:nil
            keyEquivalent:@""];
        NSMenu *sizeSubmenu = [[NSMenu alloc] initWithTitle:@"小组件尺寸"];
        struct { NSString *title; NSInteger size; } presets[] = {
            { @"小 (160×160)", 160 },
            { @"中 (240×240)", 240 },
            { @"大 (320×320)", 320 },
        };
        for (int i = 0; i < 3; i++) {
            NSMenuItem *item = [[NSMenuItem alloc]
                initWithTitle:presets[i].title
                       action:@selector(resizeWidgetToPreset:)
                keyEquivalent:@""];
            item.target = self;
            item.tag = presets[i].size;
            [sizeSubmenu addItem:item];
        }
        sizeParentItem.submenu = sizeSubmenu;
        [menu addItem:sizeParentItem];
    }

    NSMenuItem *quitItem = [[NSMenuItem alloc]
        initWithTitle:@"退出应用"
               action:@selector(terminate:)
        keyEquivalent:@""];
    quitItem.target = NSApp;
    [menu addItem:quitItem];

    return menu;
}

- (void)toggleWidgetMode:(id)sender {
    [AppState sharedState].isWidgetMode = ![AppState sharedState].isWidgetMode;
}

- (void)resizeWidgetToPreset:(NSMenuItem *)sender {
    NSWindow *window = self.window;
    if (!window) return;

    CGFloat newSize = (CGFloat)sender.tag;
    NSRect oldFrame = window.frame;
    NSRect newFrame = NSMakeRect(NSMidX(oldFrame) - newSize / 2.0,
                                 NSMidY(oldFrame) - newSize / 2.0,
                                 newSize,
                                 newSize);
    [window setFrame:newFrame display:YES animate:YES];
}

@end
