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
#import "WCGlass.h"
#import "WCClockCell.h"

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
@property (nonatomic, strong) NSView *mapFade;               // Glass：地图顶缘渐隐，融入页面底色
@property (nonatomic, weak) WCClockCell *fullScreenSourceCell;  // 被点单元：返回时按其当前卡片几何缩回
@end

/// 全屏页大表盘圆盘（页面坐标，自上而下）。与 ClockView 布局一致：s = 短边/768，表盘图 734×742·s 居中；
/// fs_face 实测圆盘 1452/1468 宽、圆心比图像中心低 2/1484 → 直径 726·s，圆心下移 1.0·s。
static NSRect WCBigDialPlateRect(NSSize page) {
    CGFloat s = MIN(page.width, page.height) / 768.0, d = 726.0 * s;
    return NSMakeRect(page.width / 2.0 - d / 2.0, page.height / 2.0 + 1.0 * s - d / 2.0, d, d);
}

/// 时钟条小表盘圆盘（host 视图坐标）：wcf_face 实测圆盘 268/274，居中。
static NSRect WCSmallDialPlateRect(NSView *face, NSView *host) {
    NSRect f = [face convertRect:face.bounds toView:host];
    CGFloat d = MIN(f.size.width, f.size.height) * (268.0 / 274.0);
    return NSMakeRect(NSMidX(f) - d / 2.0, NSMidY(f) - d / 2.0, d, d);
}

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

    if (WCUseGlassStyle()) [self setUpGlassChrome];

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

