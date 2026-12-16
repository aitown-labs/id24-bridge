#import <Cocoa/Cocoa.h>

static NSColor *rgb(unsigned c) {
    return [NSColor colorWithSRGBRed:(c>>16)/255. green:((c>>8)&255)/255. blue:(c&255)/255. alpha:1];
}
int main(void) {
    @autoreleasepool {
        for (int side=16;side<=512;side*=2) for (int scale=1;scale<=2;scale++) {
            int n=side*scale;
            NSBitmapImageRep *rep=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                pixelsWide:n pixelsHigh:n bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
                isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
            NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
            NSAffineTransform *t=[NSAffineTransform transform];
            [t scaleBy:n/1024.]; [t concat];
            NSBezierPath *tile=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(100,100,824,824) xRadius:190 yRadius:190];
            NSGradient *back=[[NSGradient alloc]initWithStartingColor:rgb(0x0b1528) endingColor:rgb(0x324c61)];
            [back drawInBezierPath:tile angle:75];
            [rgb(0x536476) setStroke]; tile.lineWidth=8; [tile stroke];
            int height[]={142,318,502,242,390,188};
            for(int i=0;i<6;i++) {
                int h=height[i];
                NSBezierPath *bar=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(227+i*99,512-h/2,75,h) xRadius:37.5 yRadius:37.5];
                NSGradient *g=[[NSGradient alloc]initWithStartingColor:rgb(i==4?0xff9640:0x0bc6b9)
                                                        endingColor:rgb(i==4?0xffdc89:0xb8ffe6)];
                [g drawInBezierPath:bar angle:90];
            }
            NSString *file=[NSString stringWithFormat:@"build/Bridge.iconset/icon_%dx%d%@.png",side,side,scale==2?@"@2x":@""];
            if (![[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:file atomically:YES]) return 1;
        }
    }
}
