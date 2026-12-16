import Vision
import Cocoa

// All mutations are serialized on Studio's room queue.
final class RoomScan {
    static let stride=320*180*3
    var views=[Picture]()
    var features=[Float]()
    var previous:Int32 = -1
    var x:Float=0,y:Float=0
    var accepted=0
    func add(_ frame:Picture){
        guard views.count<54 else{return}
        var descriptor=[Float](repeating:0,count:Self.stride)
        describeRoom(frame.bytes,&descriptor)
        features.append(contentsOf:descriptor)
        views.append(frame)
    }
    func sample(_ frame:Picture)->String {
        let person=VNGeneratePersonSegmentationRequest()
        person.qualityLevel = .fast
        person.outputPixelFormat=kCVPixelFormatType_OneComponent8
        let faces=VNDetectFaceRectanglesRequest()
        do{try VNImageRequestHandler(cgImage:frame.image()).perform([person,faces])}
        catch{return "Scan unavailable"}
        guard (faces.results ?? []).isEmpty,let mask=person.results?.first?.pixelBuffer else{return "Step out of view"}
        CVPixelBufferLockBaseAddress(mask,.readOnly)
        defer{CVPixelBufferUnlockBaseAddress(mask,.readOnly)}
        guard let p=CVPixelBufferGetBaseAddress(mask)?.assumingMemoryBound(to:UInt8.self) else{return "Missing mask"}
        let w=CVPixelBufferGetWidth(mask),h=CVPixelBufferGetHeight(mask),row=CVPixelBufferGetBytesPerRow(mask)
        var occupied=0
        for j in 0..<h {for i in 0..<w where p[j*row+i]>120 {occupied+=1}}
        guard occupied<w*h/250 else{return "Step out of view"}
        if !views.isEmpty {
            var f=[Float](repeating:0,count:Self.stride)
            describeRoom(frame.bytes,&f)
            let m=matchRoom(f,features,Int32(views.count),-1)
            if m.index>=0 && abs(m.x)<16 && abs(m.y)<12 {return "Angle covered"}
        }
        add(frame)
        return "Scanning"
    }
    func follow(_ live:Picture)->Picture? {
        guard !views.isEmpty else{return nil}
        var descriptor=[Float](repeating:0,count:Self.stride)
        withExtendedLifetime(live){describeRoom(live.bytes,&descriptor)}
        let m=matchRoom(descriptor,features,Int32(views.count),previous)
        guard m.index>=0 else{return nil}
        if previous != m.index {x=m.x;y=m.y}
        else {x+=0.78*(m.x-x);y+=0.78*(m.y-y)}
        previous=m.index
        let result=Picture()
        alignRoom(views[Int(m.index)].bytes,result.bytes,x,y)
        return result
    }
}
