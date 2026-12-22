import SwiftUI
import OatsCore

private let signalRed = Color(red:0.97,green:0.285,blue:0.26)

/// A single cassette window. The moving parts share the recorded-audio clock.
struct TapeDeck: View {
    @ObservedObject var model:AppModel
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var demo:Bool {CommandLine.arguments.contains("--preview") && CommandLine.arguments.contains("--cassette")}
    private var live:Bool {model.recorder != nil || demo}
    private var rolling:Bool {live && !model.paused}

    var body:some View {
        VStack(spacing:11) {
            TimelineView(.animation(minimumInterval:reduced ? 0.25 : 1/24, paused:!rolling)) { tick in
                let elapsed=model.recorder?.elapsed ?? (demo ? 768:0)
                let samples=model.recorder?.waveform ?? (demo ? Self.testSignal:[])
                TapeWindow(elapsed:elapsed,signal:samples,running:rolling,reduced:reduced)
            }
            HStack(spacing:8) {
                TimelineView(.animation(minimumInterval:0.5,paused:!rolling)) { _ in
                    let time=RollingDigits.clock(model.recorder?.elapsed ?? (demo ? 768:0),.elapsed)
                    HStack(spacing:9) {
                        if model.paused {
                            Image(systemName:"pause.fill").font(.system(size:10)).foregroundStyle(.secondary)
                        } else {
                            Circle().fill(rolling ? signalRed:Color.secondary.opacity(0.5)).frame(width:7,height:7)
                        }
                        RollingDigits(value:time,size:19,countsDown:false).foregroundStyle(.primary)
                    }
                    .frame(width:108,height:36,alignment:.leading)
                    .accessibilityElement(children:.combine)
                    .accessibilityLabel(live ? (rolling ? "Recording":"Paused"):"Ready")
                    .accessibilityValue(time)
                }
                Spacer(minLength:0)
                Button {model.togglePause()} label:{
                    Image(systemName:model.paused ? "play.fill":"pause.fill")
                        .font(.system(size:15,weight:.semibold))
                        .foregroundStyle(Color(white:0.12))
                }
                .buttonStyle(TapeKey())
                .disabled(!live)
                .allowsHitTesting(!demo)
                .accessibilityLabel(model.paused ? "Resume recording":"Pause recording")
                Button {
                    if live {model.stop()}
                    else if let call=model.calls.last {model.record(call)}
                    else {model.start()}
                } label:{
                    RoundedRectangle(cornerRadius:live ? 3:9,style:.continuous)
                        .fill(live ? Color(red:0.79,green:0.16,blue:0.14) : signalRed)
                        .frame(width:live ? 15:17,height:live ? 15:17)
                }
                .buttonStyle(TapeKey())
                .allowsHitTesting(!demo)
                .accessibilityLabel(live ? "Stop recording":model.calls.last.map{"Record \($0.name) call"} ?? "Start recording")
                .accessibilityHint(Hotkey.saved.map{"Shortcut \($0.label)"} ?? "")
                Spacer(minLength:0)
                Button {AppActions.openLibrary()} label:{
                    Image(systemName:"folder").frame(width:26,height:32)
                }.keyboardShortcut("o").accessibilityLabel("Open notes in Typora")
                Button {AppActions.openSettings()} label:{
                    Image(systemName:"gearshape").frame(width:26,height:32)
                }.keyboardShortcut(",").accessibilityLabel("Settings")
            }
            .font(.system(size:15,weight:.medium))
            .buttonStyle(.plain).foregroundStyle(.secondary).padding(.horizontal,5)
        }
    }

    private static let testSignal:[Float]=(0..<96).map { i in
        let x=Double(i)
        let envelope=exp(-pow((x-28)/9,2))+0.85*exp(-pow((x-71)/8,2))
        return Float((0.008+0.21*envelope)*(0.5+0.49*sin(x*5.7+sin(x))))
    }
}

