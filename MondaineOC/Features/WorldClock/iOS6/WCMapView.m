//
//  WCMapView.m
//  MondaineOC
//
//  World Clock 世界地图。标注为**纯文字块自由排版**（对照原版参考图）：无白点、无圆圈、无引导线；
//  经纬度只决定文字块首选大致区域，最终位置由碰撞避让确定，移动后也不画回连线。
//  整体压暗 + 左右暗角。任意相邻城市都参与避让（无 hardcode 坐标）。
//

#import "WCMapView.h"
#import "WCWorldClockMetrics.h"
#import "WCiOS6Kit.h"
#import "WCCity.h"
#import "WCWeatherService.h"
#import <QuartzCore/QuartzCore.h>

@interface WCMapMarker : NSObject
@property (nonatomic, strong) WCCity *city;
@property (nonatomic, strong) CATextLayer *timeLayer;   // 第一行：时间
@property (nonatomic, strong) CATextLayer *cityLayer;   // 第二行：城市名（视觉主体）
@property (nonatomic, strong) CATextLayer *tempLayer;   // 第三行：温度（更浅）
@property (nonatomic, strong) NSDateFormatter *fmt;
@end
@implementation WCMapMarker @end

@interface WCMapView ()
@property (nonatomic, strong) WCLayerView *mapImage;
@property (nonatomic, strong) CALayer *dimLayer;
@property (nonatomic, strong) CAGradientLayer *vignetteL, *vignetteR;
@property (nonatomic, strong) NSMutableArray<WCMapMarker *> *markers;
@end

@implementation WCMapView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        self.layer.backgroundColor = kWCColorMapBase.CGColor;
        _markers = [NSMutableArray array];

        _mapImage = [[WCLayerView alloc] initWithAsset:@"wc_map_l" capInsets:NSEdgeInsetsZero];
        _mapImage.layer.contentsGravity = kCAGravityResizeAspect;
        [self addSubview:_mapImage];

        _dimLayer = [CALayer layer];
        _dimLayer.backgroundColor = [NSColor colorWithWhite:0.0 alpha:kWCMapDimAlpha].CGColor;
        [self.layer addSublayer:_dimLayer];

        _vignetteL = [CAGradientLayer layer];
        _vignetteL.startPoint = CGPointMake(0, 0.5); _vignetteL.endPoint = CGPointMake(1, 0.5);
        _vignetteL.colors = @[(id)[NSColor colorWithWhite:0 alpha:kWCMapVignetteAlpha].CGColor,
                              (id)[NSColor colorWithWhite:0 alpha:0].CGColor];
        [self.layer addSublayer:_vignetteL];
        _vignetteR = [CAGradientLayer layer];
        _vignetteR.startPoint = CGPointMake(1, 0.5); _vignetteR.endPoint = CGPointMake(0, 0.5);
        _vignetteR.colors = _vignetteL.colors;
        [self.layer addSublayer:_vignetteR];
    }
    return self;
}

- (BOOL)isFlipped { return YES; }

- (void)setCities:(NSArray<WCCity *> *)cities { [self reloadCities:cities]; }

- (void)reloadCities:(NSArray<WCCity *> *)cities {
    _cities = [cities copy];
    for (WCMapMarker *m in self.markers) {
        [m.timeLayer removeFromSuperlayer]; [m.cityLayer removeFromSuperlayer]; [m.tempLayer removeFromSuperlayer];
    }
    [self.markers removeAllObjects];
    CGFloat scale = [[NSScreen mainScreen] backingScaleFactor] ?: 2.0;
    for (WCCity *city in _cities) {
        if (![city hasValidCoordinate]) continue;
        WCMapMarker *m = [WCMapMarker new];
        m.city = city;
        m.fmt = [[NSDateFormatter alloc] init];
        m.fmt.dateStyle = NSDateFormatterNoStyle; m.fmt.timeStyle = NSDateFormatterShortStyle;
        m.timeLayer = [self text:kWCMapMarkerTimeSize bold:NO color:kWCColorMapText scale:scale];
        m.cityLayer = [self text:kWCMapMarkerCitySize bold:YES color:kWCColorMapText scale:scale];
        m.tempLayer = [self text:kWCMapMarkerTempSize bold:NO color:kWCColorMapWeather scale:scale];
        [self.layer addSublayer:m.timeLayer];
        [self.layer addSublayer:m.cityLayer];
        [self.layer addSublayer:m.tempLayer];
        [self.markers addObject:m];
    }
    [self setNeedsLayout:YES];
}

