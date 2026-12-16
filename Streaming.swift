import Foundation
import Network
import VideoToolbox
import CoreMedia
import QuartzCore

// The control connection and interleaved RTP are both confined to IPv4 loopback.
final class StreamServer {
    static let address="rtsp://127.0.0.1:18554/crowfall"
    let q=DispatchQueue(label:"crowfall.rtsp",qos:.userInitiated)
    var listener:NWListener?
    var connections=[UUID:Peer]()
    var encoder:VTCompressionSession?
    var epoch=0, inflight=0
    var force=true
    var headers=[Data]()
    private(set) var hasViewer=false // Main queue only.
    var notify:((String,Bool)->Void)?
    let pending=DispatchSemaphore(value:2)
    func status(_ text:String,_ active:Bool=true) {
        let viewing=connections.values.contains{$0.playing}
        DispatchQueue.main.async { [weak self] in
            self?.hasViewer=viewing
            self?.notify?(text,active)
        }
    }
    func start(){
        q.async { [self] in
            guard listener==nil else{return}
            do {
                let tcp=NWProtocolTCP.Options()
                tcp.noDelay=true
                let params=NWParameters(tls:nil,tcp:tcp)
                params.requiredLocalEndpoint = .hostPort(host:"127.0.0.1",port:18554)
                params.allowLocalEndpointReuse=true
                let l=try NWListener(using:params)
                listener=l
                l.stateUpdateHandler={ [weak self,weak l] state in
                    guard let self,let l,l === self.listener else{return}
                    switch state {
                    case .ready:self.update()
                    case .waiting(let error),.failed(let error):self.shutdown();self.status("Stream failed: "+error.localizedDescription,false)
                    default:break
                    }
                }
                l.newConnectionHandler={ [weak self,weak l] connection in
                    guard let self,let l,l === self.listener,self.connections.count<6,
                          case let .hostPort(host,_) = connection.endpoint, case let .ipv4(ip)=host,
                          ip == IPv4Address.loopback else {connection.cancel();return}
                    let peer=Peer(connection,self)
                    self.connections[peer.id]=peer
                    peer.begin()
                    self.force=true
                }
                l.start(queue:q)
            }catch{shutdown();status(error.localizedDescription,false)}
        }
    }
    func update(){
        let count=connections.values.filter{$0.playing}.count
        status(count==0 ? "Ready · waiting for LemurCam" : "Streaming · \(count) local client"+(count==1 ? "" : "s"))
    }
    func shutdown(){
        listener?.cancel();listener=nil
        for peer in connections.values {peer.conn.cancel()}
        connections.removeAll();epoch+=1;inflight=0;force=true;headers=[]
        if let encoder {VTCompressionSessionInvalidate(encoder)}
        encoder=nil
    }
    func stop(){q.async{self.shutdown()}}
    func prepare()->Bool{
        let attrs=[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:1280,kCVPixelBufferHeightKey as String:720,kCVPixelBufferIOSurfacePropertiesKey as String:[:] as [String:Any]] as CFDictionary
        let code=VTCompressionSessionCreate(allocator:nil,width:1280,height:720,codecType:kCMVideoCodecType_H264,encoderSpecification:nil,imageBufferAttributes:attrs,compressedDataAllocator:nil,outputCallback:nil,refcon:nil,compressionSessionOut:&encoder)
        guard code==0,let encoder else{return false}
        let settings:[CFString:Any]=[kVTCompressionPropertyKey_RealTime:true,kVTCompressionPropertyKey_AllowFrameReordering:false,kVTCompressionPropertyKey_MaxKeyFrameInterval:30,kVTCompressionPropertyKey_ExpectedFrameRate:30,kVTCompressionPropertyKey_ProfileLevel:kVTProfileLevel_H264_Baseline_AutoLevel,kVTCompressionPropertyKey_AverageBitRate:4200000]
        for (key,value) in settings {_=VTSessionSetProperty(encoder,key:key,value:value as CFTypeRef)}
        return VTCompressionSessionPrepareToEncodeFrames(encoder)==0
    }
    func offer(_ frame:Picture){
        guard pending.wait(timeout:.now()) == .success else{return}
        q.async{[self] in
            defer{pending.signal()}
            guard !connections.isEmpty,inflight<3 else{return}
            if encoder==nil && !prepare(){shutdown();status("H.264 encoder unavailable",false);return}
            guard let encoder,let pool=VTCompressionSessionGetPixelBufferPool(encoder) else{return}
            var buf:CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil,pool,&buf)==0,let buf else{return}
            CVPixelBufferLockBaseAddress(buf,[])
            if let base=CVPixelBufferGetBaseAddress(buf) {
                let row=CVPixelBufferGetBytesPerRow(buf)
                withExtendedLifetime(frame){
                    for y in 0..<720 {memcpy(base+y*row,frame.bytes+5120*y,5120)}
                }
            }
            CVPixelBufferUnlockBaseAddress(buf,[])
            let timestamp=CMTime(seconds:CACurrentMediaTime(),preferredTimescale:90000)
            let options=force ? [kVTEncodeFrameOptionKey_ForceKeyFrame:true] as CFDictionary : nil
            force=false;inflight+=1
            let version=epoch
            let result=VTCompressionSessionEncodeFrame(encoder,imageBuffer:buf,presentationTimeStamp:timestamp,duration:CMTime(value:1,timescale:30),frameProperties:options,infoFlagsOut:nil){[weak self] code,_,sample in
                guard let owner=self else{return}
                owner.q.async{
                    guard version==owner.epoch else{return}
                    owner.inflight-=1
                    if code==0,let sample {owner.sendSample(sample)}
                }
            }
            if result != 0 {inflight-=1;force=true}
        }
    }
    func sendSample(_ sample:CMSampleBuffer){
        guard let fmt=sample.formatDescription,let raw=sample.dataBuffer else{return}
        if headers.isEmpty {
            var list=[Data]()
            for i in 0...1 {
                var p:UnsafePointer<UInt8>?,size=0
                guard CMVideoFormatDescriptionGetH264ParameterSetAtIndex(fmt,parameterSetIndex:i,parameterSetPointerOut:&p,parameterSetSizeOut:&size,parameterSetCountOut:nil,nalUnitHeaderLengthOut:nil)==0,let p else{return}
                list.append(Data(bytes:p,count:size))
            }
            headers=list
            for peer in connections.values {peer.describeIfReady()}
        }
        guard connections.values.contains(where:{$0.playing}) else{return}
        var data=Data(count:CMBlockBufferGetDataLength(raw))
        let len=data.count
        guard len>4 else{return}
        _=data.withUnsafeMutableBytes{CMBlockBufferCopyDataBytes(raw,atOffset:0,dataLength:len,destination:$0.baseAddress!)}
        var at=0,units=[Data]()
        while at+4<=len {
            let n=Int(data[at])<<24 | Int(data[at+1])<<16 | Int(data[at+2])<<8 | Int(data[at+3])
            at+=4
            guard n>0,at+n<=len else{return}
            units.append(data.subdata(in:at..<(at+n)));at+=n
        }
        let key=units.contains{($0[0]&31)==5}
        if key {units=headers+units}
        let ts=UInt32(truncatingIfNeeded:sample.presentationTimeStamp.convertScale(90000,method:.default).value)
        for peer in connections.values where peer.playing {peer.send(units,key,ts)}
    }
}

