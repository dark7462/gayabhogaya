import AppKit
import AVFoundation
import SwiftUI

// A small in-memory brightness map lets us compare the camera return with
// several recent frames, allowing for encode, resize and playout delay.
struct FrameStamp {
    let samples:[Int]
    init(_ p:Picture) {
        let base=p.bytes
        var values=[Int]()
        withExtendedLifetime(p) {
            for y in stride(from:20,to:720,by:40) {
                for x in stride(from:20,to:1280,by:40) {
                    var a=0
                    for dy in [-5,0,5] {
                        for dx in [-5,0,5] {
                            let q=base+((y+dy)*1280+x+dx)*4
                            a += Int(q[0])+Int(q[1])*2+Int(q[2])
                        }
                    }
                    values.append(a/36)
                }
            }
        }
        samples=values
    }
    func matches(_ b:FrameStamp)->Bool {
        var sum=0,large=0
        for i in samples.indices {
            let d=abs(samples[i]-b.samples[i])
            sum+=d
            if d>32 {large+=1}
        }
        return sum < samples.count*10 && large < samples.count/12
    }
}

final class LemurLink:ObservableObject {
    static let cameraID="E4695A2A-64BB-4A36-A538-EFE4279631ED"
    static let bundleID="cam.lemur.app"
    static let appURL=URL(fileURLWithPath:"/Applications/LemurCam.app")
    @Published var copied=false
    @Published var advanced=false
    @Published var deviceAvailable=false
    @Published var installed=false
    @Published var needsReload=false
    @Published var running=false
    @Published var monitor:CGImage?
    @Published var testing=false
    @Published var result=""
    @Published var verified=false
    @Published var launching=false
    private var input:Camera?
    private var reference=[FrameStamp]()
    private var generation=0
    private var hits=0,lastUpdate=0.0
    private var streamActive=false
    private var checkDate=0.0
    private var app:NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier:Self.bundleID).first
    }
    func refresh(force:Bool=false){
        let now=CACurrentMediaTime()
        guard force || now-checkDate>2 else{return}
        checkDate=now
        installed=Bundle(url:Self.appURL)?.bundleIdentifier==Self.bundleID
        deviceAvailable=AVCaptureDevice(uniqueID:Self.cameraID)?.isConnected == true
        let existing=app
        running=existing != nil
        needsReload=false
        if let date=existing?.launchDate,let dir=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask).first {
            let config=dir.appendingPathComponent("LemurCam/sources.json")
            if let modified=try? config.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate,
               modified>date,
               let data=try? Data(contentsOf:config),
               let items=try? JSONSerialization.jsonObject(with:data) as? [[String:Any]],
               items.count==1,items.first?["name"] as? String == "Crowfall" {
                needsReload=true
            }
        }
    }
    func openSettings(){
        if let url=URL(string:"x-apple.systempreferences:com.apple.LoginItems-Settings.extension?ExtensionItems") {
            NSWorkspace.shared.open(url)
        }
    }
    func open(){
        guard installed,!launching else{return}
        launching=true
        NSWorkspace.shared.openApplication(at:Self.appURL,configuration:.init()){[weak self] _,error in
            DispatchQueue.main.async {
                self?.launching=false
                self?.refresh(force:true)
                if let error {self?.result=error.localizedDescription}
            }
        }
    }
    // Only called by the explicit Reload source button. Terminate normally
    // so LemurCam can decline if another app is in the middle of a call.
    func reload(){
        guard let current=app,needsReload else{open();return}
        guard current.terminate() else{result="Quit LemurCam from its menu bar icon and reopen it.";return}
        launching=true
        waitForQuit(current,remaining:30)
    }
    private func waitForQuit(_ current:NSRunningApplication,remaining:Int){
        if current.isTerminated {launching=false;open();return}
        guard remaining>0 else{launching=false;result="LemurCam is still running. Quit and reopen it to load the source.";return}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.25){[weak self] in
            self?.waitForQuit(current,remaining:remaining-1)
        }
    }
    func sourceActive(_ active:Bool){
        streamActive=active
        if !active && testing {hits=0;verified=false;result="Waiting for the local stream…"}
    }
    func remember(_ p:Picture){
        guard testing else{return}
        reference.append(FrameStamp(p))
        if reference.count>45 {reference.removeFirst()}
    }
    func stopTest(clear:Bool=true){
        generation+=1
        input?.stop();input=nil;testing=false
        hits=0;lastUpdate=0;reference.removeAll()
        if clear {monitor=nil;result="";verified=false}
    }
    func test(){
        stopTest()
        refresh(force:true)
        guard deviceAvailable else{result="Enable the LemurCam camera extension first.";return}
        testing=true;result="Opening LemurCam…"
        let ticket=generation
        AVCaptureDevice.requestAccess(for:.video){[weak self] ok in
            DispatchQueue.main.async{
                guard let self,self.generation==ticket else{return}
                guard ok else{self.stopTest();self.result="Allow camera access for Crowfall in Privacy & Security.";return}
                self.readReturn(ticket)
            }
        }
    }
    private func readReturn(_ ticket:Int){
        let capture=Camera()
        capture.analyseHands=false
        input=capture
        capture.onFrame={ [weak self] p in
            guard let self,self.generation==ticket else{return}
            let now=CACurrentMediaTime()
            guard now-self.lastUpdate>0.095 else{return}
            self.lastUpdate=now
            self.monitor=p.image()
            let sample=FrameStamp(p)
            let matched=self.streamActive && self.reference.reversed().contains(where:{$0.matches(sample)})
            self.hits=matched ? self.hits+1 : 0
            if self.hits>=6 {
                self.result="LemurCam returned matching Crowfall frames."
                self.verified=true
                self.stopTest(clear:false)
            } else {
                self.result=self.streamActive ? "Comparing the camera with Crowfall…" : "Waiting for LemurCam to connect…"
            }
        }
        capture.error={ [weak self] text in
            guard let self,self.generation==ticket else{return}
            self.stopTest();self.result=text
        }
        // Only the extension's published UID is requested. Never fall back
        // to the laptop's camera when the virtual device is unavailable.
        capture.start(Self.cameraID)
        DispatchQueue.main.asyncAfter(deadline:.now()+14){[weak self] in
            guard let self,self.generation==ticket else{return}
            self.stopTest(clear:false)
            self.result="No match. In LemurCam, select Crowfall as the active camera and retry."
        }
    }
}
