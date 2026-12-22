import SwiftUI

/// The fill and the drag stops share the same vertical coordinates.
struct EspressoGlass: View, @preconcurrency Animatable {
    static let lip:CGFloat=42
    static let floorY:CGFloat=109
    @Environment(\.colorScheme) private var scheme:ColorScheme
    var level:Double
    var isSteaming:Bool
    var isAnimated:Bool
    @ViewState private var bloom:CGFloat=0
    var animatableData:Double {
        get {level}
        set {level=newValue}
    }

    var body:some View {
        TimelineView(.animation(minimumInterval:1/24,paused:!isSteaming || !isAnimated)) { tick in
            let time=isAnimated ? tick.date.timeIntervalSinceReferenceDate:0
            Canvas { c,_ in
                let top=Self.lip,base=Self.floorY
                func oval(_ y:CGFloat,_ width:CGFloat,_ h:CGFloat)->Path {
                    Path(ellipseIn:CGRect(x:65-width/2,y:y-h/2,width:width,height:h))
                }
                func vessel(_ x:CGFloat,_ y:CGFloat,_ bottom:CGFloat)->Path {
                    let w=65-x
                    let r=min(19,(bottom-y)*0.7)
                    var p=Path()
                    p.move(to:CGPoint(x:x,y:y))
                    p.addLine(to:CGPoint(x:x+2,y:bottom-r))
                    p.addQuadCurve(to:CGPoint(x:x+2+r,y:bottom),control:CGPoint(x:x+2,y:bottom-1))
                    p.addQuadCurve(to:CGPoint(x:128-x-r,y:bottom),control:CGPoint(x:65,y:bottom+4))
                    p.addQuadCurve(to:CGPoint(x:128-x,y:bottom-r),control:CGPoint(x:128-x,y:bottom-1))
                    p.addLine(to:CGPoint(x:65+w,y:y))
                    p.closeSubpath()
                    return p
                }
                let light=scheme == .light
                let white=Color.white
                let rim=GraphicsContext.Shading.linearGradient(Gradient(colors:light ? [.black.opacity(0.34),.white,.black.opacity(0.22)]:[white.opacity(0.76),white.opacity(0.28),white.opacity(0.55)]),startPoint:CGPoint(x:17,y:40),endPoint:CGPoint(x:115,y:110))
                // A shallow saucer and the cup's contact shadow.
                c.fill(oval(120,124,17),with:.color(white.opacity(0.15)))
                c.fill(oval(118,124,15),with:.color(Color(white:light ? 0.79:0.25)))
                c.stroke(oval(118,124,15),with:.color(white.opacity(0.28)),lineWidth:0.8)
                c.fill(oval(118,88,10),with:.color(.black.opacity(light ? 0.14:0.52)))
                var handle=Path()
                handle.move(to:CGPoint(x:108,y:56))
                handle.addCurve(to:CGPoint(x:106,y:97),control1:CGPoint(x:148,y:45),control2:CGPoint(x:139,y:94))
                c.stroke(handle,with:.color(white.opacity(0.31)),lineWidth:7)
                c.stroke(handle,with:rim,lineWidth:1.3)
                let glass=vessel(20,top,116)
                c.fill(glass,with:.color(light ? Color.black.opacity(0.045):white.opacity(0.11)))
                c.fill(oval(top,90,20),with:.color(.black.opacity(0.23)))
                let inner=vessel(24,top,base)
                let amount=CGFloat(min(1,max(0,level)))
                if amount>0.001 {
                    let y=base-amount*(base-top-3)
                    var liquid=c
                    liquid.clip(to:inner)
                    liquid.fill(Path(CGRect(x:20,y:y,width:90,height:base-y+4)),
                        with:.linearGradient(Gradient(colors:[Color(red:0.48,green:0.26,blue:0.13),Color(red:0.18,green:0.085,blue:0.04)]),startPoint:CGPoint(x:65,y:y),endPoint:CGPoint(x:65,y:base)))
                    let width=min(81,45+amount*130)
                    let height=min(18,amount*72)
                    let surface=oval(y,width,height)
                    c.fill(surface,with:.linearGradient(Gradient(colors:[
                        Color(red:0.93,green:0.75,blue:0.5),Color(red:0.63,green:0.36,blue:0.18)]),
                        startPoint:CGPoint(x:0,y:y-height/2),endPoint:CGPoint(x:0,y:y+height/2)))
                    let crema=oval(y-0.35,width-4,height*0.86)
                    c.fill(crema,with:.radialGradient(Gradient(colors:[
                        Color(red:0.74,green:0.47,blue:0.26),Color(red:0.53,green:0.275,blue:0.12)]),
                        center:CGPoint(x:65,y:y),startRadius:0,endRadius:width/2))
                    var milk=c
                    milk.clip(to:crema)
                    milk.translateBy(x:65,y:y-0.25)
                    milk.scaleBy(x:(width-5)/2,y:height*0.43)
                    milk.rotate(by:.degrees(-19))
                    drawRosetta(&milk,progress:isAnimated ? bloom:1)
                }
                var glint=c
                glint.clip(to:glass)
                glint.fill(glass,with:.linearGradient(Gradient(colors:[white.opacity(0.21),.clear,.clear,.clear,white.opacity(0.1)]),startPoint:CGPoint(x:20,y:0),endPoint:CGPoint(x:110,y:0)))
                var side=Path()
                side.move(to:CGPoint(x:28,y:55))
                side.addLine(to:CGPoint(x:29,y:88))
                c.stroke(side,with:.color(white.opacity(0.38)),style:StrokeStyle(lineWidth:2.2,lineCap:.round))
                // Stroke the curved rim separately so there is no straight line across the opening.
                var outline=Path()
                outline.move(to:CGPoint(x:20,y:top))
                outline.addLine(to:CGPoint(x:22,y:97))
                outline.addQuadCurve(to:CGPoint(x:41,y:116),control:CGPoint(x:22,y:115))
                outline.addQuadCurve(to:CGPoint(x:89,y:116),control:CGPoint(x:65,y:120))
                outline.addQuadCurve(to:CGPoint(x:108,y:97),control:CGPoint(x:108,y:115))
                outline.addLine(to:CGPoint(x:110,y:top))
                c.stroke(outline,with:rim,lineWidth:1.25)
                c.stroke(oval(top,90,20),with:rim,lineWidth:1.4)
                if isSteaming {
                    for i in -1...1 {
                        var trail=Path()
                        for n in 0...24 {
                            let f=Double(n)/24
                            let x=65+Double(i)*12+sin(time*1.7-5*f+Double(i))*3.3
                            let p=CGPoint(x:x,y:34-f*(i==0 ? 32:25))
                            if n==0 {trail.move(to:p)} else {trail.addLine(to:p)}
                        }
                        c.stroke(trail,with:.linearGradient(Gradient(colors:[.clear,(light ? Color.black: white).opacity(light ? 0.23:0.46),.clear]),startPoint:CGPoint(x:0,y:34),endPoint:CGPoint(x:0,y:3)),style:StrokeStyle(lineWidth:2.1,lineCap:.round))
                    }
                }
            }
        }.frame(width:142,height:134)
        .onAppear { reveal(level>0.001) }
        .onChange(of:level>0.001) { _,filled in reveal(filled) }
    }

