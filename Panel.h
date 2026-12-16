#import <Cocoa/Cocoa.h>

@interface Panel : NSViewController
@property (nonatomic, readonly) NSSwitch *toggle;
@property (nonatomic, readonly) NSSegmentedControl *inputs;
@property (nonatomic, readonly) NSButton *settingsButton;
- (void)showChannel:(NSInteger)channel active:(BOOL)active waiting:(BOOL)waiting
            message:(NSString *)message settings:(BOOL)settings;
- (void)displayLevel:(double)db heldPeak:(double)peak;
@end
