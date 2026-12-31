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

// —— iOS 6 Elegant（原版 MobileTimer ClockElegantUnnumbered742）全屏表盘图层 ——
// 单一 dialCenter：时/分/秒针及各自阴影全部 position = dialCenter，绕同一轴心旋转；
// 表盘刻度已烘焙进 face 位图，故不再有独立 indicator。
@property (nonatomic, strong) CALayer *backgroundLayer;
@property (nonatomic, strong) CALayer *clockFaceLayer;      // fs_face (day/night)

@property (nonatomic, strong) CALayer *hourHandLayer;       // fs_hour (day/night)
@property (nonatomic, strong) CALayer *hourShadowLayer;     // fs_hour_shadow
@property (nonatomic, strong) CALayer *minuteHandLayer;     // fs_minute (day/night)
@property (nonatomic, strong) CALayer *minuteShadowLayer;   // fs_minute_shadow

@property (nonatomic, strong) CALayer *secondContainerLayer; // 连续扫掠：绕 dialCenter 旋转
@property (nonatomic, strong) CALayer *secondHandLayer;      // fs_second_bar
@property (nonatomic, strong) CALayer *secondShadowLayer;    // fs_second_shadow
@property (nonatomic, strong) CALayer *secondEndLayer;       // fs_second_end（针尖红点）
@property (nonatomic, strong) CALayer *centerHubLayer;       // fs_second_center（红色中心轴）
@property (nonatomic, strong) CALayer *rivetLayer;           // fs_rivet（顶部金属铆钉）

// 当前背景资源名（按窗口横竖比在 layoutLayers 中选定，updateLayerImages 据此解析昼夜）。
@property (nonatomic, copy) NSString *currentBackgroundName;
@property (nonatomic, assign) CGPoint dialCenter;
@property (nonatomic, assign) CGFloat faceScale;   // s = 表盘直径 / 742

// 分针跳步触发：记录上次已跳到的分钟（-1 未知）。按分钟值变化触发，抗丢拍。
@property (nonatomic, assign) NSInteger lastJumpMinute;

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

/// 挂到窗口时：强制全量刷新时/分针并重装秒针扫掠（重进/复用视图后对齐真实时间）。
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (self.window) {
        self.lastJumpMinute = -1;
        [self updateHandsForDate:[NSDate date]];
        [self installSecondSweep];
    }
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
    _lastJumpMinute = -1;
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
    // 应用重新激活（切换回窗口 / 系统唤醒后）重装秒针动画，纠正渲染时钟相位漂移。
    [nc addObserver:self selector:@selector(appDidBecomeActive:)
               name:NSApplicationDidBecomeActiveNotification object:nil];

    // 确保时间源已启动，并立即渲染一次初始状态。
    [WCTimeService sharedService];
    [self updateHandsForDate:[NSDate date]];
    // 为当前上下文城市拉一次天气（节流：已缓存则跳过）。
    [[WCWeatherService sharedService] refreshWeatherForCity:[self effectiveCity]];
}

/**
 * 创建并配置时钟的所有 CALayer 组件。（与原实现一致）
 */
