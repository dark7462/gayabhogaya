#import <CoreMediaIO/CoreMediaIO.h>
#import <CoreAudio/CoreAudio.h>
#import <Foundation/Foundation.h>
#import <CoreVideo/CoreVideo.h>
#import <signal.h>

static CMTime now(void) {return CMClockGetTime(CMClockGetHostTimeClock());}
static uint64_t stamp(void){return CMTimeConvertScale(now(),1000000000,kCMTimeRoundingMethod_Default).value;}
static CMTime interval(void){return CMTimeMake(1,30);}

@class Endpoint;
@interface Relay:NSObject<CMIOExtensionDeviceSource>
@property(nonatomic,strong) CMIOExtensionDevice *device;
@property(nonatomic,strong) Endpoint *input, *output;
@property(nonatomic,strong) CMIOExtensionStreamFormat *format;
@property(nonatomic,strong) dispatch_source_t timer;
@property(nonatomic) BOOL pending;
@property(nonatomic) uint64_t last;
@property(nonatomic) CVPixelBufferRef blank;
-(void)update;
@end
@interface Endpoint:NSObject<CMIOExtensionStreamSource>
@property(nonatomic,weak) Relay *parent;
@property(nonatomic,strong) CMIOExtensionStream *stream;
@property(nonatomic) NSInteger count;
@property(nonatomic) BOOL sink;
@end
@implementation Endpoint
-(instancetype)initWithRelay:(Relay *)relay sink:(BOOL)sink {
    if ((self=[super init])) {
        _parent=relay; _sink=sink;
        NSString *uid=sink?@"9F2E7116-BA83-4F8A-A274-1397B75CB080":@"ECC91D71-DC44-42DF-8C82-7A090EA88802";
        _stream=[[CMIOExtensionStream alloc] initWithLocalizedName:sink?@"Crowfall Input":@"Crowfall Video" streamID:[[NSUUID alloc] initWithUUIDString:uid] direction:sink?CMIOExtensionStreamDirectionSink:CMIOExtensionStreamDirectionSource clockType:CMIOExtensionStreamClockTypeHostTime source:self];
    }
    return self;
}
-(NSArray *)formats {return @[_parent.format];}
-(NSSet *)availableProperties {
    NSMutableSet *s=[NSMutableSet setWithObjects:CMIOExtensionPropertyStreamActiveFormatIndex,CMIOExtensionPropertyStreamFrameDuration,nil];
    if(_sink) [s addObjectsFromArray:@[CMIOExtensionPropertyStreamSinkBufferQueueSize,CMIOExtensionPropertyStreamSinkBuffersRequiredForStartup,CMIOExtensionPropertyStreamSinkEndOfData]];
    return s;
}
-(CMIOExtensionStreamProperties *)streamPropertiesForProperties:(NSSet *)set error:(NSError **)error {
    CMIOExtensionStreamProperties *p=[[CMIOExtensionStreamProperties alloc]initWithDictionary:@{}];
    if([set containsObject:CMIOExtensionPropertyStreamActiveFormatIndex]) p.activeFormatIndex=@0;
    if([set containsObject:CMIOExtensionPropertyStreamFrameDuration]) p.frameDuration=CFBridgingRelease(CMTimeCopyAsDictionary(interval(),NULL));
    if(_sink){
        p.sinkBufferQueueSize=@3;p.sinkBuffersRequiredForStartup=@1;p.sinkEndOfData=@0;
    }
    return p;
}
-(BOOL)setStreamProperties:(CMIOExtensionStreamProperties *)properties error:(NSError **)error {return YES;}
-(BOOL)authorizedToStartStreamForClient:(CMIOExtensionClient *)client {
    if(!_sink) return YES;
    NSString *host=[NSBundle.mainBundle objectForInfoDictionaryKey:@"HostIdentifier"];
    return [client.signingID isEqualToString:host];
}
-(BOOL)startStreamAndReturnError:(NSError **)error {_count++;[_parent update];return YES;}
-(BOOL)stopStreamAndReturnError:(NSError **)error {if(_count>0)_count--;[_parent update];return YES;}
@end

