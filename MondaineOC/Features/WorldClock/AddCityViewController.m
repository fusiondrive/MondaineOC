//
//  AddCityViewController.m
//  MondaineOC
//

#import "AddCityViewController.h"
#import "WCCity.h"
#import "WCCityDatabase.h"

@interface AddCityViewController () <NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate>
@property (nonatomic, strong) NSSearchField *searchField;
@property (nonatomic, strong) NSTableView *tableView;
@property (nonatomic, strong) NSButton *addButton;
@property (nonatomic, strong) NSButton *cancelButton;
@property (nonatomic, strong) NSArray<WCCity *> *results;
@end

@implementation AddCityViewController

- (void)loadView {
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 420, 460)];

    _searchField = [[NSSearchField alloc] init];
    _searchField.placeholderString = @"Search for a city";
    _searchField.delegate = self;
    _searchField.translatesAutoresizingMaskIntoConstraints = NO;

    NSScrollView *scroll = [[NSScrollView alloc] init];
    scroll.hasVerticalScroller = YES;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.borderType = NSBezelBorder;

    _tableView = [[NSTableView alloc] init];
    _tableView.headerView = nil;
    _tableView.rowHeight = 44.0;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.doubleAction = @selector(confirmAdd:);
    _tableView.target = self;
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"city"];
    col.resizingMask = NSTableColumnAutoresizingMask;
    [_tableView addTableColumn:col];
    scroll.documentView = _tableView;

    _cancelButton = [NSButton buttonWithTitle:@"Cancel" target:self action:@selector(cancel:)];
    _cancelButton.keyEquivalent = @"\033"; // Esc
    _cancelButton.translatesAutoresizingMaskIntoConstraints = NO;

    _addButton = [NSButton buttonWithTitle:@"Add" target:self action:@selector(confirmAdd:)];
    _addButton.keyEquivalent = @"\r"; // Return
    _addButton.translatesAutoresizingMaskIntoConstraints = NO;

    [root addSubview:_searchField];
    [root addSubview:scroll];
    [root addSubview:_cancelButton];
    [root addSubview:_addButton];

    [NSLayoutConstraint activateConstraints:@[
        [_searchField.topAnchor constraintEqualToAnchor:root.topAnchor constant:16],
        [_searchField.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:16],
        [_searchField.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-16],

        [scroll.topAnchor constraintEqualToAnchor:_searchField.bottomAnchor constant:12],
        [scroll.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:16],
        [scroll.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-16],
        [scroll.bottomAnchor constraintEqualToAnchor:_addButton.topAnchor constant:-12],

        [_addButton.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-16],
        [_addButton.bottomAnchor constraintEqualToAnchor:root.bottomAnchor constant:-16],
        [_addButton.widthAnchor constraintGreaterThanOrEqualToConstant:90],

        [_cancelButton.trailingAnchor constraintEqualToAnchor:_addButton.leadingAnchor constant:-12],
        [_cancelButton.bottomAnchor constraintEqualToAnchor:root.bottomAnchor constant:-16],
        [_cancelButton.widthAnchor constraintGreaterThanOrEqualToConstant:90],
    ]];

    self.view = root;
    self.results = [[WCCityDatabase sharedDatabase] allCities];
}

- (void)viewDidAppear {
    [super viewDidAppear];
    [self.view.window makeFirstResponder:self.searchField];
}

#pragma mark - 搜索

- (void)controlTextDidChange:(NSNotification *)obj {
    if (obj.object == self.searchField) {
        self.results = [[WCCityDatabase sharedDatabase] searchCitiesMatching:self.searchField.stringValue];
        [self.tableView reloadData];
    }
}

#pragma mark - Table

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return self.results.count;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    static NSString *ident = @"AddCityCell";
    NSTableCellView *cell = [tableView makeViewWithIdentifier:ident owner:self];
    NSTextField *title, *subtitle;
    if (!cell) {
        cell = [[NSTableCellView alloc] init];
        cell.identifier = ident;

        title = [NSTextField labelWithString:@""];
        title.font = [NSFont systemFontOfSize:14 weight:NSFontWeightMedium];
        title.tag = 1;
        title.translatesAutoresizingMaskIntoConstraints = NO;

        subtitle = [NSTextField labelWithString:@""];
        subtitle.font = [NSFont systemFontOfSize:11 weight:NSFontWeightRegular];
        subtitle.textColor = [NSColor secondaryLabelColor];
        subtitle.tag = 2;
        subtitle.translatesAutoresizingMaskIntoConstraints = NO;

        [cell addSubview:title];
        [cell addSubview:subtitle];
        [NSLayoutConstraint activateConstraints:@[
            [title.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:8],
            [title.topAnchor constraintEqualToAnchor:cell.topAnchor constant:5],
            [title.trailingAnchor constraintLessThanOrEqualToAnchor:cell.trailingAnchor constant:-8],
            [subtitle.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:8],
            [subtitle.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:1],
            [subtitle.trailingAnchor constraintLessThanOrEqualToAnchor:cell.trailingAnchor constant:-8],
        ]];
    } else {
        title = [cell viewWithTag:1];
        subtitle = [cell viewWithTag:2];
    }

    WCCity *city = self.results[row];
    title.stringValue = city.displayName;
    NSString *country = city.country.length ? city.country : @"";
    subtitle.stringValue = country.length
        ? [NSString stringWithFormat:@"%@  ·  %@", country, city.timeZoneID]
        : city.timeZoneID;
    return cell;
}

#pragma mark - 动作

- (void)confirmAdd:(id)sender {
    NSInteger row = self.tableView.selectedRow;
    if (row < 0 && self.tableView.clickedRow >= 0) row = self.tableView.clickedRow;
    if (row < 0 || row >= (NSInteger)self.results.count) return;

    WCCity *chosen = [self.results[row] copy];
    if (self.onSelectCity) self.onSelectCity(chosen);
    [self dismissSheet];
}

- (void)cancel:(id)sender {
    [self dismissSheet];
}

- (void)dismissSheet {
    if (self.presentingViewController) {
        [self.presentingViewController dismissViewController:self];
    } else if (self.view.window.sheetParent) {
        [self.view.window.sheetParent endSheet:self.view.window];
    }
}

@end
