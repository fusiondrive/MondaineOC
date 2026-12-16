//
//  WCClockStripView.m
//  MondaineOC
//
//  从零重建：顶部横向城市时钟条。固定每页 6 槽（宽度自适应），真实城市在前、Add 占位补满页。
//  横向分页 + 吸附。尺寸取自 WCWorldClockMetrics。
//

#import "WCClockStripView.h"
#import "WCWorldClockMetrics.h"
#import "WCClockCell.h"
#import "WCiOS6Kit.h"
#import "WCCity.h"
#import "WCGlass.h"
#import <QuartzCore/QuartzCore.h>

@interface WCStripContent : NSView @end
@implementation WCStripContent - (BOOL)isFlipped { return YES; } @end

@interface WCClockStripView ()
@property (nonatomic, strong) NSScrollView *scroll;
@property (nonatomic, strong) WCStripContent *content;
@property (nonatomic, strong) WCLayerView *bottomShadow;
@property (nonatomic, strong) NSMutableArray<WCClockCell *> *slots;
@property (nonatomic, assign) NSInteger perPage;
@property (nonatomic, assign) NSInteger totalPages;
@property (nonatomic, assign) NSInteger currentPage;
@property (nonatomic, copy)   NSString *builtSignature;
@property (nonatomic, strong) NSTimer *faceTimer;   // 共享 60fps 小表盘连续走时
@end

@implementation WCClockStripView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        _slots = [NSMutableArray array];
        _perPage = 6;

        _scroll = [[NSScrollView alloc] initWithFrame:self.bounds];
        _scroll.hasHorizontalScroller = NO; _scroll.hasVerticalScroller = NO;
        _scroll.drawsBackground = NO;
        _scroll.horizontalScrollElasticity = NSScrollElasticityAllowed;
        _scroll.verticalScrollElasticity = NSScrollElasticityNone;
        _content = [[WCStripContent alloc] initWithFrame:self.bounds];
        _scroll.documentView = _content;
        [self addSubview:_scroll];

        _bottomShadow = [[WCLayerView alloc] initWithAsset:@"wc_shadow_bottom" capInsets:NSEdgeInsetsZero];
        _bottomShadow.hidden = WCUseGlassStyle();   // Glass：卡片自带层次，不要 iOS6 投影条
        [self addSubview:_bottomShadow];

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(liveScrollEnded:)
                   name:NSScrollViewDidEndLiveScrollNotification object:_scroll];
        // App 隐藏（进入后台）暂停高频刷新；重新可见按绝对时间恢复，无累计漂移。
        [nc addObserver:self selector:@selector(stopFaceClock) name:NSApplicationDidHideNotification object:nil];
        [nc addObserver:self selector:@selector(startFaceClock) name:NSApplicationDidUnhideNotification object:nil];
    }
    return self;
}

