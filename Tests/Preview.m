#import "../Panel.h"
@interface Backdrop : NSView
@end
@implementation Backdrop
- (void)drawRect:(NSRect)rect {
    [NSColor.windowBackgroundColor setFill];
    NSRectFill(rect);
}
@end
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        for (int i=0;i<4;i++) {
            Panel *panel=[Panel new];
            NSAppearance *appearance=[NSAppearance appearanceNamed:i%2?NSAppearanceNameDarkAqua:NSAppearanceNameAqua];
            NSWindow *window=[[NSWindow alloc] initWithContentRect:panel.view.frame styleMask:0 backing:NSBackingStoreBuffered defer:NO];
            window.appearance=appearance;
            Backdrop *backdrop=[[Backdrop alloc] initWithFrame:panel.view.frame];
            window.contentView=backdrop;
            [backdrop addSubview:panel.view];
            [panel showChannel:i==3?1:2 active:i==1 waiting:NO
                       message:i==2?@"请在系统设置中允许 iD24 Bridge 使用麦克风，再开启转接。":nil settings:i==2];
            if(i==1) [panel displayLevel:-10.5 heldPeak:-3.0];
            [panel.view layoutSubtreeIfNeeded];
            NSBitmapImageRep *rep=[backdrop bitmapImageRepForCachingDisplayInRect:panel.view.bounds];
            [backdrop cacheDisplayInRect:panel.view.bounds toBitmapImageRep:rep];
            [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
                writeToFile:[NSString stringWithFormat:@"build/preview%d.png",i] atomically:YES];
        }
    }
}