private extension Data {
    mutating func put<T:FixedWidthInteger>(_ value:T){
        var val=value.bigEndian
        Swift.withUnsafeBytes(of:&val){append(contentsOf:$0)}
    }
}

final class Peer {
    let id=UUID(),conn:NWConnection
    weak var server:StreamServer?
    var buffer=Data(),playing=false,needsKey=true,configured=false
    var descriptionSeq:String?
    var seq=UInt16.random(in:0...60000)
    let ssrc=UInt32.random(in:1...UInt32.max)
    let session=String(UInt32.random(in:10000000...99999999))
    var channel:UInt8=0
    var backlog=0
    init(_ c:NWConnection,_ owner:StreamServer){conn=c;server=owner}
    func begin(){
        guard let server else{return}
        conn.stateUpdateHandler={ [weak self] state in
            switch state {case .failed,.cancelled:self?.end();default:break}
        }
        conn.start(queue:server.q)
        receive()
        server.q.asyncAfter(deadline:.now()+12){ [weak self] in if self?.configured==false {self?.end()} }
    }
    func end(){
        conn.cancel()
        if let server,server.connections.removeValue(forKey:id) != nil {server.update()}
    }
    func receive(){
        conn.receive(minimumIncompleteLength:1,maximumLength:8192){ [weak self] data,_,done,error in
            guard let self else{return}
            if let data {self.buffer.append(data);self.parse()}
            if done || error != nil {self.end()} else {self.receive()}
        }
    }
    func parse(){
        while !buffer.isEmpty {
            if buffer.count>65536 {end();return}
            if buffer.first==36 {
                guard buffer.count>=4 else{return}
                let i=buffer.startIndex
                let length=4+256*Int(buffer[i+2])+Int(buffer[i+3])
                guard buffer.count>=length else{return}
                buffer.removeFirst(length);continue
            }
            guard let split=buffer.range(of:Data([13,10,13,10])) else{return}
            let lines=String(decoding:buffer[..<split.lowerBound],as:UTF8.self).components(separatedBy:"\r\n")
            var h=[String:String]()
            for line in lines.dropFirst(){
                let parts=line.split(separator:":",maxSplits:1)
                if parts.count==2 {h[parts[0].lowercased()]=parts[1].trimmingCharacters(in:.whitespaces)}
            }
            let count=Int(h["content-length"] ?? "0") ?? 0
            guard (0...16384).contains(count) else{end();return}
            guard buffer.endIndex-split.upperBound>=count else{return}
            buffer.removeFirst(split.upperBound-buffer.startIndex+count)
            let verb=lines[0].split(separator:" ")
            guard verb.count>=2 else{end();return}
            let c=String(Int(h["cseq"] ?? "1") ?? 1)
            let sessionHeader="Session: \(session)\r\n"
            let uri=String(verb[1])
            guard uri=="*" || URLComponents(string:uri)?.path.hasPrefix("/crowfall")==true else{reply(c,"",code:"404 Not Found");continue}
            switch verb[0] {
            case "OPTIONS": reply(c,"Public: OPTIONS, DESCRIBE, SETUP, PLAY, GET_PARAMETER, PAUSE, TEARDOWN\r\n")
            case "DESCRIBE":descriptionSeq=c;describeIfReady()
            case "SETUP":
                let transport=h["transport"] ?? ""
                guard transport.uppercased().contains("RTP/AVP/TCP") else {reply(c,"",code:"461 Unsupported Transport");continue}
                if let range=transport.range(of:"interleaved="),let ch=UInt8(transport[range.upperBound...].prefix(while:{$0.isNumber})),ch<255 {channel=ch}
                configured=true
                reply(c,sessionHeader+"Transport: RTP/AVP/TCP;unicast;interleaved=\(channel)-\(channel+1);ssrc="+String(format:"%08X",ssrc)+"\r\n")
            case "PLAY":
                guard configured else{reply(c,"",code:"455 Method Not Valid in This State");continue}
                reply(c,sessionHeader+"Range: npt=0.000-\r\n")
                playing=true;needsKey=true;server?.force=true;server?.update()
            case "GET_PARAMETER","SET_PARAMETER":reply(c,sessionHeader)
            case "PAUSE":playing=false;reply(c,sessionHeader);server?.update()
            case "TEARDOWN":playing=false;reply(c,sessionHeader,close:true);return
            default:reply(c,"",code:"405 Method Not Allowed")
            }
        }
    }
    func describeIfReady(){
        guard let c=descriptionSeq,let headers=server?.headers,headers.count==2 else{return}
        descriptionSeq=nil
        let profile=headers[0].dropFirst().prefix(3).map{String(format:"%02X",$0)}.joined()
        let sets=headers.map{$0.base64EncodedString()}.joined(separator:",")
        let body=["v=0","o=- 1 1 IN IP4 127.0.0.1","s=Crowfall","c=IN IP4 127.0.0.1","t=0 0","a=control:*","m=video 0 RTP/AVP 96","a=rtpmap:96 H264/90000","a=fmtp:96 packetization-mode=1;profile-level-id=\(profile);sprop-parameter-sets=\(sets)","a=framerate:30","a=control:trackID=0",""].joined(separator:"\r\n")
        reply(c,"Content-Type: application/sdp\r\nContent-Base: \(StreamServer.address)/\r\n",body:body)
    }
    func reply(_ c:String,_ fields:String,code:String="200 OK",body:String="",close:Bool=false){
        let text="RTSP/1.0 \(code)\r\nCSeq: \(c)\r\nServer: Crowfall/2.1\r\n\(fields)Content-Length: \(body.utf8.count)\r\n\r\n\(body)"
        conn.send(content:Data(text.utf8),completion:.contentProcessed{[weak self] err in if close || err != nil {self?.end()} })
    }
    func send(_ units:[Data],_ key:Bool,_ ts:UInt32){
        if backlog>3 {needsKey=true;return}
        if needsKey && !key{return}
        needsKey=false
        var packet=Data()
        func head(_ len:Int,_ last:Bool){
            packet.append(36);packet.append(channel);packet.put(UInt16(12+len))
            packet.append(128);packet.append(last ? 224 : 96)
            packet.put(seq);seq &+= 1;packet.put(ts);packet.put(ssrc)
        }
        for (i,nal) in units.enumerated(){
            let last=i==units.count-1
            if nal.count<1360 {head(nal.count,last);packet.append(nal);continue}
            var pos=1
            while pos<nal.count {
                let end=min(nal.count,pos+1350)
                head(end-pos+2,last && end==nal.count)
                packet.append((nal[0]&224)|28)
                packet.append((nal[0]&31)|(pos==1 ? 128:0)|(end==nal.count ? 64:0))
                packet.append(nal[pos..<end]);pos=end
            }
        }
        backlog+=1
        conn.send(content:packet,completion:.contentProcessed{[weak self] err in self?.backlog-=1;if err != nil{self?.end()}})
    }
}
