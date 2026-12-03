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
    return [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(NSMidX(self.bounds) - 6,
                                                          NSMidY(self.bounds) - 6, 12, 12)];
}
- (NSRect)focusRingMaskBounds { return self.bounds; }
- (void)drawFocusRingMask { [[self outline] fill]; }
- (void)drawRect:(NSRect)dirtyRect {
    static const unsigned int fills[] = {0xff6058, 0xffbd2e, 0x29c840};
    NSColor *fill = Color(fills[self.kind]);
    if (self.cell.isHighlighted) fill = [fill blendedColorWithFraction:0.17 ofColor:NSColor.blackColor];
    [fill setFill];
    NSBezierPath *disc = [self outline];
    [disc fill];
    [[NSColor colorWithWhite:0 alpha:0.16] setStroke];
    disc.lineWidth = 0.65;
    [disc stroke];
    if (!self.showsMark && !self.cell.isHighlighted && self.window.firstResponder != self) return;
    [Color(0x3d3524) setStroke];
    [Color(0x204125) setFill];
    NSPoint center = NSMakePoint(NSMidX(self.bounds), NSMidY(self.bounds));
    NSBezierPath *mark = [NSBezierPath bezierPath];
    mark.lineWidth = 1.15;
    mark.lineCapStyle = NSLineCapStyleRound;
    if (self.kind == NSWindowCloseButton) {
        [mark moveToPoint:NSMakePoint(center.x - 2.7, center.y - 2.7)];
        [mark lineToPoint:NSMakePoint(center.x + 2.7, center.y + 2.7)];
        [mark moveToPoint:NSMakePoint(center.x - 2.7, center.y + 2.7)];
        [mark lineToPoint:NSMakePoint(center.x + 2.7, center.y - 2.7)];
    } else if (self.kind == NSWindowMiniaturizeButton) {
        [mark moveToPoint:NSMakePoint(center.x - 3.3, center.y)];
        [mark lineToPoint:NSMakePoint(center.x + 3.3, center.y)];
    } else {
        CGFloat x = center.x, y = center.y;
        CGFloat a = self.fullScreen ? 0.5 : 3.0;
        CGFloat b = self.fullScreen ? 3.0 : -0.25;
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
        _closeControl = [self controlAt:7 kind:NSWindowCloseButton title:@"বন্ধ করুন" shortcut:@"⌘W" action:@selector(closeCard:)];
        _minimizeControl = [self controlAt:29 kind:NSWindowMiniaturizeButton title:@"মিনিমাইজ করুন" shortcut:@"⌘M" action:@selector(minimizeCard:)];
        _fullScreenControl = [self controlAt:51 kind:NSWindowZoomButton title:@"পূর্ণ পর্দা" shortcut:@"⌃⌘F" action:@selector(toggleCardFullScreen:)];
        _caption = [NSTextField labelWithString:@"চীনা শব্দকার্ড"];
        _caption.translatesAutoresizingMaskIntoConstraints = NO;
        _caption.textColor = Color(0x36394d);
        _caption.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
        _caption.alignment = NSTextAlignmentCenter;
        [self addSubview:_caption];
        [NSLayoutConstraint activateConstraints:@[
            [_caption.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_caption.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_caption.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.leadingAnchor constant:76]
        ]];
    }
    return self;
}
- (void)drawRect:(NSRect)dirtyRect {
    [Color(0xfbfaf7) setFill];
    NSRectFill(self.bounds);
    [Color(0xdad9df) setFill];
    NSRectFill(NSMakeRect(0, 0, NSWidth(self.bounds), 1 / MAX(1, self.window.backingScaleFactor)));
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
