import AppKit
import SwiftUI

// A quick peek doesn't warrant a prompt. One automatic return per departure.
struct GentleDeparture {
    enum Step:Equatable {case quiet, prompt, restore, manual}
    private var due:Double?
    private var resume=0.0
    private var tried=false
    var pending:Bool { due != nil || resume>0 }
    mutating func snooze(_ now:Double) { self=Self();resume=now+60 }
    mutating func manual() {tried=true}
    mutating func step(_ now:Double,busy:Bool)->Step {
        if now<resume {return .quiet}
        if tried {return .manual}
        let deadline=due ?? now+0.15
        let adjusted=busy ? max(deadline,now+0.35) : deadline
        due=adjusted
        if now>=adjusted {tried=true;return .restore}
        return busy ? .prompt : .quiet
    }
}

import StudyCore

@MainActor final class FocusBuddy:ObservableObject {
    static let shared=FocusBuddy()
    enum Pose:Int32,CaseIterable {
        case idle, asleep, peek, cheer, read, think, type, wake, yawn
        case music, bulb, happy, doubleJump, nap, walk, enter, annoyed, bubble
        case build, carry, conduct, debug, error, juggle, sweep, sneak
    }
    private struct Cue {
        let pose:Pose, priority:Int, expires:Double, duration:Double
        var start:Double?
    }
    private var cue:Cue?
    private var cooldown=[Pose:Double]()
    private var previous:(recording:Bool,awake:Bool,study:Bool,screens:Int)?
    private var keyRun=0, lastKey = -100.0, lastReturn = -100.0
    private var reading=false, napping=false
    private var departures=0, lastDeparture = -100.0
    private var now:Double {ProcessInfo.processInfo.systemUptime}
    func play(_ action:Pose,_ duration:Double=2,priority:Int=2,gap:Double=12) {
        let t=now
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              pose != .peek,pose != .cheer,t >= (cooldown[action] ?? 0) else {return}
        if let old=cue, t < (old.start.map{$0+old.duration} ?? old.expires),old.priority>priority {return}
        cue=Cue(pose:action,priority:priority,expires:t+12,duration:duration)
        cooldown[action]=t+gap
        nextTick=0
    }
    func observe(recording:Bool,awake:Bool,study:Bool,screens:Int) {
        defer {previous=(recording,awake,study,screens)}
        guard let old=previous else {play(.enter,1.1);return}
        if old.screens != screens {play(.walk,1.8)}
        if old.awake != awake {play(awake ? .wake:.yawn,1.1)}
        if old.study != study {play(study ? .conduct:.juggle,2.6,priority:3)}
        if old.recording != recording {play(recording ? .music:.bubble,3,priority:4,gap:3)}
    }
    func returnedToClock(page:Int?) {
        let t=now
        defer {lastReturn=t}
        if let page {
            switch page {
            case 0: play(.think,2,priority:1,gap:90)
            case 4: play(.debug,2,priority:1,gap:60)
            default: break
            }
        } else if t-lastReturn<3 {play(.walk,1.4,priority:1,gap:60)}
        else {play(.sneak,1,priority:1,gap:45)}
    }
    private func activity(_ t:Double,_ quiet:Double,_ sinceKey:Double) {
        let key=t-sinceKey
        if sinceKey<0.4 && key-lastKey>0.035 {
            keyRun=key-lastKey<0.75 ? keyRun+1:1
            lastKey=key
            if keyRun==7 {play(.type,3,priority:1,gap:90)}
        }
        if quiet<2 {reading=false;napping=false}
        if quiet>=18 && quiet<20 && !reading {
            reading=true;play(.read,4,priority:1,gap:120)
        }
        if quiet>=52 && quiet<54 && !napping {
            napping=true;play(.nap,4,priority:1,gap:90)
        }
    }
    private(set) var pose:Pose = .idle
    @Published var travelling=false
    @Published var dive:CGFloat=0
    @Published private(set) var frame=BuddyFrame()
    private var cycle=BuddyCycle()
    private var settle:Task<Void,Never>?
    private var nextTick=0.0, lastSample=0.0, inactive=0.0
    private var gaze=CGPoint.zero, lastPoint=CGPoint.zero
    private var night:Int32=0
    private var seed=UInt32.random(in:1...UInt32.max)
    private var peekStart=0.0
    private var glanceUntil=0.0
    func minuteChanged(_ digits:String) {
        let parts=digits.split(separator:":")
        if parts.count==3,let minute=Int(parts[1]) {
            if minute==59 {play(.bulb,2,priority:3);return}
            if minute==29 {play(.happy,1.6,priority:3);return}
            if minute==14 || minute==44 {play(.doubleJump,1.25,priority:3);return}
        }
        guard pose == .idle,frame.pose == .idle else {return}
        glanceUntil=ProcessInfo.processInfo.systemUptime+0.45
        nextTick=0
    }
    func change(_ next:Pose) {
        guard pose != next else {return}
        settle?.cancel()
        nextTick=0
        pose=next
        if next == .idle || next == .asleep {cue=nil}
        if next == .peek {
            cue=nil
            peekStart=now
            departures=peekStart-lastDeparture<45 ? departures+1:1
            lastDeparture=peekStart
        }
        if next == .cheer {
            settle=Task { [weak self] in
                try? await Task.sleep(nanoseconds:1_150_000_000)
                if !Task.isCancelled {self?.change(.asleep)}
            }
        }
    }
    func peek() {change(.peek)}
    func tick(_ now:Double,mouse:CGPoint,center:CGPoint,reduced:Bool) {
        guard now>=nextTick else {return}
        if lastSample==0 || now-lastSample>30 {
            let hour=Calendar.current.component(.hour,from:Date())
            night=hour>=23 || hour<6 ? 1:0
            lastSample=now
        }
        if lastPoint != mouse || inactive==0 {lastPoint=mouse;inactive=now}
        let sinceKey=CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:.keyDown)
        let quiet=min(now-inactive,sinceKey)
        if reduced {cue=nil}
        else if pose == .idle {activity(now,quiet,sinceKey)}
        seed=seed &* 1664525 &+ 1013904223
        let mode=pose == .cheer && now-peekStart<0.24 ? Pose.peek:pose
        let packed=buddy_step(&cycle,now,quiet,mode.rawValue,night,reduced ? 1:0,seed)
        var action=Pose(rawValue:packed & 255) ?? .idle
        var elapsed=reduced ? 0:max(0,now-cycle.started)
        if !reduced && action == .peek && departures>=2 && elapsed>0.35 {action = .annoyed}
        if var event=cue,pose == .idle || pose == .asleep {
            if event.priority==1 && (quiet>=71 || (event.pose == .nap && quiet<2)) {cue=nil}
            else {
            if event.start==nil && now<event.expires {event.start=now;cue=event}
            if let start=event.start,now-start<event.duration {
                action=event.pose;elapsed=now-start
            } else {cue=nil}
            }
        }
        nextTick=now+(reduced ? 0.25:action == .asleep ? 0.19:action == .idle ? 0.07:0.04)
        let t=elapsed
        let x=mouse.x-center.x,y=center.y-mouse.y
        gaze.x+=(max(-1,min(1,x/165))-gaze.x)*0.44
        gaze.y+=(max(-1,min(1,y/320))-gaze.y)*0.36
        let glance=action == .idle && !reduced && now<glanceUntil
        let next=glance ? BuddyFrame(pose:.idle,time:0,lookX:1,acknowledge:glanceUntil-now>0.17) : BuddyFrame(pose:action,time:t,lookX:reduced ? 0:Int(gaze.x.rounded()),lookY:reduced ? 0:Int(gaze.y.rounded()),blink:packed & 256 != 0)
        if next != frame {frame=next}
    }
}

