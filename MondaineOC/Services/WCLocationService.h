//
//  WCLocationService.h
//  MondaineOC
//
//  设备定位服务（从原 ClockView 抽出）。
//  职责：解析设备当前城市名 / 坐标 / 时区，就地更新 WCCityStore 的当前位置城市，
//  并触发该城市的天气刷新。ClockView 不再直接持有 CLLocationManager。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface WCLocationService : NSObject

+ (instancetype)sharedService;
- (instancetype)init NS_UNAVAILABLE;

/// 请求授权并开始解析当前位置（幂等，可多次调用触发刷新）。
- (void)start;

@end

NS_ASSUME_NONNULL_END
