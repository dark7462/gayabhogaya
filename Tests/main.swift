import Cocoa
import Foundation

// Move a 720p viewport across a wider textured scene. An opaque moving
// foreground is present only on the tracking inputs.
let scene=rehearsal().plate
func view(_ offset:Int,_ person:Bool)->Picture {
    let pic=Picture()
    for y in 0..<720 {
        let start=pic.bytes+y*5120, src=scene.bytes+y*5120
        memcpy(start,src+4*offset,4*(1280-offset))
        memcpy(start+4*(1280-offset),src,4*offset)
    }
    if person {
        pic.g.oval(color(0xf136b6),633,410,261,345)
    }
    return pic
}
let scan=RoomScan()
for i in 0..<25 {scan.add(view(i*24,false))}
var error=0.0,misses=0,locked=0
let start=ProcessInfo.processInfo.systemUptime
for offset in stride(from:0,to:575,by:7) {
    guard let p=scan.follow(view(offset,true)) else{misses+=1;continue}
    let e=abs(Double(scan.previous)*24+Double(scan.x)-Double(offset))
    error+=e;locked+=1
    if e>12 {print("Large error",offset,scan.previous,scan.x,e)}
    let j=410*5120+633*4
    precondition(p.bytes[j] != 182 || p.bytes[j+1] != 54 || p.bytes[j+2] != 241)
}
let time=ProcessInfo.processInfo.systemUptime-start
let empty=Picture()
empty.g.setFillColor(color(0x555555));empty.g.fill(bounds)
precondition(scan.follow(empty)==nil)
print("pan tests",locked,"lost",misses,"mean absolute offset error",error/Double(locked),"ms per test",time*1000/Double(locked))
if locked<=75 || error/Double(locked)>=6 {exit(1)}

// Small yaw/pitch changes, exposure noise and a foreground object.
let pan=RoomScan()
func rotate(_ dx:Float,_ dy:Float,_ occupied:Bool)->Picture {
    let image=Picture()
    alignRoom(scene.bytes,image.bytes,dx,dy)
    if occupied {
        image.g.oval(color(0x161629),610,385,200,280)
        image.g.oval(color(0xad4247),610,720,370,310)
        image.g.setFillColor(color(0xffffff,0.08));image.g.fill(bounds)
    }
    return image
}
for dx in stride(from:-160,through:160,by:20) {pan.add(rotate(Float(dx),0,false))}
var loss=0, deviation=0.0, num=0
for angle in stride(from:-140,through:140,by:5) {
    let pitch=12*sin(Double(angle)/55)
    let img=rotate(Float(angle),Float(pitch),true)
    guard let _=pan.follow(img) else {loss+=1;continue}
    deviation+=hypot(Double(20*Int(pan.previous)-160-angle)+Double(pan.x),Double(pan.y)-pitch)
    num+=1
}
print("rotation tests",num,"lost",loss,"average error",deviation/Double(num))
if num<50 || deviation/Double(num)>7 {exit(1)}
