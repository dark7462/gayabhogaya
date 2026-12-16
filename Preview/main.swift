import Cocoa
import AVFoundation
func exportDemo(_ path:String) throws {
    let art=rehearsal()
    let plate=art.plate.image()
    func pan(_ offset:Int,subject:Bool)->Picture {
        let f=Picture()
        f.g.scaleBy(x:1,y:-1)
        f.g.draw(plate,in:CGRect(x:-240-offset,y:-855,width:1760,height:990))
        if subject {
            let src=art.live.bytes,dst=f.bytes
            for i in art.mask.indices where art.mask[i]>125 {
                for j in 0..<4 {dst[4*i+j]=src[4*i+j]}
            }
        }
        return f
    }
    let bank=RoomScan()
    for i in -12...12 {bank.add(pan(i*20,subject:false))}
    let scene=Burst(pan(0,subject:true),pan(0,subject:false),art.mask,art.eyes)
    var previous=scene.plate
    var lost=0
    let writer=try AVAssetWriter(outputURL:URL(fileURLWithPath:path),fileType:.mp4)
    let input=AVAssetWriterInput(mediaType:.video,outputSettings:[AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:W,AVVideoHeightKey:H, AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:8500000]])
    let adapter=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:W,kCVPixelBufferHeightKey as String:H])
    writer.add(input);precondition(writer.startWriting(),writer.error.debugDescription)
    writer.startSession(atSourceTime:.zero)
    for i in 0..<390 {
        autoreleasepool {
            let t=Double(i)/30
            let frame:Picture
            if t<4 {frame=scene.render(t-0.7)}
            else if t<9 {
                let u=(t-4)/5
                let delta=Int(224*sin(2*Double.pi*u)*min(1,5*u,5*(1-u)))
                if let tracked=bank.follow(pan(delta,subject:true)) {previous=tracked}
                else {lost+=1}
                frame=previous
            } else {frame=scene.render(t-9,returning:true)}
            while !input.isReadyForMoreMediaData && writer.status == .writing {Thread.sleep(forTimeInterval:0.004)}
            var pb:CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil,adapter.pixelBufferPool!,&pb)
            CVPixelBufferLockBaseAddress(pb!,[])
            let base=CVPixelBufferGetBaseAddress(pb!)!
            for y in 0..<H { memcpy(base+y*CVPixelBufferGetBytesPerRow(pb!),frame.bytes+y*W*4,W*4) }
            CVPixelBufferUnlockBaseAddress(pb!,[])
            precondition(adapter.append(pb!,withPresentationTime:CMTime(value:Int64(i),timescale:30)),writer.error.debugDescription)
        }
    }
    print("Missed matches in pan",lost)
    input.markAsFinished()
    let done=DispatchSemaphore(value:0)
    writer.finishWriting{done.signal()};done.wait()
    if let error=writer.error {throw error}
}

try exportDemo(CommandLine.arguments[1])
