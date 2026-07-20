//
//  ClockPadTabBarController.m
//  MondaineOC
//
//  从零重建：四页容器 + 底部原版 ClockSegmentedControl。本轮 World Clock 有内容，
//  其余三段为静态占位（无实际功能）。尺寸取自 WCWorldClockMetrics。
//

#import "ClockPadTabBarController.h"
#import "WCWorldClockMetrics.h"
#import "WCiOS6Kit.h"
#import "WorldClockPadViewController.h"

@interface WCPlaceholderViewController : NSViewController
@property (nonatomic, copy) NSString *name;
@end
@implementation WCPlaceholderViewController
- (void)loadView { self.view = [[NSView alloc] initWithFrame:NSMakeRect(0,0,600,400)]; self.view.wantsLayer = YES; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.layer.backgroundColor = [NSColor colorWithWhite:0.22 alpha:1.0].CGColor;
    NSTextField *l = [NSTextField labelWithString:[NSString stringWithFormat:@"%@\n(coming soon)", self.name ?: @""]];
    l.alignment = NSTextAlignmentCenter; l.maximumNumberOfLines = 2;
    l.font = [NSFont systemFontOfSize:22 weight:NSFontWeightLight];
    l.textColor = [NSColor colorWithWhite:0.75 alpha:1.0];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:l];
    [NSLayoutConstraint activateConstraints:@[
        [l.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [l.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor]]];
}
@end

@interface WCTabRootView : NSView @end
@implementation WCTabRootView - (BOOL)isFlipped { return YES; } @end

@interface ClockPadTabBarController () <ClockSegmentedControlDelegate>
@property (nonatomic, strong) NSView *contentContainer;
@property (nonatomic, strong) WCLayerView *tabBarBG;
@property (nonatomic, strong) ClockSegmentedControl *segmented;
@property (nonatomic, strong) NSArray<NSViewController *> *pages;
@property (nonatomic, assign) NSInteger selectedIndex;
@end

@implementation ClockPadTabBarController

- (void)loadView { self.view = [[WCTabRootView alloc] initWithFrame:NSMakeRect(0,0,1024,768)]; }

- (void)viewDidLoad {
    [super viewDidLoad];

    self.contentContainer = [[NSView alloc] initWithFrame:NSZeroRect];
    self.contentContainer.wantsLayer = YES;
    [self.view addSubview:self.contentContainer];

    self.tabBarBG = [[WCLayerView alloc] initWithAsset:@"wc_nav_bg" capInsets:NSEdgeInsetsMake(0, kWCNavBgCap, 0, kWCNavBgCap)];
    self.tabBarBG.flipVertically = YES;
    [self.view addSubview:self.tabBarBG];

    self.segmented = [[ClockSegmentedControl alloc] initWithFrame:NSZeroRect];
    self.segmented.titles = @[@"World Clock", @"Alarm", @"Stopwatch", @"Timer"];
    self.segmented.selectedIndex = 0;
    self.segmented.delegate = self;
    [self.view addSubview:self.segmented];

    WorldClockPadViewController *wc = [[WorldClockPadViewController alloc] init];
    WCPlaceholderViewController *alarm = [WCPlaceholderViewController new]; alarm.name = @"Alarm";
    WCPlaceholderViewController *sw = [WCPlaceholderViewController new]; sw.name = @"Stopwatch";
    WCPlaceholderViewController *timer = [WCPlaceholderViewController new]; timer.name = @"Timer";
    self.pages = @[wc, alarm, sw, timer];
    [self selectIndex:0];

    self.view.postsFrameChangedNotifications = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(viewDidLayout)
                                                 name:NSViewFrameDidChangeNotification object:self.view];
    [self viewDidLayout];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)selectIndex:(NSInteger)index {
    NSViewController *cur = (self.selectedIndex < (NSInteger)self.pages.count) ? self.pages[self.selectedIndex] : nil;
    if (cur.isViewLoaded) [cur.view removeFromSuperview];
    self.selectedIndex = index;
    NSViewController *next = self.pages[index];
    next.view.frame = self.contentContainer.bounds;
    next.view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self.contentContainer addSubview:next.view];
    self.segmented.selectedIndex = index;
}

- (void)clockSegmentedControl:(ClockSegmentedControl *)control didSelectIndex:(NSInteger)index { [self selectIndex:index]; }

- (void)viewDidLayout {
    [super viewDidLayout];
    CGFloat w = self.view.bounds.size.width, h = self.view.bounds.size.height;
    CGFloat contentH = MAX(0, h - kWCTabBarHeight);
    self.contentContainer.frame = CGRectMake(0, 0, w, contentH);
    for (NSViewController *vc in self.pages)
        if (vc.isViewLoaded && vc.view.superview == self.contentContainer) vc.view.frame = self.contentContainer.bounds;
    self.tabBarBG.frame = CGRectMake(0, contentH, w, kWCTabBarHeight);
    CGFloat segW = MIN(kWCSegmentMaxWidth, MAX(kWCSegmentMinWidth, w * kWCSegmentWidthRatio));
    self.segmented.frame = CGRectMake((w - segW)/2.0, contentH + (kWCTabBarHeight - kWCSegmentHeight)/2.0, segW, kWCSegmentHeight);
}

@end
