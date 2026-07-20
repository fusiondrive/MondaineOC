//
//  AppDelegate.m
//  MondaineOC
//
//  Created by Steve on 2025/6/29.
//

#import "AppDelegate.h"
#import "AppState.h"
#import "WindowStyleManager.h"
#import "WorldClockPadViewController.h"
#import "WCTimeService.h"
#import "WCCityStore.h"
#import "WCLocationService.h"

@interface AppDelegate ()
@property (strong) NSWindow *window;
@property (strong) WorldClockPadViewController *rootController;
@end

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)aNotification {
    // 启动共享服务：时间源（自启动）、城市持久化、定位。
    [WCTimeService sharedService];
    [WCCityStore sharedStore];
    [[WCLocationService sharedService] start];

    self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1024, 768)
                                              styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
    [self.window setTitle:@"MondaineOC — Clock"];
    [self.window center];
    self.window.minSize = NSMakeSize(720, 520);

    // 本应用只有多地区世界时钟功能：主入口直接是 World Clock 页（无底部四段选单）。
    // 用 contentViewController 承载，便于全屏时钟以“替换 controller”方式进入/返回。
    self.rootController = [[WorldClockPadViewController alloc] init];
    self.window.contentViewController = self.rootController;

    [self.window makeKeyAndOrderFront:nil];

    // 保留悬浮小组件模式的窗口样式切换（右键菜单触发）。
    [WindowStyleManager syncWithAppStateForWindow:self.window animated:NO];
    [[NSNotificationCenter defaultCenter]
        addObserver:self selector:@selector(widgetModeDidChange:)
               name:AppStateWidgetModeDidChangeNotification object:nil];
}

- (void)widgetModeDidChange:(NSNotification *)notification {
    [WindowStyleManager syncWithAppStateForWindow:self.window animated:YES];
}

- (void)applicationWillTerminate:(NSNotification *)aNotification {}
- (BOOL)applicationSupportsSecureRestorableState:(NSApplication *)app { return YES; }
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender { return YES; }

@end
