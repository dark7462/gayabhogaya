import Cocoa
import AVFoundation
import Vision

func analyse(_ live:Picture,_ room:Picture)->Burst {
    let person=VNGeneratePersonSegmentationRequest()
    person.qualityLevel = .balanced
    person.outputPixelFormat=kCVPixelFormatType_OneComponent8
    let face=VNDetectFaceLandmarksRequest()
    let handler=VNImageRequestHandler(cgImage:live.image(),options:[:])
    try? handler.perform([person])
    try? handler.perform([face])
    var mask=[UInt8](repeating:0,count:W*H), gaze=[P]()
    if let pb=person.results?.first?.pixelBuffer {
        CVPixelBufferLockBaseAddress(pb,.readOnly)
        defer{CVPixelBufferUnlockBaseAddress(pb,.readOnly)}
        let w=CVPixelBufferGetWidth(pb),h=CVPixelBufferGetHeight(pb),row=CVPixelBufferGetBytesPerRow(pb)
        if let src=CVPixelBufferGetBaseAddress(pb)?.assumingMemoryBound(to:UInt8.self){
            for y in 0..<H {
                for x in 0..<W { mask[y*W+x]=src[(y*h/H)*row+x*w/W] }
            }
        }
    }
    if mask.filter({$0>128}).count<4000 {
        // Motion matte fallback when Vision can't locate a person.
        for i in mask.indices {
            let k=i*4
            var delta=0
            for j in 0...2 {delta+=abs(Int(live.bytes[k+j])-Int(room.bytes[k+j]))}
            mask[i]=UInt8(clamping:(delta-60)*4)
        }
    }
    if let f=face.results?.max(by:{$0.boundingBox.width<$1.boundingBox.width}),let l=f.landmarks {
        for eye in [l.leftEye,l.rightEye] {
            guard let points=eye?.pointsInImage(imageSize:bounds.size),!points.isEmpty else{continue}
            let n=Double(points.count)
            gaze.append(P(x:points.reduce(0){$0+$1.x}/n,y:720-points.reduce(0){$0+$1.y}/n))
        }
    }
    return Burst(live,room,mask,gaze)
}

final class Camera:NSObject,AVCaptureVideoDataOutputSampleBufferDelegate {
    let session=AVCaptureSession()
    let capture=DispatchQueue(label:"crowfall.capture",qos:.userInitiated)
    let vision=DispatchQueue(label:"crowfall.hands",qos:.userInitiated)
    let hand=VNDetectHumanHandPoseRequest()
    let gate=DispatchSemaphore(value:1)
    let ci=CIContext(options:[.cacheIntermediates:false])
    var onFrame:((Picture)->Void)?, onSign:((Detection)->Void)?, error:((String)->Void)?
    var analyseHands=true
    var lastVision=0.0
    func start(_ uid:String){
        capture.async { [self] in
            guard let device=AVCaptureDevice(uniqueID:uid),let input=try? AVCaptureDeviceInput(device:device),session.canAddInput(input) else {
                DispatchQueue.main.async {self.error?("Couldn’t open this camera. Try another camera.")};return
            }
            session.addInput(input)
            if session.canSetSessionPreset(.hd1280x720){ session.sessionPreset = .hd1280x720 }
            let output=AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames=true
            output.videoSettings=[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA]
            output.setSampleBufferDelegate(self,queue:capture)
            guard session.canAddOutput(output) else {
                DispatchQueue.main.async {self.error?("Camera output unavailable.")};return
            }
            session.addOutput(output)
            if let c=output.connection(with:.video),c.isVideoMirroringSupported {
                c.automaticallyAdjustsVideoMirroring=false;c.isVideoMirrored=false
            }
            hand.maximumHandCount=2
            session.startRunning()
            if !session.isRunning {DispatchQueue.main.async {self.error?("Camera failed to start.")}}
        }
    }
    func stop(){ capture.async{self.session.stopRunning()} }
    func captureOutput(_ output:AVCaptureOutput,didOutput sampleBuffer:CMSampleBuffer,from connection:AVCaptureConnection) {
        guard let pb=CMSampleBufferGetImageBuffer(sampleBuffer) else{return}
        let frame=Picture()
        let w=CVPixelBufferGetWidth(pb),h=CVPixelBufferGetHeight(pb)
        if w==W && h==H {
            CVPixelBufferLockBaseAddress(pb,.readOnly)
            if let ptr=CVPixelBufferGetBaseAddress(pb) {
                for y in 0..<H {memcpy(frame.bytes+y*4*W,ptr+y*CVPixelBufferGetBytesPerRow(pb),W*4)}
            }
            CVPixelBufferUnlockBaseAddress(pb,.readOnly)
        } else {
            let scale=max(1280.0/Double(w),720.0/Double(h))
            let im=CIImage(cvPixelBuffer:pb).transformed(by:CGAffineTransform(scaleX:scale,y:scale))
            let rect=CGRect(x:im.extent.midX-640,y:im.extent.midY-360,width:1280,height:720)
            guard let img=ci.createCGImage(im,from:rect) else{return}
            frame.g.scaleBy(x:1,y:-1);frame.g.draw(img,in:CGRect(x:0,y:-720,width:1280,height:720))
        }
        DispatchQueue.main.async { self.onFrame?(frame) }
        let now=CACurrentMediaTime()
        if analyseHands && now-lastVision>0.06 && gate.wait(timeout:.now()) == .success {
            lastVision=now
            vision.async { [self] in
                defer {gate.signal()}
                let request=VNImageRequestHandler(cvPixelBuffer:pb,orientation:.up,options:[:])
                do {
                    try request.perform([hand])
                    let sign=Detection(hand.results ?? [],width:w,height:h)
                    DispatchQueue.main.async {self.onSign?(sign)}
                } catch {DispatchQueue.main.async {self.onSign?(Detection([],width:w,height:h))}}
            }
        }
    }
}
