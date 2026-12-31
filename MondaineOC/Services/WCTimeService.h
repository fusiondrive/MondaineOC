//
//  WCTimeService.h
//  MondaineOC
//
//  全局唯一的共享时间源。
//  设计目标（第一阶段 World Clock 要求）：
//    - 每秒产生一次统一的“当前绝对时间”并广播；
//    - 所有城市根据各自 NSTimeZone 从这个绝对时间派生本地时间；
//    - 绝不给每个城市创建独立高频 Timer；
//    - 绝不靠 Timer 累加时间——每次都读取 [NSDate date]；
//    - App 隐藏（进入后台）时暂停心跳，重新可见时立即重算并广播一次。
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// stop2go 时序，全屏 ClockView 与首页小表盘共用（macOS 小组件的 Stop2Go 数值相同）：
/// 0–58.5s 秒针走一圈并停在 12 点；59.5s 分针单独走一格，0.25s 走完；两针同停 0.25s；整分秒针再出发。
static const NSTimeInterval kWCSecondSweep = 58.5;
static const NSTimeInterval kWCMinuteLead  = 0.5;
static const NSTimeInterval kWCMinuteStep  = 0.25;

/// 每秒广播一次。object = WCTimeService 单例；
/// userInfo[WCTimeServiceTickDateKey] = 本次统一的 NSDate。
extern NSString * const WCTimeServiceTickNotification;
extern NSString * const WCTimeServiceTickDateKey;

@interface WCTimeService : NSObject

+ (instancetype)sharedService;
- (instancetype)init NS_UNAVAILABLE;

/// 最近一次心跳的绝对时间（订阅者也可主动读取，用于首次布局）。
- (NSDate *)currentDate;

/// 启动心跳（幂等）。单例创建时自动调用。
- (void)start;

/// 停止心跳。
- (void)stop;

@end

NS_ASSUME_NONNULL_END
