//
//  WCCity.h
//  MondaineOC
//
//  World Clock 地点上下文模型。
//  一个 WCCity 表示用户世界时钟列表中的一个城市条目。
//  时区必须以 IANA identifier 保存（如 "America/New_York"），
//  绝不能退化为固定 GMT 偏移——DST 会随日期变化。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface WCCity : NSObject <NSCopying>

/// 稳定唯一 ID（UUID 字符串），用于天气缓存键、列表 diff、持久化。
@property (nonatomic, copy, readonly) NSString *cityID;

/// 城市显示名（如 "New York"）。
@property (nonatomic, copy) NSString *displayName;

/// 国家 / 地区（如 "United States"）。可为空串。
@property (nonatomic, copy) NSString *country;

/// IANA 时区 identifier（如 "America/New_York"）。**权威时间来源。**
@property (nonatomic, copy) NSString *timeZoneID;

/// 纬度（十进制度）。用于天气与昼夜计算。
@property (nonatomic, assign) double latitude;

/// 经度（十进制度）。
@property (nonatomic, assign) double longitude;

/// 是否为设备当前位置代表的城市（由定位服务动态更新）。
@property (nonatomic, assign) BOOL isCurrentLocation;

/// 列表排序位置（越小越靠前）。
@property (nonatomic, assign) NSInteger sortIndex;

#pragma mark - 构造

- (instancetype)initWithDisplayName:(NSString *)displayName
                            country:(nullable NSString *)country
                         timeZoneID:(NSString *)timeZoneID
                           latitude:(double)latitude
                          longitude:(double)longitude NS_DESIGNATED_INITIALIZER;

- (instancetype)init NS_UNAVAILABLE;

#pragma mark - 派生值

/// 由 IANA identifier 解析出的 NSTimeZone；无效时回退系统时区。
- (NSTimeZone *)timeZone;

/// 坐标是否已知（非 0/0 哨兵）。当前位置在定位解析前坐标未知。
- (BOOL)hasValidCoordinate;

#pragma mark - 持久化（plist 友好字典）

/// 序列化为可写入 plist 的字典。
- (NSDictionary<NSString *, id> *)dictionaryRepresentation;

/// 从字典恢复；字段缺失时安全跳过返回 nil。
+ (nullable instancetype)cityFromDictionary:(NSDictionary<NSString *, id> *)dict;

@end

NS_ASSUME_NONNULL_END
