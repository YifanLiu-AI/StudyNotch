import AppKit
import SwiftUI

// Shared by the host and both independently compiled SwiftUI modules.
enum ToolPalette {
    private static func gray(_ light: CGFloat, _ dark: CGFloat) -> Color {
        Color(nsColor: NSColor(name:nil) { appearance in
            let darkMode = appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
            return NSColor(white:darkMode ? dark : light,alpha:1)
        })
    }
    static let selection = gray(0.18,0.92)
    static let onSelection = gray(1,0.10)
    static let recess = gray(0.94,0.14)
    static let raised = gray(0.88,0.21)
}

/// A single transition for clocks and changing quantities.
struct RollingDigits: View {
    static let duration = 0.22
    let value: String
    let size: CGFloat
    var countsDown = true
    var animated = true
    var weight: Font.Weight = .medium
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        Text(verbatim:value)
            .font(.system(size:size,weight:weight,design:.rounded))
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.68)
            .contentTransition(.numericText(countsDown:countsDown))
            .animation(reduced || !animated ? nil : .easeOut(duration:Self.duration),value:value)
    }

    enum Format { case full, compact, elapsed }
    static func clock(_ seconds:TimeInterval, _ format:Format = .full) -> String {
        let t = max(0,Int(seconds.rounded(format == .elapsed ? .down : .up)))
        if format == .full || t >= 3600 {
            return String(format:format == .full ? "%02d:%02d:%02d" : "%d:%02d:%02d",t/3600,t/60%60,t%60)
        }
        return String(format:format == .elapsed ? "%02d:%02d" : "%d:%02d",t/60,t%60)
    }
}

func keyGradient(_ a:Double,_ b:Double)->LinearGradient {
    LinearGradient(colors:[Color(white:a),Color(white:b)],startPoint:.top,endPoint:.bottom)
}

struct PresetKey:ButtonStyle {
    let chosen:Bool
    var size:CGFloat=13
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration:Configuration)->some View {
        let down=chosen || configuration.isPressed
        let dark=scheme == .dark
        let key=RoundedRectangle(cornerRadius:7,style:.continuous)
        let paint=chosen ? (dark ? keyGradient(0.86,0.97):keyGradient(0.19,0.27)) :
            (dark ? keyGradient(0.34,0.25):keyGradient(1,0.91))
        configuration.label.font(.system(size:size,weight:.semibold,design:.rounded))
            .foregroundStyle(chosen ? ToolPalette.onSelection:Color.primary)
            .frame(maxWidth:.infinity).frame(height:32)
            .background(paint,in:key)
            .overlay(key.strokeBorder(.white.opacity(down ? 0.08:0.28),lineWidth:0.65))
            .offset(y:down ? 1:-1)
            .padding(2).background(Color.black.opacity(dark ? 0.56:0.23),in:RoundedRectangle(cornerRadius:9,style:.continuous))
            .contentShape(Rectangle()).animation(reduced ? nil:.easeOut(duration:0.09),value:down)
    }
}
