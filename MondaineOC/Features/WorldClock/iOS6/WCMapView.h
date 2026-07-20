//
//  WCMapView.h
//  MondaineOC
//
//  World Clock 中部世界地图：贴原版 wc_map 资源，按经纬度放置城市标记
//  （当地时间 / 城市名 / 温度）。第一轮为静态布局，暂不做标记避让。
//

#import <Cocoa/Cocoa.h>
@class WCCity;

NS_ASSUME_NONNULL_BEGIN

@interface WCMapView : NSView
@property (nonatomic, copy) NSArray<WCCity *> *cities;
- (void)reloadCities:(NSArray<WCCity *> *)cities;
- (void)refreshWithDate:(NSDate *)date;
@end

NS_ASSUME_NONNULL_END