@implementation Relay
-(instancetype)init {
    if((self=[super init])){
        CMVideoFormatDescriptionRef description=NULL;
        if(CMVideoFormatDescriptionCreate(NULL,kCVPixelFormatType_32BGRA,1280,720,NULL,&description))return nil;
        _format=[[CMIOExtensionStreamFormat alloc]initWithFormatDescription:description maxFrameDuration:interval() minFrameDuration:interval() validFrameDurations:nil];
        CFRelease(description);
        _device=[[CMIOExtensionDevice alloc]initWithLocalizedName:@"Crowfall Camera" deviceID:[[NSUUID alloc]initWithUUIDString:@"6BCF1D35-B492-44F4-91B6-845C89D00421"] legacyDeviceID:@"CrowfallCameraV2" source:self];
        _input=[[Endpoint alloc]initWithRelay:self sink:YES];
        _output=[[Endpoint alloc]initWithRelay:self sink:NO];
        NSError *e=nil;
        if(![_device addStream:_output.stream error:&e] || ![_device addStream:_input.stream error:&e]){NSLog(@"Stream creation failed %@",e);return nil;}
        NSDictionary *a=@{(id)kCVPixelBufferIOSurfacePropertiesKey:@{}};
        if(CVPixelBufferCreate(NULL,1280,720,kCVPixelFormatType_32BGRA,(__bridge CFDictionaryRef)a,&_blank))return nil;
        CVPixelBufferLockBaseAddress(_blank,0);
        uint32_t *p=CVPixelBufferGetBaseAddress(_blank);
        for(size_t i=0;i<720*CVPixelBufferGetBytesPerRow(_blank)/4;i++) p[i]=0xff111119;
        CVPixelBufferUnlockBaseAddress(_blank,0);
    }
    return self;
}
-(void)dealloc {if(_blank)CVPixelBufferRelease(_blank);}
-(NSSet *)availableProperties{return [NSSet setWithObjects:CMIOExtensionPropertyDeviceModel,CMIOExtensionPropertyDeviceTransportType,nil];}
-(CMIOExtensionDeviceProperties *)devicePropertiesForProperties:(NSSet *)set error:(NSError **)e{
    CMIOExtensionDeviceProperties *p=[[CMIOExtensionDeviceProperties alloc]initWithDictionary:@{}];
    p.model=@"Crowfall 2";p.transportType=@(kAudioDeviceTransportTypeVirtual);return p;
}
-(BOOL)setDeviceProperties:(CMIOExtensionDeviceProperties *)p error:(NSError **)e{return YES;}
-(void)update {
    if(_input.count+_output.count==0){
        if(_timer)dispatch_source_cancel(_timer);
        _timer=nil;_pending=NO;return;
    }
    if(_timer)return;
    _timer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,dispatch_get_main_queue());
    dispatch_source_set_timer(_timer,DISPATCH_TIME_NOW,NSEC_PER_SEC/30,500000);
    __weak Relay *weakSelf=self;
    dispatch_source_set_event_handler(_timer,^{[weakSelf pump];});
    dispatch_resume(_timer);
}
-(void)idleFrame {
    CMSampleTimingInfo t={interval(),now(),kCMTimeInvalid};
    CMSampleBufferRef sample=NULL;
    if(!CMSampleBufferCreateReadyWithImageBuffer(NULL,_blank,_format.formatDescription,&t,&sample)){
        [_output.stream sendSampleBuffer:sample discontinuity:0 hostTimeInNanoseconds:stamp()];
        CFRelease(sample);
    }
}
-(void)pump {
    CMIOExtensionClient *client=_input.stream.streamingClients.firstObject;
    if(_output.count && (!client || stamp()-_last>400000000)) [self idleFrame];
    if(!client || _pending)return;
    _pending=YES;
    [_input.stream consumeSampleBufferFromClient:client completionHandler:^(CMSampleBufferRef buffer,uint64_t seq,CMIOExtensionStreamDiscontinuityFlags flags,BOOL more,NSError *error){
        if(buffer)CFRetain(buffer);
        dispatch_async(dispatch_get_main_queue(),^{
            self.pending=NO;
            if(!buffer)return;
            uint64_t ts=stamp();
            CVPixelBufferRef pixels=CMSampleBufferGetImageBuffer(buffer);
            if(pixels && CVPixelBufferGetWidth(pixels)==1280 && CVPixelBufferGetHeight(pixels)==720 && CVPixelBufferGetPixelFormatType(pixels)==kCVPixelFormatType_32BGRA && [self.input.stream.streamingClients containsObject:client]){
                self.last=ts;
                if(self.output.count)[self.output.stream sendSampleBuffer:buffer discontinuity:flags hostTimeInNanoseconds:ts];
            }
            [self.input.stream notifyScheduledOutputChanged:[[CMIOExtensionScheduledOutput alloc]initWithSequenceNumber:seq hostTimeInNanoseconds:ts]];
            CFRelease(buffer);
        });
    }];
}
@end

@interface Provider:NSObject<CMIOExtensionProviderSource>
@property(nonatomic,strong) CMIOExtensionProvider *provider;
@property(nonatomic,strong) Relay *relay;
@end
@implementation Provider
-(BOOL)connectClient:(CMIOExtensionClient *)client error:(NSError **)e {return YES;}
-(void)disconnectClient:(CMIOExtensionClient *)client {}
-(NSSet *)availableProperties {return [NSSet setWithObjects:CMIOExtensionPropertyProviderName,CMIOExtensionPropertyProviderManufacturer,nil];}
-(CMIOExtensionProviderProperties *)providerPropertiesForProperties:(NSSet *)s error:(NSError **)e{
    CMIOExtensionProviderProperties *p=[[CMIOExtensionProviderProperties alloc]initWithDictionary:@{}];
    p.name=@"Crowfall Camera";p.manufacturer=@"Crowfall";return p;
}
-(BOOL)setProviderProperties:(CMIOExtensionProviderProperties *)p error:(NSError **)e{return YES;}
@end
int main(void){
    @autoreleasepool{
        static Provider *owner;
        owner=[Provider new];
        owner.provider=[[CMIOExtensionProvider alloc]initWithSource:owner clientQueue:dispatch_get_main_queue()];
        owner.relay=[Relay new];
        NSError *error=nil;
        if(!owner.relay || ![owner.provider addDevice:owner.relay.device error:&error]){NSLog(@"Unable to publish Crowfall %@",error);return 1;}
        [CMIOExtensionProvider startServiceWithProvider:owner.provider];
        dispatch_main();
    }
}
