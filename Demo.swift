import Cocoa
import AVFoundation

// Original, offline rehearsal scene. Coordinates are in 720p camera space.
func rehearsal()->Burst {
    let plate=Picture(), live=Picture()
    let g=plate.g
    let sky=CGGradient(colorsSpace:rgb,colors:[color(0x817ca1),color(0xffad94),color(0xffd49d)] as CFArray,locations:[0,0.65,1])!
    g.drawLinearGradient(sky,start:P(x:0,y:0),end:P(x:0,y:490),options:.drawsAfterEndLocation)
    g.halo(862,240,290,0xff9e64,0.7)
    g.oval(color(0xffefd2),862,240,118,118)
    var r=RNG()
    for _ in 0..<47 {
        g.oval(color(0xffdbbc,r.next()*0.25),r.next()*1280,60+r.next()*380,40+r.next()*310,0.7+r.next()*4)
    }
    func pine(_ x:Double,_ y:Double,_ h:Double,_ c:CGColor){
        g.shape(c,[P(x:x-h*0.02,y:y),P(x:x,y:y-h),P(x:x+h*0.02,y:y)])
        for j in 0..<22 {
            let a=Double(j)/24, w=(a+0.05)*h*(0.07+r.next()*0.17), top=y-h*(1-a)
            g.shape(c,[P(x:x-w,y:top+h*0.14),P(x:x,y:top),P(x:x+w*0.9,y:top+h*0.13),P(x:x,y:top+h*0.085)])
        }
    }
    for (i,hex) in [0xcd848a,0xa2697c,0x725473,0x443d5b,0x25273f,0x141728].enumerated(){
        let c=color(hex)
        var ridge=[P(x:0,y:720)]
        for x in stride(from:0,through:1284,by:4) {
            let a=Double(x), b=Double(i)
            var y = 259+78*b+73*sin(a*0.005+b*1.6)+21*sin(a*0.017+b*2)
            y += 11*sin(a*0.029+b*3)+7*r.next()
            if i>=3 {y -= abs(a-640)*0.13;pine(a,y+6,(9+r.next()*18)*(b-2),c)}
            ridge.append(P(x:a,y:y))
        }
        ridge.append(P(x:1284,y:720));g.shape(c,ridge)
    }
    for x in [14.0,72,172,1150,1220,1276] {pine(x,740,260+r.next()*305,color(0x111426))}
    for i in 0..<(W*H) {
        let n=Int(r.next()*10)-5
        for j in 0..<3 {plate.bytes[4*i+j]=UInt8(clamping:Int(plate.bytes[4*i+j])+n)}
    }
    memcpy(live.bytes,plate.bytes,W*H*4)
    let ink=live.g
    func poly(_ hex:Int,_ coords:[Double]){
        ink.shape(color(hex),stride(from:0,to:coords.count,by:2).map{P(x:coords[$0],y:coords[$0+1])})
    }
    poly(0x17182b,[269,720,308,597,352,544,518,461,564,406,713,406,763,470,927,544,968,586,1018,720])
    poly(0x38334a,[276,720,313,600,359,550,509,476,388,589,406,647,386,610,327,720])
    poly(0x2c2b42,[927,555,817,535,735,574,854,551,913,581,851,715,938,606,993,720,971,615])
    poly(0xb65d54,[311,602,351,541,509,460,516,467,354,553])
    poly(0x9d494c,[742,468,775,471,931,540,971,594,926,550])
    poly(0x9b514d,[555,350,552,470,642,521,725,478,725,360])
    poly(0x683242,[553,421,637,486,715,449,722,382,571,369])
    for x in [519.0,758.0] {ink.oval(color(0xcc6e54),x,305,23,39)}
    poly(0xf5a576,[511,233,554,154,705,148,763,226,748,342,731,383,664,437,616,437,543,380,526,332])
    poly(0xcd7359,[519,240,588,192,572,251,657,214,640,314,618,348,646,353,646,366,591,376,627,390,642,427,604,428,541,379,525,326])
    poly(0xffcf91,[728,252,744,299,733,358,707,398,736,376,753,331,766,228])
    poly(0x85434b,[617,347,632,350,650,348,638,357])
    poly(0x612f3a,[607,381,636,376,672,380,639,383])
    for x in [581.0,695.0] {
        let d=x<630 ? 1.0 : -1.0
        ink.saveGState();ink.translateBy(x:x,y:292);ink.scaleBy(x:d,y:1)
        poly(0x241d30,[-41,-24,-10,-26,34,-11,26,-23,-19,-34])
        poly(0xffe1b9,[-30,-4,-8,-7,24,3,-7,10,-21,6])
        ink.oval(color(0x352433),-1,0,9,10);ink.oval(color(0xffd8a4),2,-3,2.8,2.8)
        poly(0x231a2c,[-37,-10,-11,-11,23,-1,27,5,-11,-5,-26,-2])
        ink.restoreGState()
    }
    poly(0x282439,[511,314,487,245,498,183,477,189,516,149,508,133,555,120,581,81,585,98,660,67,651,84,724,84,706,99,773,142,755,144,796,208,779,204,770,298,746,324,741,246,712,198,629,257,645,214,563,256,578,222,532,247,526,314])
    poly(0xb5a3ad,[494,236,505,187,565,122,635,85,613,111,714,91,671,119,737,120,780,189,718,151,654,202,679,159,574,222,611,177,511,231,551,186])
    poly(0xf5d3b2,[494,180,559,121,579,93,579,107,640,78,591,126,531,169,569,124])
    poly(0xfae4c8,[610,142,654,92,708,87,675,113,649,117])
    poly(0xf7b581,[734,124,765,140,748,141,792,199,775,196,772,237])
    poly(0x68314a,[477,473,505,402,542,410,630,475,758,406,807,457,783,554,627,617,499,563])
    poly(0xb44144,[487,462,522,417,616,478,720,439,654,509,780,448,798,480,695,548,577,527])
    poly(0xe46249,[480,467,514,421,586,469,520,440,504,462,626,527])
    poly(0xef7d56,[619,477,748,418,760,430,697,450])
    poly(0x8c3446,[787,482,787,527,688,592,568,581,497,536,616,565,669,560])
    poly(0x332b43,[452,544,610,622,696,600,605,650])
    poly(0x9f5557,[614,643,627,641,624,720,614,720])
    var mask=[UInt8](repeating:0,count:W*H)
    for i in mask.indices where live.bytes[i*4] != plate.bytes[i*4] || live.bytes[i*4+2] != plate.bytes[i*4+2]{mask[i]=255}
    return Burst(live,plate,mask,[P(x:580,y:292),P(x:696,y:292)])
}

