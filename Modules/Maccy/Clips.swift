import StudyCore
import SwiftUI
import ImageIO
import AppKit

// The Rust store is separate from any older clipboard databases.
struct Clip: Identifiable {
  let id: Int64
  let title: String
  let pinned: Bool
  let kind: String
  var displayTitle:String {
    guard title.hasPrefix("file:///"),!title.contains("\n"),let url=URL(string:title),url.isFileURL else {return title}
    return url.path
  }
}
final class ClipThumbnail {
  let image:NSImage
  let dimensions:String
  init(_ image:NSImage,_ dimensions:String) {
    self.image=image
    self.dimensions=dimensions
  }
}
@MainActor final class Clips: ObservableObject {
  let anchors=NSMapTable<NSNumber,NSView>.strongToWeakObjects()
  var previewID:Int64?
  var previewTask:Task<Void,Never>?
  var previewPanel:NSPanel?
  var hasPreviewed=false
  @Published var rows = [Clip]()
  @Published var selection:Int64?
  @Published var scrollTarget:Int64?
  private var keyboardPoint:CGPoint?
  var isKeyboardSelection:Bool {keyboardPoint != nil}
  private static let decodeQueue=DispatchQueue(label:"countdown.clipboard.thumbnails",qos:.userInitiated)
  private let thumbnails=NSCache<NSNumber,ClipThumbnail>()