    private func reveal(_ filled:Bool) {
        guard filled && isAnimated else {bloom=filled ? 1:0;return}
        withAnimation(.easeOut(duration:0.78).delay(0.12)) {bloom=1}
    }

    // Draw the milk in a circular plane, then project it onto the tilted surface.
    private func drawRosetta(_ c:inout GraphicsContext,progress:CGFloat) {
        let cream=Color(red:1,green:0.948,blue:0.81)
        for row in 0..<4 {
            let t=CGFloat(row)
            let growth=min(1,max(0,progress*6-t))
            let reach=(0.75-0.105*t)*growth
            let base=0.65-t*0.255
            for sign in [-1.0,1.0] {
                var leaf=Path()
                leaf.move(to:CGPoint(x:0,y:base))
                leaf.addCurve(to:CGPoint(x:sign*reach,y:base-0.58),
                    control1:CGPoint(x:sign*reach*0.58,y:base+0.02),
                    control2:CGPoint(x:sign*reach*1.15,y:base-0.29))
                leaf.addCurve(to:CGPoint(x:0,y:base-0.08),
                    control1:CGPoint(x:sign*reach*0.63,y:base-0.45),
                    control2:CGPoint(x:sign*reach*0.49,y:base-0.23))
                c.fill(leaf,with:.color(cream.opacity(0.95)))
            }
        }
        var bud=Path()
        bud.move(to:CGPoint(x:0,y:-0.28))
        for sign in [-1.0,1.0] {
            bud.move(to:CGPoint(x:0,y:-0.28))
            bud.addCurve(to:CGPoint(x:0,y:-0.78),control1:CGPoint(x:sign*0.51,y:-0.68),control2:CGPoint(x:sign*0.18,y:-1.04))
        }
        c.fill(bud,with:.color(cream.opacity(min(1,max(0,progress*6-4)))))
        let stem=min(1,max(0,progress*6-5))
        var line=Path()
        line.move(to:CGPoint(x:0,y:-0.48))
        line.addLine(to:CGPoint(x:0,y:-0.48+stem*1.32))
        c.stroke(line,with:.color(cream),style:StrokeStyle(lineWidth:0.054,lineCap:.round))
    }
}
