//
//  WCCityDatabase.h
//  MondaineOC
//
//  可搜索的世界城市库（第一版在代码中内置一份主要城市种子数据，
//  避免额外的资源打包不确定性；后续可替换为打包 JSON）。
//  每条记录携带 IANA 时区 identifier 与经纬度，供添加城市与天气/昼夜使用。
//

#import <Foundation/Foundation.h>
@class WCCity;

NS_ASSUME_NONNULL_BEGIN

@interface WCCityDatabase : NSObject

+ (instancetype)sharedDatabase;
- (instancetype)init NS_UNAVAILABLE;

/// 全部候选城市（每次返回全新的 WCCity 实例，带独立 cityID）。
- (NSArray<WCCity *> *)allCities;

/// 按名称/国家子串搜索（大小写不敏感）；query 为空返回全部。
- (NSArray<WCCity *> *)searchCitiesMatching:(nullable NSString *)query;

@end

NS_ASSUME_NONNULL_END
