#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#import <math.h>
#import "TitleBar.h"
#import "ResizeGrip.h"

static NSString *const CardKey = @"CurrentCardIndex";
static NSString *const FrameKey = @"CardWindowFrame";
static const NSSize InitialSize = {348, 440};
static const NSSize MinimumSize = {250, 246};

@interface CardApp : NSObject <NSApplicationDelegate, NSWindowDelegate,
                               WKScriptMessageHandler, WKNavigationDelegate>
@property(nonatomic, strong) NSWindow *panel;
@property(nonatomic, strong) WKWebView *webView;
@property(nonatomic, strong) NSURL *webDirectory;
@property(nonatomic, strong) CardTitleBar *cardTitleBar;
@property(nonatomic, strong) CardResizeGrip *resizeGrip;
@property(nonatomic) BOOL changingFullScreen;
@property(nonatomic) BOOL minimizeAfterFullScreen;
@end

@implementation CardApp

- (void)createMenus {
    NSMenu *menuBar = [[NSMenu alloc] init];
    NSMenuItem *appItem = [[NSMenuItem alloc] init];
    [menuBar addItem:appItem];
    NSMenu *appMenu = [[NSMenu alloc] initWithTitle:@"Hanzi Cards"];
    [appMenu addItemWithTitle:@"Hanzi Cards বন্ধ করুন"
                       action:@selector(terminate:) keyEquivalent:@"q"];
    appItem.submenu = appMenu;

    NSMenuItem *editItem = [[NSMenuItem alloc] init];
    [menuBar addItem:editItem];
    NSMenu *editMenu = [[NSMenu alloc] initWithTitle:@"সম্পাদনা"];
    [editMenu addItemWithTitle:@"কাট" action:@selector(cut:) keyEquivalent:@"x"];
    [editMenu addItemWithTitle:@"কপি" action:@selector(copy:) keyEquivalent:@"c"];
    [editMenu addItemWithTitle:@"পেস্ট" action:@selector(paste:) keyEquivalent:@"v"];
    [editMenu addItemWithTitle:@"সব নির্বাচন করুন" action:@selector(selectAll:) keyEquivalent:@"a"];
    [editMenu addItem:NSMenuItem.separatorItem];
    [editMenu addItemWithTitle:@"কার্ড খুঁজুন…" action:@selector(focusCardSearch:) keyEquivalent:@"k"].target = self;
    editItem.submenu = editMenu;

    NSMenuItem *windowItem = [[NSMenuItem alloc] init];
    [menuBar addItem:windowItem];
    NSMenu *windowMenu = [[NSMenu alloc] initWithTitle:@"উইন্ডো"];
    [windowMenu addItemWithTitle:@"উইন্ডো বন্ধ করুন"
                          action:@selector(performClose:) keyEquivalent:@"w"];
    [windowMenu addItemWithTitle:@"মিনিমাইজ করুন"
                          action:@selector(minimizeCardWindow:) keyEquivalent:@"m"].target = self;
    NSMenuItem *screenItem = [windowMenu addItemWithTitle:@"পূর্ণ পর্দা বদলান"
                                                 action:@selector(toggleCardWindowFullScreen:) keyEquivalent:@"f"];
    screenItem.target = self;
    screenItem.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagControl;
    windowItem.submenu = windowMenu;
    NSApp.mainMenu = menuBar;
}

- (void)focusCardSearch:(id)sender {
    [self.panel makeFirstResponder:self.webView];
    [self.webView evaluateJavaScript:@"window.focusCardSearch?.()" completionHandler:nil];
}

- (void)restoreFrame {
    NSScreen *screen = NSScreen.mainScreen ?: NSScreen.screens.firstObject;
    if (!screen) return;

    NSString *stored = [NSUserDefaults.standardUserDefaults stringForKey:FrameKey];
    NSRect frame = stored ? NSRectFromString(stored) : NSZeroRect;
    CGFloat bestArea = 0;
    for (NSScreen *candidate in NSScreen.screens) {
        NSRect overlap = NSIntersectionRect(frame, candidate.visibleFrame);
        CGFloat area = NSWidth(overlap) * NSHeight(overlap);
        if (area > bestArea) {
            bestArea = area;
            screen = candidate;
        }
    }

    NSRect visible = screen.visibleFrame;
    if (bestArea == 0) {
        frame = self.panel.frame;
        frame.origin = NSMakePoint(NSMaxX(visible) - NSWidth(frame) - 16,
                                   NSMaxY(visible) - NSHeight(frame) - 16);
    }
    NSSize minimumContent = NSMakeSize(MinimumSize.width, MinimumSize.height + CardTitleBarHeight);
    NSRect minFrame = (NSRect){NSZeroPoint, minimumContent};
    frame.size.width = MIN(MAX(NSWidth(frame), NSWidth(minFrame)), NSWidth(visible));
    frame.size.height = MIN(MAX(NSHeight(frame), NSHeight(minFrame)), NSHeight(visible));
    frame.origin.x = MAX(NSMinX(visible), MIN(NSMinX(frame), NSMaxX(visible) - NSWidth(frame)));
    frame.origin.y = MAX(NSMinY(visible), MIN(NSMinY(frame), NSMaxY(visible) - NSHeight(frame)));
    [self.panel setFrame:frame display:NO];
}

