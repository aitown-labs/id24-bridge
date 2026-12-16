#include "../AudioPipe.h"
#include <assert.h>
#include <stdio.h>
#include <limits.h>
int main(void) {
    AudioPipe p;
    float in[512][12], out[512][2];
    AudioBufferList a={1,{{12,sizeof in,in}}}, b={1,{{2,sizeof out,out}}};
    for (unsigned c=1;c<=2;c++) {
        resetPipe(&p,c);
        if (c==2) p.read=p.written=UINT_MAX-767;
        for (int j=0;j<1000;j++) {
            for (int i=0;i<512;i++) {
                for(int k=0;k<12;k++) in[i][k]=-0.9;
                in[i][c-1]=(j*512+i)/512000.f;
            }
            pushAudio(&p,&a);
            pullAudio(&p,&b);
            for (int i=0;i<512;i++) {
                float expected=j<3?0:((j-3)*512+i)/512000.f;
                assert(out[i][0]==expected && out[i][1]==expected);
            }
        }
        assert(p.peak>0.99 && !p.fault && !p.xruns);
        for(int j=0;j<4;j++) pullAudio(&p,&b);
        assert(!p.running && p.xruns==1 && !out[0][0]);
        for(int j=0;j<4;j++) pushAudio(&p,&a);
        pullAudio(&p,&b);
        assert(p.running && out[0][0]>0);
        for(int j=0;j<80;j++)pushAudio(&p,&a);
        pullAudio(&p,&b);
        assert(p.xruns>1 && p.written-p.read==Lead);
        a.mBuffers[0].mNumberChannels=2;
        pushAudio(&p,&a);
        pullAudio(&p,&b);
        assert(p.fault && !out[0][0]);
        a.mBuffers[0].mNumberChannels=12;
    }
    resetPipe(&p,3);
    pushAudio(&p,&a);
    assert(p.fault&&!p.written);
    puts("PASS channel isolation, stereo, wrap, backpressure, underrun, recovery, wrong format");
}
