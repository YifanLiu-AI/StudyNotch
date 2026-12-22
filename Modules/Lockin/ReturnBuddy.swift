import SwiftUI
import AppKit

// Keep a live anchor in the layout, even when the sprite is travelling.
struct CapsuleAnchor:NSViewRepresentable {
    static weak var slot:NSView?
    func makeNSView(context:Context)->NSView {
        let v=NSView();Self.slot=v;return v
    }
    func updateNSView(_ view:NSView,context:Context){Self.slot=view}
    static var location:CGRect? {
        guard let slot,let window=slot.window,window.isVisible,window.alphaValue>0.9,
              !slot.isHiddenOrHasHiddenAncestor,slot.bounds.width>10 else {return nil}
        let rect=window.convertToScreen(slot.convert(slot.bounds,to:nil))
        return window.frame.contains(CGPoint(x:rect.midX,y:rect.midY)) ? rect:nil
    }
}

struct BuddyFlight {
    let from:CGPoint,to:CGPoint,keyboard:Bool
    var arrival:Double {keyboard ? 0.52:0.70}
    var press:Double {arrival+0.30}
    var end:Double {press+0.88}
    func smooth(_ t:Double)->Double {
        let u=min(1,max(0,t));return u*u*(3-2*u)
    }
    func progress(_ t:Double)->Double {
        smooth(t/arrival)-smooth((t-press-0.25)/0.63)
    }
    func position(_ t:Double)->CGPoint {
        let p=progress(t)
        let arc=min(60,hypot(to.x-from.x,to.y-from.y)*0.16)
        return CGPoint(x:from.x+(to.x-from.x)*p,y:from.y+(to.y-from.y)*p-arc*4*p*(1-p))
    }
}

struct ReturnGesture:View {
    let flight:BuddyFlight
    let time:Double
    let side:CGFloat
    var body:some View {
        let t=time-flight.press
        let down=flight.smooth((t+0.16)/0.16)-flight.smooth((t-0.04)/0.16)
        let visible=flight.smooth((t+0.45)/0.17)-flight.smooth((t-0.13)/0.16)
        let direction=flight.to.x<flight.from.x ? -1:1
        ZStack {
            if flight.keyboard {
                HStack(spacing:5) {
                    key("command",t > -0.19 && t<0.15)
                    key("arrow.right.to.line",t > -0.04 && t<0.10)
                }.padding(7).background(.regularMaterial,in:Capsule())
                 .offset(x:59).opacity(visible)
            } else if t>=0 && t<0.28 {
                Circle().stroke(Color.orange,lineWidth:1.5)
                    .frame(width:15+65*t,height:15+65*t)
                    .offset(x:-18,y:-10).opacity(1-t/0.28)
            }
            BuddyFrame(pose:.idle,time:0,lookX:visible>0.4 ? (flight.keyboard ? 1:-1):(t>0 ? -direction:direction),lookY:t>0 ? -1:0,acknowledge:flight.keyboard && t > -0.3 && t<0)
                .frame(width:side,height:side)
                .scaleEffect(x:1+0.05*down,y:1-0.16*down)
                .offset(x:(flight.keyboard ? 5:-6)*down,y:-side*0.14+(flight.keyboard ? 2:-4)*down)
        }.frame(width:210,height:80)
    }
    private func key(_ icon:String,_ down:Bool)->some View {
        Image(systemName:icon).font(.system(size:14,weight:.medium))
            .frame(width:27,height:24)
            .background(.primary.opacity(down ? 0.19:0.07),in:RoundedRectangle(cornerRadius:6))
            .offset(y:down ? 2:0)
    }
}

