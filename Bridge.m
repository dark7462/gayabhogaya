#import "Bridge.h"
#import <CoreMediaIO/CoreMediaIO.h>
#import <CoreVideo/CoreVideo.h>
#import <math.h>

static NSArray<NSNumber *> *listIDs(CMIOObjectID object, UInt32 selector,UInt32 scope){
    CMIOObjectPropertyAddress a={selector,scope,kCMIOObjectPropertyElementMain};
    UInt32 size=0;
    if(CMIOObjectGetPropertyDataSize(object,&a,0,NULL,&size) || !size)return @[];
    NSMutableData *storage=[NSMutableData dataWithLength:size];
    UInt32 used=0;
    if(CMIOObjectGetPropertyData(object,&a,0,NULL,size,&used,storage.mutableBytes))return @[];
    NSMutableArray *items=[NSMutableArray array];
    for(int i=0;i<used/4;i++)[items addObject:@(((UInt32 *)storage.bytes)[i])];
    return items;
}
static void changed(CMIOStreamID id,void *token,void *ref){}
@implementation Feed {
    CMIODeviceID device;
    CMIOStreamID sink;
    CMSimpleQueueRef queue;
    CVPixelBufferPoolRef pool;
    CMVideoFormatDescriptionRef format;
}
-(BOOL)start {
    if(queue)return YES;
    for(NSNumber *n in listIDs(kCMIOObjectSystemObject,kCMIOHardwarePropertyDevices,kCMIOObjectPropertyScopeGlobal)){
        CMIOObjectPropertyAddress a={kCMIODevicePropertyDeviceUID,kCMIOObjectPropertyScopeGlobal,0};
        UInt32 used=0; CFStringRef uid=NULL;
        if(CMIOObjectGetPropertyData(n.unsignedIntValue,&a,0,NULL,sizeof(uid),&used,&uid) || !uid) continue;
        NSString *key=CFBridgingRelease(uid);
        if(![key isEqual:@"CrowfallCameraV2"] && ![key.uppercaseString isEqual:@"6BCF1D35-B492-44F4-91B6-845C89D00421"])continue;
        device=n.unsignedIntValue;
        sink=listIDs(device,kCMIODevicePropertyStreams,kCMIODevicePropertyScopeOutput).firstObject.unsignedIntValue;
        if(!sink)continue;
        NSDictionary *attr=@{(id)kCVPixelBufferWidthKey:@1280,(id)kCVPixelBufferHeightKey:@720,
            (id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA),(id)kCVPixelBufferIOSurfacePropertiesKey:@{}};
        if(CVPixelBufferPoolCreate(NULL,NULL,(__bridge CFDictionaryRef)attr,&pool) ||
           CMVideoFormatDescriptionCreate(NULL,kCVPixelFormatType_32BGRA,1280,720,NULL,&format) ||
           CMIOStreamCopyBufferQueue(sink,changed,NULL,&queue) || !queue || CMIODeviceStartStream(device,sink)){
            [self stop];return NO;
        }
        return YES;
    }
    return NO;
}
-(void)send:(const void *)data {
    if(!queue || CMSimpleQueueGetCount(queue)>=2)return;
    CVPixelBufferRef pb=NULL;
    if(CVPixelBufferPoolCreatePixelBuffer(NULL,pool,&pb))return;
    CVPixelBufferLockBaseAddress(pb,0);
    for(int y=0;y<720;y++)memcpy(CVPixelBufferGetBaseAddress(pb)+y*CVPixelBufferGetBytesPerRow(pb),data+5120*y,5120);
    CVPixelBufferUnlockBaseAddress(pb,0);
    CMSampleTimingInfo info={CMTimeMake(1,30),CMClockGetTime(CMClockGetHostTimeClock()),kCMTimeInvalid};
    CMSampleBufferRef sample=NULL;
    if(!CMSampleBufferCreateReadyWithImageBuffer(NULL,pb,format,&info,&sample)){
        if(CMSimpleQueueEnqueue(queue,sample)!=noErr)CFRelease(sample);
    }
    CVPixelBufferRelease(pb);
}
-(void)stop {
    if(queue){CMIODeviceStopStream(device,sink);CFRelease(queue);queue=NULL;}
    if(format){CFRelease(format);format=NULL;}
    if(pool){CVPixelBufferPoolRelease(pool);pool=NULL;}
}
-(void)dealloc {[self stop];}
@end
static inline float ramp(float a,float b,float x){
    float v=fminf(1,fmaxf(0,(x-a)/(b-a))); return v*v*(3-2*v);
}
// Field is stable in subject space. First ink the matte, then tear it apart.
void dissolve(unsigned char *out,const unsigned char *live,const unsigned char *plate,const unsigned char *mask,const float *field,float t){
    const float fade=ramp(.15,.72,t);
    const float pulse=ramp(0,.35,t)*(1-ramp(.7,1.8,t));
    for(int y=0;y<720;y++){
        float dy=(y-360)/360.f;
        for(int x=0;x<1280;x++){
            int i=y*1280+x, k=i*4;
            float dx=(x-640)/640.f;
            float m=ramp(.03,.75,mask[i]/255.f);
            float edge=field[i]+.25f*(1-y/720.f);
            float hole=ramp(edge-.08f,edge+.08f,t);
            float ink=m*ramp(.07f, .32f+edge*.22f,t);
            float keep=(1-fade)*(1-m)+m*(1-hole);
            float v=pulse*(.08f+.24f*(dx*dx+dy*dy));
            float luma=.1f*live[k]+.6f*live[k+1]+.3f*live[k+2];
            for(int j=0;j<3;j++){
                float fg=live[k+j]+(luma-live[k+j])*.65f*pulse;
                fg=fg*(1-ink)+ink*(j==0?21:10);
                float c=(plate[k+j]*(1-keep)+keep*fg)*(1-v)+v*(j==2?84:14);
                out[k+j]=fminf(255,fmaxf(0,c));
            }
            out[k+3]=255;
        }
    }
}

