//
//  WorldClockRowView.h
//  MondaineOC
//
//  World Clock 列表行视图。低成本数字时钟：每秒只更新文字，不跑高帧率动画。
//  展示：城市名 / 当地数字时间 / Today·Yesterday·Tomorrow + 时差 / 昼夜 / 天气摘要。
//

#import <Cocoa/Cocoa.h>
@class WCCity;

NS_ASSUME_NONNULL_BEGIN

@interface WorldClockRowView : NSTableCellView

@property (nonatomic, strong, nullable) WCCity *city;

/// 用给定绝对时间刷新本行所有随时间变化的文字。
- (void)refreshWithDate:(NSDate *)date;

@end

NS_ASSUME_NONNULL_END
