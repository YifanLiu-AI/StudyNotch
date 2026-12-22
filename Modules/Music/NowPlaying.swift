import SwiftUI
import AppKit

// Same BSD MediaRemote Adapter used by Boring Notch. No library access or web lookup.
@MainActor final class IslandMusic {
    struct Track {
        var title="",artist="",bundleIdentifier=""
        var playing=false
        var artworkData:Data?
        init(_ data:[String:Any]){
            title=data["title"] as? String ?? ""
            artist=data["artist"] as? String ?? ""
            bundleIdentifier=data["bundleIdentifier"] as? String ?? ""
            playing=data["playing"] as? Bool ?? false
            if let raw=data["artworkData"] as? String {artworkData=Data(base64Encoded:raw)}
        }
    }
    private(set) var track=Track([:])
    private(set) var artwork:NSImage?
    var changed:(()->Void)?
    private var stream:Process?
    private var live=false
    private var retries=0
    private func process(_ args:[String])->Process {
        let p=Process(),root=Bundle.main.bundleURL.appendingPathComponent("Contents")
        p.executableURL=URL(fileURLWithPath:"/usr/bin/perl")
        p.arguments=[root.appendingPathComponent("Resources/mediaremote-adapter.pl").path,root.appendingPathComponent("Frameworks/MediaRemoteAdapter.framework").path]+args
        p.standardError=FileHandle.nullDevice
        return p
    }
    func accept(_ data:[String:Any]){
        let next=Track(data)
        let update=next.title != track.title || next.artist != track.artist || next.bundleIdentifier != track.bundleIdentifier || next.artworkData != track.artworkData
        if update {
            var image:NSImage?
            if let bytes=next.artworkData,let source=CGImageSourceCreateWithData(bytes as CFData,nil),
               let thumb=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:64] as CFDictionary){
                image=NSImage(cgImage:thumb,size:.zero)
            }
            if image==nil,!next.bundleIdentifier.isEmpty,let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:next.bundleIdentifier){
                image=NSWorkspace.shared.icon(forFile:url.path)
            }
            artwork=image
        }
        let notify=update || track.playing != next.playing
        track=next
        if notify {changed?()}
    }
    func start(){
        guard stream==nil else{return}
        live=true
        let p=process(["stream","--no-diff","--micros","--debounce=180"])
        let pipe=Pipe()
        p.standardOutput=pipe
        do {try p.run()}catch{return}
        stream=p
        DispatchQueue.global(qos:.utility).async { [weak self] in
            var buffer=Data()
            let file=pipe.fileHandleForReading
            while true {
                let chunk=file.availableData
                if chunk.isEmpty {break}
                buffer.append(chunk)
                while let end=buffer.firstIndex(of:10) {
                    if let obj=try? JSONSerialization.jsonObject(with:buffer[..<end]) as? [String:Any],let payload=obj["payload"] as? [String:Any] {
                        DispatchQueue.main.async { [weak self] in
                            guard let self,self.stream===p else{return}
                            self.retries=0;self.accept(payload)
                        }
                    }
                    buffer.removeSubrange(...end)
                }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self,self.stream===p else{return}
                self.stream=nil;self.accept([:])
                if self.live && self.retries<3 {
                    self.retries+=1
                    DispatchQueue.main.asyncAfter(deadline:.now()+5){[weak self] in if self?.live==true { self?.start() }}
                }
            }
        }
    }
    func stop(){live=false;stream?.terminate();stream=nil}
}

// Each wing owns only its adjacent strip. The physical cutout stays available to hover.
@MainActor final class MusicWings {
    private let pair=(0...1).map{_ -> NSPanel in
        let p=NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.ignoresMouseEvents=true;p.isOpaque=false;p.backgroundColor = .clear;p.hasShadow=false;p.hidesOnDeactivate=false
        p.level = .init(rawValue:NSWindow.Level.statusBar.rawValue+1)
        p.collectionBehavior=[.canJoinAllSpaces,.stationary,.fullScreenAuxiliary,.ignoresCycle]
        return p
    }
    func show(_ music:IslandMusic,notch:NSRect){
        guard music.track.playing,!music.track.title.isEmpty,notch.height>5,
              NSScreen.screens.contains(where:{$0.safeAreaInsets.top>0 && $0.frame.midX==notch.midX}) else {
            for panel in pair {panel.orderOut(nil);panel.contentView=nil}
            return
        }
        let height=notch.height-5, width=height+3
        for (i,p) in pair.enumerated(){
            let left=i==0
            let frame=NSRect(x:left ? notch.minX-width:notch.maxX,y:notch.maxY-height,width:width,height:height)
            p.setFrame(frame,display:false)
            let host=NSHostingView(rootView:Wing(art:music.artwork,left:left))
            host.sizingOptions=[]
            host.frame=NSRect(origin:.zero,size:frame.size)
            p.contentView=host
            p.orderFrontRegardless()
        }
    }
}
private struct Wing:View {
    let art:NSImage?
    let left:Bool
    @Environment(\.accessibilityReduceMotion) var reduced
    var body:some View {
        ZStack{
            UnevenRoundedRectangle(bottomLeadingRadius:left ? 9:0,bottomTrailingRadius:left ? 0:9).fill(.black)
            if left {
                if let art {
                Image(nsImage:art).resizable().scaledToFill().frame(width:20,height:20).clipShape(RoundedRectangle(cornerRadius:4))
                } else {Image(systemName:"music.note").foregroundStyle(.white)}
            } else {
                TimelineView(.animation(minimumInterval:1/15,paused:reduced)){ timeline in
                    HStack(spacing:1.5){
                        ForEach(0..<5,id:\.self){ j in
                            let phase=timeline.date.timeIntervalSinceReferenceDate*5+Double(j)*1.8
                            Capsule().fill(Color(red:0.61,green:0.62,blue:0.84)).frame(width:1.6,height:3+abs(sin(phase))*CGFloat(j==2 ? 8:5))
                        }
                    }
                }
            }
        }.allowsHitTesting(false)
    }
}