- (void)saveFrame {
    if (self.panel && !self.changingFullScreen && !(self.panel.styleMask & NSWindowStyleMaskFullScreen)) {
        [NSUserDefaults.standardUserDefaults setObject:NSStringFromRect(self.panel.frame)
                                              forKey:FrameKey];
    }
}

- (void)useFloatingWindowMode {
    self.panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                                    NSWindowCollectionBehaviorFullScreenAuxiliary;
    self.panel.level = NSFloatingWindowLevel;
}

- (void)toggleCardWindowFullScreen:(id)sender {
    if (self.changingFullScreen) return;
    if (!(self.panel.styleMask & NSWindowStyleMaskFullScreen)) {
        [self saveFrame];
        self.changingFullScreen = YES;
        self.panel.level = NSNormalWindowLevel;
        self.panel.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary;
    }
    [self.panel toggleFullScreen:sender];
}

- (void)minimizeCardWindow:(id)sender {
    if (self.changingFullScreen) return;
    if (self.panel.styleMask & NSWindowStyleMaskFullScreen) {
        self.minimizeAfterFullScreen = YES;
        [self toggleCardWindowFullScreen:sender];
    } else {
        [self.panel miniaturize:sender];
    }
}

- (void)windowWillEnterFullScreen:(NSNotification *)notification {
    self.changingFullScreen = YES;
    self.resizeGrip.hidden = YES;
}
- (void)windowDidEnterFullScreen:(NSNotification *)notification {
    self.changingFullScreen = NO;
    [self.cardTitleBar updateForFullScreen:YES];
}
- (void)windowDidFailToEnterFullScreen:(NSWindow *)window {
    [self useFloatingWindowMode];
    self.resizeGrip.hidden = NO;
    self.changingFullScreen = NO;
}
- (void)windowWillExitFullScreen:(NSNotification *)notification { self.changingFullScreen = YES; }
- (void)windowDidExitFullScreen:(NSNotification *)notification {
    [self useFloatingWindowMode];
    self.resizeGrip.hidden = NO;
    [self.cardTitleBar updateForFullScreen:NO];
    self.changingFullScreen = NO;
    if (self.minimizeAfterFullScreen) {
        self.minimizeAfterFullScreen = NO;
        [self.panel miniaturize:nil];
    }
}
- (void)windowDidFailToExitFullScreen:(NSWindow *)window {
    self.changingFullScreen = NO;
    self.minimizeAfterFullScreen = NO;
}

- (void)refreshBridge {
    NSInteger index = MAX(0, [NSUserDefaults.standardUserDefaults integerForKey:CardKey]);
    NSString *script = [NSString stringWithFormat:
        @"Object.defineProperty(window, 'flashcardHost', { value: Object.freeze({"
          "initialIndex: %ld,"
          "saveIndex(n) { if (Number.isSafeInteger(n) && n >= 0)"
          " window.webkit.messageHandlers.saveIndex.postMessage(n); },"
          "close() { window.webkit.messageHandlers.closeCardWindow.postMessage(true); }"
        "}) });", (long)index];
    WKUserContentController *controller = self.webView.configuration.userContentController;
    [controller removeAllUserScripts];
    [controller addUserScript:[[WKUserScript alloc] initWithSource:script
                        injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                     forMainFrameOnly:YES]];
}

