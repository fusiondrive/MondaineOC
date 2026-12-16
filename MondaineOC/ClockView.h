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

/// 纯色底用的扁平文字：去掉 iOS 6 浮雕投影（白天白色高光 / 夜间黑色投影），文字颜色按纯色底重调。
/// 默认 NO（原版纹理底保持浮雕字）。
@property (nonatomic, assign) BOOL flatTextStyle;

/// 转场快照用：秒针扫掠是渲染服务器动画，模型值恒为 0°，快照（渲染模型树）会画出“停在 12 点”的秒针。
/// 传入日期：把秒针模型角度临时设为该时刻的 stop2go 角度（不影响屏幕上运行中的动画）；传 nil 复位。
- (void)setSecondHandSnapshotDate:(nullable NSDate *)date;

@end

NS_ASSUME_NONNULL_END
