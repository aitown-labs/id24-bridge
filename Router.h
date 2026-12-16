#import <Foundation/Foundation.h>

@interface Router : NSObject
@property (readonly) BOOL active;
@property (readonly) NSInteger channel;
@property (readonly) unsigned interruptions;
- (NSString *)start:(NSInteger)channel;
- (NSString *)selectChannel:(NSInteger)channel;
- (NSString *)stop;
- (NSString *)checkHealth;
- (float)takePeak;
@end