- (CATextLayer *)text:(CGFloat)size bold:(BOOL)bold color:(NSColor *)c scale:(CGFloat)scale {
    CATextLayer *t = [CATextLayer layer];
    t.alignmentMode = kCAAlignmentLeft; t.contentsScale = scale;
    NSFont *f = WCHelv(size, bold);
    t.font = (__bridge CFTypeRef)f; t.fontSize = size;
    t.foregroundColor = c.CGColor;
    t.shadowColor = [NSColor blackColor].CGColor; t.shadowOpacity = 0.5;   // 很轻的深色阴影保证可读
    t.shadowOffset = CGSizeMake(0, 1); t.shadowRadius = 1.0;
    return t;
}

- (void)refreshWithDate:(NSDate *)date {
    for (WCMapMarker *m in self.markers) {
        m.fmt.timeZone = m.city.timeZone;
        m.timeLayer.string = [m.fmt stringFromDate:date];
        m.cityLayer.string = m.city.displayName;
        NSString *t = [[WCWeatherService sharedService] cachedTemperatureTextForCity:m.city];
        m.tempLayer.string = t.length ? t : @"--°";
    }
}

#pragma mark - 自由排版 + 碰撞避让（无点/无线）

- (CGFloat)collisionWidthForMarker:(WCMapMarker *)m {
    NSString *time = [m.timeLayer.string isKindOfClass:NSString.class] ? m.timeLayer.string : nil;
    if (!time.length) {
        m.fmt.timeZone = m.city.timeZone;
        time = [m.fmt stringFromDate:[NSDate date]];
    }
    NSString *city = m.city.displayName ?: @"";
    NSString *temp = [m.tempLayer.string isKindOfClass:NSString.class] ? m.tempLayer.string : @"--°";
    CGFloat timeW = [time sizeWithAttributes:@{NSFontAttributeName: WCHelv(kWCMapMarkerTimeSize, NO)}].width;
    CGFloat cityW = [city sizeWithAttributes:@{NSFontAttributeName: WCHelv(kWCMapMarkerCitySize, YES)}].width;
    CGFloat tempW = [temp sizeWithAttributes:@{NSFontAttributeName: WCHelv(kWCMapMarkerTempSize, NO)}].width;
    CGFloat measured = ceil(MAX(timeW, MAX(cityW, tempW))) + kWCMapCollisionTextGutter;
    return MIN(kWCMapMarkerWidth, MAX(kWCMapCollisionMinWidth, measured));
}

- (CGFloat)scoreForRect:(CGRect)r base:(CGPoint)base width:(CGFloat)w height:(CGFloat)h {
    CGFloat dx = r.origin.x - base.x, dy = r.origin.y - base.y;
    // 空间优先级：同一水平线 > 向下错开 > 向上错开。
    // 位移仍是软评分，所以边界和零重叠约束仍然有效。
    CGFloat verticalWeight = (dy < 0.0) ? kWCMapUpWeight : kWCMapDownWeight;
    CGFloat score = kWCMapHorizontalWeight * dx * dx + verticalWeight * dy * dy;
    CGFloat excessX = MAX(0.0, fabs(dx) - kWCMapSoftMaxDX);
    CGFloat excessY = MAX(0.0, fabs(dy) - kWCMapSoftMaxDY);
    score += kWCMapExcessPenalty * (excessX * excessX + excessY * excessY);
    // 边缘只是软约束：同距离时优先留在地图内部，不强行推远。
    CGFloat edge = MIN(MIN(CGRectGetMinX(r), w - CGRectGetMaxX(r)),
                       MIN(CGRectGetMinY(r), h - CGRectGetMaxY(r)));
    if (edge < 12.0) score += (12.0 - edge) * (12.0 - edge) * 2.0;
    return score;
}

