import AppKit
import OatsCore
import SwiftUI

/// The menu bar panel: Start/Stop, elapsed time and level meters while recording, the Processing queue.
struct MenuView: View {
    @ObservedObject var model: AppModel
    /// The panel is key exactly while it is open (it closes when it loses focus); `onDisappear` doesn't fire on close.
    /// The meters, timer and Processing sweep only run while it is.
    @Environment(\.controlActiveState) private var active
    private var visible: Bool { true }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TapeDeck(model:model)
            if let free = model.lowDiskSpace {
                HStack(alignment: .firstTextBaseline, spacing: Theme.s2) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.attention)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Low disk space").font(Theme.uiStrong).foregroundStyle(Theme.attention)
                        Text("\(ByteCountFormatter.string(fromByteCount: free, countStyle: .file)) free. Recording stops below 200 MB.")
                            .font(Theme.meta).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    }
                }
                    .padding(Theme.s3).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .card(Theme.attention, radius: Theme.r2)
                    .padding([.horizontal, .bottom], Theme.s4)
                    .transition(Theme.rise)
            }
            if !model.queue.isEmpty { queue.padding(.top,12).transition(Theme.rise) }
        }
        .frame(width:340)
        .animation(Theme.gentle, value: model.recorder == nil)
        .animation(Theme.gentle, value: model.queue.map(\.id))
        .animation(Theme.gentle, value: model.lowDiskSpace == nil)
    }

    private var queue: some View {
        VStack(alignment: .leading, spacing: Theme.s2) {
            Text("Processing").font(Theme.eyebrow).textCase(.uppercase).tracking(0.6).foregroundStyle(Theme.ink2)
            ForEach(model.queue, id: \.id) { meeting in
                let active = meeting.id == model.processingID
                VStack(alignment: .leading, spacing: Theme.s1 + 2) {
                    HStack(spacing: Theme.s2) {
                        Text(meeting.label).font(Theme.ui).foregroundStyle(Theme.ink).lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: Theme.s2)
                        Text(active ? "Processing" : "Waiting").font(Theme.meta).foregroundStyle(active ? ToolPalette.selection : Theme.ink3)
                    }
                    if active { ProcessingBar(running: visible) }
                }
                .accessibilityElement(children: .combine)
                .transition(Theme.rise)
            }
        }
        .padding([.horizontal, .bottom], Theme.s4)
    }

}

struct ProcessingBar: View {
    let running: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !running || Theme.reduceMotion)) { timeline in
            GeometryReader { geo in
                let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
                let width = geo.size.width * 0.35
                Capsule().fill(ToolPalette.raised)
                    .overlay(alignment: .leading) {
                        Capsule().fill(ToolPalette.selection.opacity(running ? 1 : 0.35))
                            .frame(width: running && !Theme.reduceMotion ? width : geo.size.width * (running ? 1 : 0.0))
                            .offset(x: running && !Theme.reduceMotion ? (geo.size.width + width) * phase - width : 0)
                    }
                    .clipShape(Capsule())
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}

/// The OpenOats mark, as in the app icon: two concentric white rings on a black tile.
struct OatMark: View {
    var size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
            .fill(.black)
            .overlay {
                ZStack {
                    // Ring centrelines and widths measured from AppIcon.png (1024 px).
                    Circle().strokeBorder(.white, lineWidth: size * 0.081).frame(width: size * 0.664, height: size * 0.664)
                    Circle().strokeBorder(.white, lineWidth: size * 0.07).frame(width: size * 0.344, height: size * 0.344)
                }
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
