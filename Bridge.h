#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
@interface Feed: NSObject
-(BOOL)start;
-(void)send:(const void *_Nonnull)data;
-(void)stop;
@end
void dissolve(unsigned char *_Nonnull out, const unsigned char *_Nonnull live, const unsigned char *_Nonnull plate, const unsigned char *_Nonnull mask, const float *_Nonnull field, float t);

typedef struct { float x,y,score; int index; } RoomMatch;
void describeRoom(const unsigned char *_Nonnull bgra, float *_Nonnull features);
RoomMatch matchRoom(const float *_Nonnull frame,const float *_Nonnull bank,int count,int previous);
void alignRoom(const unsigned char *_Nonnull clean,unsigned char *_Nonnull result,float dx,float dy);
