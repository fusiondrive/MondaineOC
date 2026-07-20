//
//  WCCity.m
//  MondaineOC
//

#import "WCCity.h"

@interface WCCity ()
@property (nonatomic, copy, readwrite) NSString *cityID;
@end

@implementation WCCity

- (instancetype)initWithDisplayName:(NSString *)displayName
                            country:(NSString *)country
                         timeZoneID:(NSString *)timeZoneID
                           latitude:(double)latitude
                          longitude:(double)longitude {
    self = [super init];
    if (self) {
        _cityID = [[NSUUID UUID] UUIDString];
        _displayName = [displayName copy];
        _country = [(country ?: @"") copy];
        _timeZoneID = [timeZoneID copy];
        _latitude = latitude;
        _longitude = longitude;
        _isCurrentLocation = NO;
        _sortIndex = 0;
    }
    return self;
}

#pragma mark - 派生值

- (NSTimeZone *)timeZone {
    NSTimeZone *tz = [NSTimeZone timeZoneWithName:self.timeZoneID];
    return tz ?: [NSTimeZone systemTimeZone];
}

- (BOOL)hasValidCoordinate {
    return !(self.latitude == 0.0 && self.longitude == 0.0);
}

#pragma mark - NSCopying

- (id)copyWithZone:(NSZone *)zone {
    WCCity *copy = [[WCCity allocWithZone:zone] initWithDisplayName:self.displayName
                                                           country:self.country
                                                        timeZoneID:self.timeZoneID
                                                          latitude:self.latitude
                                                         longitude:self.longitude];
    copy->_cityID = [self.cityID copy];
    copy.isCurrentLocation = self.isCurrentLocation;
    copy.sortIndex = self.sortIndex;
    return copy;
}

#pragma mark - 持久化

- (NSDictionary<NSString *, id> *)dictionaryRepresentation {
    return @{
        @"cityID": self.cityID ?: [[NSUUID UUID] UUIDString],
        @"displayName": self.displayName ?: @"",
        @"country": self.country ?: @"",
        @"timeZoneID": self.timeZoneID ?: @"",
        @"latitude": @(self.latitude),
        @"longitude": @(self.longitude),
        @"isCurrentLocation": @(self.isCurrentLocation),
        @"sortIndex": @(self.sortIndex),
    };
}

+ (instancetype)cityFromDictionary:(NSDictionary<NSString *, id> *)dict {
    NSString *name = dict[@"displayName"];
    NSString *tzID = dict[@"timeZoneID"];
    if (![name isKindOfClass:[NSString class]] || name.length == 0) return nil;
    if (![tzID isKindOfClass:[NSString class]] || tzID.length == 0) return nil;

    WCCity *city = [[WCCity alloc] initWithDisplayName:name
                                              country:dict[@"country"] ?: @""
                                           timeZoneID:tzID
                                             latitude:[dict[@"latitude"] doubleValue]
                                            longitude:[dict[@"longitude"] doubleValue]];
    NSString *storedID = dict[@"cityID"];
    if ([storedID isKindOfClass:[NSString class]] && storedID.length > 0) {
        city->_cityID = [storedID copy];
    }
    city.isCurrentLocation = [dict[@"isCurrentLocation"] boolValue];
    city.sortIndex = [dict[@"sortIndex"] integerValue];
    return city;
}

@end
