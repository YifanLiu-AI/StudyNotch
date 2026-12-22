#if os(macOS)
import AppKit
import SwiftUI
import DisplayDomain
import IOKit.graphics

// Match the physical raster, not a scaled framebuffer or the current desktop.
struct ScaleOptions {
    static let presets = [100,125,150,175,200,250]
    let width:Int
    let choices:[DisplayMode]
    init(id:CGDirectDisplayID, modes:[DisplayMode]) {
        let options=[kCGDisplayShowDuplicateLowResolutionModes:true] as CFDictionary
        let all=CGDisplayCopyAllDisplayModes(id,options) as? [CGDisplayMode] ?? []
        let native=all.filter{$0.ioFlags & UInt32(kDisplayModeNativeFlag) != 0}.max{$0.pixelWidth < $1.pixelWidth}
        let w=native?.pixelWidth ?? 0, h=native?.pixelHeight ?? 0
        width=w
        choices=modes.filter {
            guard w>0,h>0,$0.pointHeight>0,$0.pointWidth>0 else {return false}
            let aspect=Double($0.pointWidth*h)/Double($0.pointHeight*w)
            return abs(aspect-1)<0.006
        }
    }
    func percent(_ mode:DisplayMode)->Double {100*Double(width)/Double(max(1,mode.pointWidth))}
    func nearest(_ target:Int, current:DisplayMode?) -> DisplayMode? {
        let request=Double(target)
        func score(_ m:DisplayMode)->(Double,Int,Int,Double) {
            let keep=abs(m.refreshHz-(current?.refreshHz ?? -1))<0.5
            return (abs(percent(m)-request),m.isHiDPI ? 0:1,keep ? 0:1,-m.refreshHz)
        }
        return choices.filter{abs(percent($0)-request)<=request*0.1}.min{score($0)<score($1)}
    }
}

