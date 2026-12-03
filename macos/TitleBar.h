#import <Cocoa/Cocoa.h>

extern const CGFloat CardTitleBarHeight;

@interface CardTitleBar : NSView
@property(nonatomic, readonly) NSButton *closeControl;
@property(nonatomic, readonly) NSButton *minimizeControl;
@property(nonatomic, readonly) NSButton *fullScreenControl;
- (void)updateForFullScreen:(BOOL)fullScreen;
@end