- (void)setupLayers {
    // 背景：iOS6 原版 worldclock_fullscreen_base（浅/深、横/竖），内容自带柔和噪底与暗角。
    self.backgroundLayer = [CALayer layer];
    self.backgroundLayer.contentsGravity = kCAGravityResizeAspectFill;
    self.backgroundLayer.masksToBounds = YES;

    // 表盘（刻度已烘焙进位图，无独立 indicator）。face 位图自带柔和投影，不再叠 CALayer 阴影。
    self.clockFaceLayer = [CALayer layer];
    self.clockFaceLayer.contentsGravity = kCAGravityResize;

    // 所有指针/阴影/圆点：内容一律在 updateLayerImages 里解析为 CGImage 后赋值，
    // 不用 NSImage 直接当 contents —— 后者在每次事务提交时可能被 CA 重新栅格化，
    // 造成走时动画周期性卡顿。此处只建层，不设 contents。
    self.hourShadowLayer = [self elegantLayer];
    self.hourHandLayer = [self elegantLayer];   // 昼夜由 updateLayerImages 解析
    self.minuteShadowLayer = [self elegantLayer];
    self.minuteHandLayer = [self elegantLayer];

    // 秒针组：容器绕 dialCenter 扫掠，容器只放针杆与针尖红点；秒针阴影为顶层（向下偏移）。
    self.secondContainerLayer = [CALayer layer];
    self.secondShadowLayer = [self elegantLayer];
    // 秒针阴影：定向实时投影（光源在上 → 固定屏幕向下偏移；随秒针扫掠自然落到针身各侧）。
    // opacity 略重一点，位置见 layoutLayers 的 kSecondShadowDrop。
    self.secondShadowLayer.opacity = 0.50;
    self.secondHandLayer = [self elegantLayer];
    self.secondEndLayer = [self elegantLayer];
    [self.secondContainerLayer addSublayer:self.secondHandLayer];
    [self.secondContainerLayer addSublayer:self.secondEndLayer];

    // 红色中心轴 + 顶部金属铆钉（静态，永不旋转）。
    self.centerHubLayer = [self elegantLayer];
    self.rivetLayer = [self elegantLayer];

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

    // z 序：背景 → 文本 → 表盘 → 时/分阴影 → 时/分针 → 秒针容器(阴影/杆/红点) → 红色中心轴 → 铆钉
    [self.layer addSublayer:self.backgroundLayer];
    [self.layer addSublayer:self.locationTextLayer];
    [self.layer addSublayer:self.weatherTextLayer];
    [self.layer addSublayer:self.clockFaceLayer];
    [self.layer addSublayer:self.hourShadowLayer];
    [self.layer addSublayer:self.minuteShadowLayer];
    [self.layer addSublayer:self.hourHandLayer];
    [self.layer addSublayer:self.minuteHandLayer];
    [self.layer addSublayer:self.secondShadowLayer];
    [self.layer addSublayer:self.secondContainerLayer];
    [self.layer addSublayer:self.centerHubLayer];
    [self.layer addSublayer:self.rivetLayer];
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

/// iOS6 elegant 指针/阴影/圆点用图层：contentsGravity=resize（bounds 按素材原生比例设，无失真），
/// contentsScale 跟随屏幕以保持清晰。
- (CALayer *)elegantLayer {
    CALayer *l = [CALayer layer];
    l.contentsGravity = kCAGravityResize;
    l.contentsScale = self.window.backingScaleFactor > 0
        ? self.window.backingScaleFactor
        : ([[NSScreen mainScreen] backingScaleFactor] ?: 2.0);
    return l;
}

/// 指针/阴影摆位：bounds = 原生 pt × s；anchorPoint=(0.5, pivot) 把源枢轴映射到 c；旋转中心即 c。
- (void)placeHand:(CALayer *)l w:(CGFloat)w h:(CGFloat)h pivot:(CGFloat)piv s:(CGFloat)s at:(CGPoint)c {
    l.bounds = CGRectMake(0, 0, w * s, h * s);
    l.anchorPoint = CGPointMake(0.5, piv);
    l.position = c;
}

#pragma mark - 秒针 stop2go（渲染服务器动画：主线程空闲/App Nap 时仍平滑）

/// 安装秒针 stop2go 扫掠：**单条无限重复的关键帧动画**，本身把每分钟末的停顿也包含进去，
/// 因此永不需要「每分钟重启」——不存在丢拍卡死，且完全跑在渲染服务器上，
/// 光标不在窗口、主线程空闲时依旧平滑（这正是主项目流畅的原因）。
/// beginTime 按城市本地「分内秒」回拨对齐真实相位；只在 layout / 挂窗口 / 应用激活时重装。
- (void)installSecondSweep {
    if (!self.secondContainerLayer) return;

    NSDate *now = [NSDate date];
    NSTimeInterval ts = [now timeIntervalSince1970]
        + [[self effectiveCity].timeZone secondsFromGMTForDate:now];
    double secOfMin = fmod(ts, 60.0); if (secOfMin < 0) secOfMin += 60.0;

    // 一分钟周期：前 58.5s 线性 0 → -2π（扫掠），后 1.5s 保持 -2π（停在 12 点）。
    // 循环回绕时 -2π ≡ 0，视觉无跳变。
    CAKeyframeAnimation *sweep = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
    sweep.values   = @[@(0.0), @(-2.0 * M_PI), @(-2.0 * M_PI)];
    sweep.keyTimes = @[@(0.0), @(kWCSecondSweep / 60.0), @(1.0)];
    sweep.timingFunctions = @[[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear],
                              [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear]];
    sweep.calculationMode = kCAAnimationLinear;
    sweep.duration = 60.0;
    sweep.repeatCount = HUGE_VALF;                 // 无限循环：永不需要重启
    sweep.removedOnCompletion = NO;
    sweep.fillMode = kCAFillModeForwards;
    sweep.beginTime = [self.secondContainerLayer convertTime:CACurrentMediaTime() fromLayer:nil] - secOfMin;

    [self.secondContainerLayer removeAnimationForKey:@"iOS6SecondSweep"];
    [self.secondShadowLayer removeAnimationForKey:@"iOS6SecondSweep"];
    self.secondContainerLayer.transform = CATransform3DIdentity;   // 模型态归零，角度由动画驱动
    self.secondShadowLayer.transform    = CATransform3DIdentity;
    [self.secondContainerLayer addAnimation:sweep forKey:@"iOS6SecondSweep"];
    [self.secondShadowLayer addAnimation:sweep forKey:@"iOS6SecondSweep"];  // 阴影同步（相同确定性时间线）
}

- (void)setSecondHandSnapshotDate:(NSDate *)date {
    CATransform3D t = CATransform3DIdentity;
    if (date) {
        NSTimeInterval ts = [date timeIntervalSince1970]
            + [[self effectiveCity].timeZone secondsFromGMTForDate:date];
        double secOfMin = fmod(ts, 60.0); if (secOfMin < 0) secOfMin += 60.0;
        double angle = (secOfMin < kWCSecondSweep) ? (-2.0 * M_PI * secOfMin / kWCSecondSweep) : 0.0;   // 与 installSecondSweep 同一时间线
        t = CATransform3DMakeRotation(angle, 0, 0, 1);
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.secondContainerLayer.transform = t;
    self.secondShadowLayer.transform = t;
    [CATransaction commit];
}

/// 应用重新激活 / 系统唤醒后，渲染服务器媒体时钟可能与真实时间产生相位偏移，重装对齐。
- (void)appDidBecomeActive:(NSNotification *)note {
    self.lastJumpMinute = -1;   // 强制全量刷新时/分针（可能在后台已跨多小时/分钟）
    [self updateHandsForDate:[NSDate date]];
    [self installSecondSweep];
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
    [self updateHandsForDate:[NSDate date]];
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

- (void)setFlatTextStyle:(BOOL)flatTextStyle {
    _flatTextStyle = flatTextStyle;
    [self updateLocationTextLayerAppearance];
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
        [self updateHandsForDate:[NSDate date]];
        self.hasPerformedInitialLayout = YES;
    }
}

- (void)layoutLayers {
    CGFloat size = MIN(NSWidth(self.bounds), NSHeight(self.bounds));
    CGFloat scale = size / 834.0;                 // 文本/信息层沿用原参考基准
    CGPoint center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));

    // —— iOS6 Elegant 表盘几何 ——
    // 参考屏 768pt（iPad 短边），原版 742pt 表盘在其中留 ~3.4% 边距。
    // 各件原生 pt = 742 素材 px / 2；pivot = 自图像底部起的比例，映射到 dialCenter。
    // 轴心按原版实测校准（fraction from bottom）：
    //  · 分针针头正好抵分钟刻度根部（实测内径 631px / 850px 图高 → 前伸 0.742）。
    //  · 时针针头到秒针红点根部内 ~4px（红点内缘 386px，前伸至 382px → 0.627）。
    //  · 轴心均较此前更偏后，轴后配重柄更长。秒针轴心已对，不变。
    const CGFloat kSecondPivot = 45.0 / 134.0;    // ≈0.336（不变）
    const CGFloat kHourPivot   = 0.373;
    const CGFloat kMinutePivot = 0.258;
    const CGFloat kShadowDrop       = 4.0;        // 时/分针阴影下移（光源在上），单位=原生pt
    const CGFloat kSecondShadowDrop = 6.0;        // 秒针在最上层、离面最高 → 定向投影偏移略大、更明显
    // 真实刻度圆心≠表盘图像几何中心：实测圆心在图像中心的下方约 2px、左约 0.5px
    //（原版 PNG 在画布里并非完美居中）。指针须绕**真实刻度圆心**旋转才能与刻度重合，
    // 否则等宽的分针在刻度位会偏出一两像素。表盘位图仍按几何中心摆放，只挪指针轴心。
    const CGFloat kDialDX = -0.25;   // 原生pt（= -0.5 图像px）
    const CGFloat kDialDY = -1.0;    // 原生pt（= -2 图像px；屏幕向下）
    CGFloat s = size / 768.0;
    CGPoint dial = CGPointMake(center.x + kDialDX * s, center.y + kDialDY * s);
    self.dialCenter = dial;
    self.faceScale  = s;
    CGPoint shadowC = CGPointMake(dial.x, dial.y - kShadowDrop * s);  // 屏幕向下 = -y

    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    // 背景（横/竖两版；昼夜变体由 updateLayerImages 按外观解析）。
    self.currentBackgroundName = (NSWidth(self.bounds) >= NSHeight(self.bounds))
        ? @"fs_bg_land" : @"fs_bg_port";
    self.backgroundLayer.frame = self.bounds;

    // 表盘：高度=742·s（≈短边×0.966），宽度按素材比例 734:742。
    self.clockFaceLayer.bounds = CGRectMake(0, 0, 734.0 * s, 742.0 * s);
    self.clockFaceLayer.position = center;

    // 时/分针绕 dial（真实刻度圆心）；其阴影同角，但整体向下偏移 kShadowDrop（光源在上 → 影朝下）。
    [self placeHand:self.hourShadowLayer   w:55.0 h:327.5 pivot:kHourPivot   s:s at:shadowC];
    [self placeHand:self.hourHandLayer     w:32.0 h:305.0 pivot:kHourPivot   s:s at:dial];
    [self placeHand:self.minuteShadowLayer w:55.0 h:448.0 pivot:kMinutePivot s:s at:shadowC];
    [self placeHand:self.minuteHandLayer   w:32.0 h:425.0 pivot:kMinutePivot s:s at:dial];
    // 秒针阴影：固定屏幕向下偏移 kSecondShadowDrop（定向实时投影），随扫掠落到针身各侧。
    CGPoint secShadowC = CGPointMake(dial.x, dial.y - kSecondShadowDrop * s);
    [self placeHand:self.secondShadowLayer w:82.0 h:379.0 pivot:kSecondPivot s:s at:secShadowC];

    // 秒针容器（绕 dial 连续扫掠）。容器内以 containerCenter 为轴。
    CGFloat R = size;
    CGPoint cc = CGPointMake(R, R);
    self.secondContainerLayer.bounds = CGRectMake(0, 0, 2.0 * R, 2.0 * R);
    self.secondContainerLayer.anchorPoint = CGPointMake(0.5, 0.5);
    self.secondContainerLayer.position = dial;
    [self placeHand:self.secondHandLayer   w:12.0 h:333.0 pivot:kSecondPivot s:s at:cc];
    CGFloat tipRadius = (1.0 - kSecondPivot) * 333.0 * s;   // 中心→针尖红点
    self.secondEndLayer.bounds = CGRectMake(0, 0, 60.0 * s, 60.0 * s);
    self.secondEndLayer.anchorPoint = CGPointMake(0.5, 0.5);
    self.secondEndLayer.position = CGPointMake(cc.x, cc.y + tipRadius);

    // 红色中心轴 + 顶部铆钉（静态）。
    self.centerHubLayer.bounds = CGRectMake(0, 0, 28.0 * s, 28.0 * s);
    self.centerHubLayer.anchorPoint = CGPointMake(0.5, 0.5);
    self.centerHubLayer.position = dial;
    self.rivetLayer.bounds = CGRectMake(0, 0, 8.0 * s, 12.0 * s);
    self.rivetLayer.anchorPoint = CGPointMake(0.5, 0.5);
    self.rivetLayer.position = dial;

    [CATransaction commit];

    // 几何刷新后按当前相位重装秒针扫掠动画。
    [self installSecondSweep];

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

        // 昼夜/外观相关：背景（横竖变体）、表盘、时针、分针。
        NSString *bgName = self.currentBackgroundName ?: @"fs_bg_land";
        self.backgroundLayer.contents = (__bridge id)cgImageForLayer(bgName, self.backgroundLayer);
        self.clockFaceLayer.contents = (__bridge id)cgImageForLayer(@"fs_face", self.clockFaceLayer);
        self.hourHandLayer.contents = (__bridge id)cgImageForLayer(@"fs_hour", self.hourHandLayer);
        self.minuteHandLayer.contents = (__bridge id)cgImageForLayer(@"fs_minute", self.minuteHandLayer);
        // 单一变体件：同样解析为 CGImage（只在 layout/外观变化时重设，动画期间不触碰），
        // 避免 NSImage 直接当 contents 导致的每帧/每提交重栅格化卡顿。
        self.hourShadowLayer.contents   = (__bridge id)cgImageForLayer(@"fs_hour_shadow", self.hourShadowLayer);
        self.minuteShadowLayer.contents = (__bridge id)cgImageForLayer(@"fs_minute_shadow", self.minuteShadowLayer);
        self.secondHandLayer.contents   = (__bridge id)cgImageForLayer(@"fs_second_bar", self.secondHandLayer);
        self.secondShadowLayer.contents = (__bridge id)cgImageForLayer(@"fs_second_shadow", self.secondShadowLayer);
        self.secondEndLayer.contents    = (__bridge id)cgImageForLayer(@"fs_second_end", self.secondEndLayer);
        self.centerHubLayer.contents    = (__bridge id)cgImageForLayer(@"fs_second_center", self.centerHubLayer);
        self.rivetLayer.contents        = (__bridge id)cgImageForLayer(@"fs_rivet", self.rivetLayer);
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
            ? [NSColor colorWithWhite:(self.flatTextStyle ? 0.94 : 0.9) alpha:1.0]
            : [NSColor colorWithWhite:(self.flatTextStyle ? 0.14 : 0.25) alpha:1.0];
        NSString *weatherText = [self currentWeatherText];
        self.weatherTextLayer.string = [[NSAttributedString alloc] initWithString:weatherText
                                                                       attributes:@{
            NSFontAttributeName: weatherFont,
            NSForegroundColorAttributeName: primaryTextColor,
            NSParagraphStyleAttributeName: weatherParagraphStyle
        }];

        if (self.flatTextStyle) {
            self.locationTextLayer.shadowOpacity = 0.0f;
            self.weatherTextLayer.shadowOpacity  = 0.0f;
        } else if (isDark) {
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
    if (self.flatTextStyle) {
        // 纯色底（白天 ≈#B2B5B7、夜间 ≈#373C41）：主文字高对比，日期为次级但仍清晰可读。
        cityColor = isDark ? [NSColor colorWithWhite:0.94 alpha:1.0] : [NSColor colorWithWhite:0.14 alpha:1.0];
        dateColor = isDark ? [NSColor colorWithWhite:0.94 alpha:0.62] : [NSColor colorWithWhite:0.14 alpha:0.62];
    }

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
    [self scheduleMinuteStepAfterDate:now];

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

/// 心跳只在整秒触发，因此在每分钟最后一拍（:59）预约 59.5s 的走针。
/// 即使预约丢失，整分那一拍也会由 updateHandsForDate: 补走。
- (void)scheduleMinuteStepAfterDate:(NSDate *)date {
    // 时区偏移都是整分钟，分内秒与城市无关。
    NSTimeInterval delay = 60.0 - kWCMinuteLead - fmod([date timeIntervalSince1970], 60.0);
    if (delay <= 0.0 || delay > 1.0) return;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf updateHandsForDate:[NSDate date]];
    });
}

