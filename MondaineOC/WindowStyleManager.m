//
//  WindowStyleManager.m
//  MondaineOC
//

#import "WindowStyleManager.h"
#import "AppState.h"
#import "WCGlass.h"
#import <objc/runtime.h>

static const NSWindowStyleMask kNormalStyleMask =
    NSWindowStyleMaskTitled         |
    NSWindowStyleMaskClosable       |
    NSWindowStyleMaskResizable      |
    NSWindowStyleMaskMiniaturizable;

static const NSTimeInterval kTransitionDuration = 0.25;
static void *kPendingWidgetModeKey = &kPendingWidgetModeKey;
static void *kPendingAnimationKey = &kPendingAnimationKey;
static void *kFullscreenExitObserverKey = &kFullscreenExitObserverKey;
static void *kIsExitingFullscreenKey = &kIsExitingFullscreenKey;

@implementation WindowStyleManager

#pragma mark - Public API

+ (void)applyWidgetMode:(BOOL)widgetMode
               toWindow:(NSWindow *)window
               animated:(BOOL)animated {
    if (!window) return;

    if ([self _windowIsFullscreen:window]) {
        [self _queueModeChangeForWindow:window widgetMode:widgetMode animated:animated];
        [self _beginFullscreenExitIfNeededForWindow:window];
        return;
    }

    if (animated) {
        [self performTransitionOnWindow:window block:^{
            if (widgetMode) {
                [self _applyWidgetModeToWindow:window];
            } else {
                [self _applyNormalModeToWindow:window];
            }
        }];
    } else {
        if (widgetMode) {
            [self _applyWidgetModeToWindow:window];
        } else {
            [self _applyNormalModeToWindow:window];
        }
    }
}

+ (void)syncWithAppStateForWindow:(NSWindow *)window animated:(BOOL)animated {
    BOOL widgetMode = [AppState sharedState].isWidgetMode;
    [self applyWidgetMode:widgetMode toWindow:window animated:animated];
}

#pragma mark - Private: Fullscreen Coordination

+ (BOOL)_windowIsFullscreen:(NSWindow *)window {
    return (window.styleMask & NSWindowStyleMaskFullScreen) == NSWindowStyleMaskFullScreen;
}

