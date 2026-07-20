//
//  WCCityDatabase.m
//  MondaineOC
//

#import "WCCityDatabase.h"
#import "WCCity.h"

@interface WCCityDatabase ()
// 原始种子数据：@[name, country, ianaTZ, @(lat), @(lon)]
@property (nonatomic, strong) NSArray<NSArray *> *seed;
@end

@implementation WCCityDatabase

+ (instancetype)sharedDatabase {
    static WCCityDatabase *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[self alloc] initPrivate]; });
    return shared;
}

- (instancetype)initPrivate {
    self = [super init];
    if (self) {
        _seed = [WCCityDatabase seedData];
    }
    return self;
}

- (NSArray<WCCity *> *)allCities {
    return [self citiesFromRows:self.seed];
}

- (NSArray<WCCity *> *)searchCitiesMatching:(NSString *)query {
    NSString *q = [[query stringByTrimmingCharactersInSet:
                    [NSCharacterSet whitespaceCharacterSet]] lowercaseString];
    if (q.length == 0) return [self allCities];

    NSMutableArray<NSArray *> *rows = [NSMutableArray array];
    for (NSArray *row in self.seed) {
        NSString *name = [row[0] lowercaseString];
        NSString *country = [row[1] lowercaseString];
        if ([name containsString:q] || [country containsString:q]) {
            [rows addObject:row];
        }
    }
    return [self citiesFromRows:rows];
}

- (NSArray<WCCity *> *)citiesFromRows:(NSArray<NSArray *> *)rows {
    NSMutableArray<WCCity *> *result = [NSMutableArray arrayWithCapacity:rows.count];
    for (NSArray *row in rows) {
        WCCity *c = [[WCCity alloc] initWithDisplayName:row[0]
                                               country:row[1]
                                            timeZoneID:row[2]
                                              latitude:[row[3] doubleValue]
                                             longitude:[row[4] doubleValue]];
        [result addObject:c];
    }
    return result;
}

#pragma mark - 种子数据