/**
 * 根据给定绝对时间与「有效城市」的时区计算时/分/秒，并驱动指针。
 * 关键：时/分/秒从传入的绝对时间派生，绝不靠累加。
 */
- (void)updateHandsForDate:(NSDate *)date {
    if (!date) date = [NSDate date];

    // iOS6 Elegant 外观 + 铁路钟 stop2go 运动：
    //  · 秒针由 installSecondSweep 的无限重复关键帧动画（渲染服务器）独立驱动，此处完全不触碰；
    //  · 时/分针 stop2go 分内静止，故**仅在分钟值变化时**提交一次事务更新——
    //    分内不再有任何逐秒 CATransaction，秒针扫掠因此不被主线程提交打断（消除偶发卡顿）。
    NSTimeInterval ts = [date timeIntervalSince1970]
        + [[self effectiveCity].timeZone secondsFromGMTForDate:date];
    ts += kWCMinuteLead + 0.005;   // 时/分针显示的分钟提前 kWCMinuteLead 切换；5ms 容差防止定时器边界误差漏拍
    double secOfDay = fmod(ts, 86400.0); if (secOfDay < 0) secOfDay += 86400.0;
    NSInteger minute = ((NSInteger)(secOfDay / 60.0)) % 60;

    if (minute == self.lastJumpMinute) return;   // 分未变：不提交任何事务，秒针独立平滑走

    double h = fmod(secOfDay / 3600.0, 12.0);
    CGFloat hourA   = h / 12.0 * 2.0 * M_PI;
    CGFloat minuteA = (minute / 60.0) * 2.0 * M_PI;

    // 时针每分钟随分量步进一次（0.5°/分，肉眼平滑），与分针同一次提交。
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.hourHandLayer.transform   = CATransform3DMakeRotation(-hourA, 0, 0, 1);
    self.hourShadowLayer.transform = CATransform3DMakeRotation(-hourA, 0, 0, 1);
    [CATransaction commit];

    if (self.lastJumpMinute < 0) {
        // 首帧：分针直接静置到当前分（不做跳步动画）。
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        self.minuteHandLayer.transform   = CATransform3DMakeRotation(-minuteA, 0, 0, 1);
        self.minuteShadowLayer.transform = CATransform3DMakeRotation(-minuteA, 0, 0, 1);
        [CATransaction commit];
    } else {
        // 分钟已变：跳一格（含阴影）。抗丢拍——即使某拍被合并，下一拍仍会补跳。
        [self animateMinuteJumpForMinute:minute];
    }
    self.lastJumpMinute = minute;
}

