import AppKit
import SwiftUI

enum DockAppearance {
    static func accent(_ name: String) -> Color {
        switch name {
        case "blue": return .blue
        case "cyan": return .cyan
        case "green": return .green
        case "orange": return .orange
        case "pink": return .pink
        case "white": return .white
        default: return Color(red: 0.64, green: 0.60, blue: 0.96)
        }
    }
}

struct DockSurface: View {
    let dock: DockConfiguration
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ViewState private var systemAccent = NSColor.controlAccentColor
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: dock.cornerRadius, style: .continuous) }
    var body: some View {
        if #available(macOS 26.0, *), Self.isLiquidGlass(dock.dockStyle), !reduceTransparency {
            Color.clear
                .glassEffect(glass, in: shape)
                .opacity(dock.backgroundOpacity)
                .onReceive(NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification)) { _ in
                    systemAccent = NSColor.controlAccentColor
                }
        } else {
            classicSurface
                .overlay(shape.fill(DockAppearance.accent(dock.accentName).opacity(dock.dockStyle == "solid" ? 0.04 : 0.02)))
                .overlay(shape.strokeBorder(.white.opacity(0.16), lineWidth: 1))
                .opacity(dock.backgroundOpacity)
        }
    }

    static func isLiquidGlass(_ style: String) -> Bool {
        style == "liquidGlass" || style == "liquidGlassClear"
    }

    @available(macOS 26.0, *)
    private var glass: Glass {
        let material: Glass = dock.dockStyle == "liquidGlassClear" ? .clear : .regular
        let tint = dock.liquidGlassUsesSystemAccent ? Color(nsColor: systemAccent).opacity(0.35) : nil
        return material.tint(tint).interactive()
    }

    @ViewBuilder private var classicSurface: some View {
        if reduceTransparency || dock.dockStyle == "solid" {
            shape.fill(Color(white: 0.10))
        } else if dock.dockStyle == "midnight" {
            shape.fill(LinearGradient(colors: [Color(white: 0.14), Color(white: 0.075)], startPoint: .topLeading, endPoint: .bottomTrailing))
        } else {
            shape.fill(.ultraThinMaterial)
        }
    }
}