- (void)dealloc { [self stopFaceClock]; [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (BOOL)isFlipped { return YES; }

#pragma mark - 共享连续走时驱动（单一 timer，非每 cell；不可见时暂停）

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (self.window) [self startFaceClock]; else [self stopFaceClock];
}

- (void)startFaceClock {
    if (self.faceTimer || !self.window) return;
    self.faceTimer = [NSTimer timerWithTimeInterval:kWCFaceFrameInterval target:self
                                           selector:@selector(faceTick) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:self.faceTimer forMode:NSRunLoopCommonModes];
}

- (void)stopFaceClock { [self.faceTimer invalidate]; self.faceTimer = nil; }

- (void)faceTick {
    NSDate *now = [NSDate date];   // 每帧读绝对时间重算角度（不累加，无漂移）
    for (WCClockCell *cell in self.slots) [cell updateFaceForDate:now];
}

- (void)setCities:(NSArray<WCCity *> *)cities { [self reloadCities:cities]; }
- (void)reloadCities:(NSArray<WCCity *> *)cities {
    _cities = [cities copy];
    self.builtSignature = nil;
    [self relayoutPages];
}
- (void)refreshWithDate:(NSDate *)date {
    for (WCClockCell *c in self.slots) if (!c.addSlot) [c refreshWithDate:date];
}
- (void)layout { [super layout]; [self relayoutPages]; }

/// 真实城市在前，Add 补满页；末页被真实城市填满且未达上限则再加一页以露出 Add。
- (NSInteger)slotsTotalForCityCount:(NSInteger)n perPage:(NSInteger)perPage {
    NSInteger pages = MAX(1, (NSInteger)ceil((double)n / perPage));
    NSInteger filled = pages * perPage;
    if (n >= kWCMaxCities) return MAX(n, perPage);
    if (n == filled) filled = (pages + 1) * perPage;
    return filled;
}

- (void)relayoutPages {
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    if (w < 1) return;
    self.scroll.frame = self.bounds;

    NSInteger perPage = MAX(1, (NSInteger)floor(w / kWCCellPreferredWidth));
    NSInteger n = self.cities.count;
    NSInteger slotsTotal = [self slotsTotalForCityCount:n perPage:perPage];

    NSMutableString *sig = [NSMutableString stringWithFormat:@"%ld|", (long)perPage];
    for (WCCity *c in self.cities) { [sig appendString:c.cityID]; [sig appendString:@","]; }
    if (![sig isEqualToString:self.builtSignature]) {
        [self rebuildSlots:slotsTotal cityCount:n];
        self.builtSignature = sig;
    }
    self.perPage = perPage;
    self.totalPages = MAX(1, (NSInteger)ceil((double)slotsTotal / perPage));

    CGFloat cellW = w / perPage;
    for (NSInteger i = 0; i < (NSInteger)self.slots.count; i++) {
        NSInteger page = i / perPage, col = i % perPage;
        WCClockCell *cell = self.slots[i];
        cell.frame = CGRectMake(page * w + col * cellW, 0, cellW, h);
        cell.showsRightDivider = (col != perPage - 1);
    }
    self.content.frame = CGRectMake(0, 0, self.totalPages * w, h);
    self.bottomShadow.frame = CGRectMake(0, h - 6, w, 6);

    NSDate *now = [NSDate date];
    for (WCClockCell *c in self.slots) if (!c.addSlot) [c refreshWithDate:now];
    if (self.onPagingChanged) self.onPagingChanged(self.currentPage, self.totalPages);
}

- (void)rebuildSlots:(NSInteger)slotsTotal cityCount:(NSInteger)n {
    for (WCClockCell *c in self.slots) [c removeFromSuperview];
    [self.slots removeAllObjects];
    __weak typeof(self) weakSelf = self;
    for (NSInteger i = 0; i < slotsTotal; i++) {
        WCClockCell *cell = [[WCClockCell alloc] initWithFrame:NSZeroRect];
        if (i < n) {
            WCCity *city = self.cities[i];
            cell.addSlot = NO; cell.city = city;
            __weak WCClockCell *weakCell = cell;
            cell.onTap = ^{ if (weakSelf.onSelectCity) weakSelf.onSelectCity(city, weakCell); };
        } else {
            cell.addSlot = YES;
            cell.onTap = ^{ if (weakSelf.onAddTapped) weakSelf.onAddTapped(); };
            // Glass：只保留紧随城市之后的一张“添加”卡片，其余补位槽留空（不重复堆叠空表盘）。
            if (WCUseGlassStyle() && i > n) cell.hidden = YES;
        }
        [self.content addSubview:cell];
        [self.slots addObject:cell];
    }
}

- (void)liveScrollEnded:(NSNotification *)note {
    CGFloat w = self.bounds.size.width; if (w < 1) return;
    NSInteger page = (NSInteger)round(self.scroll.contentView.bounds.origin.x / w);
    [self scrollToPage:MAX(0, MIN(self.totalPages - 1, page)) animated:YES];
}

- (void)scrollToPage:(NSInteger)page animated:(BOOL)animated {
    self.currentPage = page;
    NSPoint target = NSMakePoint(page * self.bounds.size.width, 0);
    if (animated) {
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
            ctx.duration = 0.25;
            [self.scroll.contentView.animator setBoundsOrigin:target];
        } completionHandler:nil];
    } else {
        [self.scroll.contentView setBoundsOrigin:target];
    }
    [self.scroll reflectScrolledClipView:self.scroll.contentView];
    if (self.onPagingChanged) self.onPagingChanged(self.currentPage, self.totalPages);
}

@end
