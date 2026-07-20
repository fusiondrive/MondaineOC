//
//  WCSolarDayNight.m
//  MondaineOC
//

#import "WCSolarDayNight.h"

static inline double WCDeg2Rad(double d) { return d * M_PI / 180.0; }
static inline double WCRad2Deg(double r) { return r * 180.0 / M_PI; }

@implementation WCSolarDayNight

+ (WCDayNight)dayNightForLatitude:(double)latitude
                        longitude:(double)longitude
                             date:(NSDate *)date {
    // 1. Unix 秒 → 儒略日 → J2000 起算天数
    double unix = [date timeIntervalSince1970];
    double jd = unix / 86400.0 + 2440587.5;
    double n = jd - 2451545.0;

    // 2. 太阳黄经（度）
    double L = fmod(280.460 + 0.9856474 * n, 360.0);      // 平黄经
    double g = fmod(357.528 + 0.9856003 * n, 360.0);      // 平近点角
    if (L < 0) L += 360.0;
    if (g < 0) g += 360.0;
    double lambda = L + 1.915 * sin(WCDeg2Rad(g)) + 0.020 * sin(WCDeg2Rad(2.0 * g)); // 视黄经
    double epsilon = 23.439 - 0.0000004 * n;              // 黄赤交角

    // 3. 赤纬 delta 与赤经 alpha
    double lambdaR = WCDeg2Rad(lambda);
    double epsilonR = WCDeg2Rad(epsilon);
    double delta = asin(sin(epsilonR) * sin(lambdaR));                 // 弧度
    double alpha = atan2(cos(epsilonR) * sin(lambdaR), cos(lambdaR));  // 弧度
    double alphaDeg = WCRad2Deg(alpha);

    // 4. 格林尼治平恒星时 → 本地时角
    double gmst = fmod(280.16 + 360.9856235 * n, 360.0);
    if (gmst < 0) gmst += 360.0;
    double lmst = gmst + longitude;                       // 本地平恒星时（度）
    double H = lmst - alphaDeg;                           // 时角（度）
    H = fmod(H + 180.0, 360.0);
    if (H < 0) H += 360.0;
    H -= 180.0;                                           // 归一化到 [-180,180]

    // 5. 太阳高度角
    double latR = WCDeg2Rad(latitude);
    double HR = WCDeg2Rad(H);
    double elevation = asin(sin(latR) * sin(delta) + cos(latR) * cos(delta) * cos(HR));
    double elevationDeg = WCRad2Deg(elevation);

    // 阈值 -0.833°：日面上缘接触地平线（含大气折射与日面半径）。
    return (elevationDeg > -0.833) ? WCDayNightDay : WCDayNightNight;
}

+ (WCDayNight)fallbackDayNightForDate:(NSDate *)date timeZone:(NSTimeZone *)timeZone {
    NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone = timeZone ?: [NSTimeZone systemTimeZone];
    NSInteger hour = [cal component:NSCalendarUnitHour fromDate:date];
    return (hour >= 6 && hour < 18) ? WCDayNightDay : WCDayNightNight;
}

@end
