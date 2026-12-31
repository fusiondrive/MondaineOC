//
//  WCWorldClockFaceView.m
//  MondaineOC
//
//  原版 iOS 6 World Clock 小表盘（ClockElegantUnnumbered137）。
//  **单一 dialCenter**：时/分/秒针及各自阴影、红色中心圆全部 position=dialCenter、绕同一轴心旋转；
//  pivot 只决定针杆在自身图像内相对轴心的前后长度，不改变旋转中心。
//  秒针末端红点每帧按角度定位到针尖；红色中心圆固定于 dialCenter 最上层，不随秒针位移。
//  stop2go 走时：每帧按绝对时间(含小数秒)重算角度，时序与全屏 ClockView 相同；不缩放全屏 ClockView。
//

#import "WCWorldClockFaceView.h"
#import "WCWorldClockMetrics.h"
#import "WCCity.h"
#import "WCTimeService.h"
#import "WCSolarDayNight.h"
#import <QuartzCore/QuartzCore.h>

@interface WCWorldClockFaceView ()
@property (nonatomic, strong) CALayer *faceLayer;
@property (nonatomic, strong) CALayer *hourShadow, *minuteShadow, *secondShadow;
@property (nonatomic, strong) CALayer *hourLayer, *minuteLayer, *secondBar;
@property (nonatomic, strong) CALayer *secondEnd, *centerHub;
@property (nonatomic, assign) NSInteger lastDayNight, lastCheckSecond;
@property (nonatomic, assign) CGFloat scale;
@property (nonatomic, assign) CGPoint dialCenter;
@end

@implementation WCWorldClockFaceView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        _lastDayNight = -1; _lastCheckSecond = -1;
        CGFloat sc = [[NSScreen mainScreen] backingScaleFactor] ?: 2.0;
        _faceLayer = [self L:sc];
        _hourShadow = [self L:sc]; _minuteShadow = [self L:sc]; _secondShadow = [self L:sc];
        _hourLayer = [self L:sc]; _minuteLayer = [self L:sc]; _secondBar = [self L:sc];
        _secondEnd = [self L:sc]; _centerHub = [self L:sc];
        // z 序：面 → 时/分阴影 → 时/分针 → 秒阴影 → 秒杆 → 秒尖红点 → 红色中心轴
        for (CALayer *l in @[_faceLayer,_hourShadow,_minuteShadow,_hourLayer,_minuteLayer,
                             _secondShadow,_secondBar,_secondEnd,_centerHub]) [self.layer addSublayer:l];
        _secondBar.contents = [NSImage imageNamed:@"wcf_second_bar"];
        _secondShadow.contents = [NSImage imageNamed:@"wcf_second_shadow"];
        _secondEnd.contents = [NSImage imageNamed:@"wcf_second_end"];
        _centerHub.contents = [NSImage imageNamed:@"wcf_second_center"];
    }
    return self;
}

- (CALayer *)L:(CGFloat)sc { CALayer *l=[CALayer layer]; l.contentsGravity=kCAGravityResize; l.contentsScale=sc; return l; }
- (BOOL)isFlipped { return NO; }   // y-up：指针 12 点朝 +y，顺时针 = 负 z

- (void)setCity:(WCCity *)city {
    _city = city; self.lastDayNight = -1; self.lastCheckSecond = -1;
    [self updateForDate:[NSDate date]];
}

