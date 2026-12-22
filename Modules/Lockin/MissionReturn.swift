import AppKit

// Operate only on the system overview we opened. Never guess a window by
// title or app name, and never send a mouse event to a screen coordinate.
@MainActor final class MissionReturn {
    private var owner:AXUIElement?
    private var task:Task<Void,Never>?
    private var opened=false
    private var since=0.0
    var running:Bool {task != nil}
    private func value(_ e:AXUIElement,_ key:String)->CFTypeRef? {
        var v:CFTypeRef?
        AXUIElementCopyAttributeValue(e,key as CFString,&v)
        return v
    }
    private func children(_ e:AXUIElement)->[AXUIElement] {
        value(e,"AXChildren") as? [AXUIElement] ?? []
    }
    private var displays:[AXUIElement] {
        guard let owner else {return []}
        return children(owner).filter{value($0,"AXIdentifier") as? String=="mc.display"}
    }
    private func button(_ id:CGWindowID)->AXUIElement? {
        for screen in displays {
            for child in children(screen) where (value(child,"wid") as? NSNumber)?.uint32Value==id {
                if value(child,"AXRole") as? String=="AXButton" {return child}
            }
        }
        return nil
    }
    private func spaceButton(_ id:CGWindowID)->AXUIElement? {
        guard let target=DesktopIndex.resolve(id) else {return nil}
        for display in displays {
            guard let bar=children(display).first(where:{value($0,"AXIdentifier") as? String=="mc.spaces"}),
                  let list=children(bar).first(where:{value($0,"AXIdentifier") as? String=="mc.spaces.list"}) else {continue}
            let items=children(list).filter{value($0,"AXRole") as? String=="AXButton"}
            guard items.count==target.count,items.indices.contains(target.index),
                  let frame=ChromeGuard.frame(of:items[target.index]),
                  target.screen.contains(CGPoint(x:frame.midX,y:frame.midY)) else {continue}
            return items[target.index]
        }
        return nil
    }
    private func toggle() {
        NSWorkspace.shared.open(URL(fileURLWithPath:"/System/Applications/Mission Control.app"))
    }
    func cancel() {
        task?.cancel();task=nil
        if opened && !interrupted && !displays.isEmpty {toggle()}
        opened=false;owner=nil
    }
    func begin(_ id:CGWindowID,gesture:ReturnBuddy,openIfNeeded:Bool=true,valid:@escaping ()->Bool, fallback:@escaping ()->Void)->Bool {
        guard !running,AXIsProcessTrusted(),!NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let manager=NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.WindowManager").first else {return false}
        owner=AXUIElementCreateApplication(manager.processIdentifier)
        AXUIElementSetMessagingTimeout(owner!,0.1)
        let needsOpen=displays.isEmpty
        guard !needsOpen || openIfNeeded else {owner=nil;return false}
        since=ProcessInfo.processInfo.systemUptime
        opened=needsOpen
        if needsOpen {toggle()}
        task=Task { [weak self] in
            try? await Task.sleep(nanoseconds:needsOpen ? 550_000_000:80_000_000)
            guard !Task.isCancelled,let self else {return}
            guard !self.displays.isEmpty else {self.cancel();return}
            guard valid(),!self.interrupted else {self.cancel();return}
            let ordinary=self.button(id)
            let cross=ordinary==nil
            guard let item=ordinary ?? self.spaceButton(id),let rect=ChromeGuard.frame(of:item),!rect.isEmpty else {
                self.cancel();if needsOpen {fallback()};return
            }
            // WindowManager reports the centre of a space tile as its AX position.
            let compact=cross && rect.height<70
            let edge=ReturnBuddy.cocoa(rect.origin).y-(cross ? (compact ? 0:12):0)
            let point=CGPoint(x:cross ? rect.minX:rect.midX-min(34,rect.width/4),y:edge-(compact ? 0:min(20,rect.height/3)))
            gesture.jump(at:point,edge:edge,overview:true,ongoing:{ [weak self] in
                guard let self else {return false}
                return self.running && !self.interrupted
            },abort:{ [weak self] in self?.cancel() }) { [weak self] in
                guard let self,self.running else {return}
                guard valid(),!self.interrupted,let current=(cross ? self.spaceButton(id):self.button(id)),
                      let frame=ChromeGuard.frame(of:current),(cross ? hypot(frame.minX-rect.minX,frame.minY-rect.minY)<3 : frame.contains(CGPoint(x:point.x,y:ReturnBuddy.cocoa(point).y))) else {
                    self.cancel();return
                }
                let ok=AXUIElementPerformAction(current,"AXPress" as CFString) == .success
                if ok {self.opened=false}
                self.cancel()
                if needsOpen && !ok && !self.interrupted {fallback()}
            }
        }
        return true
    }
    private var interrupted:Bool {
        return FocusInput.recent(within:ProcessInfo.processInfo.systemUptime-since)
    }
}

enum DesktopIndex {
 static func resolve(_ window:CGWindowID)->(index:Int,count:Int,screen:CGRect)? {
    let scope=UnsafeMutableRawPointer(bitPattern:-2)
    guard let connection=dlsym(scope,"CGSMainConnectionID"),let spaces=dlsym(scope,"CGSCopyManagedDisplaySpaces"),let membership=dlsym(scope,"CGSCopySpacesForWindows") else {return nil}
    let cid=unsafeBitCast(connection,to:(@convention(c)()->Int32).self)()
    let managed=unsafeBitCast(spaces,to:(@convention(c)(Int32)->Unmanaged<CFArray>?).self)
    let query=unsafeBitCast(membership,to:(@convention(c)(Int32,Int32,CFArray)->Unmanaged<CFArray>?).self)
    guard let list=managed(cid)?.takeRetainedValue() as? [[String:Any]],
          let ids=query(cid,7,[NSNumber(value:window)] as CFArray)?.takeRetainedValue() as? [NSNumber],ids.count==1,
          let info=(CGWindowListCopyWindowInfo(.optionIncludingWindow,window) as? [[String:Any]])?.first,
          let bounds=info[kCGWindowBounds as String] as? NSDictionary,let rect=CGRect(dictionaryRepresentation:bounds),
          let display=NSScreen.screens.compactMap({$0.deviceDescription[.init("NSScreenNumber")] as? UInt32}).map({CGDisplayBounds($0)}).first(where:{$0.contains(CGPoint(x:rect.midX,y:rect.midY))}) else {return nil}
    for group in list {
        guard let items=group["Spaces"] as? [[String:Any]],let index=items.firstIndex(where:{$0["ManagedSpaceID"] as? NSNumber == ids[0]}) else {continue}
        return (index,items.count,display)
    }
    return nil
 }
}

enum FocusInput {
    static func recent(within interval:Double)->Bool {
        let events:[CGEventType]=[.mouseMoved,.leftMouseDown,.rightMouseDown,.otherMouseDown,
            .leftMouseDragged,.rightMouseDragged,.scrollWheel,.keyDown,.flagsChanged]
        return events.contains { CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:$0)<interval }
    }
}
