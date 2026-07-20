//
//  WCWeatherService.h
//  MondaineOC
//
//  多城市天气服务（复用原 ClockView 的 Open-Meteo 逻辑，改为按城市工作）。
//  设计要点（第一阶段要求）：
//    - 当前城市用设备位置解析出的坐标，手动城市用保存的经纬度；
//    - 每个城市独立缓存，键为 cityID；
//    - 合理刷新间隔节流，列表刷新不会对所有城市反复请求；
//    - 请求失败保留上次成功结果；
//    - 全异步，绝不阻塞时钟显示。
//

#import <Foundation/Foundation.h>
@class WCCity;

NS_ASSUME_NONNULL_BEGIN

/// 某城市天气更新成功后广播。userInfo[WCWeatherServiceCityIDKey] = cityID。
extern NSString * const WCWeatherServiceDidUpdateNotification;
extern NSString * const WCWeatherServiceCityIDKey;

@interface WCWeatherService : NSObject

+ (instancetype)sharedService;
- (instancetype)init NS_UNAVAILABLE;

/// 返回城市当前缓存的温度摘要（如 "72°"）；无缓存返回 nil。绝不触发网络。
- (nullable NSString *)cachedTemperatureTextForCity:(WCCity *)city;

/// 全局温标偏好。切换后会立即广播所有已缓存城市，无需重新请求天气。
@property (nonatomic, assign) BOOL usesCelsius;

/// 如缓存过期且坐标有效则异步刷新单个城市；未过期直接跳过（节流）。
- (void)refreshWeatherForCity:(WCCity *)city;

/// 批量刷新：内部只会对“已过期且坐标有效”的城市发起请求。
- (void)refreshWeatherForCities:(NSArray<WCCity *> *)cities;

/// 强制刷新（忽略节流），用于用户手动下拉/新添加城市。
- (void)forceRefreshWeatherForCity:(WCCity *)city;

@end

NS_ASSUME_NONNULL_END