- (BOOL)rect:(CGRect)r isFreeIn:(NSArray<NSValue *> *)placed {
    CGRect padded = CGRectInset(r, -kWCMapCollisionPadX, -kWCMapCollisionPadY);
    for (NSValue *v in placed) if (CGRectIntersectsRect(padded, v.rectValue)) return NO;
    return YES;
}

- (NSDictionary<NSString *, NSValue *> *)layoutForOrder:(NSArray<WCMapMarker *> *)order
                                                       inW:(CGFloat)w height:(CGFloat)h
                                                     block:(CGSize)size total:(CGFloat *)total {
    NSMutableDictionary<NSString *, NSValue *> *frames = [NSMutableDictionary dictionary];
    NSMutableArray<NSValue *> *placed = [NSMutableArray array];
    CGFloat sum = 0.0;
    for (WCMapMarker *m in order) {
        CGSize markerSize = CGSizeMake([self collisionWidthForMarker:m], size.height);
        CGFloat px = (CGFloat)((m.city.longitude + 180.0) / 360.0) * w;
        CGFloat py = (CGFloat)((90.0 - m.city.latitude) / 180.0) * h;
        // 投影锚点仍按固定文本层宽度计算，仅碰撞矩形收紧到实际文字。
        CGPoint base = CGPointMake(px - size.width * 0.14, py - size.height / 2.0);
        CGRect chosen = CGRectZero; CGFloat best = CGFLOAT_MAX;

        // 生成有限半径内的全部合法候选，再评分；不在第一个合法点停止。
        for (NSInteger dx = -kWCMapMaxSearchRing; dx <= kWCMapMaxSearchRing; dx++) {
            for (NSInteger dy = -kWCMapMaxSearchRing; dy <= kWCMapMaxSearchRing; dy++) {
                CGRect r = CGRectMake(base.x + dx * kWCMapCandStepX,
                                      base.y + dy * kWCMapCandStepY, markerSize.width, markerSize.height);
                if (r.origin.x < 4 || CGRectGetMaxX(r) > w - 4 ||
                    r.origin.y < 4 || CGRectGetMaxY(r) > h - 4 || ![self rect:r isFreeIn:placed]) continue;
                CGFloat score = [self scoreForRect:r base:base width:w height:h];
                if (score < best) { best = score; chosen = r; }
            }
        }
        if (best == CGFLOAT_MAX) {
            chosen = [self scanForFreeRect:markerSize near:base inW:w h:h placed:placed];
            best = [self scoreForRect:chosen base:base width:w height:h];
        }
        frames[m.city.cityID] = [NSValue valueWithRect:chosen];
        [placed addObject:[NSValue valueWithRect:CGRectInset(chosen, -kWCMapCollisionPadX, -kWCMapCollisionPadY)]];
        sum += best;
    }
    if (total) *total = sum;
    return frames;
}