+ (NSArray<NSArray *> *)seedData {
    return @[
        @[@"New York",       @"United States",   @"America/New_York",       @40.7128,  @(-74.0060)],
        @[@"Los Angeles",    @"United States",   @"America/Los_Angeles",    @34.0522,  @(-118.2437)],
        @[@"Chicago",        @"United States",   @"America/Chicago",        @41.8781,  @(-87.6298)],
        @[@"Columbus",       @"United States",   @"America/New_York",       @39.9612,  @(-82.9988)],
        @[@"Denver",         @"United States",   @"America/Denver",         @39.7392,  @(-104.9903)],
        @[@"Toronto",        @"Canada",          @"America/Toronto",        @43.6532,  @(-79.3832)],
        @[@"Vancouver",      @"Canada",          @"America/Vancouver",      @49.2827,  @(-123.1207)],
        @[@"Mexico City",    @"Mexico",          @"America/Mexico_City",    @19.4326,  @(-99.1332)],
        @[@"Bogotá",         @"Colombia",        @"America/Bogota",         @4.7110,   @(-74.0721)],
        @[@"Lima",           @"Peru",            @"America/Lima",           @(-12.0464),@(-77.0428)],
        @[@"São Paulo",      @"Brazil",          @"America/Sao_Paulo",      @(-23.5505),@(-46.6333)],
        @[@"Rio de Janeiro", @"Brazil",          @"America/Sao_Paulo",      @(-22.9068),@(-43.1729)],
        @[@"Buenos Aires",   @"Argentina",       @"America/Argentina/Buenos_Aires", @(-34.6037), @(-58.3816)],
        @[@"Santiago",       @"Chile",           @"America/Santiago",       @(-33.4489),@(-70.6693)],
        @[@"London",         @"United Kingdom",  @"Europe/London",          @51.5074,  @(-0.1278)],
        @[@"Dublin",         @"Ireland",         @"Europe/Dublin",          @53.3498,  @(-6.2603)],
        @[@"Lisbon",         @"Portugal",        @"Europe/Lisbon",          @38.7223,  @(-9.1393)],
        @[@"Madrid",         @"Spain",           @"Europe/Madrid",          @40.4168,  @(-3.7038)],
        @[@"Barcelona",      @"Spain",           @"Europe/Madrid",          @41.3851,  @2.1734],
        @[@"Paris",          @"France",          @"Europe/Paris",           @48.8566,  @2.3522],
        @[@"Amsterdam",      @"Netherlands",     @"Europe/Amsterdam",       @52.3676,  @4.9041],
        @[@"Brussels",       @"Belgium",         @"Europe/Brussels",        @50.8503,  @4.3517],
        @[@"Berlin",         @"Germany",         @"Europe/Berlin",          @52.5200,  @13.4050],
        @[@"Munich",         @"Germany",         @"Europe/Berlin",          @48.1351,  @11.5820],
        @[@"Zurich",         @"Switzerland",     @"Europe/Zurich",          @47.3769,  @8.5417],
        @[@"Geneva",         @"Switzerland",     @"Europe/Zurich",          @46.2044,  @6.1432],
        @[@"Rome",           @"Italy",           @"Europe/Rome",            @41.9028,  @12.4964],
        @[@"Milan",          @"Italy",           @"Europe/Rome",            @45.4642,  @9.1900],
        @[@"Vienna",         @"Austria",         @"Europe/Vienna",          @48.2082,  @16.3738],
        @[@"Prague",         @"Czechia",         @"Europe/Prague",          @50.0755,  @14.4378],
        @[@"Warsaw",         @"Poland",          @"Europe/Warsaw",          @52.2297,  @21.0122],
        @[@"Stockholm",      @"Sweden",          @"Europe/Stockholm",       @59.3293,  @18.0686],
        @[@"Oslo",           @"Norway",          @"Europe/Oslo",            @59.9139,  @10.7522],
        @[@"Copenhagen",     @"Denmark",         @"Europe/Copenhagen",      @55.6761,  @12.5683],
        @[@"Helsinki",       @"Finland",         @"Europe/Helsinki",        @60.1699,  @24.9384],
        @[@"Athens",         @"Greece",          @"Europe/Athens",          @37.9838,  @23.7275],
        @[@"Istanbul",       @"Türkiye",         @"Europe/Istanbul",        @41.0082,  @28.9784],
        @[@"Moscow",         @"Russia",          @"Europe/Moscow",          @55.7558,  @37.6173],
        @[@"Kyiv",           @"Ukraine",         @"Europe/Kyiv",            @50.4501,  @30.5234],
        @[@"Cairo",          @"Egypt",           @"Africa/Cairo",           @30.0444,  @31.2357],
        @[@"Lagos",          @"Nigeria",         @"Africa/Lagos",           @6.5244,   @3.3792],
        @[@"Nairobi",        @"Kenya",           @"Africa/Nairobi",         @(-1.2921),@36.8219],
        @[@"Johannesburg",   @"South Africa",    @"Africa/Johannesburg",    @(-26.2041),@28.0473],
        @[@"Cape Town",      @"South Africa",    @"Africa/Johannesburg",    @(-33.9249),@18.4241],
        @[@"Casablanca",     @"Morocco",         @"Africa/Casablanca",      @33.5731,  @(-7.5898)],
        @[@"Dubai",          @"UAE",             @"Asia/Dubai",             @25.2048,  @55.2708],
        @[@"Abu Dhabi",      @"UAE",             @"Asia/Dubai",             @24.4539,  @54.3773],
        @[@"Riyadh",         @"Saudi Arabia",    @"Asia/Riyadh",            @24.7136,  @46.6753],
        @[@"Tel Aviv",       @"Israel",          @"Asia/Jerusalem",         @32.0853,  @34.7818],
        @[@"Tehran",         @"Iran",            @"Asia/Tehran",            @35.6892,  @51.3890],
        @[@"Karachi",        @"Pakistan",        @"Asia/Karachi",           @24.8607,  @67.0011],
        @[@"Mumbai",         @"India",           @"Asia/Kolkata",           @19.0760,  @72.8777],
        @[@"Delhi",          @"India",           @"Asia/Kolkata",           @28.7041,  @77.1025],
        @[@"Bengaluru",      @"India",           @"Asia/Kolkata",           @12.9716,  @77.5946],
        @[@"Colombo",        @"Sri Lanka",       @"Asia/Colombo",           @6.9271,   @79.8612],
        @[@"Kathmandu",      @"Nepal",           @"Asia/Kathmandu",         @27.7172,  @85.3240],
        @[@"Dhaka",          @"Bangladesh",      @"Asia/Dhaka",             @23.8103,  @90.4125],
        @[@"Bangkok",        @"Thailand",        @"Asia/Bangkok",           @13.7563,  @100.5018],
        @[@"Hanoi",          @"Vietnam",         @"Asia/Ho_Chi_Minh",       @21.0278,  @105.8342],
        @[@"Ho Chi Minh City",@"Vietnam",        @"Asia/Ho_Chi_Minh",       @10.8231,  @106.6297],
        @[@"Jakarta",        @"Indonesia",       @"Asia/Jakarta",           @(-6.2088),@106.8456],
        @[@"Kuala Lumpur",   @"Malaysia",        @"Asia/Kuala_Lumpur",      @3.1390,   @101.6869],
        @[@"Singapore",      @"Singapore",       @"Asia/Singapore",         @1.3521,   @103.8198],
        @[@"Manila",         @"Philippines",     @"Asia/Manila",            @14.5995,  @120.9842],
        @[@"Hong Kong",      @"Hong Kong",       @"Asia/Hong_Kong",         @22.3193,  @114.1694],
        @[@"Taipei",         @"Taiwan",          @"Asia/Taipei",            @25.0330,  @121.5654],
        @[@"Shanghai",       @"China",           @"Asia/Shanghai",          @31.2304,  @121.4737],
        @[@"Beijing",        @"China",           @"Asia/Shanghai",          @39.9042,  @116.4074],
        @[@"Shenzhen",       @"China",           @"Asia/Shanghai",          @22.5431,  @114.0579],
        @[@"Seoul",          @"South Korea",     @"Asia/Seoul",             @37.5665,  @126.9780],
        @[@"Tokyo",          @"Japan",           @"Asia/Tokyo",             @35.6762,  @139.6503],
        @[@"Osaka",          @"Japan",           @"Asia/Tokyo",             @34.6937,  @135.5023],
        @[@"Perth",          @"Australia",       @"Australia/Perth",        @(-31.9505),@115.8605],
        @[@"Adelaide",       @"Australia",       @"Australia/Adelaide",     @(-34.9285),@138.6007],
        @[@"Sydney",         @"Australia",       @"Australia/Sydney",       @(-33.8688),@151.2093],
        @[@"Melbourne",      @"Australia",       @"Australia/Melbourne",    @(-37.8136),@144.9631],
        @[@"Brisbane",       @"Australia",       @"Australia/Brisbane",     @(-27.4698),@153.0251],
        @[@"Auckland",       @"New Zealand",     @"Pacific/Auckland",       @(-36.8485),@174.7633],
        @[@"Honolulu",       @"United States",   @"Pacific/Honolulu",       @21.3069,  @(-157.8583)],
        @[@"Anchorage",      @"United States",   @"America/Anchorage",      @61.2181,  @(-149.9003)],
        @[@"Reykjavik",      @"Iceland",         @"Atlantic/Reykjavik",     @64.1466,  @(-21.9426)],
    ];
}

@end
