//
//  WCSolarDayNight.h
//  MondaineOC
//
//  按经纬度 + 绝对时间计算某地的昼/夜状态。
//  与系统深色模式**解耦**：一个城市可能在系统浅色时正处于夜晚。
//  采用标准太阳高度角公式（NOAA 简化版），阈值 -0.833°（含大气折射）。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, WCDayNight) {
    WCDayNightDay = 0,
    WCDayNightNight = 1,
};

@interface WCSolarDayNight : NSObject

/// 计算给定坐标在给定绝对时刻的昼夜。
/// @param latitude  纬度（度）
/// @param longitude 经度（度）
/// @param date      绝对时间（UTC 无关，内部按儒略日计算）
+ (WCDayNight)dayNightForLatitude:(double)latitude
                        longitude:(double)longitude
                             date:(NSDate *)date;

/// 便捷：坐标未知时的回退——用本地小时粗略判断（6:00–18:00 记为白天）。
+ (WCDayNight)fallbackDayNightForDate:(NSDate *)date timeZone:(NSTimeZone *)timeZone;

@end

NS_ASSUME_NONNULL_END