struct ClawdCompanion:View {
    @ObservedObject var buddy=FocusBuddy.shared
    var body:some View {buddy.frame.accessibilityHidden(true).allowsHitTesting(false)}
}

// The companion and the rounded digits share one baseline and one retreat.
struct CompanionTime:View {
    let digits:RollingDigits
    @ObservedObject var buddy=FocusBuddy.shared
    var body:some View {
        let side=max(32,(digits.size*1.5).rounded())
        HStack(spacing:(digits.size*0.32).rounded()) {
            (buddy.dive == 0 ? buddy.frame:BuddyFrame(lookY:buddy.dive>0 ? 1:-1)).frame(width:side,height:side)
                .opacity(buddy.travelling ? 0:1)
                .offset(y:buddy.dive-(side*(buddy.dive==0 && buddy.frame.headroom ? 0.035:0.14)).rounded()).clipped().background(CapsuleAnchor()).accessibilityHidden(true)
            digits.layoutPriority(1)
        }.padding(.horizontal,(digits.size*0.31).rounded())
         .frame(maxWidth:.infinity,maxHeight:.infinity)
         .allowsHitTesting(false)
    }
}

// Frame values are quantized so a still pose does not invalidate SwiftUI.
struct BuddyFrame:View,Equatable {
    typealias Pose=FocusBuddy.Pose
    let pose:Pose
    let dx,dy,gaze,lift,arm,beat:Int
    let closed:Bool
    let acknowledge:Bool
    var headroom:Bool {
        switch pose {
        case .peek,.bulb,.happy,.doubleJump,.bubble,.type,.juggle,.error,.conduct,.build,.music,.think,.nap,.asleep: return true
        default: return false
        }
    }
    init(pose:Pose = .idle,time t:Double=0,lookX:Int=0,lookY:Int=0,blink:Bool=false,acknowledge:Bool=false) {
        self.acknowledge=acknowledge
        self.pose=pose
        let breathing=sin(t*2.3)>0.5 ? 1:0
        var x=0, y=breathing, eyeX=lookX, eyeY=lookY, jump=0, hand=0, phase=0
        var shut=blink
        switch pose {
        case .asleep:
            y=2+breathing;shut=true;phase=Int(t*1.5)%3
        case .peek:
            x=t<0.12 ? 0:-1;y=t<0.1 ? 1:0;eyeX = -1;eyeY=0;hand=1
        case .cheer:
            let u=max(0,(t-0.1)/0.39)
            let f=u-floor(u)
            jump=u>=2 ? 0:Int((4*f*(1-f)*(u<1 ? 4:2)).rounded())
            y=t<0.1 || (u<2 && f>0.9) ? 1:0;hand=jump>0 ? 3:1
        case .read:
            eyeX=Int(t*1.6)%2==0 ? -1:1;eyeY=0;y=0;phase=Int(t*4)%7
        case .think:
            eyeX=1;eyeY = -1;phase=1+Int(t*1.7)%3;hand=1
        case .type:
            phase=Int(t*7)%10;eyeX=0;eyeY=0;y=0
        case .wake:
            y=t<0.2 ? 2:0;hand=t>0.15 && t<0.65 ? 3:0;shut=t<0.28
        case .yawn:
            shut=true;hand=2;y=1
        case .nap: shut=true;y=2;phase=Int(t*2)%3
        case .walk,.carry,.sweep:
            phase=Int(t*7)%8
            x=Int((sin(t*4)*1.45).rounded());eyeX=x<0 ? -1:1;hand=phase%2
        case .sneak:
            let reveal=min(1,t/0.22)
            jump = -Int((18-8*reveal-10*min(1,max(0,(t-0.72)/0.28))).rounded())
            eyeX=t<0.46 ? -1:1;y=0
        case .enter:
            let progress=min(1,t/0.55)
            jump = -Int(((1-progress)*(1-progress)*18).rounded())
            eyeX=1;y=0;hand=progress>0.75 ? 2:0
        case .annoyed: x=Int((sin(t*17)*max(0,1.5-t)).rounded());y=1;eyeX = -1
        case .bubble,.error,.bulb,.conduct,.build,.juggle,.debug:
            phase=Int(t*8)%16;hand=phase%4<2 ? 2:0;eyeX=phase<8 ? 1:-1;y=0
        case .music:
            phase=Int(t*8)%8;x=Int(sin(t*6).rounded());jump=phase%4==0 ? 1:0;hand=phase%4<2 ? 2:0;y=0
        case .happy,.doubleJump:
            let u=max(0,(t-0.1)/0.43),v=u-floor(u)
            let count=pose == .happy ? 1.0:2.0
            jump=u>=count ? 0:Int((4*v*(1-v)*(pose == .happy ? 6:3)).rounded())
            phase=Int(t*8)%12;hand=jump>0 ? 3:0;y=t<0.1 ? 1:0;eyeX=0
        case .idle: break
        }
        dx=x;dy=y;gaze=eyeX;lift=jump;arm=hand;beat=phase
        closed=shut && pose != .cheer
        self.eyeY=eyeY
    }
    let eyeY:Int
    var body:some View {
        PixelBody(frame:self).clipped()
    }
}

