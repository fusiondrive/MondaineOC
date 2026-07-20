//
//  WorldClockPadViewController.m
//  MondaineOC
//
//  从零重建的 World Clock 主页（对照 IMG_0005/0008）：
//    导航栏(Edit 静态 + 居中标题) + 顶部横向城市时钟条 + page control + 世界地图。
//  本轮只做视觉结构 + 最基础导航：点击“真实城市”进入冻结的全屏时钟；Edit/Add/选单/地图为静态。
//  所有尺寸取自 WCWorldClockMetrics。ClockView/服务/全屏页均冻结，仅组合接入。
//

#import "WorldClockPadViewController.h"
#import "WCWorldClockMetrics.h"
#import "WCiOS6Kit.h"
#import "WCMotion.h"
#import "WCClockStripView.h"
#import "WCMapView.h"
#import "WCFullScreenClockController.h"
#import "WCEditPopover.h"
#import "AddCityViewController.h"
#import "WCCity.h"
#import "WCCityStore.h"
#import "WCTimeService.h"
#import "WCWeatherService.h"

@interface WCPadRootView : NSView @end
@implementation WCPadRootView - (BOOL)isFlipped { return YES; } @end

@interface WorldClockPadViewController ()
@property (nonatomic, strong) WCLayerView *navBar;
@property (nonatomic, strong) NSView *navSeparator;      // 导航栏底部深灰分隔线
@property (nonatomic, strong) WCBarButton *editButton;   // Edit/Done：弹出编辑面板
@property (nonatomic, strong) NSTextField *titleLabel;
@property (nonatomic, strong) WCClockStripView *strip;
@property (nonatomic, strong) WCPageControl *pageControl;
@property (nonatomic, strong) WCMapView *map;
@property (nonatomic, strong) WCFullScreenClockController *fullScreen;
@property (nonatomic, strong) WCEditPopover *editPopover;
@end

@implementation WorldClockPadViewController

- (void)loadView { self.view = [[WCPadRootView alloc] initWithFrame:NSMakeRect(0,0,1024,724)]; }

- (void)viewDidLoad {
    [super viewDidLoad];

    // 导航栏（原版 navigation_bg 九宫格金属底）
    self.navBar = [[WCLayerView alloc] initWithAsset:@"wc_nav_bg" capInsets:NSEdgeInsetsMake(0, kWCNavBgCap, 0, kWCNavBgCap)];
    [self.view addSubview:self.navBar];
    // 底部深灰分隔线（iOS6 导航栏特征）
    self.navSeparator = [[NSView alloc] initWithFrame:NSZeroRect];
    self.navSeparator.wantsLayer = YES;
    self.navSeparator.layer.backgroundColor = kWCColorNavSeparator.CGColor;
    [self.view addSubview:self.navSeparator];

    // Edit：原版银色按钮，点击弹出编辑面板（删除/排序）。
    self.editButton = [[WCBarButton alloc] initWithTitle:@"Edit" normalAsset:@"ui_edit_silver" pressedAsset:@"ui_edit_silver_pressed"];
    self.editButton.target = self; self.editButton.action = @selector(toggleEdit:);
    [self.navBar addSubview:self.editButton];

    self.titleLabel = [NSTextField labelWithString:@"World Clock"];
    self.titleLabel.font = WCHelv(kWCNavTitleFontSize, YES);
    self.titleLabel.textColor = kWCColorNavTitle;
    self.titleLabel.alignment = NSTextAlignmentCenter;
    [self.navBar addSubview:self.titleLabel];

    self.strip = [[WCClockStripView alloc] initWithFrame:NSZeroRect];
    [self.view addSubview:self.strip];
    self.pageControl = [[WCPageControl alloc] initWithFrame:NSZeroRect];
    [self.view addSubview:self.pageControl];
    self.map = [[WCMapView alloc] initWithFrame:NSZeroRect];
    [self.view addSubview:self.map];

    __weak typeof(self) weakSelf = self;
    self.strip.onPagingChanged = ^(NSInteger cur, NSInteger total) {
        weakSelf.pageControl.numberOfPages = total;
        weakSelf.pageControl.currentPage = cur;
        weakSelf.pageControl.hidden = (total <= 1);
    };
    // 点击真实城市 → 进入冻结的全屏时钟；点击 Add 占位 → 添加城市。
    self.strip.onSelectCity = ^(WCCity *city) { [weakSelf openFullScreenForCity:city]; };
    self.strip.onAddTapped = ^{ [weakSelf presentAddCity]; };

    [self loadCities];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(tick:) name:WCTimeServiceTickNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(storeChanged:) name:WCCityStoreDidChangeNotification object:nil];

    self.view.postsFrameChangedNotifications = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(viewDidLayout)
                                                 name:NSViewFrameDidChangeNotification object:self.view];
    [self viewDidLayout];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)loadCities {
    NSArray<WCCity *> *cities = [WCCityStore sharedStore].cities;
    [self.strip reloadCities:cities];
    [self.map reloadCities:cities];
    NSDate *now = [WCTimeService sharedService].currentDate;
    [self.strip refreshWithDate:now];
    [self.map refreshWithDate:now];
}

