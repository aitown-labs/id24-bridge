#import "Router.h"
#import "AudioPipe.h"
#import <unistd.h>

#define Global kAudioObjectPropertyScopeGlobal
#define Input kAudioDevicePropertyScopeInput
#define Output kAudioDevicePropertyScopeOutput
#define SystemID kAudioObjectSystemObject

static BOOL readProp(AudioObjectID d, UInt32 prop, UInt32 scope, void *out, UInt32 bytes) {
    AudioObjectPropertyAddress addr = {prop, scope, 0};
    return !AudioObjectGetPropertyData(d, &addr, 0, NULL, &bytes, out);
}

static NSString *uid(AudioDeviceID d) {
    CFStringRef value = NULL;
    if (!d || !readProp(d, kAudioDevicePropertyDeviceUID, Global, &value, sizeof value)) return nil;
    return CFBridgingRelease(value);
}

static AudioDeviceID findDevice(BOOL audient) {
    AudioDeviceID devices[128] = {0}, found = 0;
    if (!readProp(SystemID, kAudioHardwarePropertyDevices, Global, devices, sizeof devices)) return 0;
    for (unsigned i = 0; i < 128 && devices[i]; i++) {
        NSString *s = uid(devices[i]);
        if (audient ? [s hasPrefix:@"AppleUSBAudioEngine:Audient:Audient iD24:"]
                    : [s isEqualToString:@"SteamStreamingMicrophone_UID"]) {
            if (found) return 0;
            found = devices[i];
        }
    }
    return found;
}

static AudioDeviceID defaultDevice(BOOL input) {
    AudioDeviceID d = 0;
    readProp(SystemID, input ? kAudioHardwarePropertyDefaultInputDevice :
             kAudioHardwarePropertyDefaultOutputDevice, Global, &d, sizeof d);
    return d;
}

static double rate(AudioDeviceID d) {
    double value = 0;
    readProp(d, kAudioDevicePropertyNominalSampleRate, Global, &value, sizeof value);
    return value;
}

static BOOL formatOK(AudioDeviceID d, UInt32 scope, unsigned channels) {
    AudioStreamBasicDescription f = {0};
    return readProp(d, kAudioDevicePropertyStreamFormat, scope, &f, sizeof f)
        && f.mFormatID == kAudioFormatLinearPCM && f.mSampleRate == 48000
        && (f.mFormatFlags & kAudioFormatFlagIsFloat)
        && !(f.mFormatFlags & (kAudioFormatFlagIsNonInterleaved | kAudioFormatFlagIsBigEndian))
        && f.mBitsPerChannel == 32 && f.mChannelsPerFrame == channels
        && f.mBytesPerFrame == channels * sizeof(float);
}

static BOOL setRate(AudioDeviceID d, double value) {
    if (rate(d) == value) return YES;
    AudioObjectPropertyAddress a = {kAudioDevicePropertyNominalSampleRate, Global, 0};
    if (AudioObjectSetPropertyData(d, &a, 0, NULL, sizeof value, &value)) return NO;
    for (int i = 0; i < 50 && rate(d) != value; i++) usleep(10000);
    return rate(d) == value;
}

static BOOL setInput(AudioDeviceID d) {
    AudioObjectPropertyAddress a = {kAudioHardwarePropertyDefaultInputDevice, Global, 0};
    if (!d || AudioObjectSetPropertyData(SystemID, &a, 0, NULL, sizeof d, &d)) return NO;
    for (int i = 0; i < 50 && defaultDevice(YES) != d; i++) usleep(10000);
    return defaultDevice(YES) == d;
}

#define IO_ARGS AudioDeviceID device, const AudioTimeStamp *now, const AudioBufferList *in, \
    const AudioTimeStamp *ti, AudioBufferList *out, const AudioTimeStamp *to, void *context
static OSStatus capture(IO_ARGS) { pushAudio(context, in); return noErr; }
static OSStatus render(IO_ARGS) { pullAudio(context, out); return noErr; }

@implementation Router {
    AudioDeviceID _mic, _steam, _previousInput;
    NSString *_previousUID;
    double _previousRate;
    AudioDeviceIOProcID _inputProc, _outputProc;
    AudioPipe _pipe;
    unsigned _lastWrite, _lastPlay;
    BOOL _active;
}

- (BOOL)active { return _active; }
- (NSInteger)channel { return _pipe.channel; }
- (unsigned)interruptions { return _pipe.xruns; }
- (float)takePeak { return atomic_exchange(&_pipe.peak, 0); }