- (void)loadCards {
    [self refreshBridge];
    NSURL *index = [self.webDirectory URLByAppendingPathComponent:@"index.html"];
    [self.webView loadFileURL:index allowingReadAccessToURL:self.webDirectory];
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [self createMenus];
    NSRect contentFrame = NSMakeRect(0, 0, InitialSize.width, InitialSize.height + CardTitleBarHeight);
    self.panel = [[NSWindow alloc] initWithContentRect:contentFrame
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                  NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable |
                  NSWindowStyleMaskFullSizeContentView
          backing:NSBackingStoreBuffered defer:NO];
    self.panel.title = @"চীনা শব্দকার্ড";
    [self useFloatingWindowMode];
    self.panel.hidesOnDeactivate = NO;
    self.panel.releasedWhenClosed = NO;
    self.panel.minSize = NSMakeSize(MinimumSize.width, MinimumSize.height + CardTitleBarHeight);
    self.panel.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    self.panel.titlebarAppearsTransparent = YES;
    self.panel.titleVisibility = NSWindowTitleHidden;
    if (@available(macOS 11.0, *)) self.panel.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    for (NSNumber *type in @[@(NSWindowCloseButton), @(NSWindowMiniaturizeButton), @(NSWindowZoomButton)]) {
        [self.panel standardWindowButton:type.unsignedIntegerValue].hidden = YES;
    }
    [self.panel setFrame:contentFrame display:NO];
    self.panel.backgroundColor = [NSColor colorWithSRGBRed:251/255.0 green:250/255.0
                                                      blue:247/255.0 alpha:1];
    [self restoreFrame];
    self.panel.delegate = self;

    WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
    config.websiteDataStore = WKWebsiteDataStore.nonPersistentDataStore;
    [config.userContentController addScriptMessageHandler:self name:@"saveIndex"];
    [config.userContentController addScriptMessageHandler:self name:@"closeCardWindow"];
    NSView *container = self.panel.contentView;
    NSRect area = container.bounds;
    NSRect titleRect, webRect;
    NSDivideRect(area, &titleRect, &webRect, CardTitleBarHeight, NSMaxYEdge);
    self.webView = [[WKWebView alloc] initWithFrame:webRect configuration:config];
    self.webView.underPageBackgroundColor = self.panel.backgroundColor;
    self.webView.navigationDelegate = self;
    self.webView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [container addSubview:self.webView];
    NSRect gripRect = NSMakeRect(NSMaxX(area) - CardResizeGripSize, NSMinY(area),
                                 CardResizeGripSize, CardResizeGripSize);
    self.resizeGrip = [[CardResizeGrip alloc] initWithFrame:gripRect];
    self.resizeGrip.autoresizingMask = NSViewMinXMargin | NSViewMaxYMargin;
    [container addSubview:self.resizeGrip];
    self.cardTitleBar = [[CardTitleBar alloc] initWithFrame:titleRect];
    self.cardTitleBar.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
    [container addSubview:self.cardTitleBar];
    self.webDirectory = [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"web"
                                                                         isDirectory:YES];
    [self loadCards];
    [self.panel makeKeyAndOrderFront:nil];
    [self.panel makeFirstResponder:self.webView];
    [NSApp activateIgnoringOtherApps:YES];
}

- (void)userContentController:(WKUserContentController *)controller
      didReceiveScriptMessage:(WKScriptMessage *)message {
    if (!message.frameInfo.isMainFrame) return;
    if ([message.name isEqualToString:@"saveIndex"] && [message.body isKindOfClass:NSNumber.class]) {
        double value = [message.body doubleValue];
        if (isfinite(value) && value >= 0 && value <= INT_MAX && floor(value) == value) {
            [NSUserDefaults.standardUserDefaults setInteger:(NSInteger)value forKey:CardKey];
        }
    } else if ([message.name isEqualToString:@"closeCardWindow"]) {
        if (self.panel.styleMask & NSWindowStyleMaskFullScreen) {
            [self toggleCardWindowFullScreen:nil];
        } else if (!self.changingFullScreen) {
            [self.panel close];
        }
    }
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    [self loadCards];
}

- (void)windowDidMove:(NSNotification *)notification { [self saveFrame]; }
- (void)windowDidResize:(NSNotification *)notification { [self saveFrame]; }
- (void)windowWillClose:(NSNotification *)notification { [self saveFrame]; }
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender { return YES; }

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)visible {
    if (self.panel.miniaturized) [self.panel deminiaturize:nil];
    [self.panel makeKeyAndOrderFront:nil];
    return YES;
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    [self saveFrame];
    [NSUserDefaults.standardUserDefaults synchronize];
}
@end

int main(void) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        __attribute__((objc_precise_lifetime)) CardApp *delegate = [[CardApp alloc] init];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
