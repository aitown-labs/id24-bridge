#import "Panel.h"

@interface Flipped : NSView
@end
@implementation Flipped
- (BOOL)isFlipped { return YES; }
@end

@interface Meter : NSView
@property double value;
@property double hold;
@end
@implementation Meter
- (void)drawRect:(NSRect)rect {
    CGFloat width = self.bounds.size.width / 48;
    NSColor *idle = [NSColor.labelColor colorWithAlphaComponent:0.10];
    for (int i=0; i<48; i++) {
        double step = i*60./48 - 60;
        NSColor *lit = step >= -3 ? NSColor.systemRedColor :
                       step >= -12 ? NSColor.systemOrangeColor : NSColor.systemGreenColor;
        BOOL held = _hold > -60 && (int)fmin(47, (_hold+60)*48/60) == i;
        [(step < _value || held ? lit : idle) setFill];
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(i*width+0.7,0,width-1.4,18)
                                         xRadius:1.6 yRadius:1.6] fill];
    }
}
@end

@implementation Panel {
    NSTextField *_subtitle, *_value, *_note;
    NSImageView *_icon;
    Meter *_meter;
    NSButton *_quit;
}
- (NSTextField *)label:(NSString *)text rect:(NSRect)rect size:(CGFloat)size
                weight:(CGFloat)weight color:(NSColor *)color {
    NSTextField *l = [NSTextField labelWithString:text];
    l.frame=rect;
    l.font=[NSFont systemFontOfSize:size weight:weight];
    l.textColor=color;
    [self.view addSubview:l];
    return l;
}

- (void)line:(CGFloat)y {
    NSBox *line = [[NSBox alloc] initWithFrame:NSMakeRect(20,y,304,1)];
    line.boxType = NSBoxSeparator;
    [self.view addSubview:line];
}