// The same frames as the companion gallery. Only the stage and timing change.
enum JumpRoute:String {case still,forward,faster}
private struct LedgeBuddy:View {
    static let contact=7.09
    static let end=7.95
    let elapsed:Double
    let depth:CGFloat
    func ease(_ start:Double,_ duration:Double)->Double {
        let z=min(1,max(0,(elapsed-start)/duration))
        return z*z*(3-2*z)
    }
    let variant:JumpRoute
    let compact:Bool
    let overview:Bool
    private var count:Double {
        let u=easeLinear((elapsed-2.55)/4.51)
        return 6*(variant == .faster ? u*(0.60+0.40*u):u)
    }
    private func easeLinear(_ t:Double)->Double {min(1,max(0,t))}
    private var sprite:BuddyFrame {
        if overview {
            if elapsed<0.99 {return BuddyFrame(pose:.sneak,time:max(0,(elapsed-0.3)/0.69))}
            return BuddyFrame(pose:.idle,lookX:-1,lookY:1,blink:elapsed>1.53)
        }
        switch elapsed {
        case ..<1.82: return BuddyFrame(pose:.sneak,time:max(0,(elapsed-0.32)/1.5))
        case ..<2.55: return variant == .still ? BuddyFrame(pose:.walk,time:elapsed-1.82):BuddyFrame(pose:.peek,time:elapsed-1.82)
        default: return BuddyFrame(pose:.doubleJump,time:0,lookY:1,blink:elapsed>7.02)
        }
    }
    var body:some View {
        if compact {
            let rise=ease(0.32,0.45)
            let hop=sin(.pi*ease(1.05,0.51))
            BuddyFrame(pose:.idle,lookY:-1,blink:elapsed>1.53)
                .frame(width:42,height:42)
                .offset(x:27,y:64+42*(1-rise)-21*hop)
                .opacity(rise*(1-ease(1.60,0.10)))
                .frame(width:192,height:120,alignment:.topLeading)
        } else {
        let phase=overview ? easeLinear((elapsed-1.08)/0.49):count-floor(count)
        let air=easeLinear((phase-0.04)/0.90)
        let arc=4*air*(1-air)
        let travel=floor(count)+air*air*(3-2*air)
        let progress=variant == .still ? 0:(variant == .faster ? pow(travel/6,1.6):travel/6)
        let x=overview ? 34*(1-air*air*(3-2*air)):variant == .still ? 76-68*ease(1.82,0.73):76-68*progress
        let land=overview ? ease(1.40,0.17):ease(6.89,0.17)
        let height=variant == .faster ? 10+floor(count)*1.6:15.0
        let drop=land*(depth+3)-height*arc+40*ease(overview ? 1.60:Self.contact,0.16)
        sprite.frame(width:64,height:64)
            .offset(x:(48+x-32).rounded(),y:(20+drop).rounded())
            .frame(width:192,height:80+land*(depth+4),alignment:.topLeading).clipped()
            .frame(width:192,height:120,alignment:.topLeading)
        }
    }
}
private final class FlightPanel:NSPanel {
    override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?)->NSRect {frameRect}
}

