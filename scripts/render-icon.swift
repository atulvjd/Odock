import AppKit

// Draw at each target resolution so small sizes keep a crisp dock silhouette.
let directory = URL(fileURLWithPath:CommandLine.arguments[1])
for points in [16,32,128,256,512] {
    for scale in [1,2] {
        let pixels = points * scale
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),
            let context=NSGraphicsContext(bitmapImageRep:bitmap) else { fatalError("Cannot create icon canvas") }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=context
        context.cgContext.scaleBy(x:CGFloat(pixels)/1024,y:CGFloat(pixels)/1024)
        func color(_ r:CGFloat,_ g:CGFloat,_ b:CGFloat) -> NSColor {
            NSColor(srgbRed:r/255,green:g/255,blue:b/255,alpha:1)
        }
        let tile=NSBezierPath(roundedRect:NSRect(x:100,y:100,width:824,height:824),xRadius:188,yRadius:188)
        NSGraphicsContext.saveGraphicsState()
        let shadow=NSShadow()
        shadow.shadowOffset=NSSize(width:0,height:-14)
        shadow.shadowBlurRadius=22
        shadow.shadowColor=NSColor.black.withAlphaComponent(0.22)
        shadow.set()
        color(37,39,117).setFill()
        tile.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(colors:[color(53,192,242),color(58,97,234),color(62,28,149)])!.draw(in:tile,angle:-66)
        let ring=NSBezierPath(ovalIn:NSRect(x:254,y:254,width:516,height:516))
        ring.lineWidth=70
        NSColor.white.withAlphaComponent(0.94).setStroke()
        ring.stroke()
        let tray=NSBezierPath(roundedRect:NSRect(x:185,y:201,width:654,height:234),xRadius:112,yRadius:112)
        NSGradient(starting:color(22,29,85),ending:color(55,61,145))!.draw(in:tray,angle:90)
        NSColor.white.withAlphaComponent(0.46).setStroke()
        tray.lineWidth=10
        tray.stroke()
        for (i,fill) in [color(99,228,249),NSColor.white,color(183,158,255)].enumerated(){
            fill.setFill()
            NSBezierPath(roundedRect:NSRect(x:274+176*i,y:256,width:124,height:124),xRadius:36,yRadius:36).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        let suffix=scale==2 ? "@2x":""
        try bitmap.representation(using:.png,properties:[:])!.write(to:directory.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
    }
}