// Clawd on Desk static-base proportions, in its 15 by 16 coordinate grid.
// Snap the unit first so symmetric feet and eyes have equal device-pixel widths.
private struct PixelBody:View {
    let frame:BuddyFrame
    @Environment(\.displayScale) private var density
    var body:some View {
        Canvas { c,size in
            let f=frame, sleep=f.pose == .asleep
            let width:CGFloat=sleep ? 17:16
            let unit=max(1,floor(min(size.width/width,size.height/16)*density))/density
            func snap(_ v:CGFloat)->CGFloat {(v*density).rounded()/density}
            let ox=snap((size.width-unit*15)/2+CGFloat(f.dx)*unit/2)
            let oy=snap((size.height-unit*16)/2-CGFloat(f.lift)*unit/2)
            let ink=Color(white:0.09)
            let shell=Color(red:0.875,green:0.47,blue:0.325)
            let paper=Color(white:0.84)
            func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ color:Color) {
                let rect=CGRect(x:ox+snap(x*unit),y:oy+snap(y*unit),
                                width:max(1/density,snap((x+w)*unit)-snap(x*unit)),height:max(1/density,snap((y+h)*unit)-snap(y*unit)))
                c.fill(Path(rect),with:.color(color))
            }
            let feet:[CGFloat]=[3,5,9,11]
            if sleep {
                let top:CGFloat=f.dy==3 ? 10+1/(unit*density):10
                box(1,top,13,15-top,shell)
                for a in feet {box(a,top-1,1,1,shell)}
                for a:CGFloat in [-1,14] {box(a,13,2,2,shell)}
                for a:CGFloat in [3.5,9.5] {box(a,12.5,2,0.4,ink)}
                let z=4-CGFloat(f.beat)
                box(10,z,4,1,shell);box(12,z+1,1,1,shell)
                box(11,z+2,1,1,shell);box(10,z+3,4,1,shell)
                return
            }
            let top=6+CGFloat(f.dy)/(density*unit)
            box(2,top,11,13-top,shell)
            for (index,a) in feet.enumerated() {
                let step=(f.pose == .walk || f.pose == .carry) && index%2==f.beat%2
                box(a,13,1,step ? 1:2,shell)
            }
            let armY=top+3-CGFloat(f.arm)/2
            if f.pose != .type && f.pose != .bulb {
                box(0,armY,2,2,shell)
                box(13,armY-(f.acknowledge ? 2:0),2,2,shell)
            }
            let eye=top+2+CGFloat(f.eyeY)/2
            for a:CGFloat in [4,10] {
                if f.pose == .music || f.pose == .bulb {
                    let y=eye+(f.pose == .music ? 1:0)
                    let side=y+(f.pose == .music ? -0.75:0.75)
                    box(a,y,1,0.75,ink);box(a-0.75,side,0.75,0.75,ink);box(a+1,side,0.75,0.75,ink)
                } else if f.pose == .annoyed {
                    box(a-0.5,eye,2,0.7,ink);box(a+(a<7 ? 1:-0.5),eye+0.5,0.75,1,ink)
                } else if f.closed {box(a-0.5,eye+1,2,0.4,ink)}
                else if f.pose == .cheer {
                    box(a,eye,1,0.5,ink);box(a-0.5,eye+0.5,0.5,0.5,ink);box(a+1,eye+0.5,0.5,0.5,ink)
                } else {box(a+CGFloat(f.gaze)/2,eye,1,2,ink)}
            }
            switch f.pose {
            case .peek:
                box(9,0.5,6,4,paper);box(10,4.5,1,1,paper)
                box(11.5,1,1,1.5,ink);box(11.5,3,1,0.5,ink)
            case .read,.type,.music,.bulb,.doubleJump,.happy,.bubble,.conduct,.carry,.sweep,.build,.debug,.error,.juggle,.nap:
                f.props(box)
            case .think:
                for i in 0..<f.beat {box(CGFloat(8+2*i),CGFloat(4-i),1,1,shell)}
            case .yawn: box(6,top+4,3,2,ink)
            default: break
            }
        }
    }
}

