import AppKit
import SwiftUI

enum Theme {
    static let green = Color(white:0.23)
    static let greenDeep = Color(white:0.12)
    static let crema = Color(white:0.91)
    static let cream = Color(white:0.98)
    static let cremaInk = Color.primary

}

/// A rounded square with a white symbol, like the rows in System Settings.
struct IconBadge: View {
    let symbol: String
    var tint: Color = Theme.green
    var size: CGFloat = 26

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(tint.gradient)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
    }
}

/// A row with a badge, a title, an optional line under it and a trailing control.
struct BadgeRow<Trailing: View>: View {
    let symbol: String
    var tint: Color = Theme.green
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 10) {
            IconBadge(symbol: symbol, tint: tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}

/// Small rounded button used for the duration chips.
struct ChipButtonStyle: ButtonStyle {
    var isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size:12,weight:.medium,design:.rounded))
            .frame(maxWidth:.infinity,minHeight:28)
            .foregroundStyle(isSelected ? ToolPalette.onSelection : Color.primary)
            .background(.primary.opacity(configuration.isPressed ? 0.09:0),in:RoundedRectangle(cornerRadius:8))
            .contentShape(Rectangle())
    }
}

/// Text button that only shows a background on hover, for the panel footer.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QuietButton(configuration: configuration)
    }

    private struct QuietButton: View {
        let configuration: Configuration
        @ViewState private var isHovered = false

        var body: some View {
            configuration.label
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(.primary.opacity(isHovered || configuration.isPressed ? 0.08 : 0))
                )
                .onHover { isHovered = $0 }
        }
    }
}
