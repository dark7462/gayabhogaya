import Foundation

struct GestureSettings: Equatable {
    static let sensitivityKey = "signSensitivity"
    static let holdKey = "signHoldSeconds"
    var sensitivity: Double = 65
    var seconds: Double = 0.35

    static func load(from defaults: UserDefaults) -> Self {
        var result = Self()
        let level = defaults.double(forKey: sensitivityKey)
        let wait = defaults.double(forKey: holdKey)
        if defaults.object(forKey: sensitivityKey) != nil, (0...100).contains(level) {
            result.sensitivity = level
        }
        if (0.25...0.90).contains(wait) { result.seconds = wait }
        return result
    }

    func save(to defaults: UserDefaults) {
        defaults.set(sensitivity, forKey: Self.sensitivityKey)
        defaults.set(seconds, forKey: Self.holdKey)
    }

    var tolerance: Double { min(1, max(0, sensitivity / 100)) }
    var durationText: String { String(format: "%.2f s", seconds) }
    func limit(_ hands: Int) -> Double {
        hands == 1 ? 0.205 + 0.14 * tolerance : 0.245 + 0.175 * tolerance
    }
}

// Compare each hand independently, including both assignments if Vision
// swaps hand order. The stored templates retain their original coordinates.
extension Pose {
    func error(comparedTo template: Pose, confidence: [[Double]], settings: GestureSettings) -> Double {
        guard count == template.count, (1...2).contains(count) else { return 99 }
        let level = settings.tolerance
        func compare(_ index: Int, _ reference: Int) -> Double {
            let a = hands[index], b = template.hands[reference]
            guard a.count == 21, b.count == 21 else { return 99 }
            let weights = confidence.indices.contains(index) ? confidence[index] : []
            func weight(_ i: Int) -> Double {
                guard weights.indices.contains(i) else { return 1 }
                return max(0.16, min(1, weights[i] / 0.5))
            }

            // Fit a small in-plane rotation from the knuckles. Limit it so
            // turning a hand sideways still counts as a different sign.
            var dot = 0.0, cross = 0.0
            for i in [5, 9, 13, 17] {
                dot += weight(i) * (a[i].x*b[i].x + a[i].y*b[i].y)
                cross += weight(i) * (a[i].x*b[i].y - a[i].y*b[i].x)
            }
            let cap = 0.035 + 0.27 * level
            let angle = max(-cap, min(cap, atan2(cross, dot)))
            let c = cos(angle), s = sin(angle)
            func delta(_ i: Int) -> Double {
                hypot(c*a[i].x - s*a[i].y - b[i].x, s*a[i].x + c*a[i].y - b[i].y)
            }
            let gap = delta(0)
            // Both wrists must remain in roughly the recorded arrangement.
            if gap > 0.72 + 1.10 * level { return 99 }
            var sum = 0.0, mass = 0.0, worstFinger = 0.0
            for i in 1...20 {
                let d = delta(i)
                let w = weight(i)
                sum += w*d*d
                mass += w
                if i % 4 == 0 {
                    let tip = d * sqrt(w)
                    let joint = delta(i-1) * sqrt(weight(i-1))
                    // A lone misplaced tip contributes less than a whole
                    // finger changing direction.
                    worstFinger = max(worstFinger, 0.70*tip + 0.30*joint)
                }
            }
            return 0.65*sqrt(sum/mass) + 0.35*worstFinger + 0.085*gap + 0.24*abs(angle)
        }
        if count == 1 { return compare(0, 0) }
        // Require each hand to match. A good hand cannot hide an unrelated one.
        return min(max(compare(0,0),compare(1,1)), max(compare(0,1),compare(1,0)))
    }
}

struct GestureResult {
    var match: Target?
    var ambiguous = false
    var near: Target?
}

extension Library {
    func evaluate(_ pose: Pose?, confidence: [[Double]] = [], settings: GestureSettings = .init()) -> GestureResult {
        guard let pose else { return GestureResult() }
        func score(_ t: Target) -> Double {
            guard let template = saved[t] else { return 99 }
            return pose.error(comparedTo: template, confidence: confidence, settings: settings)
        }
        let vanish = score(.vanish), back = score(.back)
        let best: Target = vanish < back ? .vanish : .back
        let d = min(vanish, back), limit = settings.limit(pose.count)
        guard d < limit else { return GestureResult(near: d < limit*1.28 ? best : nil) }
        // Compare both signs even if only one action is currently possible.
        if abs(vanish - back) <= 0.055 {
            // If the user taught two nearby angles of the same hand shape,
            // alignment can erase the very detail that distinguishes them.
            // Only break the tie when the original strict metric is clear.
            if let v = saved[.vanish], let b = saved[.back] {
                let rawV = pose.distance(v), rawB = pose.distance(b)
                if min(rawV, rawB) < (pose.count == 1 ? 0.255 : 0.325),
                   abs(rawV - rawB) > 0.12 {
                    return GestureResult(match: rawV < rawB ? .vanish : .back)
                }
            }
            return GestureResult(ambiguous: true)
        }
        return GestureResult(match: best)
    }
    func match(_ p: Pose?) -> Target? { evaluate(p).match }
}

// Count observed matching time only. Brief tracking losses pause the meter.
// A different recognized gesture cancels the hold immediately.
struct Hold {
    private var lastHit: Double?
    private var lastEvent: Double?
    private var credit = 0.0
    private var hits = 0
    private var misses = 0
    mutating func step(_ matched: Bool, _ now: Double, seconds: Double = 0.35, opposite: Bool = false) -> Double {
        if opposite || now < (lastEvent ?? now) || now - (lastHit ?? now) > 0.245 {
            self = Hold()
        }
        if opposite { return 0 }
        let elapsed = min(0.11, now - (lastEvent ?? now))
        lastEvent = now
        if matched {
            if hits > 0 { credit += elapsed }
            hits += 1
            lastHit = now
        } else if hits > 0 {
            misses += 1
            if misses > 2 && misses >= hits { self = Hold(); return 0 }
        }
        let progress = credit / max(0.25, seconds)
        if !matched || hits < 4 || hits*2 < misses*3 { return min(0.95, progress) }
        return min(1, progress)
    }
}
