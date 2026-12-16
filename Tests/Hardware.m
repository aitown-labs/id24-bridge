// Manual smoke test. With explicit mic access, uses channel 2 for four seconds.
// Only aggregate levels and frame counters are inspected. No recording.
#import "../Router.h"
#import <CoreAudio/CoreAudio.h>
#include <unistd.h>
#include <assert.h>
int main(void) {
    @autoreleasepool {
        Router *router=[Router new];
        for (int i=0;i<2;i++) {
            NSString *message=[router start:2];
            if (message) {fprintf(stderr,"%s\n",message.UTF8String); return 1;}
            assert(router.active && router.channel==2);
            usleep(1500000);
            message=[router checkHealth];
            if (message) {fprintf(stderr,"%s\n",message.UTF8String); return 2;}
            printf("pass %d, signal=%s, interruptions=%u\n",i+1,[router takePeak]>0.0001?"yes":"no",router.interruptions);
            assert(![router stop]);
            assert(!router.active);
            usleep(500000);
        }
    }
    return 0;
}
