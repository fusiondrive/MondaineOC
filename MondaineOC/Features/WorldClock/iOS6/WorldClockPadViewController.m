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
@property (nonatomic, assign) NSRect fullScreenSourceRect;   // 记录被点单元位置，用于返回缩回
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
    // 点击真实城市 → 从被点单元放大进入全屏；点击 Add 占位 → 添加城市。
    self.strip.onSelectCity = ^(WCCity *city, NSView *sourceCell) { [weakSelf openFullScreenForCity:city fromView:sourceCell]; };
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

- (void)openFullScreenForCity:(WCCity *)city fromView:(NSView *)sourceView {
    NSWindow *win = self.view.window;
    if (!win || self.fullScreen) return;
    NSViewController *previous = win.contentViewController;   // 主页面 controller（返回时状态保留）
    WCFullScreenClockController *fs = [[WCFullScreenClockController alloc] initWithCity:city];
    [fs loadViewIfNeeded];                                    // 触发 viewDidLoad：确定该城市昼夜外观

    // 目标为夜间(黑底)时用浅色面纱做“白→黑”渐变；白天与主页同为浅色则无需面纱。
    NSAppearance *ap = fs.view.appearance ?: fs.view.effectiveAppearance;
    BOOL night = [[ap bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]]
                     isEqualToString:NSAppearanceNameDarkAqua];
    NSColor *veil = night ? [NSColor colorWithWhite:0.92 alpha:1.0] : nil;

    // 被点单元在主页(win.contentView)坐标系里的矩形——放大/缩回的锚点。
    NSView *host = win.contentView;
    NSRect src = [sourceView convertRect:sourceView.bounds toView:host];
    self.fullScreenSourceRect = src;
    sourceView.hidden = YES;   // 放大期间隐藏原单元，避免与叠加层重影（衔接更干净）

    __weak typeof(self) weakSelf = self;
    __weak NSView *weakSource = sourceView;
    fs.onBack = ^{
        NSWindow *w = weakSelf.view.window ?: win;
        WCFullScreenClockController *cur = weakSelf.fullScreen;
        weakSelf.fullScreen = nil;
        NSRect back = weakSelf.fullScreenSourceRect;
        NSView *full = cur.view;
        weakSource.hidden = NO;   // 主页恢复时露出原单元，供叠加层缩回其位置
        // 同一事务内完成「换回主页面 + 立即把全屏视图重叠到最上层」，
        // 避免中间渲染出“主页单独一帧”造成的闪跳（衔接更稳）。
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        if (previous) w.contentViewController = previous;
        NSView *host2 = w.contentView;
        full.frame = host2.bounds;
        [host2 addSubview:full positioned:NSWindowAbove relativeTo:nil];
        [CATransaction commit];
        // 缩回被点单元位置（返回控件已在 backTapped 里同步淡出消失）。
        [WCMotion zoomCollapseView:full toRect:back veilColor:veil
                        completion:^{ [full removeFromSuperview]; }];
    };

    // 叠加在主页之上，从单元位置放大铺满；完成后在关闭隐式动画的事务里无缝接管。
    [host addSubview:fs.view positioned:NSWindowAbove relativeTo:nil];
    [WCMotion zoomExpandView:fs.view toRect:host.bounds fromRect:src veilColor:veil
                  completion:^{
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        win.contentViewController = fs;   // fs.view 已铺满，frame 不变 → 无缝接管
        [CATransaction commit];
    }];
    self.fullScreen = fs;
}

@end
