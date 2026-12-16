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
/// Glass 外壳：整页为纯色底（夜间 = 主页底色，白天 = 冷浅灰），不再贴 fs_bg 纹理底图。
@property (nonatomic, readonly) BOOL usesSolidBackdrop;
/// 转场取快照前置 YES：暂时不画底色（快照只含表盘/文字），底色由转场单独整窗淡入淡出。
@property (nonatomic, assign) BOOL backdropHidden;
/// 转场快照前传入转场结束时刻：快照里的秒针画在该时刻的角度（结束接管时无跳变）；快照后传 nil 复位。
- (void)setSecondHandSnapshotDate:(nullable NSDate *)date;
@end

NS_ASSUME_NONNULL_END