- (void)tick:(NSNotification *)note {
    NSDate *now = note.userInfo[WCTimeServiceTickDateKey] ?: [NSDate date];
    [self.strip refreshWithDate:now];
    [self.map refreshWithDate:now];
}
- (void)storeChanged:(NSNotification *)note { [self loadCities]; }

- (void)viewDidLayout {
    [super viewDidLayout];
    CGFloat w = self.view.bounds.size.width, h = self.view.bounds.size.height;

    // 严格遵循安全区：标题栏/窗口控件下方开始，左右按安全区内缩。
    NSEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat navTop = safe.top;                       // 内容延伸到标题栏下时 > 0
    CGFloat editX = MAX(kWCNavEditLeftInset, safe.left + kWCNavEditLeftInset);

    self.navBar.frame = CGRectMake(0, navTop, w, kWCNavBarHeight);
    self.navSeparator.frame = CGRectMake(0, navTop + kWCNavBarHeight - 1, w, 1);
    self.editButton.frame = CGRectMake(editX, navTop + (kWCNavBarHeight - kWCNavEditHeight)/2.0, kWCNavEditWidth, kWCNavEditHeight);
    self.titleLabel.frame = CGRectMake((w - 300)/2.0, navTop + (kWCNavBarHeight - 26)/2.0, 300, 26);

    CGFloat stripTop = navTop + kWCNavBarHeight;
    self.strip.frame = CGRectMake(0, stripTop, w, kWCStripHeight);

    CGFloat mapTop = stripTop + kWCStripHeight;
    self.map.frame = CGRectMake(0, mapTop, w, MAX(0, h - mapTop - safe.bottom));
    self.pageControl.frame = CGRectMake(0, mapTop + 2, w, kWCPageControlHeight);

    [self.editPopover positionBelowAnchorInWindow];
}

#pragma mark - Edit 弹出面板（删除/排序）

- (void)toggleEdit:(id)sender {
    if (self.editPopover) { [self dismissEdit]; return; }
    WCEditPopover *pop = [[WCEditPopover alloc] init];
    __weak typeof(self) weakSelf = self;
    pop.anchorView = self.editButton;
    pop.onRequestDismiss = ^{ [weakSelf dismissEdit]; };
    pop.onAddCity = ^{ [weakSelf presentAddCity]; };
    [pop presentOverViewController:self];
    self.editPopover = pop;
    self.editButton.title = @"Done";
}

- (void)dismissEdit {
    [self.editPopover dismiss];
    self.editPopover = nil;
    self.editButton.title = @"Edit";
}

#pragma mark - 添加城市

- (void)presentAddCity {
    AddCityViewController *vc = [[AddCityViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    vc.onSelectCity = ^(WCCity *city) {
        if ([[WCCityStore sharedStore] addCity:city]) {
            [[WCWeatherService sharedService] forceRefreshWeatherForCity:city];
        }
        [weakSelf.editPopover reloadCities];
    };
    [self presentViewControllerAsSheet:vc];
}

#pragma mark - 进入冻结的全屏时钟（替换 contentViewController，返回恢复）

- (void)openFullScreenForCity:(WCCity *)city {
    NSWindow *win = self.view.window;
    if (!win || self.fullScreen) return;
    NSViewController *previous = win.contentViewController;   // 主页面 controller（返回时状态保留）
    WCFullScreenClockController *fs = [[WCFullScreenClockController alloc] initWithCity:city];
    __weak typeof(self) weakSelf = self;
    fs.onBack = ^{
        NSWindow *w = weakSelf.view.window ?: win;
        WCFullScreenClockController *cur = weakSelf.fullScreen;
        weakSelf.fullScreen = nil;
        // 进出同一路径：全屏淡出 → 换回主页面并淡入（不透明容器用纯透明度，避免暴露窗口背板）。
        [WCMotion crossfadeOut:cur.view completion:^{
            if (previous) { w.contentViewController = previous; [WCMotion crossfadeIn:previous.view]; }
        }];
    };
    win.contentViewController = fs;
    [WCMotion crossfadeIn:fs.view];
    self.fullScreen = fs;
}

@end
