//
//  WCClockStripView.h
//  MondaineOC
//
//  顶部横向城市时钟区：分页排列 WCClockCell，横向翻页。
//  每页城市数依宽度自适应（每单元 ≈170pt，贴近原版横屏 6/页）。
//

#import <Cocoa/Cocoa.h>
@class WCCity;

NS_ASSUME_NONNULL_BEGIN

@interface WCClockStripView : NSView
@property (nonatomic, copy) NSArray<WCCity *> *cities;
/// 页数/当前页变化回调（用于外部 page control）。
@property (nonatomic, copy, nullable) void (^onPagingChanged)(NSInteger currentPage, NSInteger totalPages);
/// 点击真实城市槽位（附带被点单元视图，用于从其位置放大进入全屏）。
@property (nonatomic, copy, nullable) void (^onSelectCity)(WCCity *city, NSView *sourceCell);
/// 点击 Add 占位槽位。
@property (nonatomic, copy, nullable) void (^onAddTapped)(void);
- (void)reloadCities:(NSArray<WCCity *> *)cities;
- (void)refreshWithDate:(NSDate *)date;
- (void)scrollToPage:(NSInteger)page animated:(BOOL)animated;
@end

NS_ASSUME_NONNULL_END