- (void)loadView {
    self.view = [[Flipped alloc] initWithFrame:NSMakeRect(0,0,344,338)];
    NSColor *main = NSColor.labelColor, *sub = NSColor.secondaryLabelColor;
    _icon = [[NSImageView alloc] initWithFrame:NSMakeRect(19,23,32,32)];
    _icon.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:24 weight:NSFontWeightMedium];
    [self.view addSubview:_icon];
    [self label:@"iD24 Bridge" rect:NSMakeRect(61,14,210,24) size:18 weight:NSFontWeightSemibold color:main];
    _subtitle = [self label:@"" rect:NSMakeRect(61,39,222,20) size:12 weight:NSFontWeightRegular color:sub];
    _toggle = [NSSwitch new];
    [_toggle sizeToFit];
    [_toggle setFrameOrigin:NSMakePoint(324-_toggle.frame.size.width,37-_toggle.frame.size.height/2)];
    [_toggle setAccessibilityLabel:@"转接麦克风"];
    [self.view addSubview:_toggle];
    [self line:72];
    [self label:@"话筒输入" rect:NSMakeRect(20,94,102,22) size:13 weight:NSFontWeightMedium color:main];
    _inputs=[NSSegmentedControl segmentedControlWithLabels:@[@"1 号口",@"2 号口"]
                          trackingMode:NSSegmentSwitchTrackingSelectOne target:nil action:nil];
    _inputs.frame=NSMakeRect(150,88,176,30);
    [_inputs setAccessibilityLabel:@"选择 iD24 输入口"];
    [self.view addSubview:_inputs];
    [self label:@"实时电平" rect:NSMakeRect(20,136,130,20) size:13 weight:NSFontWeightMedium color:main];
    _value = [self label:@"" rect:NSMakeRect(162,136,162,20) size:13 weight:NSFontWeightMedium color:sub];
    _value.font=[NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightMedium];
    _value.alignment=NSTextAlignmentRight;
    _meter=[[Meter alloc] initWithFrame:NSMakeRect(20,161,304,18)];
    [self.view addSubview:_meter];
    for (int i=0;i<=5;i++) {
        NSString *s=[NSString stringWithFormat:@"%d",i*12-60];
        NSTextField *tick=[self label:s rect:NSMakeRect(20+60.8*i-15,184,30,16)
                                size:10 weight:NSFontWeightRegular color:sub];
        tick.alignment=NSTextAlignmentCenter;
        if (!i) { [tick setFrameOrigin:NSMakePoint(20,184)]; tick.alignment=NSTextAlignmentLeft; }
        if (i==5) { [tick setFrameOrigin:NSMakePoint(294,184)]; tick.alignment=NSTextAlignmentRight; }
    }
    [self line:211];
    NSImageView *arrow = [NSImageView imageViewWithImage:[NSImage imageWithSystemSymbolName:@"arrow.right" accessibilityDescription:@"送至"]];
    arrow.frame=NSMakeRect(20,226,16,17);
    arrow.contentTintColor=sub;
    [self.view addSubview:arrow];
    [self label:@"Steam Streaming Microphone" rect:NSMakeRect(43,224,286,20)
          size:13 weight:NSFontWeightMedium color:main];
    _note=[self label:@"" rect:NSMakeRect(20,247,304,43) size:12 weight:NSFontWeightRegular color:sub];
    _note.usesSingleLineMode=NO;
    _note.lineBreakMode=NSLineBreakByCharWrapping;
    _note.maximumNumberOfLines=2;
    _settingsButton=[NSButton buttonWithTitle:@"打开麦克风设置" target:nil action:nil];
    _settingsButton.bezelStyle=NSBezelStyleInline;
    _settingsButton.frame=NSMakeRect(18,298,134,26);
    [self.view addSubview:_settingsButton];
    _quit=[NSButton buttonWithTitle:@"退出" target:NSApp action:@selector(terminate:)];
    _quit.frame=NSMakeRect(225,295,104,32);
    _quit.keyEquivalent=@"q";
    _quit.keyEquivalentModifierMask=NSEventModifierFlagCommand;
    [self.view addSubview:_quit];
    [self displayLevel:-100 heldPeak:-100];
}

- (void)showChannel:(NSInteger)channel active:(BOOL)active waiting:(BOOL)waiting
            message:(NSString *)message settings:(BOOL)settings {
    (void)self.view;
    _inputs.selectedSegment=channel-1;
    _toggle.state=active?NSControlStateValueOn:NSControlStateValueOff;
    _toggle.enabled=_inputs.enabled=!waiting;
    _subtitle.stringValue= waiting ? @"等待麦克风授权…" :
        active ? @"正在转接  ·  48 kHz  ·  双声道" : @"已关闭  ·  48 kHz  ·  双声道";
    _icon.image=[NSImage imageWithSystemSymbolName:active?@"waveform":@"mic.slash.fill" accessibilityDescription:nil];
    _icon.contentTintColor=active?NSColor.systemGreenColor:NSColor.secondaryLabelColor;
    _note.textColor=message?NSColor.systemOrangeColor:NSColor.secondaryLabelColor;
    _note.stringValue=message ?: (active ?
        @"使用系统默认输入的应用可以听到话筒声音。\n右键点菜单栏图标可停止转接。" :
        @"开启后将虚拟麦克风设为系统默认输入。\n关闭时恢复先前的输入设置。");
    _settingsButton.hidden=!settings;
    _quit.title=active?@"停止并退出":@"退出";
    if (!active) [self displayLevel:-100 heldPeak:-100];
}

- (void)displayLevel:(double)db heldPeak:(double)peak {
    _meter.value=db;
    _meter.hold=peak;
    _meter.needsDisplay=YES;
    _value.stringValue=db < -96 ? @"— dBFS" : [NSString stringWithFormat:@"%.1f dBFS",db];
    _value.textColor=db>=-1?NSColor.systemRedColor:NSColor.secondaryLabelColor;
}
@end