- (void)haltIO {
    _active = NO;
    if (_inputProc) {
        AudioDeviceStop(_mic, _inputProc);
        AudioDeviceDestroyIOProcID(_mic, _inputProc);
        _inputProc = NULL;
    }
    if (_outputProc) {
        AudioDeviceStop(_steam, _outputProc);
        AudioDeviceDestroyIOProcID(_steam, _outputProc);
        _outputProc = NULL;
    }
    resetPipe(&_pipe, 0);
}

- (NSString *)stop {
    [self haltIO];
    BOOL ok = YES;
    // Only undo settings this session changed. Respect a later manual switch.
    if (_steam && [uid(_steam) isEqualToString:@"SteamStreamingMicrophone_UID"]) {
        if (_previousInput && defaultDevice(YES) == _steam) {
            ok = [uid(_previousInput) isEqualToString:_previousUID] && setInput(_previousInput);
        }
        if (_previousRate && _previousRate != 48000 && rate(_steam) == 48000)
            ok = setRate(_steam, _previousRate) && ok;
    }
    _previousInput = _steam = _mic = 0;
    _previousUID = nil;
    _previousRate = 0;
    return ok ? nil : @"转接已停止。请在声音设置中检查输入设备和采样率。";
}

- (NSString *)fail:(NSString *)reason { return [self stop] ?: reason; }

- (NSString *)selectChannel:(NSInteger)channel {
    [self haltIO];
    if (channel != 1 && channel != 2) return [self fail:@"请选择输入 1 或 2。"];
    if (!_mic || !_steam || defaultDevice(YES) != _steam || defaultDevice(NO) == _steam)
        return [self fail:@"音频设备已更改，请重新开启转接。"];
    resetPipe(&_pipe, (unsigned)channel);
    _lastPlay = _lastWrite = 0;
    if (AudioDeviceCreateIOProcID(_steam, render, &_pipe, &_outputProc) ||
        AudioDeviceCreateIOProcID(_mic, capture, &_pipe, &_inputProc) ||
        AudioDeviceStart(_steam, _outputProc) || AudioDeviceStart(_mic, _inputProc))
        return [self fail:@"无法启动音频。请检查声卡连接和麦克风权限。"];
    _active = YES;
    return nil;
}

- (NSString *)start:(NSInteger)channel {
    if (_active) return nil;
    _mic = findDevice(YES);
    _steam = findDevice(NO);
    if (!_mic) return [self fail:@"请连接一台 Audient iD24。"];
    if (!_steam) return [self fail:@"找不到 Steam Streaming Microphone。"];
    if (!formatOK(_mic, Input, 12))
        return [self fail:@"请将 iD24 设为 48 kHz。不会自动修改声卡采样率。"];
    if (!defaultDevice(NO) || defaultDevice(NO) == _steam)
        return [self fail:@"请先将声音输出切到耳机或 iD24。"];
    AudioDeviceID current = defaultDevice(YES);
    if (!current || !uid(current)) return [self fail:@"无法读取系统默认输入。"];
    _previousRate = rate(_steam);
    if (!_previousRate || !setRate(_steam, 48000))
        return [self fail:@"虚拟麦克风无法切到 48 kHz。"];
    if (!formatOK(_steam, Input, 2) || !formatOK(_steam, Output, 2))
        return [self fail:@"虚拟麦克风需要 48 kHz 双声道。"];
    if (defaultDevice(YES) != current) return [self fail:@"输入设备刚刚更改，请重试。"];
    if (current != _steam) {
        _previousInput = current;
        _previousUID = uid(current);
        if (!setInput(_steam)) return [self fail:@"请手动选择 Steam Streaming Microphone 作为输入。"];
    }
    return [self selectChannel:channel];
}

- (NSString *)checkHealth {
    if (!_active) return nil;
    if (_pipe.fault || defaultDevice(YES) != _steam || defaultDevice(NO) == _steam ||
        rate(_mic) != 48000 || rate(_steam) != 48000)
        return [self fail:@"设备或采样率已更改，转接已停止。"];
    unsigned written = _pipe.written, played = _pipe.played;
    if (written == _lastWrite || played == _lastPlay)
        return [self fail:@"音频流中断，请检查设备后重新开启。"];
    _lastWrite = written;
    _lastPlay = played;
    return nil;
}
@end
