//
//  WCClockCell.h
//  MondaineOC
//
//  顶部时钟区的单个槽位。两种形态：
//   - 真实城市：AM/PM + 小号模拟表盘(复用 ClockView) + 城市名 + Today/Tomorrow；点击进入全屏。
//   - Add 占位：原版 add_clock 灰色空表盘(+) + "Add"；点击进入添加城市。
//  背景使用原版 wc_cell_noise；右侧竖分隔线。
//

#import <Cocoa/Cocoa.h>
@class WCCity;

NS_ASSUME_NONNULL_BEGIN

@interface WCClockCell : NSView
@property (nonatomic, strong, nullable) WCCity *city;   ///< 设为 nil 且 addSlot=YES 即 Add 占位
@property (nonatomic, assign) BOOL addSlot;
@property (nonatomic, assign) BOOL showsRightDivider;
@property (nonatomic, copy, nullable) void (^onTap)(void);
- (void)refreshWithDate:(NSDate *)date;         // 每秒：数字文字/城市/昼夜
- (void)updateFaceForDate:(NSDate *)date;       // 每帧：小表盘指针连续走时

/// 全屏放大转场的起点：Glass 为圆角玻璃卡片，原版为整个单元。
@property (nonatomic, readonly) NSView *zoomCardView;
/// 卡片里的小表盘（大表盘对齐用）。
@property (nonatomic, readonly) NSView *zoomFaceView;
/// 起点圆角：Glass 为卡片圆角，原版为 0。
@property (nonatomic, readonly) CGFloat zoomCornerRadius;
@end

NS_ASSUME_NONNULL_END
