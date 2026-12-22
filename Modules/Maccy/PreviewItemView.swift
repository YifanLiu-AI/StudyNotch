// Adapted from Maccy 2.6.1 PreviewItemView and HistoryItemDecorator (MIT).
import AppKit
import SwiftUI
import StudyCore
import ImageIO

struct ClipInfo {
  var app:String
  var first,last,copies:Int64
  static func read(_ path:String,_ id:Int64)->ClipInfo? {
    var result:ClipInfo?
    _=withUnsafeMutablePointer(to:&result){ptr in
      clip_info(path,id,UnsafeMutableRawPointer(ptr)){ptr,app,first,last,n in
        guard let ptr,let app else {return}
        ptr.assumingMemoryBound(to:ClipInfo?.self).pointee=ClipInfo(app:String(cString:app),first:first,last:last,copies:n)
      }
    }
    return result
  }
}

struct PreviewContent: @unchecked Sendable {
  let info:ClipInfo?
  var text:String=""
  var image:CGImage?
  static func decode(_ formats:[Format],pixels:Int)->CGImage? {
    guard let data=formats.first(where:{$0.type=="public.png" || $0.type=="public.tiff"})?.data,
          let src=CGImageSourceCreateWithData(data as CFData,nil) else {return nil}
    return CGImageSourceCreateThumbnailAtIndex(src,0,[
      kCGImageSourceCreateThumbnailFromImageAlways:true,
      kCGImageSourceCreateThumbnailWithTransform:true,
      kCGImageSourceShouldCacheImmediately:true,
      kCGImageSourceThumbnailMaxPixelSize:pixels] as CFDictionary)
  }
  static func load(_ path:String,_ id:Int64,_ fallback:String)->PreviewContent {
    let formats=Clips.readFormats(path,id)
    var content=PreviewContent(info:ClipInfo.read(path,id))
    content.image=decode(formats,pixels:1600)
    if content.image != nil {return content}
    let paths=formats.filter{$0.type=="public.file-url"}.compactMap{String(data:$0.data,encoding:.utf8)}.map{URL(string:$0)?.path ?? $0}
    let plain=formats.first{$0.type=="public.utf8-plain-text"}.flatMap{String(data:$0.data,encoding:.utf8)}
    let value=paths.isEmpty ? (plain ?? fallback) : paths.joined(separator:"\n")
    let excerpt=value.prefix(10000)
    content.text=String(excerpt)+(excerpt.endIndex==value.endIndex ? "" : "…")
    return content
  }
}

struct PreviewItemView: View {
  let content:PreviewContent
  var room:CGFloat=410
  var body:some View {
    VStack(alignment:.leading,spacing:4) {
      if let image=content.image {
        Image(decorative:image,scale:1).resizable().aspectRatio(contentMode:.fit)
          .frame(width:min(room,CGFloat(image.width),350*CGFloat(image.width)/CGFloat(image.height)))
          .clipShape(.rect(cornerRadius:5))
      } else {
        ScrollView {
          Text(verbatim:content.text).font(.body).textSelection(.enabled)
            .fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,alignment:.leading)
        }.frame(width:min(room,320),height:textHeight)
      }
      if let info=content.info {
        Divider().padding(.vertical,6)
        if !info.app.isEmpty {
          HStack(spacing:4) {
            Text("来源")
            if let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:info.app) {
              Image(nsImage:NSWorkspace.shared.icon(forFile:url.path)).resizable().frame(width:13,height:13)
              Text(url.deletingPathExtension().lastPathComponent)
            } else {Text(verbatim:info.app)}
          }
        }
        Text("首次复制  "+stamp(info.first))
        Text("最近复制  "+stamp(info.last))
        Text("复制次数  \(info.copies)")
      }
    }.font(.caption).controlSize(.small).padding(14).frame(minWidth:230).fixedSize()
  }
  private var textHeight:CGFloat {
    let rect=(content.text as NSString).boundingRect(with:NSSize(width:min(room,320)-10,height:10000),
      options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:[.font:NSFont.systemFont(ofSize:13)])
    return min(320,max(24,ceil(rect.height)+6))
  }
  private func stamp(_ t:Int64)->String {
    Date(timeIntervalSince1970:Double(t)).formatted(date:.abbreviated,time:.standard)
  }
}

