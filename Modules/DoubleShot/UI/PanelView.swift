import SwiftUI

/// What opens from the menu bar cup.
struct PanelView: View {
    let engine: AwakeEngine
    var openSettings: (SettingsTab) -> Void
    @Bindable private var prefs = Preferences.shared

    /// Pour stops, bottom to top. -1 = until turned off, 0 = off.
    private static let stops = [0, 15, 30, 60, 120, 180, 300, 480, -1]
    @ViewState private var pourIndex: Int?
    @ViewState private var overCup=false
    @ViewState private var showAgents=false
    @Namespace private var segment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing:12) {
            hero
            chips
            if let cutoff = engine.lastCutoff, !engine.isAwake {
                CutoffBanner(cutoff: cutoff)
            }
            modes
            if let version = engine.updates.newVersion {
                UpdateBanner(version: version, page: engine.updates.releasePage)
            }
        }
        .frame(width: 340)
        .focusEffectDisabled()
    }

    // MARK: - Hero

    private var hero: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            HStack(spacing: 18) {
                EspressoGlass(level: glassLevel, isSteaming: engine.isAwake && pourIndex == nil,
                              isAnimated: !reduceMotion)
                    .animation(reduceMotion ? nil : .spring(duration: pourIndex==nil ? 0.52:0.16, bounce: 0.04), value: glassLevel)
                    .scaleEffect(overCup && !reduceMotion && pourIndex==nil ? 1.025:1)
                    .animation(reduceMotion ? nil:.easeOut(duration:0.16),value:overCup)
                    .contentShape(Rectangle())
                    .onHover {overCup=$0}
                    .gesture(pourGesture)
                    .onTapGesture { engine.toggle() }
                    .accessibilityHint("点按切换，沿杯身上下拖动选择时长")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Time left")
                    .accessibilityValue("\(bigTitle == "∞" ? "Until you turn it off" : bigTitle). \(sentence)")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { engine.toggle() }
                    .accessibilityAdjustableAction { direction in step(direction == .increment ? 1 : -1) }

                VStack(alignment:.leading,spacing:6) {
                    HStack(spacing:6) {
                        if engine.isAwake {Circle().fill(Color.green).frame(width:6,height:6)}
                        Text(pourIndex != nil ? "Duration" : engine.isAwake ? "Awake":"")
                            .font(.system(size:12,weight:.medium)).foregroundStyle(.secondary)
                        Spacer()
                        if engine.isLidHeld {
                            Button {engine.sleepNow()} label:{Image(systemName:"moon").frame(width:24,height:24)}
                                .buttonStyle(.plain).accessibilityLabel("Sleep now")
                        }
                        Button {openSettings(.general)} label:{Image(systemName:"gearshape").font(.system(size:15)).frame(width:24,height:24)}
                            .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Settings")
                    }
                    RollingDigits(value:bigTitle,size:35).foregroundStyle(.primary)
                    Text(sentence).font(.system(size:12)).foregroundStyle(.secondary)
                        .lineLimit(2).fixedSize(horizontal:false,vertical:true)
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            .padding(.horizontal,7)
        }
    }

    private var glassLevel: Double {
        if let pourIndex { return Double(pourIndex) / Double(Self.stops.count - 1) }
        if engine.isManualOn, let end = engine.manualEnd, engine.manualMinutes > 0 {
            return max(end.timeIntervalSinceNow, 0) / Double(engine.manualMinutes * 60) * 0.92
        }
        return engine.isAwake ? 0.92 : 0
    }

    private static let liquidTop = EspressoGlass.lip
    private static let liquidBottom = EspressoGlass.floorY

    /// Keyboard and VoiceOver: one pour stop up or down from where it is now.
    private func step(_ delta: Int) {
        let current = engine.isManualOn ? (Self.stops.firstIndex(of: engine.manualEnd == nil ? -1 : engine.manualMinutes) ?? 0) : 0
        let next = min(max(current + delta, 0), Self.stops.count - 1)
        let minutes = Self.stops[next]
        if minutes == 0 { engine.turnOff() } else { engine.turnOn(minutes: max(minutes, 0)) }
    }

    private var pourGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                // The higher the pointer over the coffee, the fuller the shot
                let span = Self.liquidBottom - Self.liquidTop
                let fraction = 1 - min(max((value.location.y - Self.liquidTop) / span, 0), 1)
                let index = Int((fraction * Double(Self.stops.count - 1)).rounded())
                if index != pourIndex {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    pourIndex = index
                }
            }
            .onEnded { _ in
                guard let index = pourIndex else { return }
                let minutes = Self.stops[index]
                if minutes == 0 { engine.turnOff() } else { engine.turnOn(minutes: max(minutes, 0)) }
                withAnimation(.easeOut(duration: 0.2)) { pourIndex = nil }
            }
    }

    private var bigTitle: String {
        if let pourIndex { return Self.label(for: Self.stops[pourIndex]) }
        if engine.isManualOn {
            guard let end = engine.manualEnd else { return "∞" }
            return RollingDigits.clock(end.timeIntervalSinceNow,.compact)
        }
        if engine.isHeldForAgents { return "Auto" }
        return "Standby"
    }

    private var sentence: String {
        if pourIndex != nil {return "Release to set"}
        if engine.isManualOn {
            if let end=engine.manualEnd {return "Until "+end.formatted(date:.omitted,time:.shortened)}
            return "No time limit"
        }
        if engine.isHeldForAgents {return engine.agents.running.contains(where:\.isWorking) ? "Agent active":"Finishing up"}
        if engine.isAgentHoldSuppressed {return "Auto wake paused"}
        return "Tap or drag the cup"
    }

    static func label(for minutes: Int) -> String {
        switch minutes {
        case 0: "Off"
        case -1: "∞"
        case ..<60: "\(minutes)m"
        default: "\(minutes / 60)h"
        }
    }

    // MARK: - Quick picks

    private var chips: some View {
        HStack(spacing: 2) {
            ForEach([15, 30, 60, 120, 300, 0], id: \.self) { minutes in
                let selected = pourIndex.map { Self.stops[$0] == (minutes == 0 ? -1:minutes) } ?? (engine.isManualOn && engine.manualMinutes == minutes)
                Button(minutes == 0 ? "∞" : Self.label(for: minutes)) {
                    selected ? engine.turnOff() : engine.turnOn(minutes: minutes)
                }
                .buttonStyle(ChipButtonStyle(isSelected:selected))
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius:8,style:.continuous)
                            .fill(ToolPalette.selection)
                            .matchedGeometryEffect(id:"activeDuration",in:segment)
                    }
                }
                .accessibilityLabel(minutes == 0 ? "Until you turn it off" : StatusItemController.durations.first { $0.minutes == minutes }?.title ?? "")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.primary.opacity(0.075),in:RoundedRectangle(cornerRadius:11,style:.continuous))
        .animation(reduceMotion ? nil:.spring(duration:0.25,bounce:0.06),value:pourIndex)
        .animation(reduceMotion ? nil:.spring(duration:0.25,bounce:0.06),value:engine.manualMinutes)
    }

    // MARK: - Modes

    private var lidOn: Bool {
        engine.isLidSetUp && prefs.lidClosed
    }

    private var modes: some View {
        VStack(alignment: .leading, spacing: 10) {
            if SystemState.hasLid {
                ModeRow(symbol: "laptopcomputer", title: "Keep awake with lid closed", detail: engine.isLidHeld ? lidDetail : "", isOn: lidOn) {
                    if engine.isLidSetUp {
                        Toggle("Lid closed", isOn: $prefs.lidClosed)
                            .accessibilityHint(lidDetail)
                    } else {
                        Button("Set up") { openSettings(.lid) }.tint(.primary).accessibilityHint(lidDetail)
                            .controlSize(.small)
                    }
                }
            }
            HStack(spacing:10) {
                Image(systemName:"cpu").frame(width:22,height:24).foregroundStyle(.secondary)
                Text("AI agents").font(.system(size:13,weight:.medium))
                Spacer(minLength:0)
                if prefs.agentMode, !engine.agents.running.isEmpty {
                    Button {
                        withAnimation(reduceMotion ? nil:.easeOut(duration:0.15)) {showAgents.toggle()}
                    } label:{
                        HStack(spacing:5) {
                            RollingDigits(value:agentSummary,size:11,countsDown:false,weight:.regular)
                            Image(systemName:"chevron.down").font(.system(size:9,weight:.medium))
                                .rotationEffect(.degrees(showAgents ? 180:0))
                        }.font(.system(size:11)).foregroundStyle(.secondary).frame(height:24)
                    }.buttonStyle(.plain).accessibilityLabel(showAgents ? "Hide agent activity":"Show agent activity")
                }
                Toggle("AI agents", isOn:$prefs.agentMode).accessibilityHint(agentDetail)
            }
            if prefs.agentMode,showAgents,!engine.agents.running.isEmpty {
                AgentsList(agents:engine.agents.running).padding(.leading,32)
            }
        }
        .toggleStyle(.switch)
        .labelsHidden()
        .controlSize(.small)
        .tint(.green)
        .padding(.horizontal,8).padding(.bottom,4)
    }

    private var lidDetail: String {
        guard engine.isLidSetUp else {return "Requires authorization"}
        if engine.isLidHeld {return "Safe to close the lid"}
        return lidOn ? "Enabled while awake":"Sleep when closed"
    }

    private var agentSummary:String {
        if engine.isAgentHoldSuppressed {return "Paused"}
        let n=engine.agents.running.filter { $0.isWorking || $0.backgroundRuns>0 || $0.kind.countsUntilExit }.count
        if n>0 {return "\(n) active"}
        return engine.isHeldForAgents ? "Finishing":"Idle"
    }

    private var agentDetail: String {
        if !prefs.agentMode {return "Automatic wake off"}
        if engine.isAgentHoldSuppressed {return "Paused until tasks finish"}
        if engine.isHeldForAgents {return "Keeping Mac awake"}
        return "Wake during active tasks"
    }

}

