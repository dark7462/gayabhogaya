import Foundation
import Vision

extension Pose {
    init(normalized:[[CGPoint]]) { self.hands=normalized }
}
struct Noise {
    var state:UInt64=19237
    mutating func next(_ amplitude:Double)->Double {
        state=state &* 6364136223846793005 &+ 1442695040888963407
        return (2*Double(state >> 32)/Double(UInt32.max)-1)*amplitude
    }
}
var noise=Noise()
func distort(_ p:Pose,_ degrees:Double,noiseAmount:Double=0,wristShift:Double=0,tilt:Double=0)->Pose {
    var hands=[[CGPoint]]()
    for (i,hand) in p.hands.enumerated() {
        let sign:Double=i==0 ? 1 : -1
        var points=[CGPoint]()
        for (index,point) in hand.enumerated() {
            let angle=(degrees+(index==0 ? 0 : sign*tilt))*Double.pi/180
            let change=index==0 ? sign*wristShift : noise.next(noiseAmount)
            let x=cos(angle)*point.x-sin(angle)*point.y+change
            let y=sin(angle)*point.x+cos(angle)*point.y+(index==0 ? 0 : noise.next(noiseAmount))
            points.append(CGPoint(x:x,y:y))
        }
        hands.append(points)
    }
    return Pose(normalized:hands)
}
func oldMatch(_ p:Pose, _ library:Library)->Target? {
    for t in Target.allCases {
        guard let a=library.saved[t] else { continue }
        let d=p.distance(a)
        let other=library.saved[t.opposite].map{p.distance($0)} ?? 99
        if d < (p.count==1 ? 0.255 : 0.325) && d+0.055<other {return t}
    }
    return nil
}
func sample(_ angle:Double)->Pose {
    var points=[CGPoint.zero]
    for i in 1...20 {
        let x=Double((i-1)/4-2)*17, y=Double((i-1)%4)*24+65
        points.append(CGPoint(x:x,y:y))
    }
    return distort(Pose([points])!,angle)
}
func timingTests(){
    var hold=Hold()
    for i in 0...5 {precondition(hold.step(true,Double(i)*0.065)<1)}
    precondition(hold.step(true,0.39)==1)
    var gap=Hold()
    for i in 0...3 {_=gap.step(true,Double(i)*0.065)}
    let credit=gap.step(false,0.26)
    precondition(credit>0.4 && credit<1)
    precondition(gap.step(false,0.325)==credit)
    precondition(gap.step(true,0.39)<1)
    precondition(gap.step(true,0.455)<1)
    precondition(gap.step(true,0.52)==1)
    precondition(gap.step(false,0.58,opposite:true)==0)
    precondition(gap.step(true,0.65)==0)
    var sparse=Hold()
    for i in 0..<50 {precondition(sparse.step(i%3==0,Double(i)*0.07)<1)}
    var slow=Hold()
    for i in 0..<12 {precondition(slow.step(true,Double(i)*0.07,seconds:0.80)<1)}
    precondition(slow.step(true,0.84,seconds:0.80)==1)
    precondition(slow.step(true,1.10)==0)
}
timingTests()
var test=Library(readOnly:true)
let upright=sample(0)
test.saved=[.vanish:upright,.back:sample(90)]
precondition(test.match(sample(45))==nil)
precondition(test.match(sample(180))==nil)
precondition(test.evaluate(sample(15),settings:.init(sensitivity:0)).match==nil)
precondition(test.evaluate(sample(15),settings:.init(sensitivity:65)).match == .vanish)
precondition(test.evaluate(sample(25),settings:.init(sensitivity:100)).match == .vanish)
test.saved[.back]=sample(18)
precondition(test.evaluate(sample(9)).ambiguous)
precondition(test.match(upright) == .vanish && test.match(sample(18)) == .back)
test.saved[.back]=sample(12)
precondition(test.evaluate(sample(6)).ambiguous)
precondition(test.match(upright) == .vanish && test.match(sample(12)) == .back)
var badTip=upright.hands
badTip[0][8].x+=1.25
let uncertain=Pose(normalized:badTip)
var weights=[Double](repeating:1,count:21); weights[8]=0.06
test.saved[.back]=sample(90)
precondition(test.match(uncertain)==nil)
precondition(test.evaluate(uncertain,confidence:[weights]).match == .vanish)
let id="local.crowfall.gesture-tests."+UUID().uuidString
let settings=UserDefaults(suiteName:id)!
let chosen=GestureSettings(sensitivity:85,seconds:0.45)
chosen.save(to:settings)
precondition(GestureSettings.load(from:settings)==chosen)
settings.removePersistentDomain(forName:id)
print("PASS | timing, dropouts, sparse hits, opposing signs, confidence, ambiguity, sensitivity and settings")

let library=Library(readOnly:true)
for target in Target.allCases {
    guard let expected=library.saved[target] else {continue}
    var baseline=0,improved=0,wrong=0,rejected=0
    for i in 0..<1000 {
        var probe=distort(expected,noise.next(15),noiseAmount:0.055,wristShift:expected.count==2 ? noise.next(0.24) : 0,tilt:noise.next(4))
        if i%2==0 {probe=Pose(normalized:Array(probe.hands.reversed()))}
        if oldMatch(probe,library)==target {baseline+=1}
        let result=library.match(probe)
        if result==target {improved+=1}
        if result==target.opposite {wrong+=1}
        let off=distort(expected,(i%2==0 ? 90 : -90)+noise.next(20),noiseAmount:0.05)
        if library.match(off)==nil {rejected+=1}
    }
    print(target.rawValue,"rotated 10° old",oldMatch(distort(expected,10),library)==target,"new",library.match(distort(expected,10))==target)
    print("Simulated frames 1000 | old",baseline,"new",improved,"wrong sign",wrong,"large rotation rejected",rejected)
    if expected.count==2 {
        let partial=Pose(normalized:[expected.hands[0]])
        precondition(library.match(partial) != target)
        let far=distort(expected,0,wristShift:2.20)
        precondition(library.match(far) != target)
        var wrongHand=expected.hands
        wrongHand[1]=distort(expected,100).hands[1]
        precondition(library.match(Pose(normalized:wrongHand)) != target)
    }
}
