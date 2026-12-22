import AppKit
import SwiftUI

final class Orb: NSButton {
  var htmlReady=false {didSet {needsDisplay=true}}
  var chosen=false {didSet {if chosen != oldValue {needsDisplay=true}}}
  var active=false {didSet {if active != oldValue {needsDisplay=true}}}
  init(_ number:Int,_ name:String,_ glyph:String) {
    super.init(frame:NSRect(x:0,y:0,width:44,height:44))
    tag=number
    title=""
    isBordered=false
    wantsLayer=true
    image=NSImage(systemSymbolName:glyph,accessibilityDescription:name)?.withSymbolConfiguration(.init(pointSize:16,weight:.medium))
    toolTip=nil
    setAccessibilityLabel(name)
    setButtonType(.momentaryChange)
  }
  required init?(coder:NSCoder){fatalError()}
  override func acceptsFirstMouse(for event:NSEvent?) -> Bool {true}
  override func resetCursorRects() {addCursorRect(bounds,cursor:.pointingHand)}
  override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance();needsDisplay=true }
  override func draw(_ dirtyRect:NSRect) {
    let dark=effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
    if chosen && !htmlReady {
      NSColor.labelColor.setFill()
      NSBezierPath(ovalIn:bounds.insetBy(dx:3,dy:3)).fill()
    }
    let ink:NSColor = chosen ? (dark ? .black:.white) : NSColor(white:dark ? 0.94:0.14,alpha:1)
    if let icon=image?.withSymbolConfiguration(.init(paletteColors:[ink])) {
      let size=icon.size
      icon.isTemplate=false
      icon.draw(in:NSRect(x:round(22-size.width/2),y:round(22-size.height/2),width:size.width,height:size.height),from:.zero,operation:.sourceOver,fraction:isHighlighted ? 0.5:1,respectFlipped:true,hints:nil)
    }
    if active {
      let dot=NSBezierPath(ovalIn:CGRect(x:31,y:6,width:6,height:6))
      (tag==2 ? NSColor.systemRed:NSColor.systemGreen).setFill();dot.fill()
    }
  }
}
@MainActor func clipPanel(_ model:Clips) -> NSView { NSHostingView(rootView:ClipsView(model:model)) }

import WebKit
// HTML only paints the rail. The native controls handle accessibility and all events.
final class OrbRail: WKWebView, WKNavigationDelegate {
  var onReady: ((Bool)->Void)?
  private var loaded=false
  private var last=""
  init() {
    let config=WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    super.init(frame:NSRect(x:370,y:0,width:54,height:204),configuration:config)
    setValue(false,forKey:"drawsBackground")
    setAccessibilityElement(false)
    navigationDelegate=self
    if let url=Bundle.main.url(forResource:"Orbs",withExtension:"html"),let source=try? String(contentsOf:url,encoding:.utf8) {
      loadHTMLString(source,baseURL:nil)
    }
  }
  required init?(coder:NSCoder){fatalError()}
  override func hitTest(_ point:NSPoint)->NSView? { nil }
  override var acceptsFirstResponder:Bool {false}
  func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!) {
    loaded=true;last="";onReady?(true)
  }
  func webViewWebContentProcessDidTerminate(_ webView:WKWebView) {
    loaded=false;onReady?(false)
  }
  func paint(_ page:Int,_ hover:Int32,_ awake:Bool,_ rec:Bool){
    guard loaded else{return}
    let next="window.paint(\(page),\(hover),\(awake),\(rec))"
    guard next != last else{return}
    last=next
    evaluateJavaScript(next) { [weak self] _,error in
      if error != nil { self?.loaded=false; self?.onReady?(false) }
    }
  }
}

// Keep the SwiftUI identity stable across AppKit refreshes.
@MainActor struct DigitField {
    private final class Reading: ObservableObject {
        @Published var digits = RollingDigits(value:"",size:14,animated:false)
        var color = NSColor.labelColor
    }
    private struct Content: View {
        @ObservedObject var reading:Reading
        let alignment:Alignment
        let companion:Bool
        var body:some View {
            Group {
                if companion {CompanionTime(digits:reading.digits)}
                else {reading.digits}
            }.foregroundStyle(Color(nsColor:reading.color))
                .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:alignment).clipped()
        }
    }
    private let reading = Reading()
    let view:NSView
    init(frame:NSRect = .zero,companion:Bool=false) {
        let host = NSHostingView(rootView:Content(reading:reading,alignment:frame.isEmpty ? .center:.trailing,companion:companion))
        host.sizingOptions=[]
        host.frame=frame
        view=host
    }
    func update(_ value:String, size:CGFloat=14, color:NSColor = .labelColor, animated:Bool=true) {
        let old=reading.digits
        guard old.value != value || old.size != size || reading.color != color else {return}
        reading.color=color
        let roll=animated && old.size==size && !old.value.isEmpty && view.window?.isVisible==true && !view.isHiddenOrHasHiddenAncestor
        reading.digits=RollingDigits(value:value,size:size,animated:roll)
    }
}