// MARK: - Pieces

private struct ModeRow<Control: View>: View {
    let symbol: String
    let title: String
    let detail: String
    let isOn: Bool
    @ViewBuilder var control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isOn ? Color.primary : Color.secondary)
                .frame(width:22,height:24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size:13,weight:.medium))
                if !detail.isEmpty {
                    Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.2), value: detail)
                }
            }
            Spacer(minLength: 8)
            control
        }
    }
}

private struct AgentsList: View {
    let agents: [AgentMonitor.Status]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(agents) { agent in
                HStack(spacing: 8) {
                    PulseDot(isActive: agent.isWorking)
                    Text(agent.kind.name).font(.callout.weight(.medium))
                    if agent.sessions > 1 {
                        RollingDigits(value:"×\(agent.sessions)",size:11,countsDown:false,weight:.regular).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(agent.kind.countsUntilExit ? "Running" : agent.backgroundRuns > 0 ? "Background run" : (agent.isWorking ? "Working" : "Idle"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(agent.backgroundRuns > 0 ? Theme.cremaInk : (agent.isWorking ? Color.green : .secondary))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PulseDot: View {
    let isActive: Bool
    var body:some View {
        Circle().fill(isActive ? Color.green:Color.secondary.opacity(0.5)).frame(width:6,height:6)
    }
}

private struct CutoffBanner: View {
    let cutoff: AwakeEngine.Cutoff

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: cutoff == .heat ? "thermometer.high" : "battery.25")
                .foregroundStyle(.orange)
            Text(cutoff == .heat ? "Your Mac got too warm, so I let it rest." : "Battery got low, so I let it sleep.")
            Spacer(minLength: 0)
        }
        .font(.callout)
        .padding(10)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct UpdateBanner: View {
    let version: String
    let page: URL
    @ViewState private var copied = false

    /// Installed with Homebrew: updating there keeps brew in sync and skips the Gatekeeper steps.
    private static let isHomebrew = ["/opt/homebrew/Caskroom/double-shot", "/usr/local/Caskroom/double-shot"]
        .contains { FileManager.default.fileExists(atPath: $0) }

    var body: some View {
        Button {
            if Self.isHomebrew {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("brew upgrade --cask double-shot", forType: .string)
                copied = true
            } else {
                NSWorkspace.shared.open(page)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill").foregroundStyle(Theme.cremaInk)
                Text("Version \(version) is out")
                Spacer(minLength: 0)
                if Self.isHomebrew {
                    Text(copied ? "Copied, paste in Terminal" : "Copy brew upgrade").foregroundStyle(.secondary)
                } else {
                    Text("Get it").foregroundStyle(.secondary)
                    Image(systemName: "arrow.up.right").imageScale(.small).foregroundStyle(.secondary)
                }
            }
            .font(.callout)
            .padding(10)
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
