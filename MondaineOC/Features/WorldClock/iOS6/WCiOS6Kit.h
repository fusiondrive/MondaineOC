//
//  WCiOS6Kit.h
//  MondaineOC
//
//  iOS 6 World Clock 复刻用的共享 UI 基元。
//  全部皮肤来自项目内提取的原版资源（Assets.xcassets 中 wc_* / ui_* imageset），
//  通过 CALayer.contents + contentsCenter 做九宫格拉伸，**不手绘任何渐变/边框/阴影**。
//

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// 一个图层承载的图片视图，支持九宫格（capInsets 以资源自身 point 计）。
@interface WCLayerView : NSView
@property (nonatomic, copy, nullable) NSString *assetName;
@property (nonatomic, assign) NSEdgeInsets capInsets;   ///< 设置后按九宫格拉伸
@property (nonatomic, assign) BOOL flipVertically;      ///< 用于把顶部栏资源翻转做底部栏
- (instancetype)initWithAsset:(nullable NSString *)name capInsets:(NSEdgeInsets)insets;
@end

/// 导航栏按钮（Edit / Done），贴 ui_edit_button / ui_done_button 九宫格皮肤。
@interface WCBarButton : NSControl
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *normalAsset;
@property (nonatomic, copy) NSString *pressedAsset;
- (instancetype)initWithTitle:(NSString *)title normalAsset:(NSString *)n pressedAsset:(NSString *)p;
@end

/// 底部四段选单（World Clock / Alarm / Stopwatch / Timer），贴 wc_tab_* 皮肤。
@class ClockSegmentedControl;
@protocol ClockSegmentedControlDelegate <NSObject>
- (void)clockSegmentedControl:(ClockSegmentedControl *)control didSelectIndex:(NSInteger)index;
@end

@interface ClockSegmentedControl : NSView
@property (nonatomic, copy) NSArray<NSString *> *titles;
@property (nonatomic, assign) NSInteger selectedIndex;
@property (nonatomic, weak) id<ClockSegmentedControlDelegate> delegate;
@end

/// 页码圆点，贴 wc_page_white(_current) 皮肤。
@interface WCPageControl : NSView
@property (nonatomic, assign) NSInteger numberOfPages;
@property (nonatomic, assign) NSInteger currentPage;
@end

NS_ASSUME_NONNULL_END
