//
//  WCCityStore.h
//  MondaineOC
//
//  世界时钟城市列表的唯一数据源 + 持久化。
//  第一版能力：添加 / 删除 / 拖动排序 / 重启恢复 / 当前地区作为默认城市 /
//  防止相同时区且相同城市名重复添加。
//  持久化方式：Application Support 下的 plist（与部署目标兼容，不引入 SwiftData）。
//

#import <Foundation/Foundation.h>
@class WCCity;

NS_ASSUME_NONNULL_BEGIN

/// 列表内容发生任何变化（增删改排序）后广播。object = WCCityStore 单例。
extern NSString * const WCCityStoreDidChangeNotification;

@interface WCCityStore : NSObject

+ (instancetype)sharedStore;
- (instancetype)init NS_UNAVAILABLE;

/// 当前有序城市列表（只读快照）。索引 0 通常是当前位置城市。
@property (nonatomic, copy, readonly) NSArray<WCCity *> *cities;

/// 当前位置对应的城市（始终存在；定位解析后就地更新）。
- (WCCity *)currentLocationCity;

#pragma mark - 变更

/// 添加城市。若已存在相同 timeZoneID + displayName（大小写不敏感）则忽略。
/// @return 实际是否添加。
- (BOOL)addCity:(WCCity *)city;

/// 删除城市（当前位置城市不可删除，返回 NO）。
- (BOOL)removeCity:(WCCity *)city;

/// 拖动排序。
- (void)moveCityFromIndex:(NSInteger)fromIndex toIndex:(NSInteger)toIndex;

/// 定位解析成功后就地更新当前位置城市的名称/坐标/时区。
- (void)updateCurrentLocationName:(nullable NSString *)name
                         latitude:(double)latitude
                        longitude:(double)longitude
                       timeZoneID:(nullable NSString *)timeZoneID;

@end

NS_ASSUME_NONNULL_END