- (void)layout {
    [super layout];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    self.mapImage.frame = self.bounds;
    self.dimLayer.frame = self.bounds;
    CGFloat vw = w * 0.28;
    self.vignetteL.frame = CGRectMake(0, 0, vw, h);
    self.vignetteR.frame = CGRectMake(w - vw, 0, vw, h);

    CGFloat lineH = kWCMapMarkerLineH, bw = kWCMapMarkerWidth, bh = 3 * lineH;
    NSArray<WCMapMarker *> *byID = [self.markers sortedArrayUsingComparator:^NSComparisonResult(WCMapMarker *a, WCMapMarker *b) {
        return [a.city.cityID compare:b.city.cityID];
    }];
    NSArray *reverse = [[byID reverseObjectEnumerator] allObjects];
    NSArray *byLat = [self.markers sortedArrayUsingComparator:^NSComparisonResult(WCMapMarker *a, WCMapMarker *b) {
        if (a.city.latitude != b.city.latitude) return a.city.latitude > b.city.latitude ? NSOrderedAscending : NSOrderedDescending;
        return [a.city.cityID compare:b.city.cityID];
    }];
    NSArray *byLon = [self.markers sortedArrayUsingComparator:^NSComparisonResult(WCMapMarker *a, WCMapMarker *b) {
        if (a.city.longitude != b.city.longitude) return a.city.longitude < b.city.longitude ? NSOrderedAscending : NSOrderedDescending;
        return [a.city.cityID compare:b.city.cityID];
    }];
    NSDictionary *bestFrames = nil; CGFloat bestTotal = CGFLOAT_MAX;
    for (NSArray *order in @[byID, reverse, byLat, byLon]) {
        CGFloat total = 0;
        NSDictionary *frames = [self layoutForOrder:order inW:w height:h block:CGSizeMake(bw, bh) total:&total];
        if (total < bestTotal) { bestTotal = total; bestFrames = frames; }
    }

    NSMutableArray<NSValue *> *placed = [NSMutableArray array];
    for (WCMapMarker *m in self.markers) {
        CGRect chosen = [bestFrames[m.city.cityID] rectValue];
        [placed addObject:[NSValue valueWithRect:CGRectInset(chosen, -kWCMapCollisionPadX, -kWCMapCollisionPadY)]];

        m.timeLayer.frame = CGRectMake(chosen.origin.x, chosen.origin.y, bw, lineH);
        m.cityLayer.frame = CGRectMake(chosen.origin.x, chosen.origin.y + lineH, bw, lineH + 1);
        m.tempLayer.frame = CGRectMake(chosen.origin.x, chosen.origin.y + 2 * lineH + 1, bw, lineH);
    }

#if DEBUG
    // 最终全量校验：任意两块（含 padding）不得相交
    for (NSInteger i = 0; i < (NSInteger)placed.count; i++)
        for (NSInteger j = i+1; j < (NSInteger)placed.count; j++)
            if (CGRectIntersectsRect(placed[i].rectValue, placed[j].rectValue))
                NSLog(@"[WCMapView] overlap between markers %ld,%ld", (long)i, (long)j);
#endif
}

/// 确定性网格扫描：在地图内找一个与已放置块（含 padding）不相交、且离首选点最近的位置。
- (CGRect)scanForFreeRect:(CGSize)size near:(CGPoint)base inW:(CGFloat)w h:(CGFloat)h placed:(NSArray<NSValue *> *)placed {
    CGFloat stepX = kWCMapCandStepX, stepY = kWCMapCandStepY;
    NSMutableArray<NSValue *> *cells = [NSMutableArray array];
    for (CGFloat x = 4; x + size.width <= w - 4; x += stepX)
        for (CGFloat y = 4; y + size.height <= h - 4; y += stepY)
            [cells addObject:[NSValue valueWithRect:CGRectMake(x, y, size.width, size.height)]];
    [cells sortUsingComparator:^NSComparisonResult(NSValue *a, NSValue *b) {
        CGRect ra = a.rectValue, rb = b.rectValue;
        double da = [self scoreForRect:ra base:base width:w height:h];
        double db = [self scoreForRect:rb base:base width:w height:h];
        return da < db ? NSOrderedAscending : (da > db ? NSOrderedDescending : NSOrderedSame);
    }];
    for (NSValue *v in cells) {
        CGRect r = v.rectValue;
        if ([self rect:r isFreeIn:placed]) return r;
    }
    return CGRectMake(MIN(MAX(4, base.x), w - size.width - 4), MIN(MAX(4, base.y), h - size.height - 4), size.width, size.height);
}

@end