  func initialSelection() {
    let items=filtered
    selection=(query.isEmpty ? items.first(where:{!$0.pinned}) ?? items.first : items.first)?.id
  }
  func navigate(_ delta:Int) {
    let items=filtered
    guard !items.isEmpty else {return}
    let index=items.firstIndex{$0.id==selection} ?? 0
    let row=items[max(0,min(items.count-1,index+delta))]
    keyboardPoint=NSEvent.mouseLocation
    selection=row.id
    scrollTarget=row.id
    schedulePreview(row)
  }
  func hoverRow(_ row:Clip) {
    if let origin=keyboardPoint {
      let point=NSEvent.mouseLocation
      if hypot(point.x-origin.x,point.y-origin.y)<3 {return}
      keyboardPoint=nil
    }
    if selection != row.id {selection=row.id}
    schedulePreview(row)
  }
  func submitSelection() {
    if let row=filtered.first(where:{$0.id==selection}) {copy(row)}
  }
  @Published var query = ""
  var filtered:[Clip] {query.isEmpty ? rows : rows.filter{clip_match($0.title,query)==1 || ($0.title.hasPrefix("file:///") && clip_match($0.displayTitle,query)==1)}}
  @Published var unavailable = false
  @Published var error = false {didSet {if error && !demo {FocusBuddy.shared.play(.error,priority:5)}}}
  var selected: (()->Void)?
  let demo: Bool
  let path:String
  private var generation = -1
  @Published var paused = ClipMonitor.shared.paused
  @Published var writeFailed=false
  func pause() {
    paused.toggle()
    if !demo {ClipMonitor.shared.paused=paused}
  }
  func pin(_ row:Clip) {
    guard !demo else{return}
    guard clip_pin(path,row.id)==1 else {error=true;return}
    FocusBuddy.shared.play(row.pinned ? .sweep:.build,2,priority:3)
    generation = -1;refresh()
  }
  func formats(_ id:Int64)->[Format] { Self.readFormats(path,id) }
  nonisolated static func readFormats(_ path:String,_ id:Int64)->[Format] {
    var result=Data()
    let status = withUnsafeMutablePointer(to:&result) { target in clip_read(path,id,UnsafeMutableRawPointer(target),{ ctx,bytes,n in
      if let ctx,let bytes,n>0 {ctx.assumingMemoryBound(to:Data.self).pointee=Data(bytes:bytes,count:Int(n))}
    }) }
    guard status==1 else {return []}
    return (try? PropertyListDecoder().decode([Format].self,from:result)) ?? []
  }
  init(demo:Bool,path:String?=nil) {
    self.path=path ?? ClipMonitor.store
    self.demo=demo
    if demo {
      rows=["期末复习计划","Fluid Mechanics · Chapter 4","公式整理.png","自习室预约","Mechanical Design","课堂笔记"].enumerated().map { Clip(id:Int64($0.offset),title:$0.element,pinned:$0.offset==0,kind:$0.offset==2 ? "photo":"text.alignleft") }
      if CommandLine.arguments.contains("--photos") {
        rows=(0..<17).map {Clip(id:Int64($0),title:$0==5 ? "file:///demo/%E7%AC%94%E8%AE%B0.html" : "复习笔记",pinned:false,kind:$0<5 ? "photo":"text.alignleft")}
      }
      if CommandLine.arguments.contains("--fourteen") {
        for i in 6..<14 {rows.append(Clip(id:Int64(i),title:"复习笔记 "+String(i+1),pinned:false,kind:"text.alignleft"))}
      }
    } else { refresh() }
    thumbnails.totalCostLimit=8*1024*1024
    initialSelection()
  }
  func refresh() {
    guard !demo, generation != ClipMonitor.shared.generation else {return}
    generation=ClipMonitor.shared.generation
    writeFailed=ClipMonitor.shared.writeFailed
    guard FileManager.default.fileExists(atPath:path) else {rows=[];return}
    var result=[Clip]()
    let ok=withUnsafeMutablePointer(to:&result) { target in clip_rows(path,UnsafeMutableRawPointer(target),{ ctx,id,title,pin in
      guard let ctx,let title else {return}
      let text=String(cString:title)
      ctx.assumingMemoryBound(to:[Clip].self).pointee.append(Clip(id:id,title:text.isEmpty ? "图片":text,pinned:pin==1,kind:text.isEmpty ? "photo":"text.alignleft"))
    }) }
    if ok==1 {
      rows=result
      unavailable=false
      if !filtered.contains(where:{$0.id==selection}) {cancelPreview();initialSelection()}
    } else {unavailable=true;generation = -1}
  }
  func thumbnail(_ id:Int64) async -> ClipThumbnail? {
    if demo {
      guard CommandLine.arguments.contains("--photos") else {return nil}
      let size=NSSize(width:[140,80,42,190,106][Int(id%5)],height:72)
      let sample=NSImage(size:size,flipped:false){rect in
        NSColor(white:0.08+CGFloat(id%5)*0.035,alpha:1).setFill()
        rect.fill()
        NSColor(white:0.75,alpha:1).setFill()
        for i in 0..<4 {NSRect(x:6,y:52-i*10,width:Int(size.width)-14-i*3,height:3).fill()}
        return true
      }
      return ClipThumbnail(sample,"\(Int(size.width)) × 72")
    }
    let key=NSNumber(value:id)
    if let cached=thumbnails.object(forKey:key) {return cached}
    let result:(CGImage,String)?=await withCheckedContinuation { continuation in
      Self.decodeQueue.async { [path] in
        let result:(CGImage,String)?=autoreleasepool {
          let formats=Clips.readFormats(path,id)
          guard let bytes=formats.first(where:{$0.type=="public.png" || $0.type=="public.tiff"})?.data,
                let source=CGImageSourceCreateWithData(bytes as CFData,nil),
                let image=PreviewContent.decode(formats,pixels:160) else {return nil}
          let props=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any]
          if let w=props?[kCGImagePropertyPixelWidth] as? Int,let h=props?[kCGImagePropertyPixelHeight] as? Int {
            return (image,"\(w) × \(h)")
          }
          return (image,"图片")
        }
        continuation.resume(returning:result)
      }
    }
    guard !Task.isCancelled,let (image,dimensions)=result else {return nil}
    let thumb=ClipThumbnail(NSImage(cgImage:image,size:.zero),dimensions)
    thumbnails.setObject(thumb,forKey:key,cost:image.bytesPerRow*image.height)
    return thumb
  }
  func copy(_ row:Clip) {
    if demo { selected?(); return }
    let values=formats(row.id).map{(NSPasteboard.PasteboardType($0.type),$0.data)}
    guard !values.isEmpty else { error=true;return }
    let board=NSPasteboard.general
    let files=values.filter{$0.0 == .fileURL}
    let objects=files.isEmpty ? [NSPasteboardItem()] : files.map { pair in
      let item=NSPasteboardItem(); item.setData(pair.1,forType:pair.0); return item
    }
    if let first=objects.first {
      for (type,data) in values where type != .fileURL { first.setData(data,forType:type) }
      first.setString("",forType:.init("org.p0deje.Maccy"))
    }
    board.clearContents()
    if board.writeObjects(objects) { FocusBuddy.shared.play(.carry,1.8,priority:3,gap:8);selected?() } else { error=true }
  }
}
private typealias ClipState<T> = SwiftUI.State<T>
struct ClipsView: View {
  @ObservedObject var model: Clips