+ (void)_queueModeChangeForWindow:(NSWindow *)window
                       widgetMode:(BOOL)widgetMode
                         animated:(BOOL)animated {
    objc_setAssociatedObject(window,
                             kPendingWidgetModeKey,
                             @(widgetMode),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(window,
                             kPendingAnimationKey,
                             @(animated),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

+ (void)_beginFullscreenExitIfNeededForWindow:(NSWindow *)window {
    NSNumber *isExitingFullscreen = objc_getAssociatedObject(window, kIsExitingFullscreenKey);
    if (isExitingFullscreen.boolValue) {
        return;
    }

    objc_setAssociatedObject(window,
                             kIsExitingFullscreenKey,
                             @YES,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    id observer = [[NSNotificationCenter defaultCenter]
        addObserverForName:NSWindowDidExitFullScreenNotification
                    object:window
                     queue:nil
                usingBlock:^(NSNotification * _Nonnull note) {
        [self _handleWindowDidExitFullscreen:window];
    }];

    objc_setAssociatedObject(window,
                             kFullscreenExitObserverKey,
                             observer,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    [window toggleFullScreen:nil];
}

+ (void)_handleWindowDidExitFullscreen:(NSWindow *)window {
    id observer = objc_getAssociatedObject(window, kFullscreenExitObserverKey);
    if (observer) {
        [[NSNotificationCenter defaultCenter] removeObserver:observer];
    }

    NSNumber *pendingWidgetMode = objc_getAssociatedObject(window, kPendingWidgetModeKey);
    NSNumber *pendingAnimation = objc_getAssociatedObject(window, kPendingAnimationKey);

    objc_setAssociatedObject(window, kFullscreenExitObserverKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(window, kIsExitingFullscreenKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(window, kPendingWidgetModeKey, nil, OBJC_ASSOCIATION_ASSIGN);
    objc_setAssociatedObject(window, kPendingAnimationKey, nil, OBJC_ASSOCIATION_ASSIGN);

    if (!pendingWidgetMode) {
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        [self applyWidgetMode:pendingWidgetMode.boolValue
                     toWindow:window
                     animated:pendingAnimation.boolValue];
    });
}

#pragma mark - Private: Apply Widget Mode

/// Configures the window as a floating, borderless, transparent widget.
+ (void)_applyWidgetModeToWindow:(NSWindow *)window {
    window.styleMask = NSWindowStyleMaskBorderless;

    window.backgroundColor = NSColor.clearColor;
    window.opaque = NO;
    window.hasShadow = YES;

    // NSFloatingWindowLevel sits above normal windows but below panels and menus.
    window.level = NSFloatingWindowLevel;

    window.collectionBehavior =
        NSWindowCollectionBehaviorCanJoinAllSpaces |
        NSWindowCollectionBehaviorStationary       |
        NSWindowCollectionBehaviorIgnoresCycle;

    // Allow drag-to-move since there is no title bar.
    window.movableByWindowBackground = YES;

    NSView *contentView = window.contentView;
    contentView.wantsLayer = YES;
    contentView.layer.cornerRadius = 32.0;
    contentView.layer.cornerCurve = kCACornerCurveContinuous;
    contentView.layer.masksToBounds = YES;

    [window makeKeyAndOrderFront:nil];

    // Force AppKit to recompute the shadow shape from the masked, rounded content view.
    [window invalidateShadow];
}

#pragma mark - Private: Apply Normal Mode

/// Restores the window to its standard titled, opaque, normal-level state.
+ (void)_applyNormalModeToWindow:(NSWindow *)window {
    window.styleMask = kNormalStyleMask;
    if (WCUseGlassStyle()) {
        // Liquid Glass：内容延伸到标题栏下，标题栏透明、隐藏窗口标题（页内有大标题）。
        window.styleMask |= NSWindowStyleMaskFullSizeContentView;
        window.titlebarAppearsTransparent = YES;
        window.titleVisibility = NSWindowTitleHidden;
    }

    window.backgroundColor = NSColor.windowBackgroundColor;
    if (WCUseGlassStyle()) {
        // Glass 主页是深色底：窗口底色与之一致，转场/重排时未绘制的帧不会闪浅灰。
        NSColor *mapBase = [NSColor colorWithSRGBRed:0x3F/255.0 green:0x45/255.0 blue:0x4A/255.0 alpha:1.0];   // kWCColorMapBase
        window.backgroundColor = [mapBase blendedColorWithFraction:0.12 ofColor:NSColor.blackColor];          // 同主页底色
    }
    window.opaque = YES;
    window.hasShadow = YES;

    window.level = NSNormalWindowLevel;
    window.collectionBehavior = NSWindowCollectionBehaviorDefault;
    window.movableByWindowBackground = NO;

    NSView *contentView = window.contentView;
    contentView.layer.cornerRadius = 0.0;
    contentView.layer.masksToBounds = NO;

    [window makeKeyAndOrderFront:nil];
}

#pragma mark - Private: Transition Animation

/// Wraps a style-mutation block in a fade-out/in animation.
/// Mutating styleMask mid-animation causes visual artifacts; the fade hides them.
+ (void)performTransitionOnWindow:(NSWindow *)window block:(void (^)(void))styleBlock {
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
        context.duration = kTransitionDuration;
        window.animator.alphaValue = 0.0;
    } completionHandler:^{
        styleBlock();
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
            context.duration = kTransitionDuration;
            window.animator.alphaValue = 1.0;
        } completionHandler:nil];
    }];
}

@end
