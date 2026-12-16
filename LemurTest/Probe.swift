import Foundation
import CoreVideo
import IPCamKit
import os

enum Log { static let rtsp = Logger(subsystem: "local.crowfall.probe",category:"rtsp") }
struct Stats { var frames=0, low=255, high=0, badSize=0 }
@main struct Probe {
    static func main() async {
        do {
            let duration=CommandLine.arguments.dropFirst().first.flatMap(Double.init) ?? 11
            guard duration>=10 && duration<=3600 else {print("Use a duration from 10 to 3600 seconds");exit(4)}
            for seconds in [duration,3] { try await check(seconds) }
            print("PASS • IPCamKit + LemurCam video decode and reconnect")
        } catch { print("ERROR",error); exit(1) }
    }
    static func check(_ seconds:Double) async throws {
        let session=RTSPClientSession(url:"rtsp://127.0.0.1:18554/crowfall",credentials:nil)
        let description = try await session.start()
        guard let video=description.video else {print("No video");exit(2)}
        print("Codec",video.codec,"Audio",description.audio != nil)
        let processor=NALProcessor(codec:video.codec,sps:video.sps ?? Data(),pps:video.pps ?? Data(),vps:video.vps)
        let decoder=VideoDecoder()
        let stats=OSAllocatedUnfairLock(initialState:Stats())
        decoder.onDecodedFrame={buf in
            CVPixelBufferLockBaseAddress(buf,.readOnly)
            defer {CVPixelBufferUnlockBaseAddress(buf,.readOnly)}
            guard CVPixelBufferGetWidth(buf)==1280,CVPixelBufferGetHeight(buf)==720,let addr=CVPixelBufferGetBaseAddressOfPlane(buf,0) else {stats.withLock {$0.badSize+=1};return}
            let value=Int(addr.load(fromByteOffset:360*CVPixelBufferGetBytesPerRowOfPlane(buf,0)+640,as:UInt8.self))
            stats.withLock { s in
                s.frames+=1;s.low=min(s.low,value);s.high=max(s.high,value)
            }
        }
        let start=ProcessInfo.processInfo.systemUptime
        var input=0,loss=0,keys=0
        for try await item in session.frames(){
            guard case .video(let frame)=item else{continue}
            input+=1;loss+=Int(frame.loss)
            if frame.isKeyframe {keys+=1}
            if let processed=processor.process(frame){
                decoder.updateFormatDescription(processed.formatDescription,isKeyframe:processed.isKeyframe)
                decoder.decode(blockBuffer:processed.blockBuffer,formatDescription:processed.formatDescription,isKeyframe:processed.isKeyframe)
            }
            if ProcessInfo.processInfo.systemUptime-start>seconds {break}
        }
        await session.stop()
        decoder.tearDown()
        let s=stats.withLock{$0}
        print("Duration",seconds,"received",input,"keyframes",keys,"packets lost",loss,"decoded 1280x720",s.frames,"luma",s.low,s.high)
        if s.badSize>0 || s.frames<Int(18*seconds) || (seconds>5 && s.high-s.low<50) || loss>0 {exit(3)}
    }
}
