//
//  WCLocationService.m
//  MondaineOC
//

#import "WCLocationService.h"
#import "WCCityStore.h"
#import "WCCity.h"
#import "WCWeatherService.h"
#import <CoreLocation/CoreLocation.h>

@interface WCLocationService () <CLLocationManagerDelegate>
@property (nonatomic, strong) CLLocationManager *locationManager;
@property (nonatomic, strong) CLGeocoder *geocoder;
@end

@implementation WCLocationService

+ (instancetype)sharedService {
    static WCLocationService *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[self alloc] initPrivate]; });
    return shared;
}

- (instancetype)initPrivate {
    self = [super init];
    if (self) {
        _geocoder = [[CLGeocoder alloc] init];
        _locationManager = [[CLLocationManager alloc] init];
        _locationManager.delegate = self;
        _locationManager.desiredAccuracy = kCLLocationAccuracyKilometer;
    }
    return self;
}

- (void)start {
    [self.locationManager requestWhenInUseAuthorization];
    [self.locationManager requestLocation];
}

#pragma mark - CLLocationManagerDelegate

- (void)locationManager:(CLLocationManager *)manager
     didUpdateLocations:(NSArray<CLLocation *> *)locations {
    CLLocation *location = locations.lastObject;
    if (!location) return;

    CLLocationCoordinate2D coord = location.coordinate;

    [self.geocoder reverseGeocodeLocation:location
                        completionHandler:^(NSArray<CLPlacemark *> *placemarks, NSError *error) {
        NSString *city = nil;
        NSString *tzID = nil;
        if (!error && placemarks.count > 0) {
            CLPlacemark *placemark = placemarks.firstObject;
            city = placemark.locality ?: placemark.subAdministrativeArea;
            tzID = placemark.timeZone.name; // 用当地时区，而非设备时区
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [[WCCityStore sharedStore] updateCurrentLocationName:city
                                                        latitude:coord.latitude
                                                       longitude:coord.longitude
                                                      timeZoneID:tzID];
            // 坐标已知，触发当前城市天气刷新（强制一次，确保有初值）。
            WCCity *cur = [[WCCityStore sharedStore] currentLocationCity];
            [[WCWeatherService sharedService] forceRefreshWeatherForCity:cur];
        });
    }];
}

- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
    NSLog(@"WCLocationService error: %@", error);
}

@end
