import SwiftUI

enum DockTheme {
    static let accent = Color(red: 0.56, green: 0.91, blue: 0.81)
    static let canvas = Color(red: 0.054, green: 0.071, blue: 0.095)
    static let sidebar = Color(red: 0.074, green: 0.094, blue: 0.123)
    static let panel = Color(red: 0.094, green: 0.116, blue: 0.154)
    static let raised = Color(red: 0.13, green: 0.16, blue: 0.20)
    static let border = Color.white.opacity(0.09)
}

struct StudioCard: ViewModifier {
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content.padding(padding)
            .background(DockTheme.panel, in: RoundedRectangle(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(DockTheme.border).allowsHitTesting(false))
    }
}

struct StudioIcon: View {
    let symbol: String
    var selected = false
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.43, weight: .semibold))
            .foregroundStyle(selected ? DockTheme.accent : Color.secondary)
            .frame(width: size, height: size)
            .background(selected ? DockTheme.accent.opacity(0.15) : .white.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: size * 0.27))
            .accessibilityHidden(true)
    }
}

struct StudioButtonStyle: ButtonStyle {
    var emphasized = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(emphasized ? Color.black : Color.primary)
            .padding(.horizontal, 11).frame(minHeight: 30)
            .background(emphasized ? DockTheme.accent : DockTheme.raised, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(DockTheme.border))
            .opacity(enabled ? (configuration.isPressed ? 0.70 : 1) : 0.45)
    }
}

struct DockPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.10 : 0)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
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
            Capsule().fill(.primary.opacity(0.23)).frame(height: 1).padding(.horizontal, 8)
                .accessibilityHidden(true)
        } else {
            Capsule().fill(.primary.opacity(0.23)).frame(width: 1).padding(.vertical, 8)
                .accessibilityHidden(true)
        }
    }
}
