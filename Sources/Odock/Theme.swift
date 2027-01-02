import SwiftUI

enum DockTheme {
    static let accent = Color(red: 0.59, green: 0.80, blue: 1.0)
    static let canvas = Color(red: 0.066, green: 0.074, blue: 0.092)
    static let sidebar = Color(red: 0.091, green: 0.101, blue: 0.126)
    static let panel = Color(red: 0.119, green: 0.133, blue: 0.162)
    static let raised = Color(red: 0.166, green: 0.182, blue: 0.218)
    static let border = Color.white.opacity(0.065)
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
            .font(.system(size: size * 0.46, weight: .medium))
            .foregroundStyle(selected ? DockTheme.accent : Color.secondary)
            .frame(width: size, height: size)
            .background(selected ? DockTheme.accent.opacity(0.08) : .white.opacity(0.035),
                        in: RoundedRectangle(cornerRadius: size * 0.27))
            .accessibilityHidden(true)
    }
}

struct StudioSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    init(value: Binding<Double>, in range: ClosedRange<Double>, step: Double) {
        _value = value
        self.range = range
        self.step = step
    }

    var body: some View {
        Slider(value: Binding(get: { value }, set: { proposed in
            let ticks = ((proposed - range.lowerBound) / step).rounded()
            let snapped = range.lowerBound + ticks * step
            update(snapped)
        }), in: range)
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
            let increase = press.key == .rightArrow || press.key == .upArrow
            update(value + (increase ? step : -step))
            return .handled
        }
        .accessibilityAdjustableAction { direction in
            update(value + (direction == .increment ? step : -step))
        }
    }

    private func update(_ proposed: Double) {
        let bounded = min(range.upperBound, max(range.lowerBound, proposed))
        if value != bounded { value = bounded }
    }
}

struct StudioRowHighlight: ViewModifier {
    @ViewState private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.contentShape(Rectangle())
            .background(Color.primary.opacity(hovered ? 0.055 : 0), in: RoundedRectangle(cornerRadius: 9))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovered)
            .onHover { hovered = $0 }
    }
}

struct StudioButtonStyle: ButtonStyle {
    var emphasized = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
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
            .modifier(DockHoverScale(scale: scale, edge: dock.edge, size: dock.iconSize, inset: dock.surfacePadding ?? 10))
            .frame(width: dock.iconSize + 4, height: dock.iconSize + 4)
            .background {
                let shape = RoundedRectangle(cornerRadius: min(14, dock.iconSize / 4))
                if selected {
                    shape.fill(DockAppearance.accent(dock.accentName).opacity(0.25))
                        .overlay(shape.strokeBorder(DockAppearance.accent(dock.accentName).opacity(0.8)))
                } else if hovered && dock.hoverHighlight == true {
                    let intensity = dock.hoverHighlightStrength ?? 0.09
                    shape.fill(LinearGradient(colors: [.white.opacity(intensity * 1.45), .white.opacity(intensity * 0.35)], startPoint: .top, endPoint: .bottom))
                        .overlay(shape.strokeBorder(.primary.opacity(intensity)))
                }
            }
            .contentShape(Rectangle())
    }
}

struct DockHoverScale: ViewModifier {
    @AppStorage("extra.physics") var physics = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let scale: CGFloat
    let edge: Edge
    let size: CGFloat
    let inset: CGFloat

    private var anchor: UnitPoint {
        // Grow toward the desktop until the panel margin runs out, then use both sides.
        let share = min(1, max(0.5, (inset + 8) / max(1, size * (scale - 1))))
        switch edge {
        case .left: return UnitPoint(x: 1 - share, y: 0.5)
        case .right: return UnitPoint(x: share, y: 0.5)
        case .top: return UnitPoint(x: 0.5, y: 1 - share)
        case .bottom: return UnitPoint(x: 0.5, y: share)
        }
    }

    func body(content: Content) -> some View {
        content.scaleEffect(reduceMotion ? 1 : min(scale, 1 + 2 * (inset + 8) / max(size, 1)), anchor: anchor)
            .shadow(color: .black.opacity(scale > 1 && !reduceMotion ? 0.24 : 0), radius: 4, y: 2)
            .animation(reduceMotion ? nil : (physics ? .interactiveSpring(response:0.22,dampingFraction:0.79) : .smooth(duration:0.18)), value: scale)
    }
}

struct DockHoverTracking: ViewModifier {
    let grid: DockGrid
    @Binding var hovered: UUID?
    var pointer: Binding<CGPoint?>? = nil

    func body(content: Content) -> some View {
        content.onContinuousHover { phase in
            let next: UUID?
            switch phase {
            case .active(let point): next = grid.icon(at: point); if next != nil { pointer?.wrappedValue = point }
            case .ended: next = nil; pointer?.wrappedValue = nil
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
