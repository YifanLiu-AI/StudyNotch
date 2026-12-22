// Adapted from p0deje/Maccy 2.6.1 for StudyCountdown. See Maccy-LICENSE.txt.
import SwiftUI

struct KeyboardShortcutView: View {
  var shortcut: String?

  var modifiers: String {
    if var shortcut = shortcut {
      _ = shortcut.popLast()
      return shortcut
    }
    return ""
  }

  var character: String {
    return shortcut?.last?.description ?? ""
  }

  var body: some View {
    HStack(spacing: 1) {
      Text(modifiers).frame(width: 17, alignment: .trailing)
      Text(character).frame(width: 12, alignment: .center)
    }
    .lineLimit(1)
    .opacity(character.isEmpty ? 0 : 0.58)
  }
}

