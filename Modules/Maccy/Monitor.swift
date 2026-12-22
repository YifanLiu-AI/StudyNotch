// Adapted from Maccy 2.6.1 Clipboard.swift, Alex Rodionov (MIT).
import AppKit
import Carbon.HIToolbox
import StudyCore

struct Format: Codable {
  let type:String
  let data:Data
}
@MainActor final class ClipMonitor {
  static let shared=ClipMonitor()
  static let home=URL(fileURLWithPath:String(cString:getpwuid(getuid()).pointee.pw_dir))
  static let root=home.appendingPathComponent("Library/Application Support/StudyCountdown")
  static let store=root.appendingPathComponent("Clips.sqlite").path
  private let settings:[String:Any] = ["historySize":1000]
  private var last=0
  private var timer:Timer?
  private var shortcut:EventHotKeyRef?
  private var toggle:(()->Void)?
  private let queue=DispatchQueue(label:"countdown.clipboard.storage",qos:.utility)
  private(set) var generation=0
  private(set) var writeFailed=false
  var paused:Bool {
    get { (UserDefaults.standard.object(forKey:"pauseClipboard") as? Bool) ?? (settings["ignoreEvents"] as? Bool ?? false) }
    set { UserDefaults.standard.set(newValue,forKey:"pauseClipboard");last=NSPasteboard.general.changeCount }
  }
  func start(_ action:@escaping ()->Void){
    guard timer==nil else {return}
    try? FileManager.default.createDirectory(at:Self.root,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
    toggle=action
    last=NSPasteboard.general.changeCount
    let interval=max(0.25,settings["clipboardCheckInterval"] as? Double ?? 0.5)
    timer=Timer.scheduledTimer(withTimeInterval:interval,repeats:true){_ in MainActor.assumeIsolated{ ClipMonitor.shared.poll() } }
    timer?.tolerance=0.05
    var spec=EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
    InstallEventHandler(GetApplicationEventTarget(),{_,event,_ in
      var id=EventHotKeyID()
      guard GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&id)==noErr,id.signature==0x434C4950 else {return OSStatus(eventNotHandledErr)}
      MainActor.assumeIsolated{ClipMonitor.shared.toggle?()}
      return noErr
    },1,&spec,nil,nil)
    let saved=(settings["KeyboardShortcuts_popup"] as? String).flatMap{try? JSONSerialization.jsonObject(with:Data($0.utf8)) as? [String:UInt32]}
    RegisterEventHotKey(saved?["carbonKeyCode"] ?? 8,saved?["carbonModifiers"] ?? 768,EventHotKeyID(signature:0x434C4950,id:2),GetApplicationEventTarget(),0,&shortcut)
  }
  func poll() {
    let board=NSPasteboard.general
    guard board.changeCount != last else {return}
    last=board.changeCount
    guard !paused else {return}
    let source=NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
    let listed=(settings["ignoredApps"] as? [String] ?? []).contains(source)
    guard listed == (settings["ignoreAllAppsExceptListed"] as? Bool ?? false) else{return}
    let allowed=Set(settings["enabledPasteboardTypes"] as? [String] ?? ["public.utf8-plain-text","public.tiff","public.png","public.file-url","public.html","public.rtf"])
    let ignored=Set(settings["ignoredPasteboardTypes"] as? [String] ?? [])
    let types=(board.types ?? []).map(\.rawValue)
    guard clip_accept(types.joined(separator:"\n"))==1, ignored.isDisjoint(with:types),!allowed.isDisjoint(with:types) else{return}
    var formats=[Format](),title="",size=0
    for item in board.pasteboardItems ?? [] {
      let types=item.types.map(\.rawValue)
      guard clip_accept(types.joined(separator:"\n"))==1,ignored.isDisjoint(with:types) else{return}
      if let text=item.string(forType:.string) {
        for expression in settings["ignoreRegexp"] as? [String] ?? [] where text.range(of:expression,options:.regularExpression) != nil {return}
        if allowed.contains(NSPasteboard.PasteboardType.string.rawValue) {title=String(text.prefix(1000))}
      }
      if title.isEmpty, let link=item.string(forType:.fileURL),allowed.contains(NSPasteboard.PasteboardType.fileURL.rawValue){title=URL(string:link)?.lastPathComponent ?? "文件"}
      for type in item.types where allowed.contains(type.rawValue) {
        if type == .tiff && item.types.contains(.png) && allowed.contains("public.png"){continue}
        guard let bytes=item.data(forType:type) else{continue}
        size += bytes.count
        guard size < 63000000 else{return}
        formats.append(Format(type:type.rawValue,data:bytes))
      }
    }
    guard !formats.isEmpty,board.changeCount==last else{return}
    if title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && formats.allSatisfy({$0.type==NSPasteboard.PasteboardType.string.rawValue}) {return}
    let limit=Int32(clamping:settings["historySize"] as? Int ?? 200)
    let path=Self.store
    queue.async { [formats,title] in
      guard let data=try? PropertyListEncoder().encode(formats) else{return}
      let ok=data.withUnsafeBytes { clip_save_from(path,title,$0.baseAddress,$0.count,limit,source) }
      DispatchQueue.main.async {
        self.writeFailed=ok==0
        self.generation+=1
      }
    }
  }
}
