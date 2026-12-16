#import "Panel.h"
#import "Router.h"
#import <AVFoundation/AVFoundation.h>
#import <signal.h>

static volatile sig_atomic_t quitting;
static void handleSignal(int signal) { quitting = 1; }
static NSString *const PortKey = @"inputChannel";

@interface AppDelegate : NSObject <NSApplicationDelegate, NSPopoverDelegate>
@end

@implementation AppDelegate {
    NSStatusItem *_item;
    NSPopover *_popover;
    Panel *_panel;
    Router *_router;
    NSTimer *_heartbeat, *_meter;
    NSInteger _channel;
    BOOL _pending, _permissionError;
    NSUInteger _requestID;
    NSString *_message;
    double _level, _held, _holdUntil;
    NSTimeInterval _nextCheck;
}

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    _router=[Router new];
    _channel=[[NSUserDefaults standardUserDefaults] integerForKey:PortKey] == 1 ? 1 : 2;
    _panel=[Panel new];
    (void)_panel.view;
    _panel.toggle.target=self;
    _panel.toggle.action=@selector(toggle:);
    _panel.inputs.target=self;
    _panel.inputs.action=@selector(changeInput:);
    _panel.settingsButton.target=self;
    _panel.settingsButton.action=@selector(permissions:);
    _popover=[NSPopover new];
    _popover.contentViewController=_panel;
    _popover.contentSize=_panel.view.frame.size;
    _popover.behavior=NSPopoverBehaviorTransient;
    _popover.delegate=self;
    _item=[NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    _item.button.target=self;
    _item.button.action=@selector(clicked:);
    [_item.button sendActionOn:NSEventMaskLeftMouseUp | NSEventMaskRightMouseUp];
    _item.button.imagePosition=NSImageLeft;
    _item.button.font=[NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightSemibold];
    [self refresh];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(sleep:)
                                                        name:NSWorkspaceWillSleepNotification object:nil];
    _heartbeat=[NSTimer timerWithTimeInterval:0.5 target:self selector:@selector(heartbeat:)
                                    userInfo:nil repeats:YES];
    [NSRunLoop.mainRunLoop addTimer:_heartbeat forMode:NSRunLoopCommonModes];
    [self show];
}

- (void)clicked:(id)sender {
    if (NSApp.currentEvent.type==NSEventTypeRightMouseUp ||
        (NSApp.currentEvent.modifierFlags & NSEventModifierFlagControl)) [self toggle:nil];
    else if (_popover.shown) [_popover performClose:nil];
    else [self show];
}

- (void)show {
    if (!_item || _popover.shown) return;
    [NSApp activateIgnoringOtherApps:YES];
    [_popover showRelativeToRect:_item.button.bounds ofView:_item.button preferredEdge:NSRectEdgeMinY];
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)windows {
    [self show]; return YES;
}
- (void)permissions:(id)sender {
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:
        @"x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"]];
}
- (void)popoverDidShow:(NSNotification *)note {
    _meter=[NSTimer timerWithTimeInterval:1./24 target:self selector:@selector(drawMeter:)
                               userInfo:nil repeats:YES];
    [NSRunLoop.mainRunLoop addTimer:_meter forMode:NSRunLoopCommonModes];
    [_router takePeak];
}
- (void)popoverDidClose:(NSNotification *)note { [_meter invalidate]; _meter=nil; }

- (void)drawMeter:(NSTimer *)timer {
    if (!_router.active) return;
    double value=20*log10(fmax([_router takePeak],1e-6));
    double now=NSProcessInfo.processInfo.systemUptime;
    _level=fmax(value,_level-1.6);
    if (value>=_held) { _held=value; _holdUntil=now+0.8; }
    if (now>_holdUntil) _held=fmax(_level,_held-2);
    [_panel displayLevel:_level heldPeak:_held];
}

- (void)refresh {
    BOOL active=_router.active;
    NSString *icon=active?@"mic.fill":(_message?@"exclamationmark.triangle.fill":@"mic.slash.fill");
    _item.button.image=[NSImage imageWithSystemSymbolName:icon accessibilityDescription:@"iD24 Bridge"];
    _item.button.title=[NSString stringWithFormat:@" %ld",(long)_channel];
    _item.button.toolTip=[NSString stringWithFormat:@"iD24 Bridge · %ld 号口 · %@\n左键查看，右键开关",
        (long)_channel,_message ?: (active ? @"正在转接" : @"已关闭")];
    [_panel showChannel:_channel active:active waiting:_pending message:_message settings:_permissionError];
    _level=_held=-100;
    [_panel displayLevel:_level heldPeak:_held];
    _nextCheck=NSProcessInfo.processInfo.systemUptime+1.5;
}

- (void)changeInput:(NSSegmentedControl *)sender {
    if (_pending) return;
    NSInteger next=sender.selectedSegment+1;
    if (next==_channel || (next!=1 && next!=2)) return;
    if (_router.active) _message=[_router selectChannel:next];
    _channel=next;
    [[NSUserDefaults standardUserDefaults] setInteger:next forKey:PortKey];
    [self refresh];
}

- (void)toggle:(id)sender {
    if (_pending) return;
    _message=nil;
    _permissionError=NO;
    if (_router.active) {
        _message=[_router stop];
        [self refresh];
        return;
    }
    AVAuthorizationStatus status=[AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
    if (status==AVAuthorizationStatusNotDetermined) {
        _pending=YES;
        NSUInteger requested=++_requestID;
        [self refresh];
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio completionHandler:^(BOOL granted){
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self->_requestID!=requested) return;
                self->_pending=NO;
                [self startWithPermission:granted];
                [self show];
            });
        }];
    } else [self startWithPermission:status==AVAuthorizationStatusAuthorized];
}

- (void)startWithPermission:(BOOL)granted {
    _permissionError=!granted;
    _message=granted ? [_router start:_channel] : @"请在系统设置中允许 iD24 Bridge 使用麦克风，再开启转接。";
    [self refresh];
    if (_message) [self show];
}

- (void)heartbeat:(NSTimer *)timer {
    if (quitting) { [NSApp terminate:nil]; return; }
    if (!_router.active || NSProcessInfo.processInfo.systemUptime<_nextCheck) return;
    _nextCheck=NSProcessInfo.processInfo.systemUptime+1;
    if ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio]!=AVAuthorizationStatusAuthorized) {
        [_router stop];
        _permissionError=YES;
        _message=@"麦克风权限已关闭，转接已停止。";
    } else _message=[_router checkHealth];
    if (_message) [self refresh];
}

- (void)sleep:(NSNotification *)note {
    if (!_pending && !_router.active) return;
    _requestID++;
    _pending=NO;
    _message=[_router stop] ?: @"Mac 休眠时已停止转接，需要时请重新开启。";
    [self refresh];
}
- (void)applicationWillTerminate:(NSNotification *)note {
    _requestID++;
    [_heartbeat invalidate];
    [_meter invalidate];
    [_router stop];
    [NSStatusBar.systemStatusBar removeStatusItem:_item];
}
@end

int main(void) {
    @autoreleasepool {
        signal(SIGTERM,handleSignal);
        signal(SIGINT,handleSignal);
        [NSApplication sharedApplication];
        __attribute__((objc_precise_lifetime)) AppDelegate *delegate=[AppDelegate new];
        NSApp.delegate=delegate;
        [NSApp run];
    }
    return 0;
}
