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
    @ViewState private var systemAccent = NSColor.controlAccentColor
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: dock.cornerRadius, style: .continuous) }
    var body: some View {
        if #available(macOS 26.0, *), Self.isLiquidGlass(dock.dockStyle) {
            Color.clear
                .glassEffect(glass, in: shape)
                .opacity(dock.backgroundOpacity)
                .onReceive(NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification)) { _ in
                    systemAccent = NSColor.controlAccentColor
                }
        } else {
            classicSurface
                .overlay(shape.fill(DockAppearance.accent(dock.accentName).opacity(dock.dockStyle == "solid" ? 0.12 : 0.06)))
                .overlay(shape.stroke(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.05), DockAppearance.accent(dock.accentName).opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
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
        if dock.dockStyle == "solid" {
            shape.fill(Color(white: 0.10))
        } else if dock.dockStyle == "midnight" {
            shape.fill(LinearGradient(colors: [Color(red: 0.09, green: 0.10, blue: 0.20), .black], startPoint: .topLeading, endPoint: .bottomTrailing))
        } else {
            shape.fill(.ultraThinMaterial)
        }
    }
}