/// Glass 外壳：去掉 iOS6 金属导航栏与分隔线；整页铺地图同色深底，卡片浮于其上。
/// 标题改为左对齐大标题（系统字体），Edit 胶囊（已是玻璃）移到右侧。
- (void)setUpGlassChrome {
    self.navBar.layer.contents = nil;
    self.navBar.layer.backgroundColor = NSColor.clearColor.CGColor;
    self.navSeparator.hidden = YES;
    // 页面底 = 地图实际呈现色（地图基色再压暗 kWCMapDimAlpha），用独立底层视图保证可见。
    NSColor *pageColor = [kWCColorMapBase blendedColorWithFraction:kWCMapDimAlpha ofColor:NSColor.blackColor];
    NSView *pageBG = [[NSView alloc] initWithFrame:self.view.bounds];
    pageBG.wantsLayer = YES;
    pageBG.layer.backgroundColor = pageColor.CGColor;
    pageBG.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self.view addSubview:pageBG positioned:NSWindowBelow relativeTo:nil];
    self.view.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.titleLabel.font = [NSFont systemFontOfSize:26 weight:NSFontWeightBold];
    self.titleLabel.textColor = [NSColor labelColor];
    self.titleLabel.alignment = NSTextAlignmentLeft;

    // 地图自带压暗/暗角，与纯色页面底不同色：在地图顶缘叠一层“页面底色→透明”的渐变，消除硬分界。
    self.mapFade = [[NSView alloc] initWithFrame:NSZeroRect];
    self.mapFade.wantsLayer = YES;
    CAGradientLayer *g = [CAGradientLayer layer];
    g.colors = @[(id)pageColor.CGColor, (id)[pageColor colorWithAlphaComponent:0].CGColor];
    g.startPoint = CGPointMake(0.5, 1.0); g.endPoint = CGPointMake(0.5, 0.0);   // layer 坐标 y-up：顶(1.0)=页面底色 → 底(0.0)=透明
    g.name = @"fade";
    [self.mapFade.layer addSublayer:g];
    [self.view addSubview:self.mapFade positioned:NSWindowAbove relativeTo:self.map];
}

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

    if (WCUseGlassStyle()) {
        // 大标题与 Edit 同一行；左缘与第一张卡片对齐（卡片内缩 7pt + 单元 0）。
        CGFloat rowH = 48;
        self.navBar.frame = CGRectMake(0, navTop, w, rowH);
        self.titleLabel.frame = CGRectMake(MAX(16, safe.left + 16), (rowH - 32) / 2.0, 400, 32);
        self.editButton.frame = CGRectMake(w - MAX(16, safe.right + 16) - kWCNavEditWidth,
                                           (rowH - kWCNavEditHeight) / 2.0, kWCNavEditWidth, kWCNavEditHeight);
        navTop += rowH - kWCNavBarHeight;   // 下方仍按 kWCNavBarHeight 推算，补差即可
    }
    CGFloat stripTop = navTop + kWCNavBarHeight;
    self.strip.frame = CGRectMake(0, stripTop, w, kWCStripHeight);

    CGFloat mapTop = stripTop + kWCStripHeight;
    self.map.frame = CGRectMake(0, mapTop, w, MAX(0, h - mapTop - safe.bottom));
    self.pageControl.frame = CGRectMake(0, mapTop + 2, w, kWCPageControlHeight);
    if (self.mapFade) {
        self.mapFade.frame = CGRectMake(0, mapTop, w, 56);
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        for (CALayer *l in self.mapFade.layer.sublayers) l.frame = self.mapFade.bounds;
        [CATransaction commit];
    }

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

    // 原版外壳（浅色主页）：目标为夜间时用浅色面纱做“白→黑”渐变。
    // Glass 外壳主页本身是深色：浅色面纱会变成一次白闪，故不用面纱。
    NSAppearance *ap = fs.view.appearance ?: fs.view.effectiveAppearance;
    BOOL night = [[ap bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]]
                     isEqualToString:NSAppearanceNameDarkAqua];
    NSColor *veil = (night && !WCUseGlassStyle()) ? [NSColor colorWithWhite:0.92 alpha:1.0] : nil;

    // 起点：被点单元的卡片（Glass 为圆角玻璃卡片）。原单元保持可见，
    // 由快照图层前 22% 淡入盖住，避免起手一帧空洞。
    NSView *host = win.contentView;
    WCClockCell *cell = [sourceView isKindOfClass:[WCClockCell class]] ? (WCClockCell *)sourceView : nil;
    NSView *card = cell ? cell.zoomCardView : sourceView;
    CGFloat radius = cell ? cell.zoomCornerRadius : 0.0;
    self.fullScreenSourceCell = cell;

    __weak typeof(self) weakSelf = self;
    fs.onBack = ^{
        NSWindow *w = weakSelf.view.window ?: win;
        WCFullScreenClockController *cur = weakSelf.fullScreen;
        weakSelf.fullScreen = nil;
        WCClockCell *backCell = weakSelf.fullScreenSourceCell;
        NSView *full = cur.view;
        // 同一事务内完成「换回主页面 + 立即把全屏视图重叠到最上层」，
        // 避免中间渲染出“主页单独一帧”造成的闪跳（衔接更稳）。
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        if (previous) w.contentViewController = previous;
        NSView *host2 = w.contentView;
        full.frame = host2.bounds;
        [host2 addSubview:full positioned:NSWindowAbove relativeTo:nil];
        [CATransaction commit];
        // 缩回被点单元的卡片（按其当前几何；返回控件已在 backTapped 里同步淡出消失）。
        [host2 layoutSubtreeIfNeeded];
        NSView *backCard = backCell ? backCell.zoomCardView : host2;
        if (veil) {
            // 原版外壳：夜间目标沿用“黑→白”浅色面纱（与快照同步淡入）。
            [WCMotion zoomCollapseView:full toRect:[backCard convertRect:backCard.bounds toView:host2] veilColor:veil
                            completion:^{ [full removeFromSuperview]; }];
        } else {
            NSView *backFace = backCell.zoomFaceView;
            BOOL sep = cur.usesSolidBackdrop;
            if (sep) cur.backdropHidden = YES;   // 快照只取表盘/文字，底色单独淡出
            [cur setSecondHandSnapshotDate:[NSDate dateWithTimeIntervalSinceNow:WCMotion.cardZoomCloseDuration]];
            [WCMotion cardZoomCloseView:full toCard:backCard
                              smallDial:(backFace ? ^NSRect{ return WCSmallDialPlateRect(backFace, host2); } : nil)
                                bigDial:WCBigDialPlateRect(full.bounds.size)
                           cornerRadius:(backCell ? backCell.zoomCornerRadius : 0.0)
                        backgroundColor:cur.resizeBackingColor
                       separateBackdrop:sep
                             completion:^{ [full removeFromSuperview]; }];
            if (sep) cur.backdropHidden = NO;
            [cur setSecondHandSnapshotDate:nil];
        }
    };

    // 叠加在主页之上，从卡片放大铺满；完成后在关闭隐式动画的事务里无缝接管。
    [host addSubview:fs.view positioned:NSWindowAbove relativeTo:nil];
    void (^takeOver)(void) = ^{
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        win.contentViewController = fs;   // fs.view 已铺满，frame 不变 → 无缝接管
        [CATransaction commit];
    };
    if (veil) {
        // 原版外壳 + 夜间目标：保留“白→黑”面纱版放大（浅色主页上的原设计）。
        [WCMotion zoomExpandView:fs.view toRect:host.bounds fromRect:[card convertRect:card.bounds toView:host]
                       veilColor:veil completion:takeOver];
    } else {
        NSView *face = cell.zoomFaceView;
        BOOL sep = fs.usesSolidBackdrop;
        if (sep) fs.backdropHidden = YES;        // 快照只取表盘/文字，底色单独整窗淡入
        fs.view.frame = host.bounds;             // 先完成首次布局：layout 会重装扫掠并把秒针模型角归零
        [fs.view layoutSubtreeIfNeeded];
        // 快照里的秒针画在“转场结束时”的角度：接管真视图时无跳变（否则模型值 0° → 停在 12 点）。
        [fs setSecondHandSnapshotDate:[NSDate dateWithTimeIntervalSinceNow:WCMotion.cardZoomOpenDuration]];
        [WCMotion cardZoomOpenView:fs.view toRect:host.bounds fromCard:card
                         smallDial:(face ? ^NSRect{ return WCSmallDialPlateRect(face, host); } : nil)
                           bigDial:WCBigDialPlateRect(host.bounds.size)
                      cornerRadius:radius backgroundColor:fs.resizeBackingColor
                  separateBackdrop:sep completion:takeOver];
        if (sep) fs.backdropHidden = NO;
        [fs setSecondHandSnapshotDate:nil];
    }
    self.fullScreen = fs;
}

@end
