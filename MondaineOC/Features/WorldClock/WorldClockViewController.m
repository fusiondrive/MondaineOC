//
//  WorldClockViewController.m
//  MondaineOC
//

#import "WorldClockViewController.h"
#import "WorldClockRowView.h"
#import "AddCityViewController.h"
#import "ClockView.h"
#import "AppState.h"
#import "WCCity.h"
#import "WCCityStore.h"
#import "WCTimeService.h"
#import "WCWeatherService.h"

static NSString * const kWCRowPasteType = @"com.mondaineoc.cityrow";
static NSString * const kWCRowIdentifier = @"WorldClockRow";

@interface WorldClockViewController () <NSTableViewDataSource, NSTableViewDelegate>
@property (nonatomic, strong) NSView *sidebarContainer;
@property (nonatomic, strong) NSTableView *tableView;
@property (nonatomic, strong) ClockView *detailClock;
@property (nonatomic, strong) NSButton *addButton;
@property (nonatomic, strong) NSButton *removeButton;

@property (nonatomic, strong) NSArray<WCCity *> *cities;

// 小组件模式布局切换
@property (nonatomic, strong) NSLayoutConstraint *detailLeadingToSidebar;
@property (nonatomic, strong) NSLayoutConstraint *detailLeadingToRoot;
@end

@implementation WorldClockViewController

- (void)loadView {
    self.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 900, 620)];
    self.view.wantsLayer = YES;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self buildSidebar];
    [self buildDetail];
    [self layoutRoot];

    self.cities = [WCCityStore sharedStore].cities;
    [self.tableView reloadData];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(timeDidTick:) name:WCTimeServiceTickNotification object:nil];
    [nc addObserver:self selector:@selector(cityStoreDidChange:) name:WCCityStoreDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(weatherDidUpdate:) name:WCWeatherServiceDidUpdateNotification object:nil];
    [nc addObserver:self selector:@selector(widgetModeDidChange:) name:AppStateWidgetModeDidChangeNotification object:nil];

    // 默认选中第一个城市（当前位置）显示到详情表盘。
    if (self.cities.count > 0) {
        [self.tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    }
    // 首次为所有城市拉一次天气（服务内部节流）。
    [[WCWeatherService sharedService] refreshWeatherForCities:self.cities];

    [self applyWidgetMode:[AppState sharedState].isWidgetMode animated:NO];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - 构建 UI

- (void)buildSidebar {
    self.sidebarContainer = [[NSView alloc] init];
    self.sidebarContainer.translatesAutoresizingMaskIntoConstraints = NO;
    self.sidebarContainer.wantsLayer = YES;

    NSTextField *title = [NSTextField labelWithString:@"World Clock"];
    title.font = [NSFont systemFontOfSize:15 weight:NSFontWeightSemibold];
    title.translatesAutoresizingMaskIntoConstraints = NO;

    NSScrollView *scroll = [[NSScrollView alloc] init];
    scroll.hasVerticalScroller = YES;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.drawsBackground = NO;

    self.tableView = [[NSTableView alloc] init];
    self.tableView.headerView = nil;
    self.tableView.rowHeight = 72.0;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.selectionHighlightStyle = NSTableViewSelectionHighlightStyleRegular;
    self.tableView.backgroundColor = [NSColor clearColor];
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"city"];
    col.resizingMask = NSTableColumnAutoresizingMask;
    [self.tableView addTableColumn:col];
    // 拖动排序
    [self.tableView registerForDraggedTypes:@[kWCRowPasteType]];
    [self.tableView setDraggingSourceOperationMask:NSDragOperationMove forLocal:YES];
    scroll.documentView = self.tableView;

    self.addButton = [NSButton buttonWithTitle:@"+" target:self action:@selector(addCity:)];
    self.addButton.bezelStyle = NSBezelStyleRounded;
    self.addButton.translatesAutoresizingMaskIntoConstraints = NO;

    self.removeButton = [NSButton buttonWithTitle:@"–" target:self action:@selector(removeCity:)];
    self.removeButton.bezelStyle = NSBezelStyleRounded;
    self.removeButton.translatesAutoresizingMaskIntoConstraints = NO;

    [self.sidebarContainer addSubview:title];
    [self.sidebarContainer addSubview:scroll];
    [self.sidebarContainer addSubview:self.addButton];
    [self.sidebarContainer addSubview:self.removeButton];

    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:self.sidebarContainer.topAnchor constant:14],
        [title.leadingAnchor constraintEqualToAnchor:self.sidebarContainer.leadingAnchor constant:16],

        [scroll.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:10],
        [scroll.leadingAnchor constraintEqualToAnchor:self.sidebarContainer.leadingAnchor constant:0],
        [scroll.trailingAnchor constraintEqualToAnchor:self.sidebarContainer.trailingAnchor constant:0],
        [scroll.bottomAnchor constraintEqualToAnchor:self.addButton.topAnchor constant:-8],

        [self.addButton.leadingAnchor constraintEqualToAnchor:self.sidebarContainer.leadingAnchor constant:12],
        [self.addButton.bottomAnchor constraintEqualToAnchor:self.sidebarContainer.bottomAnchor constant:-12],
        [self.addButton.widthAnchor constraintEqualToConstant:40],

        [self.removeButton.leadingAnchor constraintEqualToAnchor:self.addButton.trailingAnchor constant:8],
        [self.removeButton.bottomAnchor constraintEqualToAnchor:self.sidebarContainer.bottomAnchor constant:-12],
        [self.removeButton.widthAnchor constraintEqualToConstant:40],
    ]];

    // 分隔线
    NSBox *divider = [[NSBox alloc] init];
    divider.boxType = NSBoxSeparator;
    divider.translatesAutoresizingMaskIntoConstraints = NO;
    [self.sidebarContainer addSubview:divider];
    [NSLayoutConstraint activateConstraints:@[
        [divider.trailingAnchor constraintEqualToAnchor:self.sidebarContainer.trailingAnchor],
        [divider.topAnchor constraintEqualToAnchor:self.sidebarContainer.topAnchor],
        [divider.bottomAnchor constraintEqualToAnchor:self.sidebarContainer.bottomAnchor],
        [divider.widthAnchor constraintEqualToConstant:1],
    ]];
}

