#import "TitleBar.h"

const CGFloat CardTitleBarHeight = 38.0;

static NSColor *Color(unsigned int rgb) {
    return [NSColor colorWithSRGBRed:((rgb >> 16) & 255) / 255.0
                              green:((rgb >> 8) & 255) / 255.0
                               blue:(rgb & 255) / 255.0 alpha:1.0];
}

@interface CardWindowButton : NSButton
@property(nonatomic) NSWindowButton kind;
@property(nonatomic) BOOL showsMark;
@property(nonatomic) BOOL fullScreen;
@end

@implementation CardWindowButton
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (void)highlight:(BOOL)flag { [super highlight:flag]; self.needsDisplay = YES; }

- (NSBezierPath *)outline {
    return [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(NSMidX(self.bounds) - 7.5,
                                                          NSMidY(self.bounds) - 7.5, 15, 15)];
}
- (NSRect)focusRingMaskBounds { return self.bounds; }
- (void)drawFocusRingMask { [[self outline] fill]; }
- (void)drawRect:(NSRect)dirtyRect {
    static const unsigned int fills[] = {0xff6058, 0xffbd2e, 0x29c840};
    NSColor *fill = Color(fills[self.kind]);
    if (self.cell.isHighlighted) fill = [fill blendedColorWithFraction:0.17 ofColor:NSColor.blackColor];
    [fill setFill];
    [[self outline] fill];
    if (!self.showsMark && !self.cell.isHighlighted) return;
    [Color(0x3d3524) setStroke];
    [Color(0x204125) setFill];
    NSPoint center = NSMakePoint(NSMidX(self.bounds), NSMidY(self.bounds));
    NSBezierPath *mark = [NSBezierPath bezierPath];
    mark.lineWidth = 1.25;
    mark.lineCapStyle = NSLineCapStyleRound;
    if (self.kind == NSWindowCloseButton) {
        [mark moveToPoint:NSMakePoint(center.x - 3.5, center.y - 3.5)];
        [mark lineToPoint:NSMakePoint(center.x + 3.5, center.y + 3.5)];
        [mark moveToPoint:NSMakePoint(center.x - 3.5, center.y + 3.5)];
        [mark lineToPoint:NSMakePoint(center.x + 3.5, center.y - 3.5)];
    } else if (self.kind == NSWindowMiniaturizeButton) {
        [mark moveToPoint:NSMakePoint(center.x - 4.5, center.y)];
        [mark lineToPoint:NSMakePoint(center.x + 4.5, center.y)];
    } else {
        CGFloat x = center.x, y = center.y;
        CGFloat a = self.fullScreen ? 0.75 : 3.8;
        CGFloat b = self.fullScreen ? 3.8 : 0.0;
        for (int direction = -1; direction <= 1; direction += 2) {
            [mark moveToPoint:NSMakePoint(x + direction*a, y + direction*a)];
            [mark lineToPoint:NSMakePoint(x + direction*b, y + direction*a)];
            [mark lineToPoint:NSMakePoint(x + direction*a, y + direction*b)];
            [mark closePath];
        }
        [mark fill];
        return;
    }
    [mark stroke];
}
@end

@implementation CardTitleBar {
    NSTextField *_caption;
    NSTrackingArea *_controlsArea;
}
- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.wantsLayer = YES;
        self.layer.backgroundColor = Color(0x204f43).CGColor;
        _closeControl = [self controlAt:7 kind:NSWindowCloseButton title:@"বন্ধ করুন" shortcut:@"⌘W" action:@selector(closeCard:)];
        _minimizeControl = [self controlAt:29 kind:NSWindowMiniaturizeButton title:@"মিনিমাইজ করুন" shortcut:@"⌘M" action:@selector(minimizeCard:)];
        _fullScreenControl = [self controlAt:51 kind:NSWindowZoomButton title:@"পূর্ণ পর্দা" shortcut:@"⌃⌘F" action:@selector(toggleCardFullScreen:)];
        _caption = [NSTextField labelWithString:@"চীনা শব্দকার্ড"];
        _caption.frame = NSMakeRect(77, 8, NSWidth(frame) - 154, 22);
        _caption.autoresizingMask = NSViewWidthSizable;
        _caption.textColor = Color(0xfcfaf3);
        _caption.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
        _caption.alignment = NSTextAlignmentCenter;
        [self addSubview:_caption];
    }
    return self;
}
- (CardWindowButton *)controlAt:(CGFloat)x kind:(NSWindowButton)kind title:(NSString *)title
                      shortcut:(NSString *)shortcut action:(SEL)action {
    CardWindowButton *button = [[CardWindowButton alloc] initWithFrame:NSMakeRect(x, 5, 22, 28)];
    button.kind = kind;
    button.title = @"";
    button.bordered = NO;
    button.focusRingType = NSFocusRingTypeExterior;
    button.toolTip = [NSString stringWithFormat:@"%@ (%@)", title, shortcut];
    [button setAccessibilityLabel:title];
    button.target = self;
    button.action = action;
    [self addSubview:button];
    return button;
}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_controlsArea) [self removeTrackingArea:_controlsArea];
    _controlsArea = [[NSTrackingArea alloc] initWithRect:NSMakeRect(7, 5, 66, 28)
        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways owner:self userInfo:nil];
    [self addTrackingArea:_controlsArea];
}
- (void)showMarks:(BOOL)visible {
    for (CardWindowButton *button in @[_closeControl, _minimizeControl, _fullScreenControl]) {
        button.showsMark = visible;
        button.needsDisplay = YES;
    }
}
- (void)mouseEntered:(NSEvent *)event { [self showMarks:YES]; }
- (void)mouseExited:(NSEvent *)event { [self showMarks:NO]; }
- (void)updateForFullScreen:(BOOL)fullScreen {
    ((CardWindowButton *)_fullScreenControl).fullScreen = fullScreen;
    NSString *label = fullScreen ? @"পূর্ণ পর্দা থেকে ফিরুন" : @"পূর্ণ পর্দা";
    _fullScreenControl.toolTip = [label stringByAppendingString:@" (⌃⌘F)"];
    [_fullScreenControl setAccessibilityLabel:label];
    _fullScreenControl.needsDisplay = YES;
}
- (void)closeCard:(id)sender { [self.window close]; }
- (void)minimizeCard:(id)sender { [NSApp sendAction:@selector(minimizeCardWindow:) to:self.window.delegate from:sender]; }
- (void)toggleCardFullScreen:(id)sender { [NSApp sendAction:@selector(toggleCardWindowFullScreen:) to:self.window.delegate from:sender]; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (NSView *)hitTest:(NSPoint)point {
    NSView *hit = [super hitTest:point];
    return (hit == _caption) ? self : hit;
}
- (void)mouseDown:(NSEvent *)event { [self.window performWindowDragWithEvent:event]; }
@end
