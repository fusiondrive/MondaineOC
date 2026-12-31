//
//  WCWorldClockFaceView.h
//  MondaineOC
//
//  World Clock 顶部专用小表盘（**独立于全屏 ClockView，不缩放全屏时钟**）。
//  用原版 iOS 6 资源 ClockElegantUnnumbered137（wcf_face/hour/minute/second/center）在目标尺寸直接绘制。
//  stop2go 走时，时序与全屏 ClockView 相同（见 WCTimeService.h）。按城市时区 + 当地昼夜切换白/黑表盘。
//

#import <Cocoa/Cocoa.h>
@class WCCity;

NS_ASSUME_NONNULL_BEGIN

@interface WCWorldClockFaceView : NSView
@property (nonatomic, strong, nullable) WCCity *city;
- (void)updateForDate:(NSDate *)date;   // 由外部（时间源）驱动
@end

NS_ASSUME_NONNULL_END
