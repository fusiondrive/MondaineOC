//
//  ClockView.h
//  MondaineOC
//
//  Created by Steve on 2025/6/29.
//

#import <Cocoa/Cocoa.h>

@class WCCity;

NS_ASSUME_NONNULL_BEGIN

/// 表盘昼夜来源。
typedef NS_ENUM(NSInteger, WCClockDayNightMode) {
    /// 跟随系统深色模式（**默认，保持现有单钟视觉行为不变**）。
    WCClockDayNightModeSystemAppearance = 0,
    /// 按城市本地日出日落计算（World Clock 详情表盘使用），与系统外观解耦。
    WCClockDayNightModeCity = 1,
};

/**
 * @class ClockView
 * @brief A custom view that animates a Swiss National Railway clock with a "stop-to-go" feature.
 *
 * 渲染引擎已参数化：接受一个「地点上下文」(city)，并由全局共享时间源
 * (WCTimeService) 驱动，而不再自带 Timer / 定位 / 天气。
 * stop2go 铁路钟动画行为保持不变。
 */
@interface ClockView : NSView

/// 地点上下文。为 nil 时回退到当前位置城市（WCCityStore），
/// 从而保持原单钟（本地时间 + 天气）的行为。
@property (nonatomic, strong, nullable) WCCity *city;

/// 昼夜来源，默认跟随系统外观。
@property (nonatomic, assign) WCClockDayNightMode dayNightMode;

/// 隐藏整窗背景层（嵌入到 World Clock 单元格时使用，让表盘落在单元噪底上）。
@property (nonatomic, assign) BOOL hidesBackground;

@end

NS_ASSUME_NONNULL_END