@MainActor final class ReturnBuddy {
    private var task:Task<Void,Never>?
    private var panel:NSPanel?
    private(set) var approaching=false
    func cancel() {
        task?.cancel();task=nil;approaching=false
        panel?.orderOut(nil);panel=nil
        FocusBuddy.shared.travelling=false;FocusBuddy.shared.dive=0
    }
    static func cocoa(_ point:CGPoint)->CGPoint {
        CGPoint(x:point.x,y:(NSScreen.screens.first?.frame.maxY ?? 0)-point.y)
    }
    func minimize(at point:CGPoint,edge:CGFloat,variant:JumpRoute = .forward,press:@escaping ()->Void) {
        jump(at:point,edge:edge,variant:variant,press:press)
    }
    func jump(at point:CGPoint,edge:CGFloat,variant:JumpRoute = .forward,overview:Bool=false,
              ongoing:@escaping ()->Bool={true},abort:@escaping ()->Void={},press:@escaping ()->Void) {
        guard let slot=CapsuleAnchor.location,
              let screen=NSScreen.screens.first(where:{$0.frame.contains(point)}),
              (overview || screen.frame.maxY-edge>=80),edge-point.y>=0,edge-point.y<=36 else {
            if overview {if ongoing() {press()} else {abort()}} else {show(at:point,press:press)};return
        }
        cancel()
        let rect=NSRect(x:point.x-48,y:edge-40,width:192,height:120)
        let panel=FlightPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=false
        panel.ignoresMouseEvents=true;panel.hidesOnDeactivate=false;panel.animationBehavior = .none
        panel.level = overview ? .screenSaver:.floating;panel.collectionBehavior=[.canJoinAllSpaces,.stationary,.fullScreenAuxiliary,.ignoresCycle]
        let compact=overview && screen.frame.maxY-edge<80
        let depth=edge-point.y
        let host=NSHostingView(rootView:LedgeBuddy(elapsed:0,depth:depth,variant:variant,compact:compact,overview:overview))
        host.sizingOptions=[];panel.contentView=host;panel.setFrame(rect,display:false)
        self.panel=panel;approaching=true
        panel.orderFrontRegardless()
        task=Task { [weak self] in
            let start=ProcessInfo.processInfo.systemUptime
            let contact=overview ? 1.60:LedgeBuddy.contact
            let source=NSWorkspace.shared.frontmostApplication?.processIdentifier
            while !Task.isCancelled {
                guard let self,self.panel === panel else {return}
                let t=ProcessInfo.processInfo.systemUptime-start
                if self.approaching && (overview ? !ongoing():FocusInput.recent(within:t) || NSWorkspace.shared.frontmostApplication?.processIdentifier != source) {
                    abort()
                    self.cancel();return
                }
                if t>=contact+0.86 {self.cancel();return}
                let pose=LedgeBuddy(elapsed:t,depth:depth,variant:variant,compact:compact,overview:overview)
                let sink=pose.ease(0.04,0.28)-pose.ease(contact+0.18,0.36)
                let settle=pose.ease(contact+0.40,0.12)-pose.ease(contact+0.52,0.17)
                FocusBuddy.shared.dive=(sink*slot.width-3*settle).rounded()
                if t<contact+0.10 {host.rootView=pose}
                else if panel.isVisible {panel.orderOut(nil)}
                if self.approaching && t>=contact {
                    self.approaching=false
                    press()
                    if Task.isCancelled {return}
                }
                try? await Task.sleep(nanoseconds:16_000_000)
            }
        }
    }
    func show(at point:CGPoint,keyboard:Bool=false,press:(()->Void)?=nil) {
        cancel()
        let slot=CapsuleAnchor.location
        let target=keyboard ? point:CGPoint(x:point.x+18,y:point.y-10)
        let origin=slot.map{CGPoint(x:$0.midX,y:$0.midY)} ?? CGPoint(x:target.x+60,y:target.y-28)
        let flight=BuddyFlight(from:origin,to:target,keyboard:keyboard)
        let side=slot?.width ?? 36
        approaching=press != nil
        let rect=NSRect(x:origin.x-105,y:origin.y-40,width:210,height:80)
        let panel=FlightPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque=false;panel.backgroundColor = .clear;panel.hasShadow=false
        panel.ignoresMouseEvents=true;panel.hidesOnDeactivate=false;panel.animationBehavior = .none
        panel.level = .screenSaver;panel.collectionBehavior=[.canJoinAllSpaces,.stationary,.fullScreenAuxiliary,.ignoresCycle]
        let host=NSHostingView(rootView:ReturnGesture(flight:flight,time:0,side:side))
        host.sizingOptions=[];panel.contentView=host
        panel.setFrame(rect,display:false)
        self.panel=panel
        FocusBuddy.shared.travelling=slot != nil
        panel.orderFrontRegardless()
        task=Task { [weak self] in
            let start=ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled {
                let t=ProcessInfo.processInfo.systemUptime-start
                guard let self,self.panel === panel else {return}
                if self.approaching && t>=flight.press {
                    self.approaching=false
                    press?()
                    if Task.isCancelled {return}
                }
                if t>=flight.end {self.cancel();return}
                let pos=flight.position(t)
                panel.setFrameOrigin(CGPoint(x:(pos.x-105).rounded(),y:(pos.y-40).rounded()))
                host.rootView=ReturnGesture(flight:flight,time:t,side:side)
                if slot==nil {panel.alphaValue=min(1,t/0.12,max(0,(flight.end-t)/0.2))}
                try? await Task.sleep(nanoseconds:16_000_000)
            }
        }
    }
}