  var body: some View {
    let rows=model.filtered
    VStack(spacing:0) {
      HStack(spacing:7) {
        Text("Maccy").font(.system(size:13,weight:.medium)).foregroundStyle(.secondary)
        SearchFieldView(placeholder:"搜索",query:$model.query) {
          model.submitSelection()
        }.frame(maxWidth:.infinity)
        if model.writeFailed || model.error || model.paused || !model.query.isEmpty {
          RollingDigits(value:model.writeFailed ? "保存失败" : model.error ? "复制失败" : model.paused ? "已暂停" : "\(rows.count) 项",size:11,weight:.regular)
          .foregroundStyle(.secondary).fixedSize().frame(minWidth:45,alignment:.trailing)
        }
        HistoryToggle(paused:model.paused,action:model.pause)
      }.frame(height:27).padding(.leading,9).padding(.trailing,3).padding(.bottom,6)
      Color.clear.frame(height:4)
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(spacing:0) {
            if rows.isEmpty {
              Text(model.unavailable ? "暂时无法读取记录" : model.query.isEmpty ? "暂无记录" : "没有匹配项").foregroundStyle(.secondary).padding(12)
            }
            ForEach(Array(rows.enumerated()),id:\.element.id) { i,row in
              if i>0 && rows[i-1].pinned && !row.pinned && model.query.isEmpty {
                Divider().padding(.horizontal,10).padding(.vertical,3)
              }
              Button {model.copy(row)} label:{
                ListItemView(id:row.id,pinned:row.pinned,shortcut:i<9 ? "⌘\(i+1)" : nil,isSelected:model.selection==row.id) {
                  if row.kind=="photo" {
                    ClipThumb(model:model,id:row.id,fallback:row.title).id(row.id)
                  } else {
                    ListItemTitleView(attributedTitle:nil) { Text(verbatim:row.displayTitle) }
                  }
                }
              }.buttonStyle(.plain).id(row.id)
              .contextMenu { Button(row.pinned ? "取消置顶":"置顶") {model.pin(row)} }
              .background(PreviewAnchor(model:model,id:row.id))
              .onContinuousHover { phase in
                if model.demo && CommandLine.arguments.contains("--test-popover") {return}
                if case .active = phase {model.hoverRow(row)}
                else if !model.isKeyboardSelection && model.previewID==row.id && model.previewPanel==nil {model.cancelPreview()}
              }
              .onDisappear {
                guard model.previewID==row.id else {return}
                Task { @MainActor in
                  try? await Task.sleep(nanoseconds:120_000_000)
                  if model.previewID==row.id && model.previewRect(row.id)==nil {model.cancelPreview()}
                }
              }
            }
          }
        }
        .onChange(of:model.query){_,_ in
          model.cancelPreview()
          model.initialSelection()
          if let top=rows.first {proxy.scrollTo(top.id,anchor:.top)}
        }
        .onChange(of:model.scrollTarget) { _,id in
          if let id {proxy.scrollTo(id);model.scrollTarget=nil}
        }
      }
    }.frame(width:340,height:CGFloat(min(390, max(178, 40 + model.rows.prefix(13).reduce(0) { $0 + ($1.kind=="photo" ? 46 : 28) }))))
  }
}

private struct ClipThumb: View {
  let model:Clips
  let id:Int64
  let fallback:String
  @ClipState private var thumb:ClipThumbnail?
  var body:some View {
    HStack(spacing:12) {
      if let thumb {
        let shape=RoundedRectangle(cornerRadius:5,style:.continuous)
        Image(nsImage:thumb.image).resizable().interpolation(.high).scaledToFill()
          .frame(width:56,height:34)
          .clipShape(shape)
          .overlay(shape.strokeBorder(.primary.opacity(0.12),lineWidth:0.5))
          .accessibilityLabel(fallback)
        Text(thumb.dimensions).font(.system(size:12)).monospacedDigit().foregroundStyle(.secondary)
      } else {
        Label(fallback,systemImage:"photo").lineLimit(1).foregroundStyle(.secondary)
      }
    }
    .frame(maxWidth:.infinity,alignment:.leading)
    .frame(height:46)
    .contentShape(Rectangle())
    .task(id:id) { thumb=await model.thumbnail(id) }
  }
}

private struct HistoryToggle: View {
  let paused:Bool
  let action:()->Void
  @ClipState private var hovering=false
  var body:some View {
    Button(action:action) {
      Image(systemName:paused ? "play.circle.fill" : "pause.circle")
        .font(.system(size:16,weight:.regular))
        .foregroundStyle(paused || hovering ? Color.primary : Color.secondary)
        .frame(width:28,height:26)
        .background(.primary.opacity(hovering ? 0.08 : 0),in:Circle())
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover {hovering=$0}
    .accessibilityLabel(paused ? "恢复记录" : "暂停记录")
  }
}
