//
//  WCEditPopover.h
//  MondaineOC
//
//  Edit 弹出面板：从 Edit 按钮下方弹出的自定义 popover（非全屏 sheet）。
//  背景用原版 _UIPopoverViewBlackBackgroundArrowUp；行含红删除(ui_delete)+城市名+排序把手(ui_grabber)；
//  底部天气来源占位 + °F/°C 分段(ui_seg_*)。覆盖主页面，主页面布局不变。
//

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@interface WCEditPopover : NSObject
@property (nonatomic, weak) NSView *anchorView;                 ///< Edit 按钮
@property (nonatomic, copy, nullable) void (^onRequestDismiss)(void);
@property (nonatomic, copy, nullable) void (^onAddCity)(void);
- (void)presentOverViewController:(NSViewController *)vc;
- (void)positionBelowAnchorInWindow;
- (void)reloadCities;
- (void)dismiss;
@end

NS_ASSUME_NONNULL_END