// Contrast-normalized local descriptors. Ignore the central foreground and
// estimate yaw and pitch against a bank of unobstructed camera views.
enum {RW=320,RH=180,RP=320*180};
void describeRoom(const unsigned char *src,float *f){
    for(int y=0;y<RH;y++)for(int x=0;x<RW;x++){
        const unsigned char *p=src+16*x+20480*y;
        int l=0;
        for(int j=0;j<4;j++)for(int k=0;k<4;k++) {
            const unsigned char *q=p+5120*j+4*k;
            l+=q[0]+2*q[1]+q[2];
        }
        f[y*RW+x]=l*(1.f/64);
    }
    for(int y=0;y<RH;y++)for(int x=0;x<RW;x++){
        int i=y*RW+x;
        int a=MAX(x-5,0),b=MIN(x+5,RW-1),c=MAX(y-5,0),d=MIN(y+5,RH-1);
        float u=f[y*RW+b]-f[y*RW+a],v=f[d*RW+x]-f[c*RW+x];
        float n=1.f/sqrtf(u*u+v*v+180);
        f[RP+i]=u*n;f[2*RP+i]=v*n;
    }
}
typedef struct {int x,y;float u,v,l;} PointSample;
static float compareView(const PointSample *pts,int len,const float *ref,float dx,float dy,int detail){
    float sum=0,weight=0;
    for(int k=0;k<len;k++){
        PointSample p=pts[k];
        const float x=p.x-159.5f,y=p.y-89.5f;
        float inv=1.f/(1-(x*dx+y*dy)/(265.f*265.f));
        int a=(int)((x+dx)*inv+160),b=(int)((y+dy)*inv+90);
        if(a<3 || b<3 || a>=RW-3 || b>=RH-3)continue;
        int j=b*RW+a;
        float u=ref[RP+j],v=ref[2*RP+j];
        float power=(u*u+v*v);
        float error=fabsf(ref[j]-p.l);
        float agreement=u*p.u+v*p.v;
        sum+=agreement*(1-.50f*fminf(1,error/(detail?36:75)));
        weight+=power+.24f;
    }
    return sum/(weight+len*.055f);
}
RoomMatch matchRoom(const float *frame,const float *bank,int count,int prev){
    RoomMatch best={0,0,0,-1};
    PointSample pts[1300];int n=0;
    // Strongest contrast in each perimeter block, so a nearby hand or
    // patterned shirt cannot monopolize the samples.
    for(int y=6;y<166;y+=8)for(int x=6;x<306;x+=8){
        if(y>34 && x>77 && x<237)continue;
        float max=.22;int key=0;
        for(int j=0;j<8;j+=2)for(int i=0;i<8;i+=2){
            int ix=(y+j)*RW+x+i;
            float a=frame[RP+ix],b=frame[2*RP+ix],m=a*a+b*b;
            if(m>max){max=m;key=ix;}
        }
        if(key)pts[n++]=(PointSample){key%RW,key/RW,frame[RP+key],frame[2*RP+key],frame[key]};
    }
    if(n<12)return best;
    for(int i=0;i<count;i++){
        const float *ref=bank+i*(3*RP);
        float local=-1,lx=0,ly=0;
        for(int y=-8;y<=8;y+=4)for(int x=-16;x<=16;x+=4){
            float s=compareView(pts,n,ref,x,y,0);
            if(s>local){local=s;lx=x;ly=y;}
        }
        float peak=-1,bx=0,by=0;
        for(int y=ly-2;y<=ly+2;y++)for(int x=lx-2;x<=lx+2;x++){
            float s=compareView(pts,n,ref,x,y,1);
            if(s>peak){peak=s;bx=x;by=y;}
        }
        float score=peak-.005f*(fabsf(bx)+fabsf(by))+(prev==i?.018f:0);
        if(score>best.score)best=(RoomMatch){bx*4,by*4,score,i};
    }
    if(best.score<.24f)best.index=-1;
    return best;
}
// Inverse projective mapping for small rotations, bilinear interpolation.
// Output pixels always come from the recorded room, never from the live person.
void alignRoom(const unsigned char *src,unsigned char *out,float dx,float dy){
    if(fabsf(dx)<.5f && fabsf(dy)<.5f){memcpy(out,src,1280*720*4);return;}
    for(int y=0;y<720;y++){
        float v=y-359.5f;
        for(int x=0;x<1280;x++){
            float u=x-639.5f,r=1.f/(1-(u*dx+v*dy)/(1060.f*1060.f));
            float a=fminf(1278.999f,fmaxf(0,(u+dx)*r+639.5f));
            float b=fminf(718.999f,fmaxf(0,(v+dy)*r+359.5f));
            int j=(int)b*5120+(int)a*4;
            float h=a-(int)a,k=b-(int)b;
            for(int c=0;c<3;c++){
                float top=src[j+c]+h*(src[j+4+c]-src[j+c]);
                float bottom=src[j+5120+c]+h*(src[j+5124+c]-src[j+5120+c]);
                out[c]=top+k*(bottom-top);
            }
            out[3]=255;out+=4;
        }
    }
}
