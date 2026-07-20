//
//  AddCityViewController.h
//  MondaineOC
//
//  “添加城市”表单（以 sheet 呈现）：搜索城市库并选择加入世界时钟。
//

#import <Cocoa/Cocoa.h>
@class WCCity;

NS_ASSUME_NONNULL_BEGIN

@interface AddCityViewController : NSViewController

/// 用户确认选择某城市后回调（在主线程）。参数为库中城市的副本。
@property (nonatomic, copy, nullable) void (^onSelectCity)(WCCity *city);

@end

NS_ASSUME_NONNULL_END
