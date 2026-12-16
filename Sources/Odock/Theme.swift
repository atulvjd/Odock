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
    let item: DockItem
    let dock: DockConfiguration
    let hovered: Bool
    var scale: CGFloat = 1
    var selected = false

    var body: some View {
        ItemIcon(item: item, size: dock.iconSize)
            .modifier(DockHoverScale(scale: scale, edge: dock.edge))
            .frame(width: dock.iconSize + 4, height: dock.iconSize + 4)
            .background {
                let shape = RoundedRectangle(cornerRadius: min(14, dock.iconSize / 4))
                if selected {
                    shape.fill(DockAppearance.accent(dock.accentName).opacity(0.25))
                        .overlay(shape.strokeBorder(DockAppearance.accent(dock.accentName).opacity(0.8)))
                } else if hovered && dock.hoverHighlight == true {
                    shape.fill(.primary.opacity(dock.hoverHighlightStrength ?? 0.09))
                }
            }
            .contentShape(Rectangle())
    }
}

struct DockHoverScale: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let scale: CGFloat
    let edge: Edge

    private var anchor: UnitPoint {
        switch edge {
        case .left: return .leading
        case .right: return .trailing
        case .top: return .top
        case .bottom: return .bottom
        }
    }

    func body(content: Content) -> some View {
        content.scaleEffect(reduceMotion ? 1 : scale, anchor: anchor)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: scale)
    }
}

struct DockHoverTracking: ViewModifier {
    let grid: DockGrid
    @Binding var hovered: UUID?

    func body(content: Content) -> some View {
        content.onContinuousHover { phase in
            let next: UUID?
            switch phase {
            case .active(let point): next = grid.icon(at: point)
            case .ended: next = nil
            }
            if next != hovered { hovered = next }
        }
    }
}

struct DockRevealEffect: ViewModifier {
    let dock: DockConfiguration
    let size: CGSize
    let revealed: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        let animates = dock.animationStyle != .instant && !reduceMotion
        let hidden = DockMotion.hiddenOffset(edge: dock.edge, size: size)
        content.offset(x: !revealed && animates ? hidden.width : 0,
                       y: !revealed && animates ? hidden.height : 0)
            .opacity(!revealed && (!animates || dock.animationStyle == .slideAndFade) ? 0 : 1)
            .animation(animates ? .easeInOut(duration: dock.animationDuration) : nil, value: revealed)
    }
}

struct DockDivider: View {
    let verticalDock: Bool
    var thickness: CGFloat = 1

    var body: some View {
        if verticalDock {
            Capsule().fill(.primary.opacity(0.23)).frame(height: thickness).padding(.horizontal, 8)
                .accessibilityHidden(true)
        } else {
            Capsule().fill(.primary.opacity(0.23)).frame(width: thickness).padding(.vertical, 8)
                .accessibilityHidden(true)
        }
    }
}

func dividerThickness(_ item: DockItem) -> CGFloat {
    min(5, max(1, item.separatorThickness ?? 1))
}