struct MenuBarView:View {
    @EnvironmentObject private var model:AppModel
    @ViewState private var applying=false
    @ViewState private var showControls=false
    @ViewState private var selection:DisplayRecordID?
    var body:some View {
        Group {
            if showControls {
                ScrollView {
                    DisplayControls(expandedID:$selection) {showControls=false}
                }.frame(width:340,height:CGFloat(36+136*max(1,NSScreen.screens.count)))
            } else { overview }
        }
    }
    private var overview:some View {
        VStack(spacing:0) {
            HStack {
                if let pending=model.pendingRevert {
                    Text("恢复前剩 \(pending.secondsRemaining) 秒").monospacedDigit()
                    Spacer()
                    Button("恢复"){Task {await model.revertArrangementChange()}}
                    Button("保留"){model.confirmArrangementChange()}
                } else {
                    Text("Displays").font(.system(size:17,weight:.semibold))
                    Spacer()
                    Button {
                        selection=model.displays.first(where:{$0.isMain})?.recordID
                        showControls=true
                    } label:{Image(systemName:"slider.horizontal.3").frame(width:30,height:30)}
                    .accessibilityLabel("全部显示器控制")
                    Button {Task {await model.reconnectAll()} } label:{
                        Image(systemName:"arrow.clockwise").frame(width:30,height:30)
                    }.disabled(model.busy || applying).accessibilityLabel("重新连接")
                    Button {NotificationCenter.default.post(name:.openDisplayShowSettings,object:nil)} label:{
                        Image(systemName:"gearshape").frame(width:30,height:30)
                    }.accessibilityLabel("显示器设置")
                }
            }.buttonStyle(.plain).frame(height:36)
            if model.displays.isEmpty {
                Text(model.phase == .scanning ? "正在读取显示器…" : "没有可用显示器").foregroundStyle(.secondary).frame(height:150)
            }
            ForEach(model.displays,id:\.recordID) { screen in
                Divider()
                ScreenStrip(screen:screen,applying:$applying) {
                    selection=screen.recordID
                    showControls=true
                }
                    .frame(height:135)
                    .disabled(applying || model.pendingRevert != nil)
            }
        }.padding(.horizontal,6).frame(width:340,height:CGFloat(36+136*max(1,NSScreen.screens.count)),alignment:.top)
        .animation(nil,value:model.displays.map(\.recordID))
    }
}
private struct ScreenStrip:View {
    @EnvironmentObject private var model:AppModel
    let screen:DisplayObservation
    @Binding var applying:Bool
    let controls:()->Void
    @ViewState private var options:ScaleOptions?
    private var level:Double {Double(model.brightness[screen.recordID] ?? 0.5)}
    private func details(_ mode:DisplayMode)->String {
        let rate=mode.refreshHz>0 ? " · \(Int(mode.refreshHz.rounded())) Hz":""
        return "\(mode.pointWidth) × \(mode.pointHeight)" + (mode.isHiDPI ? " · HiDPI":"") + rate
    }
    var body:some View {
        VStack(spacing:10) {
            Button(action:controls) {
                HStack(spacing:9) {
                    Image(systemName:screen.displayClass == .builtIn ? "laptopcomputer" : "display")
                        .font(.system(size:19,weight:.medium)).frame(width:27)
                    VStack(alignment:.leading,spacing:2) {
                        Text(model.displayName(for:screen)).font(.system(size:13,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.86)
                        Text(screen.mode.map(details) ?? "—").font(.system(size:11)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength:2)
                    if let mode=screen.mode,let options,options.width>0 {
                        RollingDigits(value:String(format:"%.0f%%",options.percent(mode)),size:14,weight:.medium).fixedSize()
                    }
                    Image(systemName:"chevron.right").font(.system(size:10,weight:.semibold)).foregroundStyle(.secondary)
                }.frame(height:34).contentShape(Rectangle())
            }.buttonStyle(.plain)
            HStack(spacing:8) {
                Image(systemName:"sun.max.fill").font(.system(size:14)).foregroundStyle(.secondary).frame(width:20)
                Slider(value:Binding(get:{level},set:{model.setBrightness(Float($0),for:screen)}),in:0...1)
                    .tint(.secondary).accessibilityLabel("亮度")
                RollingDigits(value:"\(Int((level*100).rounded()))%",size:12).frame(width:35,alignment:.trailing)
            }.frame(height:22).disabled(!screen.isActive)
            HStack(spacing:0) {
                ForEach(ScaleOptions.presets,id:\.self) { target in
                    scaleButton(target)
                }
            }.padding(2).background(.primary.opacity(0.065),in:Capsule()).disabled(!screen.isActive)
        }.task(id:screen.cgDisplayID) {
            if let id=screen.cgDisplayID {options=ScaleOptions(id:id,modes:model.allModes(for:screen))}
            await model.refreshBrightness(for:screen)
        }
    }
    private func scaleButton(_ target:Int)->some View {
        let mode=options?.nearest(target,current:screen.mode)
        let current=mode != nil && mode?.pointWidth==screen.mode?.pointWidth && mode?.pointHeight==screen.mode?.pointHeight && mode?.isHiDPI==screen.mode?.isHiDPI
        let actual=mode.flatMap {options?.percent($0)} ?? 0
        let approximate=abs(actual-Double(target))>=0.5
        return Button {
            guard let mode,!current,!applying,model.pendingRevert==nil else {return}
            applying=true
            Task {await model.setMode(mode,for:screen);applying=false}
        } label:{
            Text((approximate && mode != nil ? "≈" : "") + String(target) + "%")
                .lineLimit(1).minimumScaleFactor(0.8)
        }.buttonStyle(ScaleSegment(selected:current)).disabled(mode==nil)
         .accessibilityAddTraits(current ? .isSelected:[])
         .accessibilityHint(mode.map {String(format:"%.1f%% · ",actual)+details($0)} ?? "此屏幕没有匹配模式")
    }
}

private struct ScaleSegment:ButtonStyle {
    let selected:Bool
    @Environment(\.colorScheme) private var scheme
    func makeBody(configuration:Configuration)->some View {
        configuration.label
            .font(.system(size:11.5,weight:selected ? .semibold : .regular))
            .frame(maxWidth:.infinity).frame(height:25)
            .background {
                if selected {
                    Capsule().fill(scheme == .dark ? Color(white:0.38) : .white)
                        .shadow(color:.black.opacity(0.12),radius:1.5,y:0.5)
                } else if configuration.isPressed {
                    Capsule().fill(.primary.opacity(0.07))
                }
            }.contentShape(Rectangle())
    }
}
#endif