- (void)layout {
    [super layout];
    CGFloat D = MIN(self.bounds.size.width, self.bounds.size.height);
    CGFloat s = D / kWCFaceNativeDiameter;
    CGPoint c = CGPointMake(self.bounds.size.width/2.0, self.bounds.size.height/2.0);
    self.scale = s; self.dialCenter = c;

    self.faceLayer.frame = CGRectMake(c.x - D/2, c.y - D/2, D, D);

    // 所有指针：position = dialCenter，绕自身 pivot(= dialCenter) 旋转
    [self hand:self.hourShadow  w:kWCFaceHourShadowW  h:kWCFaceHourShadowH  piv:kWCFaceHourShadowPivot s:s c:c];
    [self hand:self.hourLayer   w:kWCFaceHourW        h:kWCFaceHourH        piv:kWCFaceHourPivot   s:s c:c];
    [self hand:self.minuteShadow w:kWCFaceMinuteShadowW h:kWCFaceMinuteShadowH piv:kWCFaceMinuteShadowPivot s:s c:c];
    [self hand:self.minuteLayer  w:kWCFaceMinuteW       h:kWCFaceMinuteH       piv:kWCFaceMinutePivot s:s c:c];
    // 阴影 PNG 的透明画布和红色针杆不同构：用自己的源枢轴映射到同一 dialCenter。
    [self hand:self.secondShadow w:kWCFaceSecondShadowW h:kWCFaceSecondShadowH piv:kWCFaceSecondShadowPivot s:s c:c];
    [self hand:self.secondBar    w:kWCFaceSecondW       h:kWCFaceSecondH       piv:kWCFaceSecondPivot s:s c:c];

    // 秒尖红点（每帧按角度定位）；红色中心圆固定于 dialCenter
    self.secondEnd.bounds = CGRectMake(0, 0, kWCFaceSecondEnd*s, kWCFaceSecondEnd*s);
    self.secondEnd.anchorPoint = CGPointMake(0.5, 0.5);
    CGFloat hub = kWCFaceSecondCenter * s;
    self.centerHub.bounds = CGRectMake(0, 0, hub, hub);
    self.centerHub.anchorPoint = CGPointMake(0.5, 0.5);
    self.centerHub.position = c;

    [self updateForDate:[NSDate date]];
}

- (void)hand:(CALayer *)l w:(CGFloat)w h:(CGFloat)h piv:(CGFloat)piv s:(CGFloat)s c:(CGPoint)c {
    l.bounds = CGRectMake(0, 0, w*s, h*s);
    l.anchorPoint = CGPointMake(0.5, piv);   // pivot 映射到 dialCenter
    l.position = c;
}

- (void)updateForDate:(NSDate *)date {
    if (!self.city) return;
    NSTimeInterval ts = [date timeIntervalSince1970];
    double local = ts + [self.city.timeZone secondsFromGMTForDate:date];
    double secOfDay = fmod(local, 86400.0); if (secOfDay < 0) secOfDay += 86400.0;
    double s = fmod(secOfDay, 60.0);          // 含小数秒（连续）
    // 分针分内静止；秒针停在 12 点期间，从 59.5s 起用 0.25s（ease-in-out）走到下一格。
    double step = MIN(1.0, MAX(0.0, (s - (60.0 - kWCMinuteLead)) / kWCMinuteStep));
    double m = floor(fmod(secOfDay/60.0, 60.0)) + step * step * (3.0 - 2.0 * step);
    double h = fmod(secOfDay/3600.0, 12.0);

    NSInteger sec = (NSInteger)s;
    if (sec != self.lastCheckSecond) {
        self.lastCheckSecond = sec;
        WCDayNight dn = [self.city hasValidCoordinate]
            ? [WCSolarDayNight dayNightForLatitude:self.city.latitude longitude:self.city.longitude date:date]
            : [WCSolarDayNight fallbackDayNightForDate:date timeZone:self.city.timeZone];
        if (dn != self.lastDayNight) {
            self.lastDayNight = dn; BOOL night = (dn == WCDayNightNight);
            self.faceLayer.contents = [NSImage imageNamed:(night ? @"wcf_face_night" : @"wcf_face_day")];
            self.hourLayer.contents = [NSImage imageNamed:(night ? @"wcf_hour_night" : @"wcf_hour_day")];
            self.minuteLayer.contents = [NSImage imageNamed:(night ? @"wcf_minute_night" : @"wcf_minute_day")];
            self.hourShadow.contents = [NSImage imageNamed:@"wcf_hour_shadow"];
            self.minuteShadow.contents = [NSImage imageNamed:@"wcf_minute_shadow"];
        }
    }

    CGFloat hourA = h/12.0*2.0*M_PI, minuteA = m/60.0*2.0*M_PI, secondA = MIN(s/kWCSecondSweep, 1.0)*2.0*M_PI;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.hourLayer.transform = self.hourShadow.transform = CATransform3DMakeRotation(-hourA, 0, 0, 1);
    self.minuteLayer.transform = self.minuteShadow.transform = CATransform3DMakeRotation(-minuteA, 0, 0, 1);
    self.secondBar.transform = self.secondShadow.transform = CATransform3DMakeRotation(-secondA, 0, 0, 1);
    // 红点定位到针尖（绕 dialCenter），不改变任何轴心
    CGFloat tip = kWCFaceSecondTipRadius * self.scale;
    self.secondEnd.position = CGPointMake(self.dialCenter.x + tip * sin(secondA),
                                          self.dialCenter.y + tip * cos(secondA));
    [CATransaction commit];
}

@end
