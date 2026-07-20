//
//  WCCityStore.m
//  MondaineOC
//

#import "WCCityStore.h"
#import "WCCity.h"

NSString * const WCCityStoreDidChangeNotification = @"WCCityStoreDidChangeNotification";

@interface WCCityStore ()
@property (nonatomic, strong) NSMutableArray<WCCity *> *mutableCities;
@end

@implementation WCCityStore

+ (instancetype)sharedStore {
    static WCCityStore *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[self alloc] initPrivate]; });
    return shared;
}

- (instancetype)initPrivate {
    self = [super init];
    if (self) {
        _mutableCities = [NSMutableArray array];
        [self load];
        [self ensureCurrentLocationCity];
    }
    return self;
}

#pragma mark - 读取

- (NSArray<WCCity *> *)cities {
    return [self.mutableCities copy];
}

- (WCCity *)currentLocationCity {
    for (WCCity *c in self.mutableCities) {
        if (c.isCurrentLocation) return c;
    }
    // 理论上 ensureCurrentLocationCity 已保证存在；兜底再建一个。
    [self ensureCurrentLocationCity];
    return self.mutableCities.firstObject;
}

#pragma mark - 变更

- (BOOL)addCity:(WCCity *)city {
    if (!city) return NO;
    if ([self containsCityWithTimeZone:city.timeZoneID displayName:city.displayName]) {
        return NO; // 去重：相同时区且相同城市名
    }
    city.sortIndex = (NSInteger)self.mutableCities.count;
    [self.mutableCities addObject:city];
    [self persistAndNotify];
    return YES;
}

- (BOOL)removeCity:(WCCity *)city {
    if (!city || city.isCurrentLocation) return NO;
    NSUInteger idx = [self indexOfCityID:city.cityID];
    if (idx == NSNotFound) return NO;
    [self.mutableCities removeObjectAtIndex:idx];
    [self reindex];
    [self persistAndNotify];
    return YES;
}

- (void)moveCityFromIndex:(NSInteger)fromIndex toIndex:(NSInteger)toIndex {
    if (fromIndex < 0 || fromIndex >= (NSInteger)self.mutableCities.count) return;
    if (toIndex < 0 || toIndex > (NSInteger)self.mutableCities.count) return;

    WCCity *moving = self.mutableCities[fromIndex];
    [self.mutableCities removeObjectAtIndex:fromIndex];
    NSInteger dest = (toIndex > fromIndex) ? toIndex - 1 : toIndex;
    if (dest > (NSInteger)self.mutableCities.count) dest = (NSInteger)self.mutableCities.count;
    [self.mutableCities insertObject:moving atIndex:dest];
    [self reindex];
    [self persistAndNotify];
}

- (void)updateCurrentLocationName:(NSString *)name
                         latitude:(double)latitude
                        longitude:(double)longitude
                       timeZoneID:(NSString *)timeZoneID {
    WCCity *cur = [self currentLocationCity];
    BOOL changed = NO;
    if (name.length > 0 && ![cur.displayName isEqualToString:name]) {
        cur.displayName = name; changed = YES;
    }
    if (latitude != 0.0 || longitude != 0.0) {
        if (cur.latitude != latitude || cur.longitude != longitude) {
            cur.latitude = latitude; cur.longitude = longitude; changed = YES;
        }
    }
    if (timeZoneID.length > 0 && ![cur.timeZoneID isEqualToString:timeZoneID]) {
        cur.timeZoneID = timeZoneID; changed = YES;
    }
    if (changed) [self persistAndNotify];
}

#pragma mark - 辅助

- (BOOL)containsCityWithTimeZone:(NSString *)tzID displayName:(NSString *)name {
    for (WCCity *c in self.mutableCities) {
        if ([c.timeZoneID caseInsensitiveCompare:tzID] == NSOrderedSame &&
            [c.displayName caseInsensitiveCompare:name] == NSOrderedSame) {
            return YES;
        }
    }
    return NO;
}

- (NSUInteger)indexOfCityID:(NSString *)cityID {
    for (NSUInteger i = 0; i < self.mutableCities.count; i++) {
        if ([self.mutableCities[i].cityID isEqualToString:cityID]) return i;
    }
    return NSNotFound;
}

- (void)reindex {
    for (NSInteger i = 0; i < (NSInteger)self.mutableCities.count; i++) {
        self.mutableCities[i].sortIndex = i;
    }
}

- (void)ensureCurrentLocationCity {
    for (WCCity *c in self.mutableCities) {
        if (c.isCurrentLocation) return;
    }
    NSString *sysTZ = [NSTimeZone systemTimeZone].name;
    WCCity *cur = [[WCCity alloc] initWithDisplayName:@"Local"
                                             country:@""
                                          timeZoneID:sysTZ
                                            latitude:0.0
                                           longitude:0.0];
    cur.isCurrentLocation = YES;
    [self.mutableCities insertObject:cur atIndex:0];
    [self reindex];
    [self persist]; // 首次创建静默保存，不必广播
}

- (void)persistAndNotify {
    [self persist];
    [[NSNotificationCenter defaultCenter]
        postNotificationName:WCCityStoreDidChangeNotification object:self];
}

#pragma mark - 持久化

- (NSURL *)storeURL {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *appSupport = [[fm URLsForDirectory:NSApplicationSupportDirectory
                                    inDomains:NSUserDomainMask] firstObject];
    NSURL *dir = [appSupport URLByAppendingPathComponent:@"MondaineOC" isDirectory:YES];
    [fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    return [dir URLByAppendingPathComponent:@"cities.plist"];
}

- (void)persist {
    NSMutableArray<NSDictionary *> *rows = [NSMutableArray arrayWithCapacity:self.mutableCities.count];
    for (WCCity *c in self.mutableCities) {
        [rows addObject:[c dictionaryRepresentation]];
    }
    NSError *err = nil;
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:rows
                                                             format:NSPropertyListXMLFormat_v1_0
                                                            options:0
                                                              error:&err];
    if (data) {
        [data writeToURL:[self storeURL] atomically:YES];
    } else {
        NSLog(@"WCCityStore persist failed: %@", err);
    }
}

- (void)load {
    NSData *data = [NSData dataWithContentsOfURL:[self storeURL]];
    if (!data) return;
    NSError *err = nil;
    id plist = [NSPropertyListSerialization propertyListWithData:data
                                                        options:NSPropertyListImmutable
                                                         format:NULL
                                                          error:&err];
    if (![plist isKindOfClass:[NSArray class]]) return;

    NSMutableArray<WCCity *> *loaded = [NSMutableArray array];
    for (id row in (NSArray *)plist) {
        if (![row isKindOfClass:[NSDictionary class]]) continue;
        WCCity *c = [WCCity cityFromDictionary:row];
        if (c) [loaded addObject:c];
    }
    // 按 sortIndex 排序，保证恢复顺序稳定。
    [loaded sortUsingComparator:^NSComparisonResult(WCCity *a, WCCity *b) {
        if (a.sortIndex < b.sortIndex) return NSOrderedAscending;
        if (a.sortIndex > b.sortIndex) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    self.mutableCities = loaded;
}

@end
