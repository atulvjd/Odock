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

extension DockAppearance {
    static func colorScheme(for dock: DockConfiguration, system: ColorScheme) -> ColorScheme {
        switch dock.colorMode {
        case "light": return .light
        case "dark": return .dark
        case "system": return system
        default:
            if #available(macOS 26.0, *), DockSurface.isLiquidGlass(dock.dockStyle) { return system }
            return .dark
        }
    }
}

struct DockSurface: View {
    let dock: DockConfiguration
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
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
                .overlay {
                    if contrast == .increased {
                        shape.strokeBorder(.primary.opacity(0.45), lineWidth: 1)
                    } else if dock.dockStyle != "prism" || reduceTransparency {
                        shape.strokeBorder(LinearGradient(
                            colors: [.primary.opacity(0.16), .primary.opacity(0.055)],
                            startPoint: .top, endPoint: .bottom
                        ), lineWidth: 1)
                    }
                }
                .opacity(reduceTransparency ? 1 : dock.backgroundOpacity)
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
            shape.fill(Color(white: colorScheme == .dark ? 0.10 : 0.94))
        } else if dock.dockStyle == "prism" {
            let dark = colorScheme == .dark
            let accent = DockAppearance.accent(dock.accentName)
            shape.fill(dark ? .regularMaterial : .thickMaterial)
                .overlay {
                    shape.fill(LinearGradient(
                        colors: [accent.opacity(dark ? 0.16 : 0.12), .clear, .black.opacity(dark ? 0.27 : 0.03)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
                }
                .overlay {
                    shape.strokeBorder(LinearGradient(
                        colors: [.white.opacity(dark ? 0.24 : 0.55), .clear, accent.opacity(0.20)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ), lineWidth: 1)
                }
        } else if dock.dockStyle == "midnight" {
            shape.fill(LinearGradient(colors: colorScheme == .dark ? [Color(white: 0.14), Color(white: 0.075)] : [Color(white: 0.96), Color(white: 0.84)], startPoint: .topLeading, endPoint: .bottomTrailing))
        } else {
            shape.fill(.ultraThinMaterial)
        }
    }
}

enum DockFinish: String, CaseIterable, Identifiable {
    case prism = "Prism"
    case graphite = "Graphite"
    case frost = "Frost"
    case paper = "Paper"
    case studio = "Studio"

    var id: Self { self }
    var symbol: String {
        switch self {
        case .prism: return "diamond"
        case .graphite: return "moon"
        case .frost: return "circle.lefthalf.filled"
        case .paper: return "sun.max"
        case .studio: return "sparkles"
        }
    }

    var swatch: Color {
        switch self {
        case .prism: return Color(red: 0.35, green: 0.72, blue: 0.68)
        case .graphite: return Color(white: 0.37)
        case .frost: return Color(red: 0.64, green: 0.77, blue: 0.89)
        case .paper: return Color(red: 0.93, green: 0.89, blue: 0.81)
        case .studio: return Color(red: 0.60, green: 0.50, blue: 0.88)
        }
    }

    func apply(to dock: inout DockConfiguration) {
        dock.backgroundOpacity = 1
        dock.hoverHighlight = self != .frost
        dock.hoverHighlightStrength = 0.08
        dock.indicatorScale = 1
        dock.indicatorUsesAccent = self == .studio
        dock.controlTileOpacity = nil
        dock.liquidGlassUsesSystemAccent = false

        switch self {
        case .prism:
            dock.dockStyle = "prism"
            dock.colorMode = "system"
            dock.cornerRadius = 22
            dock.surfacePadding = 10
            dock.controlTileStyle = "soft"
            dock.indicatorStyle = "pill"
        case .graphite:
            dock.dockStyle = "midnight"
            dock.colorMode = "dark"
            dock.cornerRadius = 18
            dock.surfacePadding = 8
            dock.controlTileStyle = "soft"
            dock.indicatorStyle = "dot"
        case .frost:
            if #available(macOS 26.0, *) { dock.dockStyle = "liquidGlass" }
            else { dock.dockStyle = "glass" }
            dock.colorMode = "system"
            dock.cornerRadius = 24
            dock.surfacePadding = 10
            dock.controlTileStyle = "bare"
            dock.indicatorStyle = "pill"
        case .paper:
            dock.dockStyle = "solid"
            dock.colorMode = "light"
            dock.cornerRadius = 14
            dock.surfacePadding = 9
            dock.controlTileStyle = "outline"
            dock.indicatorStyle = "dot"
        case .studio:
            dock.dockStyle = "midnight"
            dock.colorMode = "dark"
            dock.cornerRadius = 22
            dock.surfacePadding = 12
            dock.controlTileStyle = "soft"
            dock.indicatorStyle = "line"
        }
    }
}