private extension BuddyFrame {
    typealias Tile=(CGFloat,CGFloat,CGFloat,CGFloat,Color)->Void
    func props(_ b:Tile) {
        let blue=Color(red:0.17,green:0.59,blue:0.91),navy=Color(red:0.07,green:0.31,blue:0.46)
        let ink=Color(white:0.12), shell=Color(red:0.875,green:0.47,blue:0.325)
        let gold=Color(red:1,green:0.77,blue:0.08), red=Color(red:0.95,green:0.25,blue:0.08)
        let brown=Color(red:0.41,green:0.19,blue:0.13),steel=Color(red:0.32,green:0.42,blue:0.47)
        let mint=Color(red:0.35,green:0.82,blue:0.55)
        let k=CGFloat(beat),base=CGFloat(lift)/2
        func ring(_ x:CGFloat,_ y:CGFloat,_ color:Color) {
            b(x+1,y,3,0.6,color);b(x+1,y+4,3,0.6,color)
            b(x,y+1,0.65,3,color);b(x+4.35,y+1,0.65,3,color)
            for i:CGFloat in [0.5,3.8] {for j:CGFloat in [0.5,3.5] {b(x+i,y+j,0.8,0.8,color)}}
        }
        func spark(_ x:CGFloat,_ y:CGFloat,_ color:Color) {
            b(x-1,y,3,1,color);b(x,y-1,1,3,color)
        }
        func block(_ x:CGFloat,_ y:CGFloat,_ color:Color) {
            b(x,y,3,2.5,color);b(x+0.5,y-0.5,2,0.5,color);b(x,y+2,3,0.5,.black.opacity(0.22))
        }
        switch pose {
        case .read:
            ring(2,6.8,brown);ring(8,6.8,brown);b(6.8,8.4,1.4,0.6,brown)
            b(3,10,9,4,blue);b(7,10,1,4,navy)
            for x:CGFloat in [3.5,8.5] {b(x,10.5,3,0.5,.white);b(x,12,2,0.5,navy)}
            if beat<3 {b(9-k*2,10,1.5,3.5,.white)}
        case .type:
            b(1.5,0,12,5,ink);b(1.5,0,12,1,steel)
            b(2,0,0.75,0.75,red);b(3,0,0.75,0.75,gold)
            b(3,1.6,min(7,1+k),0.6,mint)
            if beat>3 {b(4,3,min(6,k-3),0.6,mint)}
            b(0,11,15,3.5,steel)
            for row in 0..<3 {for i in 0..<7 {b(0.5+CGFloat(i)*2,11.5+CGFloat(row),1.5,0.5,.white.opacity(0.65))}}
            b(5,13.5,5,0.6,.white)
            for i in 0...1 {b(CGFloat(i*12),beat%2==i ? 10.5:9.5,3,2,shell)}
        case .music:
            b(5,2,5,0.8,navy)
            for x:CGFloat in [3,10] {b(x,2.8,2,0.8,navy)}
            for x:CGFloat in [2,12] {b(x,3.6,1,1.5,navy)}
            for x:CGFloat in [1,13] {b(x,5,1,4,navy)}
            b(0,7,2,3,blue);b(13,7,2,3,blue)
        case .bulb:
            b(13,9,2,2,shell);b(0,5.5,2,2,shell)
            b(0,1.5,4,2,gold);b(1,0.5,2,4,gold);b(1,4.5,2,1,steel);b(2,1.2,1,1,.white)
            if beat%8<5 {b(5,2,1.5,0.75,gold);b(4.5,0,0.75,0.75,gold);b(4.5,4,0.75,0.75,gold)}
        case .doubleJump:
            b(7,base,1.5,2,red);b(7,base+3,1.5,1,red)
        case .happy:
            spark(beat<5 ? 4:10,1.5,gold)
            if lift>0 {b(4,14+base,7,0.5,.black.opacity(0.25))}
        case .nap:
            for i in 0...beat {b(8+CGFloat(i)*2,4-CGFloat(i),1,1,steel)}
        case .bubble:
            b(5,0,9,4,blue);b(6,4,1,1,blue)
            for i in 0...beat%3 {b(6.5+CGFloat(i)*2,1.5,1,1,.white)}
        case .conduct:
            let high=beat%8<4
            for j in 0..<5 {b(12+CGFloat(j)/2,(high ? 6:8)-CGFloat(j),0.7,1.2,navy)}
            b(4,1,1,3,blue);b(5,1,2,1,blue);b(3,4,2,1,blue)
        case .carry:
            b(3,10,9,4,brown);b(3.5,10,8,3.5,.orange);b(7,10,1,2,gold)
        case .build:
            block(4,11,blue);if beat>=4 {block(7,11,gold)}
            if beat>=8 {block(5.5,max(8,19-k),mint)}
        case .debug:
            let x:CGFloat=beat<8 ? 7:8
            b(x+1,8,3,3,blue.opacity(0.45));ring(x,7,navy)
            for j in 0...2 {b(x+4+CGFloat(j),11+CGFloat(j),1,1,navy)}
        case .error:
            for j in 0...4 {b(5+CGFloat(j),CGFloat(j),1,1,red);b(9-CGFloat(j),CGFloat(j),1,1,red)}
        case .juggle:
            for j in 0...2 {
                let angle=(k/16+CGFloat(j)/3)*2*CGFloat.pi
                b(6.5+5*cos(angle),2+2*sin(angle),1.8,1.8,[blue,gold,mint][j])
            }
        case .sweep:
            let x:CGFloat=beat<4 ? 1:4
            for j in 0...5 {b(x+3-CGFloat(j)/2,7+CGFloat(j),0.8,1.25,brown)}
            b(x,13,3,1,red);b(x-0.5,14,4,1.5,gold)
        default: break
        }
    }
}
