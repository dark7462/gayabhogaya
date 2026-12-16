import SwiftUI
import AVFoundation
import Vision
import ServiceManagement

enum Mode { case demo, starting, camera }
enum Phase { case visible, preparing, flying, hidden, forming }
final class Studio:ObservableObject {
    let demo=rehearsal(), feed=Feed()
    let native=Native()
    let stream=StreamServer()
    let link=LemurLink()
    @Published var streaming=false
    @Published var streamStatus="Local stream off"
    func toggleStream(openIfNeeded:Bool=true){
        if streaming {
            link.stopTest();link.sourceActive(false);streaming=false;stream.stop();streamStatus="Local stream off"
        } else {
            guard mode != .starting,!scanning,timerValue==0,!checking else{return}
            warning=""
            link.refresh(force:true)
            streaming=true;streamStatus="Starting…";stream.start()
            if openIfNeeded && link.installed && !link.running {link.open()}
        }
    }
    var activity:NSObjectProtocol?
    var output:NSWindow?
    func openOutput(){
        if let output {output.makeKeyAndOrderFront(nil);return}
        let win=NSWindow(contentRect:NSRect(x:0,y:0,width:800,height:450),styleMask:[.titled,.resizable,.closable,.miniaturizable],backing:.buffered,defer:false)
        win.title="Crowfall Video"
        win.isReleasedWhenClosed=false
        win.contentAspectRatio=NSSize(width:16,height:9)
        win.contentMinSize=NSSize(width:320,height:180)
        win.backgroundColor = .black
        win.contentView?.wantsLayer=true
        win.contentView?.layer?.contentsGravity = .resizeAspect
        win.contentView?.layer?.contents=image
        win.center();win.makeKeyAndOrderFront(nil);output=win
    }
    func refreshWindow(){
        if let layer=output?.contentView?.layer {
            CATransaction.begin();CATransaction.setDisableActions(true)
            layer.contents=image;CATransaction.commit()
        }
    }
    @Published var cameraPanel=false
    @Published var cameraMessage=Native.hasProfile ? "Install the extension, then enable output." : "Preview build · Apple signing required to activate Crowfall Camera."
    @Published var scanEnd=0.0
    @Published var scanText=""
    @Published var scanCount=0
    @Published var scanTimer=false
    @Published var tracking=""
    private var bank:RoomScan?,pendingScan:RoomScan?
    private let trackingQueue=DispatchQueue(label:"crowfall.tracking",qos:.userInitiated)
    private var nextMatch=0.0,trackingBusy=false
    private var trackingTicket=0
    var scanning:Bool {scanEnd>0}
    @Published var image:CGImage
    @Published var phase:Phase = .visible
    @Published var mode:Mode = .demo
    @Published var timerValue=0
    @Published var room:Picture?
    @Published var progress=0.0
    private let persistTuning:Bool
    @Published var tuning:GestureSettings {
        didSet {
            if persistTuning {tuning.save(to:.standard)}
            clearSign()
        }
    }
    @Published var gesturePanel=false {
        didSet {
            if !gesturePanel && practiceTarget != nil {releaseAfterPractice=true}
            releasedAt=nil
            clearSign()
        }
    }
    @Published var practiceText="Show a saved sign"
    private var practiceTarget:Target?
    private var releaseAfterPractice=false
    private var releasedAt:Double?
    var practicePassed:Bool {gesturePanel && progress>=1}
    var expectedSign:Target {phase == .hidden ? .back : .vanish}
    @Published var sign="No hands"
    @Published var library:Library
    @Published var lesson:Lesson?
    @Published var dots=[[CGPoint]]()
    @Published var tip=""
    @Published var checking=false
    var armAfter=0.0
    var messageUntil=0.0
    var busy:Bool {scanning || timerValue>0 || checking || lesson != nil || !idle}
    var canTeach:Bool {mode == .camera && phase == .visible && !busy}
    func buttonTitle(_ t:Target)->String {
        if let pose=library.saved[t] {return "✓ "+t.rawValue+" · "+String(pose.count)+"H"}
        return "Record "+t.rawValue
    }
    @Published var sending=false
    @Published var gestures=true {didSet {clearSign()}}
    @Published var warning=""
    @Published var selection=""
    @Published var devices=[AVCaptureDevice]()
    @Published var looping=false
    @Published var help=false
    private var latest:Picture?,camera:Camera?,burst:Burst?
    private var began=0.0,lastFrame=0.0,snapAt=0.0,deadline=0.0
    private var hold=Hold(),epoch=0
    private var clock:Timer?
    var ready:Bool {mode == .demo || (mode == .camera && room != nil)}
    var idle:Bool {phase == .visible || phase == .hidden}
    var label:String {
        if mode == .starting {return "Connecting"}
        if scanning {return "Scanning · "+String(scanCount)}
        if checking {return "Checking room"}
        if let l=lesson {return "Teach "+l.target.rawValue}
        if timerValue>0{return "Step out · \(timerValue)"}
        switch phase {
        case .visible:return mode == .demo ? "Rehearsal" : "Live"
        case .preparing:return "Reading silhouette"
        case .flying:return "Dispersing"
        case .hidden:return "Hidden"
        case .forming:return "Returning"
        }
    }
    var hint:String {
        if !warning.isEmpty{return warning}
        if mode == .starting {return "Allow camera access when macOS asks."}
        if mode == .demo {return "Try the animation with the sample scene, or start your camera."}
        if scanning {return scanText}
        if checking {return "Keep the camera still."}
        if timerValue>0{return "Leave the frame now. Keep the camera and chair still."}
        if lesson != nil || !tip.isEmpty {return tip}
        if gesturePanel {return "Testing signs · automatic effects paused"}
        if room==nil{return library.saved.count==2 ? "Signs ready. Capture the empty room to use them." : "Teach both signs, then capture the empty room."}
        if !gestures{return "Gesture control paused. Use the buttons or press Space."}
        if library.saved.count<2 {return "Record both signs to enable gestures. Space works anytime the room is ready."}
        if releaseAfterPractice {return "Lower your hands to finish testing."}
        return "Hold your "+expectedSign.rawValue+" sign for "+tuning.durationText+"."
    }
    func teach(_ t:Target){
        guard canTeach else{return}
        warning="";clearSign();tip="Get ready. Show one or two hands."
        lesson=Lesson(target:t,start:CACurrentMediaTime()+3)
    }
    func cancelLesson(_ note:String=""){
        lesson=nil;dots=[];clearSign();tip=note
        messageUntil=CACurrentMediaTime()+4;armAfter=CACurrentMediaTime()+2
    }
    func forget(_ t:Target) {
        guard canTeach else{return}
        library.save(nil,for:t);cancelLesson("Removed your "+t.rawValue+" sign.")
    }
    func checkRoom(_ frame:Picture){
        checking=true;timerValue=0
        let token=epoch
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let faces=VNDetectFaceRectanglesRequest()
            try? VNImageRequestHandler(cgImage:frame.image()).perform([faces])
            let occupied=faces.results?.isEmpty == false
            DispatchQueue.main.async { [weak self] in
                guard let self,self.epoch==token else{return}
                self.checking=false
                if occupied {self.warning="A face was still in view. Step out completely and retry.";return}
                self.stopScan();self.bank=nil;self.tracking="";self.room=frame;self.clearSign();self.armAfter=CACurrentMediaTime()+1.2
                self.tip="Room saved. Come back into view.";self.messageUntil=CACurrentMediaTime()+3
            }
        }
    }
    init(readOnlySigns:Bool=false){
        persistTuning = !readOnlySigns
        tuning = readOnlySigns ? GestureSettings() : GestureSettings.load(from:.standard)
        library=Library(readOnly:readOnlySigns)
        image=demo.live.image()
        stream.notify={ [weak self] msg,active in
            guard let self,self.streaming else{return}
            self.streamStatus=msg
            self.link.sourceActive(self.stream.hasViewer)
            if !active {self.link.stopTest();self.streaming=false;self.warning=msg}
        }
        native.report={ [weak self] message in self?.cameraMessage=message }
        refresh()
        let t=Timer(timeInterval:1/30,repeats:true){[weak self] _ in self?.tick(CACurrentMediaTime())}
        RunLoop.main.add(t,forMode:.common);clock=t
    }
    func refresh(){
        devices=AVCaptureDevice.DiscoverySession(deviceTypes:[.builtInWideAngleCamera,.external,.continuityCamera],mediaType:.video,position:.unspecified).devices.filter{!$0.localizedName.lowercased().contains("obs virtual") && $0.localizedName != "Crowfall Camera" && !$0.localizedName.lowercased().contains("lemurcam")}
        if !devices.contains(where:{$0.uniqueID==selection}) {
            selection=(devices.first(where:{$0.deviceType == .builtInWideAngleCamera}) ?? devices.first)?.uniqueID ?? ""
        }
    }
    func receiveCameraFrame(_ frame:Picture){
        latest=frame
        lastFrame=CACurrentMediaTime()
    }
    func start(){
        guard mode == .demo else{return}
        refresh()
        guard !selection.isEmpty else{warning="No camera found. Connect one and try again.";return}
        reset();mode = .starting;warning=""
        let token=epoch
        AVCaptureDevice.requestAccess(for:.video){ [weak self] ok in
            DispatchQueue.main.async { [weak self] in
                guard let self,token==self.epoch else{return}
                guard ok else{self.fail("Allow Crowfall in System Settings → Privacy & Security → Camera.");return}
                let cam=Camera()
                self.camera=cam
                cam.onFrame={ [weak self,weak cam] frame in
                    guard let self,let cam,cam === self.camera else{return}
                    self.receiveCameraFrame(frame)
                    if self.mode == .starting {
                        self.mode = .camera
                        self.activity=ProcessInfo.processInfo.beginActivity(options:[.userInitiatedAllowingIdleSystemSleep],reason:"Run camera effects during calls")
                    }
                }
                cam.onSign={ [weak self,weak cam] sign in
                    guard let self,let cam,cam === self.camera else{return}
                    self.recognize(sign)
                }
                cam.error={ [weak self,weak cam] message in
                    guard let self,let cam,cam === self.camera else{return}
                    self.fail(message)
                }
                self.lastFrame=CACurrentMediaTime()
                cam.start(self.selection)
            }
        }
    }
    func fail(_ message:String){reset();warning=message}
    func clearSign(){
        hold=Hold();sign="No hands";progress=0
        practiceTarget=nil;practiceText="Show a saved sign"
    }
    func reset(){
        gesturePanel=false;releaseAfterPractice=false
        epoch+=1;stopScan();bank=nil;tracking="";lesson=nil;checking=false;tip="";dots=[];looping=false;deadline=0
        if streaming {toggleStream()}
        if sending {toggleFeed()}
        if let activity {ProcessInfo.processInfo.endActivity(activity);self.activity=nil}
        camera?.stop();camera=nil;room=nil;latest=nil;burst=nil
        mode = .demo;phase = .visible;timerValue=0;clearSign()
        image=demo.live.image();refreshWindow();warning=""
    }
    func toggleFeed(){
        if sending {
            feed.stop();sending=false;cameraMessage="Output off."
        } else {
            sending=feed.start()
            cameraMessage=sending ? "Output on. Select Crowfall Camera in your call." : "Camera unavailable. Install and approve the signed extension first."
        }
    }
    func stopScan(){
        trackingTicket+=1;trackingBusy=false;scanEnd=0;scanTimer=false
        pendingScan=nil;nextMatch=0;scanText="";scanCount=0
    }
    func finishScan(){
        guard let set=pendingScan else{return}
        if scanCount>=2 {
            bank=set;room=set.views[0];tracking="Matching"
            tip="Scan saved · "+String(scanCount)+" views. Come back into view."
            messageUntil=CACurrentMediaTime()+3
        } else {warning="Need two clear angles. Try a slower sweep with more room detail."}
        stopScan();clearSign();armAfter=CACurrentMediaTime()+2
    }
    func capture(_ scan:Bool=false){
        guard mode == .camera,phase == .visible,lesson==nil,!checking,!sending,!streaming else{return}
        clearSign();warning="";tip=""
        if scanning {scanEnd=CACurrentMediaTime();return}
        if timerValue>0 {timerValue=0;scanTimer=false;return}
        scanTimer=scan;snapAt=CACurrentMediaTime()+5;timerValue=5
    }
    func updateRoom(_ now:Double) {
        guard mode == .camera,let picture=latest,timerValue==0,!checking else{return}
        if scanning && now>=scanEnd {
            if !trackingBusy {finishScan()}
            return
        }
        guard !trackingBusy,now>=nextMatch else{return}
        let token=trackingTicket
        if let set=pendingScan {
            trackingBusy=true;nextMatch=now+0.17
            trackingQueue.async { [weak self] in
                let note=set.sample(picture)
                let count=set.views.count
                DispatchQueue.main.async { [weak self] in
                    guard let self,self.trackingTicket==token else{return}
                    self.trackingBusy=false;self.scanCount=count
                    self.scanText=note+" · Sweep slowly left and right. "+String(max(0,Int(ceil(self.scanEnd-now))))+" s"
                    if count>=54 {self.finishScan()}
                }
            }
        } else if let set=bank,phase == .hidden || phase == .visible {
            trackingBusy=true;nextMatch=now+(phase == .hidden ? 1.0/30 : 0.12)
            trackingQueue.async { [weak self] in
                let match=set.follow(picture)
                DispatchQueue.main.async { [weak self] in
                    guard let self,self.trackingTicket==token else{return}
                    self.trackingBusy=false
                    if let match {self.room=match;self.tracking="Tracking"}
                    else {self.tracking="View held"}
                }
            }
        }
    }
    func recognize(_ value:Detection, at now:Double = CACurrentMediaTime()) {
        guard mode == .camera,!scanning,idle,timerValue==0,!checking else{return}
        let result=library.evaluate(value.pose,confidence:value.confidence,settings:tuning)
        let match=result.match
        if let match {sign=match.rawValue}
        else if value.seen==0 {sign="No hands"}
        else if value.pose==nil {sign="Show wrists"}
        else if result.ambiguous {sign="Too similar"}
        else if let near=result.near {sign="Near "+near.rawValue}
        else if !gesturePanel && library.saved[expectedSign]?.count==2 && value.seen==1 {sign="Show both hands"}
        else {sign=value.seen==1 ? "1 hand" : "2 hands"}
        if var l=lesson {
            dots=value.points
            if now<l.start {tip="Get ready · "+String(Int(ceil(l.start-now)))+" s. Show one or two hands.";return}
            tip=value.pose==nil ? "Show your hands clearly. Keep wrists in frame." : "Hold still. Keep both hands visible for a two-hand sign."
            let pose=l.collect(value.pose,now)
            progress=min(1,Double(l.samples.count)/10)
            lesson=l
            if let pose {
                if let other=library.saved[l.target.opposite],pose.distance(other)<0.36 {
                    cancelLesson("Too similar to "+l.target.opposite.rawValue+". Try a more distinct sign.");return
                }
                library.save(pose,for:l.target)
                cancelLesson(l.target.rawValue+" saved · "+String(pose.count)+(pose.count==1 ? " hand." : " hands."));return
            }
            return
        }
        if gesturePanel {
            if let match,match != practiceTarget {hold=Hold();practiceTarget=match}
            progress=hold.step(match != nil,now,seconds:tuning.seconds)
            if let target=practiceTarget,progress>0 || match != nil {
                practiceText=target.rawValue+(progress>=1 ? " recognized" : " · hold steady")
            } else {
                if match==nil {practiceTarget=nil}
                if library.saved.isEmpty {practiceText="Record a sign first"}
                else if value.seen==0 {practiceText="Show a saved sign"}
                else if value.seen==1 && library.saved.values.allSatisfy({$0.count==2}) {practiceText="Show both hands"}
                else if value.pose==nil {practiceText="Keep wrists and fingers visible"}
                else if result.ambiguous {practiceText="Both signs look similar"}
                else if let near=result.near {practiceText="Close to "+near.rawValue+" · try more sensitivity"}
                else {practiceText="No matching sign"}
            }
            return
        }
        if releaseAfterPractice {
            if match != nil {releasedAt=nil}
            else if let start=releasedAt {
                if now-start>=0.23 {releaseAfterPractice=false;releasedAt=nil}
            } else {releasedAt=now}
            return
        }
        guard ready,gestures,library.saved.count==2,now>armAfter else{hold=Hold();progress=0;return}
        let target=expectedSign
        progress=hold.step(match==target,now,seconds:tuning.seconds,opposite:match==target.opposite)
        if progress>=1 {trigger()}
    }
    func trigger(){
        guard ready,!busy else{return}
        warning="";tip=""
        let returning=phase == .hidden
        clearSign()
        if mode == .demo { play(demo,returning);return }
        guard let frame=latest,let room else{return}
        phase = .preparing
        let token=epoch
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let effect=analyse(frame,room)
            DispatchQueue.main.async { [weak self] in
                guard let self,self.epoch==token else{return}
                self.play(effect,returning)
            }
        }
    }
    func play(_ effect:Burst,_ returning:Bool){
        burst=effect;began=CACurrentMediaTime();phase=returning ? .forming : .flying
    }
    func show(_ p:Picture){
        image=p.image();refreshWindow()
        if streaming {link.remember(p);stream.offer(p)}
        if sending {withExtendedLifetime(p){feed.send(p.bytes)}}
    }
    func tick(_ now:Double){
        if cameraPanel {link.refresh()}
        if let lesson,now>lesson.start+15 {cancelLesson("No stable pose captured. Try a clearer angle.")}
        if lesson==nil && !tip.isEmpty && now>messageUntil {tip=""}
        if camera != nil && now-lastFrame>6 {fail("Camera stopped responding. Reconnect and start again.");return}
        if timerValue>0 {
            if now>=snapAt,now-lastFrame<0.25,let latest {
                if scanTimer {
                    stopScan();timerValue=0;pendingScan=RoomScan();scanEnd=now+12;scanText="Sweep slowly"
                } else {checkRoom(latest)}
            }
            else {timerValue=max(1,Int(ceil(snapAt-now)))}
        }
        updateRoom(now)
        if let effect=burst {
            let t=now-began,back=phase == .forming
            if t<Burst.duration {
                let frame=effect.render(t,returning:back)
                if back,let current=latest,t>Burst.duration-0.36 {
                    let a=smooth(Burst.duration-0.36,Burst.duration,t)
                    frame.g.saveGState();frame.g.setAlpha(a);frame.g.scaleBy(x:1,y:-1)
                    frame.g.draw(current.image(),in:CGRect(x:0,y:-720,width:1280,height:720))
                    frame.g.restoreGState()
                }
                show(frame);return
            }
            phase=back ? .visible : .hidden;burst=nil;deadline=now+1.1
        }
        if looping && now>deadline && idle {trigger();return}
        if phase == .preparing {return}
        if mode == .demo {
            let p=phase == .hidden ? demo.plate : demo.live
            if sending || streaming || deadline>now {show(p)}
        } else if mode == .camera {
            if let frame=phase == .hidden ? room : latest {show(frame)}
        }
    }
}
