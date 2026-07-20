//
//  WCWeatherService.m
//  MondaineOC
//

#import "WCWeatherService.h"
#import "WCCity.h"

NSString * const WCWeatherServiceDidUpdateNotification = @"WCWeatherServiceDidUpdateNotification";
NSString * const WCWeatherServiceCityIDKey             = @"cityID";
static NSString * const kWCTempUnitKey                  = @"MondaineOC.tempUnitCelsius";

/// 缓存过期时间：30 分钟（与原 ClockView 刷新周期一致）。
static const NSTimeInterval kWCWeatherStaleInterval = 1800.0;

@interface WCWeatherEntry : NSObject
@property (nonatomic, strong) NSNumber *temperatureFahrenheit; // 原始缓存，显示时按偏好换算
@property (nonatomic, strong, nullable) NSDate *fetchedAt; // 上次成功时间
@property (nonatomic, assign) BOOL inFlight;              // 是否有请求进行中
@end
@implementation WCWeatherEntry
@end

@interface WCWeatherService ()
/// cityID -> WCWeatherEntry
@property (nonatomic, strong) NSMutableDictionary<NSString *, WCWeatherEntry *> *cache;
@property (nonatomic, strong) NSURLSession *session;
@end

@implementation WCWeatherService

+ (instancetype)sharedService {
    static WCWeatherService *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[self alloc] initPrivate]; });
    return shared;
}

- (instancetype)initPrivate {
    self = [super init];
    if (self) {
        _cache = [NSMutableDictionary dictionary];
        _session = [NSURLSession sharedSession];
    }
    return self;
}

#pragma mark - 读缓存

- (NSString *)cachedTemperatureTextForCity:(WCCity *)city {
    if (!city) return nil;
    WCWeatherEntry *entry = self.cache[city.cityID];
    if (!entry.temperatureFahrenheit) return nil;
    double value = entry.temperatureFahrenheit.doubleValue;
    if (self.usesCelsius) value = (value - 32.0) * (5.0 / 9.0);
    return [NSString stringWithFormat:@"%ld°", lround(value)];
}

- (BOOL)usesCelsius {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kWCTempUnitKey];
}

- (void)setUsesCelsius:(BOOL)usesCelsius {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults boolForKey:kWCTempUnitKey] == usesCelsius) return;
    [defaults setBool:usesCelsius forKey:kWCTempUnitKey];
    for (NSString *cityID in self.cache.allKeys) {
        [[NSNotificationCenter defaultCenter]
            postNotificationName:WCWeatherServiceDidUpdateNotification
                          object:self
                        userInfo:@{ WCWeatherServiceCityIDKey: cityID }];
    }
}

#pragma mark - 刷新

- (void)refreshWeatherForCities:(NSArray<WCCity *> *)cities {
    for (WCCity *city in cities) {
        [self refreshWeatherForCity:city];
    }
}

- (void)refreshWeatherForCity:(WCCity *)city {
    [self fetchCity:city ignoreThrottle:NO];
}

- (void)forceRefreshWeatherForCity:(WCCity *)city {
    [self fetchCity:city ignoreThrottle:YES];
}

- (void)fetchCity:(WCCity *)city ignoreThrottle:(BOOL)ignoreThrottle {
    if (!city || ![city hasValidCoordinate]) return; // 坐标未知（如当前位置未解析）先不请求

    WCWeatherEntry *entry = self.cache[city.cityID];
    if (!entry) {
        entry = [[WCWeatherEntry alloc] init];
        self.cache[city.cityID] = entry;
    }

    if (entry.inFlight) return; // 已有请求进行中，避免列表刷新重复打网络

    if (!ignoreThrottle && entry.fetchedAt) {
        NSTimeInterval age = -[entry.fetchedAt timeIntervalSinceNow];
        if (age < kWCWeatherStaleInterval) return; // 未过期，节流跳过
    }

    NSString *urlString = [NSString stringWithFormat:
        @"https://api.open-meteo.com/v1/forecast?latitude=%f&longitude=%f&current_weather=true&temperature_unit=fahrenheit",
        city.latitude, city.longitude];
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) return;

    entry.inFlight = YES;
    NSString *cityID = city.cityID;

    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [self.session dataTaskWithURL:url
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;

        // 无论成败，先清除 inFlight（切回主线程串行修改缓存）
        dispatch_async(dispatch_get_main_queue(), ^{
            WCWeatherEntry *e = strongSelf.cache[cityID];
            e.inFlight = NO;

            if (error || data.length == 0) {
                // 失败：保留上次成功结果，不清空
                return;
            }
            NSError *jsonErr = nil;
            id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonErr];
            if (jsonErr || ![json isKindOfClass:[NSDictionary class]]) return;

            NSDictionary *current = ((NSDictionary *)json)[@"current_weather"];
            NSNumber *temp = [current isKindOfClass:[NSDictionary class]] ? current[@"temperature"] : nil;
            if (![temp isKindOfClass:[NSNumber class]]) return;

            e.temperatureFahrenheit = temp;
            e.fetchedAt = [NSDate date];

            [[NSNotificationCenter defaultCenter]
                postNotificationName:WCWeatherServiceDidUpdateNotification
                              object:strongSelf
                            userInfo:@{ WCWeatherServiceCityIDKey: cityID }];
        });
    }];
    [task resume];
}

@end
