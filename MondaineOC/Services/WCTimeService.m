//
//  WCTimeService.m
//  MondaineOC
//

#import "WCTimeService.h"
#import <AppKit/AppKit.h>

NSString * const WCTimeServiceTickNotification = @"WCTimeServiceTickNotification";
NSString * const WCTimeServiceTickDateKey      = @"date";

@interface WCTimeService ()
@property (nonatomic, strong, nullable) NSTimer *timer;
@property (nonatomic, strong) NSDate *lastTickDate;
@property (nonatomic, assign) BOOL running;
@end

@implementation WCTimeService

+ (instancetype)sharedService {
    static WCTimeService *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[self alloc] initPrivate];
    });
    return shared;
}

- (instancetype)initPrivate {
    self = [super init];
    if (self) {
        _lastTickDate = [NSDate date];

        // App 隐藏 = 桌面 App 最接近“进入后台”的语义：暂停非必要刷新。
        // 重新可见时立即重算并广播一次，保证时间不漂移。
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(appDidHide:)
                   name:NSApplicationDidHideNotification object:nil];
        [nc addObserver:self selector:@selector(appDidUnhide:)
                   name:NSApplicationDidUnhideNotification object:nil];

        [self start];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self stop];
}

#pragma mark - 心跳

- (NSDate *)currentDate {
    return self.lastTickDate ?: [NSDate date];
}

- (void)start {
    if (self.running) return;
    self.running = YES;

    // 对齐到下一个整秒边界后再以 1s 周期触发，让所有数字时钟同步跳秒。
    [self scheduleTimer];
    // 立即广播一次，避免订阅者要等到下一秒才拿到数据。
    [self fire:nil];
}

- (void)scheduleTimer {
    [self.timer invalidate];

    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    NSTimeInterval fraction = now - floor(now);
    NSTimeInterval delayToNextSecond = (fraction > 0.0) ? (1.0 - fraction) : 0.0;
    NSDate *fireDate = [NSDate dateWithTimeIntervalSinceNow:delayToNextSecond];

    NSTimer *timer = [[NSTimer alloc] initWithFireDate:fireDate
                                              interval:1.0
                                                target:self
                                              selector:@selector(fire:)
                                              userInfo:nil
                                               repeats:YES];
    // Common modes：菜单弹出 / 窗口拖动等 tracking 期间也持续跳动。
    [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
    self.timer = timer;
}

- (void)stop {
    self.running = NO;
    [self.timer invalidate];
    self.timer = nil;
}

- (void)fire:(NSTimer *)timer {
    // 关键：每次都读取真实绝对时间，绝不累加。
    NSDate *now = [NSDate date];
    self.lastTickDate = now;

    [[NSNotificationCenter defaultCenter]
        postNotificationName:WCTimeServiceTickNotification
                      object:self
                    userInfo:@{ WCTimeServiceTickDateKey: now }];
}

#pragma mark - 前后台

- (void)appDidHide:(NSNotification *)note {
    [self stop];
}

- (void)appDidUnhide:(NSNotification *)note {
    // 回到前台：立即基于当前绝对时间重算并广播，然后恢复心跳。
    [self start];
}

@end