private struct TapeWindow:View {
    let elapsed:Double
    let signal:[Float]
    let running:Bool
    let reduced:Bool
    var body:some View {
        Canvas { ctx,size in
            let w=size.width
            let center=w/2
            // Keep the whole tape pack visible, including at either end of travel.
            let waveTop=size.height-52
            let axis=waveTop/2
            let spacing=w*0.21
            let maxRadius=min(axis-12,spacing-12)
            let seconds=reduced ? 0:elapsed
            // Two different spool radii, matched for the same linear tape speed.
            let travel=min(seconds,5400)
            let progress=travel/5400
            for side in [-1.0,1.0] {
                let fraction=side<0 ? 1-progress:progress
                let radius=sqrt(39*39+fraction*(maxRadius*maxRadius-39*39))
                var reel=ctx
                reel.translateBy(x:center+side*spacing,y:axis)
                let initial=side<0 ? maxRadius:39
                let angle=94*travel/(initial+radius)+47*(seconds-travel)/radius
                drawSpool(&reel,radius:radius,angle:-angle)
            }
            ctx.fill(Path(CGRect(x:0,y:waveTop,width:w,height:0.5)),with:.color(.white.opacity(0.1)))
            for i in 0..<96 {
                let x=15+(w-30)*CGFloat(i)/95
                let raw=signal.indices.contains(i) ? CGFloat(signal[i]):0
                let h=min(15,0.85+sqrt(raw)*32)
                let bar=CGRect(x:x-0.8,y:waveTop+26-h,width:1.6,height:h*2)
                ctx.fill(Path(roundedRect:bar,cornerRadius:0.8),with:.color(.white.opacity(raw>0.0005 ? 0.94:0.36)))
            }
            if running {
                ctx.fill(Path(CGRect(x:center-0.65,y:waveTop+7,width:1.3,height:38)),with:.color(signalRed))
            }
        }
        .frame(height:176)
        .background(Color(white:0.095))
        .clipShape(RoundedRectangle(cornerRadius:14,style:.continuous))
        .accessibilityHidden(true)
    }

    private func drawSpool(_ c:inout GraphicsContext,radius:CGFloat,angle:Double) {
        func circle(_ r:CGFloat)->Path {Path(ellipseIn:CGRect(x:-r,y:-r,width:2*r,height:2*r))}
        let metal=GraphicsContext.Shading.color(Color(white:0.79))
        c.fill(circle(radius),with:.color(Color(red:0.195,green:0.176,blue:0.163)))
        c.stroke(circle(radius),with:.color(.white.opacity(0.12)),lineWidth:0.65)
        for r in stride(from:33.0,to:radius,by:2.1) {
            c.stroke(circle(r),with:.color(.black.opacity(0.085)),lineWidth:0.65)
        }
        c.fill(circle(29.5),with:metal)
        c.fill(circle(20.5),with:.color(Color(white:0.29)))
        c.fill(circle(19.4),with:metal)
        c.fill(circle(16),with:.color(Color(white:0.095)))
        var hub=c
        hub.rotate(by:.radians(angle))
        for _ in 0..<10 {
            let hole=Path(ellipseIn:CGRect(x:-2.45,y:-26.7,width:4.9,height:4.9))
            hub.fill(hole,with:.color(.black.opacity(0.49)))
            hub.rotate(by:.degrees(36))
        }
        for _ in 0..<6 {
            hub.fill(Path(roundedRect:CGRect(x:-1.6,y:-16,width:3.2,height:4.5),cornerRadius:0.8),with:.color(Color(white:0.77)))
            hub.rotate(by:.degrees(60))
        }
        c.fill(circle(7),with:.color(Color(white:0.16)))
        c.stroke(circle(7),with:.color(.white.opacity(0.14)),lineWidth:0.65)
    }
}

private struct TapeKey:ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration:Configuration)->some View {
        let down=configuration.isPressed
        let key=RoundedRectangle(cornerRadius:9,style:.continuous)
        configuration.label.frame(width:48,height:34)
            .background(Color(white:down ? 0.76:(scheme == .light ? 0.99:0.9)),in:key)
            .overlay(key.stroke(Color.black.opacity(scheme == .light ? 0.13:0),lineWidth:0.65))
            .scaleEffect(down && !reduced ? 0.96:1)
            .opacity(enabled ? 1:0.47)
            .contentShape(Rectangle())
            .animation(reduced ? nil:.easeOut(duration:0.09),value:down)
    }
}