/// 分针向前跳一格（0.25s ease-in-out），在秒针停于 12 点期间完成；分针与其阴影同步。
- (void)animateMinuteJumpForMinute:(NSInteger)minute {
    [self.minuteHandLayer removeAnimationForKey:@"minuteHandJump"];
    [self.minuteShadowLayer removeAnimationForKey:@"minuteHandJump"];

    CGFloat previousMinute = (minute == 0) ? 59 : minute - 1;
    CGFloat fromAngle = (previousMinute / 60.0) * 2.0 * M_PI;
    CGFloat toAngle   = (minute        / 60.0) * 2.0 * M_PI;

    CABasicAnimation *jump = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    jump.fromValue = @(-fromAngle);
    jump.duration = kWCMinuteStep;
    jump.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];

    if (minute == 0) {
        // 走过 12 点：动画到 -2π 再在完成时无痕归零，避免反向倒转一整圈。
        jump.toValue = @(-M_PI * 2.0);
        self.minuteHandLayer.transform   = CATransform3DMakeRotation(-M_PI * 2.0, 0, 0, 1);
        self.minuteShadowLayer.transform = CATransform3DMakeRotation(-M_PI * 2.0, 0, 0, 1);
        [CATransaction begin];
        [CATransaction setCompletionBlock:^{
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            self.minuteHandLayer.transform   = CATransform3DIdentity;
            self.minuteShadowLayer.transform = CATransform3DIdentity;
            [CATransaction commit];
        }];
        [self.minuteHandLayer addAnimation:jump forKey:@"minuteHandJump"];
        [self.minuteShadowLayer addAnimation:jump forKey:@"minuteHandJump"];
        [CATransaction commit];
    } else {
        jump.toValue = @(-toAngle);
        self.minuteHandLayer.transform   = CATransform3DMakeRotation(-toAngle, 0, 0, 1);
        self.minuteShadowLayer.transform = CATransform3DMakeRotation(-toAngle, 0, 0, 1);
        [self.minuteHandLayer addAnimation:jump forKey:@"minuteHandJump"];
        [self.minuteShadowLayer addAnimation:jump forKey:@"minuteHandJump"];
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
