// Exercise rollback and mid-session failures without touching an actual device.
#import "../AudioPipe.h"
#import <Foundation/Foundation.h>
#include <assert.h>
enum { Mic=101, Virtual=102, Other=103 };
static UInt32 input=Mic, output=Mic;
static double micHz=48000, steamHz=44100;
static BOOL missing, rejectInput, failStart;
static unsigned live;
static OSStatus readFake(UInt32 device, const AudioObjectPropertyAddress *address,
                         UInt32 unused, void *q, UInt32 *size, void *out) {
    switch (address->mSelector) {
        case kAudioHardwarePropertyDevices: {
            UInt32 devices[]={Mic,missing?0:Virtual};
            memcpy(out,devices,sizeof devices); break;
        }
        case kAudioDevicePropertyDeviceUID:
            *(CFStringRef *)out=CFRetain(device==Mic?CFSTR("AppleUSBAudioEngine:Audient:Audient iD24:test"):
                                        device==Virtual?CFSTR("SteamStreamingMicrophone_UID"):CFSTR("Other"));
            break;
        case kAudioHardwarePropertyDefaultInputDevice: *(UInt32 *)out=input; break;
        case kAudioHardwarePropertyDefaultOutputDevice: *(UInt32 *)out=output; break;
        case kAudioDevicePropertyNominalSampleRate: *(double *)out=device==Mic?micHz:steamHz; break;
        case kAudioDevicePropertyStreamFormat: {
            unsigned channels=device==Mic?12:2;
            *(AudioStreamBasicDescription *)out=(AudioStreamBasicDescription){
                .mSampleRate=device==Mic?micHz:steamHz, .mFormatID=kAudioFormatLinearPCM,
                .mFormatFlags=kAudioFormatFlagIsFloat,.mBitsPerChannel=32,
                .mChannelsPerFrame=channels,.mBytesPerFrame=channels*4};
            break;
        }
        default: return -1;
    }
    return 0;
}
static OSStatus writeFake(UInt32 device,const AudioObjectPropertyAddress *address,
                          UInt32 qsize,void *q,UInt32 size,void *p) {
    switch (address->mSelector) {
        case kAudioHardwarePropertyDefaultInputDevice:
            if (rejectInput) return -1;
            input=*(UInt32 *)p; break;
        case kAudioDevicePropertyNominalSampleRate:
            assert(device==Virtual);
            steamHz=*(double *)p; break;
        default: assert(false);
    }
    return 0;
}
static OSStatus createFake(UInt32 d, AudioDeviceIOProc proc, void *ctx, AudioDeviceIOProcID *id) {
    live++; *id=proc; return 0;
}
#define AudioObjectGetPropertyData readFake
#define AudioObjectSetPropertyData writeFake
#define AudioDeviceCreateIOProcID createFake
#define AudioDeviceStart(d,id) (failStart && (d)==Mic ? -1 : 0)
#define AudioDeviceStop(d,id) ((void)0)
#define AudioDeviceDestroyIOProcID(d,id) ((void)live--)
#import "../Router.m"

static void off(Router *r, UInt32 expected) {
    assert(!r.active && live==0 && input==expected && steamHz==44100);
}
int main(void) {
    @autoreleasepool {
        Router *r=[Router new];
        missing=YES; assert([r start:2]); off(r,Mic); missing=NO;
        micHz=44100; assert([r start:2]); off(r,Mic); assert(micHz==44100); micHz=48000;
        output=Virtual; assert([r start:2]); off(r,Mic); output=Mic;
        rejectInput=YES; assert([r start:2]); off(r,Mic); rejectInput=NO;
        failStart=YES; assert([r start:2]); off(r,Mic); failStart=NO;
        assert(![r start:2] && r.active && r.channel==2 && input==Virtual && steamHz==48000);
        assert(![r selectChannel:1] && r.channel==1 && live==2);
        assert(![r stop]); off(r,Mic);
        assert(![r start:2]); input=Other;
        assert([r checkHealth]); off(r,Other);
        assert(![r start:1]); assert([r checkHealth]); off(r,Other); // no packets
        assert(![r start:2]); micHz=96000;
        assert([r checkHealth]); off(r,Other); assert(micHz==96000);
        micHz=48000; input=Virtual;
        assert(![r start:2]); assert(![r stop]); off(r,Virtual);
        assert(output==Mic);
        puts("PASS missing device, rate mismatch, start failure, switch, rollback, manual overrides, stalls");
    }
}
