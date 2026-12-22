import AppKit
let folder = URL(fileURLWithPath: ".build/StudyNotch.iconset")
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
for size in [16,32,128,256,512] {
  for scale in [1,2] {
    let n=size*scale
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bitmap)
    let ctx=NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
    let tile=NSBezierPath(roundedRect:NSRect(x:82,y:82,width:860,height:860),xRadius:198,yRadius:198)
    let shadow=NSShadow()
    shadow.shadowOffset=NSSize(width:0,height:-14)
    shadow.shadowBlurRadius=29
    shadow.shadowColor=NSColor.black.withAlphaComponent(0.27)
    ctx.saveGState()
    shadow.set()
    NSColor.black.setFill()
    tile.fill()
    ctx.restoreGState()
    NSGradient(starting:NSColor(white:0.25,alpha:1),ending:NSColor(white:0.06,alpha:1))!.draw(in:tile,angle:-90)
    NSColor(white:1,alpha:0.15).setStroke()
    tile.lineWidth=4;tile.stroke()
    let dial=NSBezierPath()
    dial.appendArc(withCenter:NSPoint(x:512,y:488),radius:278,startAngle:56,endAngle:394,clockwise:false)
    dial.lineWidth=68;dial.lineCapStyle = .round
    NSColor(white:0.98,alpha:1).setStroke()
    dial.stroke()
    let hand=NSBezierPath()
    hand.move(to:NSPoint(x:512,y:657));hand.line(to:NSPoint(x:512,y:488));hand.line(to:NSPoint(x:634,y:410))
    hand.lineCapStyle = .round;hand.lineJoinStyle = .round;hand.lineWidth=61
    let orange=NSColor(srgbRed:0.99,green:0.50,blue:0.30,alpha:1)
    orange.setStroke();hand.stroke()
    orange.setFill()
    NSBezierPath(ovalIn:NSRect(x:668,y:644,width:82,height:82)).fill()
    NSGraphicsContext.restoreGraphicsState()
    let file="icon_\(size)x\(size)" + (scale==2 ? "@2x":"") + ".png"
    try bitmap.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(file))
  }
}
