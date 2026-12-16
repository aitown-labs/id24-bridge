#pragma once
#include <CoreAudio/CoreAudio.h>
#include <stdatomic.h>
#include <math.h>
#include <string.h>

// One producer (iD24), one consumer (Steam). Only the selected mono channel
// enters the queue. No allocation, locking or device queries on either thread.
enum { Capacity = 32768, Lead = 1536, MaxBlock = 8192 };
typedef struct {
    float mono[Capacity];
    unsigned channel;
    _Atomic unsigned written, read, played, xruns;
    _Atomic bool fault;
    _Atomic float peak;
    bool running;
} AudioPipe;

static inline void resetPipe(AudioPipe *p, unsigned channel) {
    // Only called while both IOProcs are stopped.
    memset(p, 0, sizeof *p);
    p->channel = channel;
}

static inline void pushAudio(AudioPipe *p, const AudioBufferList *list) {
    if (!list || list->mNumberBuffers != 1 || p->channel < 1 || p->channel > 2) {
        p->fault = true;
        return;
    }
    const AudioBuffer *b = &list->mBuffers[0];
    const float *src = b->mData;
    unsigned count = b->mDataByteSize / (12 * sizeof(float));
    if (!src || b->mNumberChannels != 12 || !count || count > MaxBlock ||
        b->mDataByteSize % (12 * sizeof(float))) {
        p->fault = true;
        return;
    }
    unsigned pos = p->written;
    if (pos - p->read > Capacity - count) {
        p->xruns++;
        return;
    }
    float high = 0;
    for (unsigned i = 0; i < count; i++) {
        float sample = src[i * 12 + p->channel - 1];
        p->mono[(pos + i) % Capacity] = sample;
        high = fmaxf(high, fabsf(sample));
    }
    p->written = pos + count;
    if (high > p->peak) p->peak = high;
}

static inline void pullAudio(AudioPipe *p, AudioBufferList *list) {
    if (!list || list->mNumberBuffers != 1) {
        p->fault = true;
        return;
    }
    AudioBuffer *b = &list->mBuffers[0];
    float *dst = b->mData;
    unsigned count = b->mDataByteSize / (2 * sizeof(float));
    if (!dst || b->mNumberChannels != 2 || !count || count > MaxBlock ||
        b->mDataByteSize % (2 * sizeof(float))) {
        p->fault = true;
        return;
    }
    unsigned pos = p->read, available = p->written - pos;
    if (available < count && p->running) {
        p->xruns++;
        p->running = false;
    }
    if (available >= count + Lead) p->running = true;
    if (!p->running || p->fault) {
        memset(dst, 0, b->mDataByteSize);
        return;
    }
    // Re-sync the two hardware clocks if the queue grows too long.
    if (available > count + Lead + MaxBlock) {
        pos += available - count - Lead;
        p->xruns++;
    }
    for (unsigned i = 0; i < count; i++)
        dst[i * 2] = dst[i * 2 + 1] = p->mono[(pos + i) % Capacity];
    p->read = pos + count;
    p->played += count;
}