- (void)buildDetail {
    self.detailClock = [[ClockView alloc] initWithFrame:NSZeroRect];
    self.detailClock.translatesAutoresizingMaskIntoConstraints = NO;
    // 详情表盘按城市本地昼夜显示（与系统外观解耦）。
    self.detailClock.dayNightMode = WCClockDayNightModeCity;
}

- (void)layoutRoot {
    [self.view addSubview:self.sidebarContainer];
    [self.view addSubview:self.detailClock];

    self.detailLeadingToSidebar = [self.detailClock.leadingAnchor constraintEqualToAnchor:self.sidebarContainer.trailingAnchor];
    self.detailLeadingToRoot    = [self.detailClock.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor];

    [NSLayoutConstraint activateConstraints:@[
        [self.sidebarContainer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.sidebarContainer.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.sidebarContainer.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.sidebarContainer.widthAnchor constraintEqualToConstant:300],

        [self.detailClock.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.detailClock.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.detailClock.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];
    self.detailLeadingToSidebar.active = YES;
}

#pragma mark - Table 数据

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return self.cities.count;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    WorldClockRowView *cell = [tableView makeViewWithIdentifier:kWCRowIdentifier owner:self];
    if (!cell) {
        cell = [[WorldClockRowView alloc] initWithFrame:NSZeroRect];
        cell.identifier = kWCRowIdentifier;
    }
    if (row < (NSInteger)self.cities.count) {
        cell.city = self.cities[row];
        [cell refreshWithDate:[WCTimeService sharedService].currentDate];
    }
    return cell;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    NSInteger row = self.tableView.selectedRow;
    if (row >= 0 && row < (NSInteger)self.cities.count) {
        self.detailClock.city = self.cities[row];
        [[WCWeatherService sharedService] refreshWeatherForCity:self.cities[row]];
    }
}

#pragma mark - 拖动排序

- (id<NSPasteboardWriting>)tableView:(NSTableView *)tableView pasteboardWriterForRow:(NSInteger)row {
    NSPasteboardItem *item = [[NSPasteboardItem alloc] init];
    [item setString:[@(row) stringValue] forType:kWCRowPasteType];
    return item;
}

- (NSDragOperation)tableView:(NSTableView *)tableView
                validateDrop:(id<NSDraggingInfo>)info
                 proposedRow:(NSInteger)row
       proposedDropOperation:(NSTableViewDropOperation)dropOperation {
    if (dropOperation == NSTableViewDropOn) {
        [tableView setDropRow:row dropOperation:NSTableViewDropAbove];
    }
    return NSDragOperationMove;
}

- (BOOL)tableView:(NSTableView *)tableView
       acceptDrop:(id<NSDraggingInfo>)info
              row:(NSInteger)row
    dropOperation:(NSTableViewDropOperation)dropOperation {
    NSString *str = [info.draggingPasteboard stringForType:kWCRowPasteType];
    if (!str) return NO;
    NSInteger fromRow = str.integerValue;
    if (fromRow < 0 || fromRow >= (NSInteger)self.cities.count) return NO;

    WCCity *moving = self.cities[fromRow];
    [[WCCityStore sharedStore] moveCityFromIndex:fromRow toIndex:row];
    // store 变更通知会触发 reload；这里维持选中被移动的城市。
    self.cities = [WCCityStore sharedStore].cities;
    [self.tableView reloadData];
    NSUInteger newIndex = [self.cities indexOfObjectPassingTest:^BOOL(WCCity *c, NSUInteger idx, BOOL *stop) {
        return [c.cityID isEqualToString:moving.cityID];
    }];
    if (newIndex != NSNotFound) {
        [self.tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:newIndex] byExtendingSelection:NO];
    }
    return YES;
}

