// Adapted from p0deje/Maccy 2.6.1 for StudyCountdown. See Maccy-LICENSE.txt.
import SwiftUI
struct ListItemView<Title: View>: View {
  var id: Int64
  var pinned: Bool
  var shortcut: String?
  var isSelected: Bool
  @ViewBuilder var title: () -> Title
  var body: some View {
    HStack(spacing: 0) {
      if pinned {
        Image(systemName:"pin.fill").frame(width:22)
      } else {
        Spacer().frame(width:10)
      }
      title().padding(.trailing,5)
      Spacer(minLength:0)
      if let shortcut {
        KeyboardShortcutView(shortcut:shortcut).font(.system(size:11,weight:.medium)).monospacedDigit().fixedSize().padding(.trailing,10)
      }
    }
    .frame(minHeight: 28)
    .id(id)
    .frame(maxWidth: .infinity, alignment: .leading)
    .foregroundStyle(Color.primary)
    // macOS 26 broke hovering if no background is present.
    // The slight opcaity white background is a workaround
    .background(isSelected ? ToolPalette.selection.opacity(0.14) : .white.opacity(0.001))
    .clipShape(.rect(cornerRadius: 6))
  }
}
