import Cocoa
let g=Picture().g
g.clear(bounds)
g.setFillColor(color(0x171420))
g.addPath(CGPath(roundedRect:CGRect(x:64,y:64,width:592,height:592),cornerWidth:140,cornerHeight:140,transform:nil));g.fillPath()
g.oval(color(0xff6446),360,360,222,222)
g.saveGState();g.translateBy(x:353,y:388);g.scaleBy(x:233,y:233);g.rotate(by:-0.28)
crow(g,1.1,1.06,0.2)
g.restoreGState()
let pic=g.makeImage()!.cropping(to:CGRect(x:0,y:0,width:720,height:720))!
try NSBitmapImageRep(cgImage:pic).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"../icon.png"))
