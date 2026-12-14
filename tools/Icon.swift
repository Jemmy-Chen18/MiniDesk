import Cocoa

for base in [16,32,128,256,512] {
    for zoom in [1,2] {
        let size = base * zoom, scale = CGFloat(size)/1024
        let space = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:0,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x:scale,y:scale)
        func rect(_ x:Int, _ y:Int,_ w:Int,_ h:Int,_ r:CGFloat) -> CGPath {
            CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerWidth:r,cornerHeight:r,transform:nil)
        }
        let white = CGColor(gray:1,alpha:1)
        let deep = CGColor(red:0.04,green:0.14,blue:0.32,alpha:1)
        let ocean = CGColor(red:0,green:0.61,blue:0.64,alpha:1)
        let tile = rect(86,86,852,852,202)
        ctx.saveGState()
        ctx.setShadow(offset:CGSize(width:0,height:-14),blur:28,color:CGColor(gray:0,alpha:0.28))
        ctx.addPath(tile);ctx.setFillColor(deep);ctx.fillPath()
        ctx.restoreGState()
        ctx.addPath(tile);ctx.clip()
        let g = CGGradient(colorsSpace:space,colors:[ocean,deep] as CFArray,locations:[0,1])!
        ctx.drawLinearGradient(g,start:CGPoint(x:820,y:990),end:CGPoint(x:180,y:20),options:[])
        ctx.setLineWidth(40)
        ctx.setStrokeColor(white)
        ctx.addPath(rect(227,378,570,390,55));ctx.strokePath()
        ctx.setFillColor(white)
        ctx.addPath(rect(255,245,514,82,31));ctx.fillPath()
        ctx.setFillColor(deep)
        ctx.fillEllipse(in:CGRect(x:683,y:271,width:30,height:30))
        ctx.setLineWidth(31);ctx.setStrokeColor(CGColor(red:0.44,green:0.98,blue:0.91,alpha:1));ctx.setLineCap(.round)
        ctx.move(to:CGPoint(x:410,y:536));ctx.addLine(to:CGPoint(x:510,y:636));ctx.addLine(to:CGPoint(x:610,y:536));ctx.strokePath()
        ctx.move(to:CGPoint(x:510,y:478));ctx.addLine(to:CGPoint(x:510,y:622));ctx.strokePath()
        let png = NSBitmapImageRep(cgImage:ctx.makeImage()!).representation(using:.png,properties:[:])!
        let file = "icon_\(base)x\(base)" + (zoom == 2 ? "@2x" : "") + ".png"
        try png.write(to:URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent(file))
    }
}

func block(_ key:String, _ data:Data) -> Data {
    var length = UInt32(data.count + 8).bigEndian
    return Data(key.utf8) + Data(bytes:&length,count:4) + data
}
let directory = URL(fileURLWithPath:CommandLine.arguments[1])
let formats = [("icp4",16),("icp5",32),("icp6",64),("ic07",128),("ic08",256),("ic09",512),("ic10",1024),("ic11",32),("ic12",64),("ic13",256),("ic14",512)]
var icns = Data()
for (key,sz) in formats {
    let doubleSize = key.hasPrefix("ic1") || sz == 64
    let n = doubleSize ? sz/2 : sz
    let file = "icon_\(n)x\(n)" + (doubleSize ? "@2x" : "") + ".png"
    icns += block(key,try Data(contentsOf:directory.appendingPathComponent(file)))
}
try block("icns",icns).write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
