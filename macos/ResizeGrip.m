#import "ResizeGrip.h"

const CGFloat CardResizeGripSize = 24;

@implementation CardResizeGrip {
    NSPoint _startPoint;
    NSRect _startFrame;
    NSSize _maximumSize;
    BOOL _dragging;
}

- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.toolTip = @"উইন্ডো ছোট-বড় করতে টানুন";
        [self setAccessibilityElement:YES];
        [self setAccessibilityRole:NSAccessibilityGrowAreaRole];
        [self setAccessibilityLabel:self.toolTip];
    }
    return self;
}

- (void)drawRect:(NSRect)dirtyRect {
    NSBezierPath *ridges = [NSBezierPath bezierPath];
    for (CGFloat length = 3; length <= 13; length += 5) {
        [ridges moveToPoint:NSMakePoint(NSWidth(self.bounds) - 5 - length, 4.5)];
        [ridges lineToPoint:NSMakePoint(NSWidth(self.bounds) - 5, 4.5 + length)];
    }
    ridges.lineWidth = 1.8;
    ridges.lineCapStyle = NSLineCapStyleRound;
    [[NSColor colorWithSRGBRed:0.27 green:0.40 blue:0.34 alpha:1] setStroke];
    [ridges stroke];
}

- (NSView *)hitTest:(NSPoint)point {
    NSPoint local = [self convertPoint:point fromView:self.superview];
    return local.x >= local.y ? [super hitTest:point] : nil;
}

- (void)resetCursorRects {
    [super resetCursorRects];
    NSCursor *cursor;
    if (@available(macOS 15.0, *)) {
        cursor = [NSCursor frameResizeCursorFromPosition:NSCursorFrameResizePositionBottomRight
                                            inDirections:NSCursorFrameResizeDirectionsAll];
    } else {
        NSImage *arrows = [NSImage imageWithSystemSymbolName:@"arrow.up.left.and.arrow.down.right"
                                    accessibilityDescription:nil];
        cursor = [[NSCursor alloc] initWithImage:arrows
                                         hotSpot:NSMakePoint(arrows.size.width / 2, arrows.size.height / 2)];
    }
    // Match the triangular hit area so the neighbouring button keeps its own cursor.
    for (CGFloat y = 0; y < CardResizeGripSize; y += 1) {
        [self addCursorRect:NSMakeRect(y, y, CardResizeGripSize - y, 1) cursor:cursor];
    }
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (BOOL)mouseDownCanMoveWindow { return NO; }

- (void)mouseDown:(NSEvent *)event {
    if (self.window.styleMask & NSWindowStyleMaskFullScreen) return;
    _dragging = YES;
    _startPoint = [self.window convertPointToScreen:event.locationInWindow];
    _startFrame = self.window.frame;
    NSScreen *screen = self.window.screen ?: NSScreen.mainScreen;
    _maximumSize = self.window.maxSize;
    if (screen) {
        NSRect visible = screen.visibleFrame;
        CGFloat roomRight = NSMaxX(visible) - NSMinX(_startFrame);
        CGFloat roomBelow = NSMaxY(_startFrame) - NSMinY(visible);
        _maximumSize.width = MIN(_maximumSize.width, MAX(roomRight, NSWidth(_startFrame)));
        _maximumSize.height = MIN(_maximumSize.height, MAX(roomBelow, NSHeight(_startFrame)));
    }
}

- (void)mouseDragged:(NSEvent *)event {
    if (!_dragging || self.window.styleMask & NSWindowStyleMaskFullScreen) return;
    NSPoint point = [self.window convertPointToScreen:event.locationInWindow];
    CGFloat width = NSWidth(_startFrame) + point.x - _startPoint.x;
    CGFloat height = NSHeight(_startFrame) - point.y + _startPoint.y;
    NSSize minimum = self.window.minSize;
    width = round(MIN(_maximumSize.width, MAX(minimum.width, width)));
    height = round(MIN(_maximumSize.height, MAX(minimum.height, height)));
    NSRect frame = NSMakeRect(NSMinX(_startFrame), NSMaxY(_startFrame) - height, width, height);
    [self.window setFrame:frame display:YES];
}

- (void)mouseUp:(NSEvent *)event {
    [self mouseDragged:event];
    _dragging = NO;
}
@end