struct PreviewAnchor: NSViewRepresentable {
  let model:Clips
  let id:Int64
  func makeNSView(context:Context)->NSView { NSView() }
  func updateNSView(_ view:NSView,context:Context) {
    model.anchors.setObject(view,forKey:NSNumber(value:id))
  }
}

extension Clips {
  func previewRect(_ id:Int64)->NSRect? {
    guard let view=anchors.object(forKey:NSNumber(value:id)),let window=view.window else {return nil}
    let visible=view.bounds.intersection(view.visibleRect)
    return visible.isEmpty ? nil : window.convertToScreen(view.convert(visible,to:nil))
  }
  func alignPreview() {
    guard let panel=previewPanel,let id=previewID,let area=panel.screen?.visibleFrame,
          let rect=previewRect(id) else {return}
    let y=max(area.minY+8,min(area.maxY-panel.frame.height-8,rect.midY-panel.frame.height/2))
    if abs(y-panel.frame.minY)>1 {panel.setFrameOrigin(NSPoint(x:panel.frame.minX,y:y))}
  }
  func cancelPreview() {
    previewTask?.cancel()
    previewTask=nil
    previewID=nil
    if let panel=previewPanel {panel.parent?.removeChildWindow(panel)}
    previewPanel?.orderOut(nil)
    previewPanel=nil
  }
  func schedulePreview(_ row:Clip) {
    guard previewID != row.id else {return}
    cancelPreview()
    previewID=row.id
    let delay:UInt64=hasPreviewed ? 200_000_000 : 1_500_000_000
    previewTask=Task { @MainActor [weak self,path,demo] in
      do {try await Task.sleep(nanoseconds:delay)} catch {return}
      let content:PreviewContent
      if demo {
        content=PreviewContent(info:ClipInfo(app:"com.apple.TextEdit",first:1700000000,last:1700000600,copies:2),text:row.title+"\n\n周一复习流体力学，周二整理公式。")
      } else {
        content=await Task.detached(priority:.userInitiated) { PreviewContent.load(path,row.id,row.title) }.value
      }
      guard !Task.isCancelled,let self,self.previewID==row.id else {return}
      guard let anchor=self.anchors.object(forKey:NSNumber(value:row.id)),let parent=anchor.window,parent.isVisible,
            let rect=self.previewRect(row.id),let screen=parent.screen else {self.cancelPreview();return}

      let area=screen.visibleFrame.insetBy(dx:8,dy:8)
      let room=min(410,max(210,max(parent.frame.minX-area.minX,area.maxX-parent.frame.maxX)-36))
      let host=NSHostingView(rootView:PreviewItemView(content:content,room:room))
      let size=host.fittingSize
      var x=parent.frame.minX-size.width-7
      if x<area.minX { x=parent.frame.maxX+7 }
      let origin=NSPoint(x:max(area.minX,min(area.maxX-size.width,x)),y:max(area.minY,min(area.maxY-size.height,rect.midY-size.height/2)))
      let panel=NSPanel(contentRect:NSRect(origin:origin,size:size),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
      panel.isReleasedWhenClosed=false
      panel.hidesOnDeactivate=false
      panel.isOpaque=false
      panel.backgroundColor = .clear
      panel.hasShadow=true
      let bg=NSVisualEffectView(frame:NSRect(origin:.zero,size:size))
      bg.material = .popover
      bg.state = .active
      bg.wantsLayer=true
      bg.layer?.cornerRadius=14
      bg.layer?.masksToBounds=true
      host.frame=bg.bounds
      bg.addSubview(host)
      panel.contentView=bg
      self.previewPanel=panel
      self.hasPreviewed=true
      parent.addChildWindow(panel,ordered:.above)
      panel.orderFrontRegardless()
    }
  }
}
