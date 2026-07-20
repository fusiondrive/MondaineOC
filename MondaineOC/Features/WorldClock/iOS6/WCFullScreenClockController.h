//
//  WCFullScreenClockController.h
//  MondaineOC
//
//  点击真实城市槽位后进入的全屏单城市时钟：复用现有大尺寸 ClockView + stop2go 动画，
//  注入对应 WCCity（时间/昼夜/天气）。顶部 Back 返回，主页面在其后保持不变。
//

#import <Cocoa/Cocoa.h>
@class WCCity;

NS_ASSUME_NONNULL_BEGIN

@interface WCFullScreenClockController : NSViewController
- (instancetype)initWithCity:(WCCity *)city;
/// 实时缩放或 controller 交换时窗口 backing store 使用的同步底色。
@property (nonatomic, strong, readonly) NSColor *resizeBackingColor;
/// 点击返回箭头时回调（外部据此把 window.contentViewController 切回主页面）。
@property (nonatomic, copy, nullable) void (^onBack)(void);
@end

NS_ASSUME_NONNULL_END
