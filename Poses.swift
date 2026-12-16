import Vision
import Foundation

enum Target:String,CaseIterable {case vanish="Vanish", back="Return"
    var opposite:Target {self == .vanish ? .back : .vanish}
}

// Translation and scale invariant. Keep finger direction and inter-hand geometry.
struct Pose:Codable {
    let hands:[[CGPoint]]
    var count:Int {hands.count}
    init?(_ raw:[[CGPoint]]) {
        guard (1...2).contains(raw.count),raw.allSatisfy({$0.count==21}) else{return nil}
        let wrists=raw.map{$0[0]}
        var result=[[CGPoint]](),sizes=[Double]()
        for h in raw {
            let palm=[5,9,13,17].map{hypot(h[$0].x-h[0].x,h[$0].y-h[0].y)}.reduce(0,+)/4
            guard palm>17 else{return nil}
            sizes.append(palm)
            result.append(h.map{CGPoint(x:($0.x-h[0].x)/palm,y:($0.y-h[0].y)/palm)})
        }
        if raw.count==2 {
            let unit=(sizes[0]+sizes[1])/2
            for i in 0...1 {
                result[i][0]=CGPoint(x:(wrists[i].x-wrists[1-i].x)/unit,y:(wrists[i].y-wrists[1-i].y)/unit)
            }
        }
        hands=result
    }
    func distance(_ other:Pose)->Double {
        guard count==other.count && (1...2).contains(count) else{return 99}
        func difference(_ a:[CGPoint],_ b:[CGPoint])->Double{
            guard a.count==21,b.count==21 else{return 99}
            var sum=0.0,peak=0.0
            for i in 1...20 {
                let d=hypot(a[i].x-b[i].x,a[i].y-b[i].y)
                sum += d*d
                if i%4==0 {peak=max(peak,d)}
            }
            let gap=hypot(a[0].x-b[0].x,a[0].y-b[0].y)
            return 0.67*sqrt(sum/20)+0.33*peak+0.09*gap
        }
        if count==1{return difference(hands[0],other.hands[0])}
        return (0...1).map{ i in
            max(difference(hands[0],other.hands[i]),difference(hands[1],other.hands[1-i]))
        }.min() ?? 99
    }
}
struct Detection {
    var points=[[CGPoint]]()
    var pose:Pose?
    var confidence=[[Double]]()
    var seen:Int
    init(_ observations:[VNHumanHandPoseObservation],width:Int,height:Int){
        seen=observations.count
        let keys:[VNHumanHandPoseObservation.JointName]=[
            .wrist,.thumbCMC,.thumbMP,.thumbIP,.thumbTip,
            .indexMCP,.indexPIP,.indexDIP,.indexTip,
            .middleMCP,.middlePIP,.middleDIP,.middleTip,
            .ringMCP,.ringPIP,.ringDIP,.ringTip,
            .littleMCP,.littlePIP,.littleDIP,.littleTip]
        let scale=max(1280/Double(width),720/Double(height))
        for hand in observations {
            let joints=keys.compactMap{try? hand.recognizedPoint($0)}
            guard joints.count==21,joints[0].confidence>0.11,
                  joints.filter({$0.confidence>0.15}).count>=14 else{continue}
            confidence.append(joints.map {Double($0.confidence)})
            points.append(joints.map{ CGPoint(x:640+($0.x-0.5)*Double(width)*scale,
                                              y:360+(0.5-$0.y)*Double(height)*scale) })
        }
        if points.count==seen {pose=Pose(points)}
    }
}
struct Library {
    var saved=[Target:Pose]()
    private let readOnly:Bool
    init(readOnly:Bool=false) {
        self.readOnly=readOnly
        let settings=UserDefaults.standard
        let current=settings.persistentDomain(forName:readOnly ? "local.crowfall.studio.v21" : (Bundle.main.bundleIdentifier ?? "local.crowfall.studio.v21")) ?? [:]
        let migrated=current["v2Migration"] as? Bool == true
        var previous=[String:Any]()
        if !migrated {
            let old=settings.persistentDomain(forName:"local.crowfall.studio.v2") ?? [:]
            // Respect signs deliberately forgotten after upgrading to v2.
            previous=old["v2Migration"] as? Bool == true ? old :
                (settings.persistentDomain(forName:"local.crowfall.studio") ?? [:]).merging(old){_,new in new}
        }
        for target in Target.allCases {
            let key="pose1."+target.rawValue
            guard let data=(current[key] ?? previous[key]) as? Data,
                  let pose=try? JSONDecoder().decode(Pose.self,from:data),
                  (1...2).contains(pose.count),pose.hands.allSatisfy({$0.count==21}) else{continue}
            saved[target]=pose
            if !readOnly && current[key]==nil {settings.set(data,forKey:key)}
        }
        if !readOnly && !migrated {settings.set(true,forKey:"v2Migration")}
    }
    mutating func save(_ pose:Pose?,for target:Target) {
        saved[target]=pose
        guard !readOnly else{return}
        let key="pose1."+target.rawValue
        if let pose {UserDefaults.standard.set(try? JSONEncoder().encode(pose),forKey:key)}
        else {UserDefaults.standard.removeObject(forKey:key)}
    }
}
struct Lesson {
    var target:Target
    var start:Double
    var samples=[Pose]()
    var last=0.0
    mutating func collect(_ p:Pose?,_ now:Double)->Pose? {
        guard now>=start else{samples=[];return nil}
        guard let p else {
            if now-last>0.245 {samples=[]}
            return nil
        }
        if now-last>0.30 || (samples.first?.distance(p) ?? 0)>0.26 {samples=[]}
        last=now
        samples.append(p)
        guard samples.count>=10 else{return nil}
        // A representative real sample is robust to occasional joint jitter.
        func cost(_ candidate:Pose)->Double {samples.reduce(0){$0+$1.distance(candidate)}}
        return samples.min{cost($0)<cost($1)}
    }
}