#pragma mark - 增删

- (void)addCity:(id)sender {
    AddCityViewController *vc = [[AddCityViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    vc.onSelectCity = ^(WCCity *city) {
        typeof(self) self_ = weakSelf;
        BOOL added = [[WCCityStore sharedStore] addCity:city];
        if (added) {
            [[WCWeatherService sharedService] forceRefreshWeatherForCity:city];
            // 选中新加入的城市
            self_.cities = [WCCityStore sharedStore].cities;
            [self_.tableView reloadData];
            NSUInteger idx = [self_.cities indexOfObjectPassingTest:^BOOL(WCCity *c, NSUInteger i, BOOL *stop) {
                return [c.cityID isEqualToString:city.cityID];
            }];
            if (idx != NSNotFound) {
                [self_.tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:idx] byExtendingSelection:NO];
            }
        } else {
            NSAlert *alert = [[NSAlert alloc] init];
            alert.messageText = @"City already added";
            alert.informativeText = @"A clock for this city and time zone already exists.";
            [alert beginSheetModalForWindow:self_.view.window completionHandler:nil];
        }
    };
    [self presentViewControllerAsSheet:vc];
}

- (void)removeCity:(id)sender {
    NSInteger row = self.tableView.selectedRow;
    if (row < 0 || row >= (NSInteger)self.cities.count) return;
    WCCity *city = self.cities[row];
    if (city.isCurrentLocation) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Can't remove current location";
        alert.informativeText = @"The current location clock stays in the list.";
        [alert beginSheetModalForWindow:self.view.window completionHandler:nil];
        return;
    }
    [[WCCityStore sharedStore] removeCity:city];
}

#pragma mark - 通知

- (void)timeDidTick:(NSNotification *)note {
    NSDate *now = note.userInfo[WCTimeServiceTickDateKey] ?: [NSDate date];
    // 只刷新可见行的文字，成本极低；不触发高帧率动画。
    NSRange visible = [self.tableView rowsInRect:self.tableView.visibleRect];
    for (NSInteger r = visible.location; r < NSMaxRange(visible); r++) {
        NSView *v = [self.tableView viewAtColumn:0 row:r makeIfNecessary:NO];
        if ([v isKindOfClass:[WorldClockRowView class]]) {
            [(WorldClockRowView *)v refreshWithDate:now];
        }
    }
}

- (void)cityStoreDidChange:(NSNotification *)note {
    NSString *selectedID = nil;
    NSInteger sel = self.tableView.selectedRow;
    if (sel >= 0 && sel < (NSInteger)self.cities.count) selectedID = self.cities[sel].cityID;

    self.cities = [WCCityStore sharedStore].cities;
    [self.tableView reloadData];

    if (selectedID) {
        NSUInteger idx = [self.cities indexOfObjectPassingTest:^BOOL(WCCity *c, NSUInteger i, BOOL *stop) {
            return [c.cityID isEqualToString:selectedID];
        }];
        if (idx != NSNotFound) {
            [self.tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:idx] byExtendingSelection:NO];
        } else if (self.cities.count > 0) {
            [self.tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
        }
    }
}

- (void)weatherDidUpdate:(NSNotification *)note {
    // 天气异步返回后刷新可见行的天气摘要。
    NSRange visible = [self.tableView rowsInRect:self.tableView.visibleRect];
    for (NSInteger r = visible.location; r < NSMaxRange(visible); r++) {
        NSView *v = [self.tableView viewAtColumn:0 row:r makeIfNecessary:NO];
        if ([v isKindOfClass:[WorldClockRowView class]]) {
            [(WorldClockRowView *)v refreshWithDate:[WCTimeService sharedService].currentDate];
        }
    }
}

#pragma mark - 小组件模式

- (void)widgetModeDidChange:(NSNotification *)note {
    [self applyWidgetMode:[AppState sharedState].isWidgetMode animated:YES];
}

- (void)applyWidgetMode:(BOOL)widgetMode animated:(BOOL)animated {
    // widget 模式：隐藏列表，表盘铺满；普通模式：显示列表。
    self.sidebarContainer.hidden = widgetMode;
    self.detailLeadingToSidebar.active = !widgetMode;
    self.detailLeadingToRoot.active = widgetMode;
    [self.view layoutSubtreeIfNeeded];
}

@end
