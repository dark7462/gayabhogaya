import Cocoa
import Foundation
import Vision

// Exercise the real Studio state machine without a physical webcam, UI
// automation or network clients outside localhost. No pose is saved.
func pose(_ tilted:Bool)->Pose {
    var points=[CGPoint.zero]
    for i in 1...20 {
        let a=Double((i-1)/4-2)*15.0, b=Double((i-1)%4)*24.0+55
        points.append(tilted ? CGPoint(x:b,y:a) : CGPoint(x:a,y:-b))
    }
    return Pose([points])!
}
func verifySignHandling() {
    func hand(_ x:Double,_ y:Double,_ t:Bool,_ scale:Double=1)->[CGPoint] {
        var points=[CGPoint(x:x,y:y)]
        for i in 1...20 {
            let a=Double((i-1)/4-2)*15.0, b=Double((i-1)%4)*24.0+55
            points.append(t ? CGPoint(x:x+b*scale,y:y+a*scale) : CGPoint(x:x+a*scale,y:y-b*scale))
        }
        return points
    }
    var library=Library(readOnly:true)
    library.saved=[:]
    let one=Pose([hand(320,410,false)])!
    let two=Pose([hand(260,410,false),hand(790,410,true)])!
    precondition(library.match(one)==nil && library.match(two)==nil)
    library.save(one,for:.vanish)
    library.save(two,for:.back)
    precondition(library.match(Pose([hand(450,320,false,1.2)])) == .vanish)
    precondition(library.match(Pose([hand(730,410,true),hand(200,410,false)])) == .back)
    precondition(library.match(Pose([hand(320,410,true)])) == nil)
    precondition(library.match(nil)==nil)
    var lesson=Lesson(target:.vanish,start:3)
    for i in 0..<9 {precondition(lesson.collect(one,3+Double(i)*0.07)==nil)}
    precondition(lesson.collect(nil,3.65)==nil)
    for i in 0..<9 {precondition(lesson.collect(one,4+Double(i)*0.07)==nil)}
    precondition(lesson.collect(one,4.64) != nil)
    var hold=Hold()
    for i in 0..<5 {precondition(hold.step(true,Double(i)*0.07)<1)}
    precondition(hold.step(true,1.0)==0)
    precondition(hold.step(false,1.02)==0)
    for i in 1..<5 {precondition(hold.step(true,1+Double(i)*0.07)<1)}
    precondition(hold.step(true,1.36)<1)
    precondition(hold.step(true,1.43)==1)
    print("PASS | initial state, custom one- and two-hand poses, scale, translation, swapped hands, distractor rejection, lesson and hold timing")
}
verifySignHandling()
let studio=Studio(readOnlySigns:true)
studio.link.refresh(force:true)
print("LemurCam installed:",studio.link.installed,"running:",studio.link.running,"device available:",studio.link.deviceAvailable,"source newer than running app:",studio.link.needsReload)
let before=studio.library.saved
print("Loaded hand counts",before[.vanish]?.count ?? 0,before[.back]?.count ?? 0)
if before.count==2 {
    for sign in Target.allCases {
        precondition(studio.library.match(before[sign])==sign)
    }
}
let vanish=before[.vanish] ?? pose(false),back=before[.back] ?? pose(true)
precondition(vanish.distance(back)>0.25)
studio.library.saved=[.vanish:vanish,.back:back]
// Turn the stored joint positions without recording or changing preferences.
extension Pose {
    init(turning source:Pose, by degrees:Double) {
        let r=degrees*Double.pi/180.0
        hands=source.hands.map { hand in hand.map { p in
            CGPoint(x:p.x*cos(r)-p.y*sin(r), y:p.x*sin(r)+p.y*cos(r))
        }}
    }
}
let tiltedVanish=Pose(turning:vanish,by:12)
let tiltedReturn=Pose(turning:back,by:-12)
let scene=studio.demo
let live=FrameStamp(scene.live),room=FrameStamp(scene.plate)
precondition(live.matches(live) && !live.matches(room))
studio.room=scene.plate
studio.mode = .camera
studio.receiveCameraFrame(scene.live)
// Verify practice cannot fire or transfer a completed hold to a call.
func input(_ pose:Pose?) -> Detection {
    var detection=Detection([],width:1280,height:720)
    detection.seen=pose?.count ?? 0
    detection.pose=pose
    return detection
}
studio.gesturePanel=true
for i in 0..<20 {
    studio.recognize(input(i<10 ? vanish : back),at:Double(i)*0.065+1)
    precondition(studio.phase == .visible)
    if i==9 || i==19 {precondition(studio.practicePassed)}
}
studio.recognize(input(vanish),at:2.4)
studio.gesturePanel=false
for i in 0..<16 {
    studio.recognize(input(i==4 ? nil : vanish),at:Double(i)*0.065+2.5)
    precondition(studio.phase == .visible && studio.progress==0)
}
for i in 0..<6 {studio.recognize(input(nil),at:Double(i)*0.065+3.7)}
studio.recognize(input(vanish),at:4.2)
studio.recognize(input(vanish),at:4.27)
precondition(studio.progress>0 && studio.progress<1)
studio.gestures=false
precondition(studio.progress==0)
studio.gestures=true
print("PASS | safe practice, release before rearming, pause clears hold")
studio.toggleStream(openIfNeeded:false)
let start=CACurrentMediaTime()
var previous=Phase.visible, stages=[Phase]()
var hiddenSince:Double?
var returned:Double?
let timer=Timer(timeInterval:0.065,repeats:true){_ in
    let now=CACurrentMediaTime(), t=now-start
    guard t<24,studio.streaming else {print("Failed",studio.streamStatus,studio.phase);exit(1)}
    studio.receiveCameraFrame(scene.live)
    var hand=Detection([],width:1280,height:720)
    // Keep the initial pose visible across the decoder's first keyframe.
    if t<2.15 {hand.pose=back;precondition(studio.phase == .visible)}
    else if hiddenSince==nil {hand.pose=(2.30..<2.42).contains(t) ? nil : tiltedVanish}
    else if let hidden=hiddenSince, now-hidden>1.45 {
        hand.pose=(1.60..<1.72).contains(now-hidden) ? nil : tiltedReturn
    }
    else {hand.pose=vanish;precondition(studio.phase == .hidden)}
    hand.seen=hand.pose?.count ?? 0
    studio.recognize(hand)
    if studio.phase != previous {
        print(String(format:"%.2fs",t),studio.phase)
        fflush(stdout)
        if studio.phase == .hidden {hiddenSince=now}
        if studio.phase == .visible {returned=now}
        previous=studio.phase;stages.append(previous)
    }
    if let returned,now-returned>4 {
        precondition(stages.filter{$0 != .preparing} == [.flying,.hidden,.forming,.visible])
        studio.reset()
        precondition(!studio.streaming && studio.mode == .demo && studio.room==nil)
        print("PASS • incorrect pose ignored, vanished, held room, returned, stopped")
        exit(0)
    }
}
RunLoop.main.add(timer,forMode:.common)
RunLoop.main.run()
