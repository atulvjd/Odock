import SwiftUI

enum DockTheme {
    static let accent = Color(red: 0.64, green: 0.60, blue: 0.96)
    static let canvas = Color(red: 0.078, green: 0.082, blue: 0.093)
    static let sidebar = Color(red: 0.098, green: 0.102, blue: 0.115)
    static let panel = Color(red: 0.128, green: 0.133, blue: 0.148)
}

struct DockIconFace: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: DockItem
    let dock: DockConfiguration
    let hovered: Bool

    var body: some View {
        ItemIcon(item: item, size: dock.iconSize)
            .scaleEffect(hovered && !reduceMotion ? dock.magnification : 1)
            .frame(width: dock.iconSize + 4, height: dock.iconSize + 4)

            .background(.primary.opacity(hovered && dock.hoverHighlight == true ? dock.hoverHighlightStrength ?? 0.09 : 0),
                        in: RoundedRectangle(cornerRadius: min(14, dock.iconSize / 4)))
            .contentShape(Rectangle())
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: hovered)
    }
}

struct DockDivider: View {
    let verticalDock: Bool

    var body: some View {
        if verticalDock {
            Rectangle().fill(.primary.opacity(0.28)).frame(height: 1).padding(.horizontal, 6)
                .accessibilityHidden(true)
        } else {
            Rectangle().fill(.primary.opacity(0.28)).frame(width: 1).padding(.vertical, 6)
                .accessibilityHidden(true)
        }
    }
}
