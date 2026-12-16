import Cocoa

let W = 1280, H = 720
let bounds = CGRect(x:0,y:0,width:W,height:H)
let rgb = CGColorSpaceCreateDeviceRGB()
typealias P = CGPoint
func color(_ hex:Int,_ alpha:Double = 1)->CGColor {
    CGColor(red:Double(hex >> 16)/255, green:Double((hex >> 8)&255)/255, blue:Double(hex&255)/255, alpha:alpha)
}
func smooth(_ a:Double,_ b:Double,_ x:Double)->Double {
    let u = max(0,min(1,(x-a)/(b-a)))
    return u*u*(3-2*u)
}
struct RNG {
    var seed:UInt64 = 461
    mutating func next()->Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double(seed >> 32) / 4294967296
    }
}
final class Picture {
    let g: CGContext
    var bytes: UnsafeMutablePointer<UInt8> { g.data!.assumingMemoryBound(to:UInt8.self) }
    init(){
        g = CGContext(data:nil,width:W,height:H,bitsPerComponent:8,bytesPerRow:4*W,space:rgb,bitmapInfo:CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        g.translateBy(x:0,y:720); g.scaleBy(x:1,y:-1)
    }
    func image()->CGImage { g.makeImage()! }
}
extension CGContext {
    func shape(_ c:CGColor,_ pts:[P]) {
        setFillColor(c); addLines(between: pts); closePath(); fillPath()
    }
    func oval(_ c:CGColor,_ x:Double,_ y:Double,_ rx:Double,_ ry:Double){
        setFillColor(c); fillEllipse(in:CGRect(x:x-rx,y:y-ry,width:rx*2,height:ry*2))
    }
    func halo(_ x:Double,_ y:Double,_ r:Double,_ hex:Int,_ a:Double) {
        let grad = CGGradient(colorsSpace:rgb, colors:[color(hex,a),color(hex,0)] as CFArray,locations:nil)!
        drawRadialGradient(grad,startCenter:P(x:x,y:y),startRadius:0,endCenter:P(x:x,y:y),endRadius:r,options:[])
    }
}

// Yaw separates the two wings in projection. Each wing has a shoulder, wrist
// and lagging primary feathers so that the tips fold during the upstroke.
func crow(_ g:CGContext,_ phase:Double,_ yaw:Double,_ bank:Double) {
    let near = color(0x090911), far = color(0x171724), light = color(0x262634)
    let c = cos(yaw), s = sin(yaw), cb = cos(bank), sb = sin(bank)
    func project(_ x:Double,_ y:Double,_ z:Double)->P {
        let side = y*sb+z*cb
        return P(x:x*c-side*s,y:y*cb-z*sb)
    }
    func wing(_ sign:Double,_ paint:CGColor){
        let flap = sin(phase), reach = 0.81 + 0.16*cos(phase)
        func w(_ x:Double,_ y:Double,_ z:Double)->P{ project(x,y,z*sign) }
        let y = -0.52*flap-0.12, z = 0.49*reach
        let bend = -0.55*sin(phase-0.83)
        let a = w(0.23,0,0.04), b = w(0.3,y*0.56,z*0.48), wrist = w(0.34,y,z)
        let d = w(-0.14,y+0.02,z*1.06)
        g.shape(paint,[a,b,wrist,d,w(-0.31,y*0.54+0.06,z*0.6),w(-0.24,0,0)])
        for i in 0..<9 {
            let f = Double(i)/8, len = 0.39 + 0.29*sin(0.48+f*3.24)
            let x = 0.32-f*0.50, sweep = 0.08-f*0.41-0.09*cos(phase)
            let tip = w(x+sweep,y+len*bend*1.64,z+len*reach)
            let p = w(x+0.035,y*0.91,z*0.92), q = w(x-0.08,y*0.85,z*0.87)
            g.move(to:p)
            g.addQuadCurve(to:tip,control:w(x+0.09+sweep*0.5,y+len*bend*0.64,z+len*reach*0.70))
            g.addQuadCurve(to:q,control:w(x-0.08+sweep*0.8,y+len*bend,z+len*reach*0.65))
            g.setFillColor(i%3 == 0 ? paint : near); g.fillPath()
        }
        if sign>0 {
            g.shape(light,[a,b,wrist,w(0.22,y+0.04,z),w(0.2,y*0.52,z*0.43)])
        }
    }
    wing(-1,far)
    for i in -3...3 {
        let q = Double(i)*0.063
        g.shape(near,[project(-0.12,0,0),project(-0.69+abs(q)*0.5,0.06,q-0.048),project(-0.69+abs(q)*0.5,0.09,q+0.048),project(-0.23,0.08,0)])
    }
    g.oval(near,0,0,0.37*c+0.055,0.127)
    g.oval(near,0.32*c,-0.058,0.131,0.124)
    g.shape(near,[P(x:0.34*c,y:-0.126),P(x:0.48*c,y:-0.098),P(x:0.614*c,y:-0.024),P(x:0.31*c,y:0.01)])
    wing(1,near)
    g.oval(color(0x9691a2),0.367*c,-0.089,0.013,0.010)
}

struct Flight {
    let home:P, dx:Double,dy:Double, arc:Double, phase:Double, size:Double, delay:Double, life:Double, yaw:Double, roll:Double
    let feather:Bool
    init(_ p:P,_ start:Double,_ f:Bool,_ r:inout RNG) {
        home=p; feather=f; phase=r.next()*6.28; delay=start
        yaw=0.32+1.06*r.next(); roll=r.next()*0.78-0.39
        let side = r.next() < (p.x/1280)*0.6+0.20 ? 1.0 : -1.0
        dx=side*(f ? 70+r.next()*480 : 1080+r.next()*930)
        dy=f ? 60+r.next()*410 : -1120+r.next()*1700
        arc=(f ? 80+r.next()*310 : r.next()*240-56)
        size=f ? 9+r.next()*40 : 26+pow(r.next(),2)*84
        life=f ? (3.24-start)*(0.6+0.4*r.next()) : 0.79+r.next()*0.93
    }
    func draw(_ g:CGContext,_ t:Double,_ incoming:Bool){
        let u=(t-delay)/life
        guard u>0 && u<1 else{return}
        let a=u*Double.pi
        let travel=feather ? u : u*(0.79+0.21*u)
        let x=home.x+dx*travel+sin(a)*sin(phase+u*8)*(feather ? 55 : 34)
        let y=home.y+dy*travel-arc*sin(a)+(feather ? 0 : 9*sin(phase+u*21))
        guard x > -270 && x < 1550 && y > -270 && y < 990 else{return}
        let q=size*smooth(0,0.075,u)*(1+u*(size>80 ? 2.3 : -0.51))
        let alpha=smooth(0,0.04,u)*(1-smooth(0.69,1,u))
        g.saveGState();g.translateBy(x:x,y:y)
        if feather {
            g.setAlpha(alpha*0.87);g.rotate(by:phase+u*6+0.8*sin(u*14))
            g.scaleBy(x:q,y:q*(0.21+0.75*abs(cos(phase+u*14))))
            g.move(to:P(x:-0.55,y:0));g.addQuadCurve(to:P(x:0.55,y:0.06),control:P(x:0.23,y:-0.29))
            g.addQuadCurve(to:P(x:-0.55,y:0),control:P(x:0.21,y:0.16))
            g.setFillColor(color(0x0c0c17));g.fillPath()
        } else {
            let dir = dx < 0 ? -1.0 : 1
            let beat = phase + (incoming ? -1.0 : 1)*(t-delay)*(19-size*0.04)
            let tilt=atan2(dy-arc*Double.pi*cos(a),abs(dx))
            g.scaleBy(x:dir*q,y:q);g.rotate(by:tilt)
            if incoming {g.scaleBy(x:-1,y:1)}
            let bank=roll+0.33*sin(a*2+phase)
            if q>52 {
                g.saveGState();g.translateBy(x:-0.18,y:0.035)
                g.setAlpha(alpha*0.17);crow(g,beat-0.25,yaw,bank);g.restoreGState()
            }
            g.setAlpha(alpha);crow(g,beat,yaw,bank)
        }
        g.restoreGState()
    }
}

final class Burst {
    let live:Picture, plate:Picture, eyes:[P]
    var mask:[UInt8], field=[Float](repeating:0,count:W*H), flock=[Flight]()
    static let duration=3.25
    init(_ frame:Picture,_ room:Picture,_ matte:[UInt8],_ gaze:[P]){
        live=frame; plate=room; mask=matte; eyes=gaze
        var rng=RNG()
        var sites=[Int]()
        for i in stride(from:0,to:W*H,by:7) where mask[i]>135 { sites.append(i) }
        if sites.count<200 { sites = (0..<2000).map { _ in (240+Int(rng.next()*480))*W+400+Int(rng.next()*480) } }
        for scale in [112,46,19,7] {
            let stride=W/scale+2
            let noise=(0..<(stride*(H/scale+2))).map{ _ in Float(rng.next())-0.5 }
            let gain:Float = scale>80 ? 0.39 : (scale>30 ? 0.24 : 0.13)
            for y in 0..<H {
                let row=(y/scale)*stride, fy=Float(y%scale)/Float(scale)
                for x in 0..<W {
                    let j=row+x/scale, fx=Float(x%scale)/Float(scale)
                    let v=noise[j]*(1-fx)+noise[j+1]*fx, w=noise[j+stride]*(1-fx)+noise[j+stride+1]*fx
                    field[y*W+x] += (v*(1-fy)+w*fy)*gain
                }
            }
        }
        for i in field.indices{field[i]=max(0.27,field[i]+0.51)}
        for n in 0..<208 {
            let k=sites[Int(rng.next()*Double(sites.count))]
            let p=P(x:k%W,y:k/W)
            let t=Double(field[k])+0.25*(1-p.y/720)-0.225+rng.next()*0.18
            flock.append(Flight(p,t,n>=78,&rng))
        }
        flock.sort{$0.size<$1.size}
    }
    func render(_ seconds:Double,returning:Bool=false)->Picture {
        let t=returning ? (Self.duration-seconds) : seconds
        if t<=0 {return live}
        if t>=Self.duration {return plate}
        let output=Picture(), g=output.g
        if t>1.8 {memcpy(output.bytes,plate.bytes,W*H*4)}
        else {dissolve(output.bytes,live.bytes,plate.bytes,mask,field,Float(t))}
        let flash=smooth(0,0.14,t)*(1-smooth(0.32,0.61,t))
        if flash>0 && eyes.count==2 {
            let unit=max(3,min(16,abs(eyes[0].x-eyes[1].x)*0.113))
            for p in eyes {
                g.halo(p.x,p.y,unit*3.7,0xff0020,flash*0.86)
                g.oval(color(0xff1034,flash),p.x,p.y,unit,unit*0.62)
                g.oval(color(0xffd0ab,flash),p.x,p.y,unit*0.33,unit*0.34)
            }
        }
        for bird in flock {bird.draw(g,t,returning)}
        return output
    }
}
