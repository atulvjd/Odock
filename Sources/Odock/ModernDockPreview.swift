import SwiftUI

struct ModernDockPreview: View {
    let dock: DockConfiguration
    @Environment(\.colorScheme) private var systemColorScheme

    var body: some View {
        let grid = DockGrid(dock)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Dock preview", systemImage: "display")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(dock.edge.title) edge")
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            GeometryReader { stage in
                let width = grid.contentSize.width + 2 * grid.surfacePadding
                let height = grid.contentSize.height + 2 * grid.surfacePadding
                let scale = max(0, min(1, (stage.size.width - 20) / width, (stage.size.height - 20) / height))
                tiles(grid)
                    .frame(width: width, height: height)
                    .background(DockSurface(dock: dock))
                    .environment(\.colorScheme, previewColorScheme)
                    .scaleEffect(scale)
                    .frame(width: width * scale, height: height * scale)
                    .padding(10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: edgeAlignment)
            }
            .frame(height: 172)
            .background {
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(colors: [
                        Color(red: 0.14, green: 0.20, blue: 0.27),
                        Color(red: 0.19, green: 0.26, blue: 0.29),
                        Color(red: 0.14, green: 0.16, blue: 0.21)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.12)))
            .overlay {
                if dock.items.isEmpty {
                    Text("Add an item to preview this dock")
                        .font(.callout).foregroundStyle(.secondary).allowsHitTesting(false)
                }
            }
        }
        .padding(16)
        .background(DockTheme.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.09)))
    }

    private var previewColorScheme: ColorScheme {
        switch dock.colorMode {
        case "light": return .light
        case "dark": return .dark
        case "system": return systemColorScheme
        default:
            if #available(macOS 26.0, *), DockSurface.isLiquidGlass(dock.dockStyle) { return systemColorScheme }
            return .dark
        }
    }

    private var edgeAlignment: Alignment {
        switch dock.edge {
        case .left: return .leading
        case .right: return .trailing
        case .top: return .top
        case .bottom: return .bottom
        }
    }

    private func tiles(_ grid: DockGrid) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(dock.items) { item in
                if let placement = grid.placements.first(where: { $0.id == item.id }) {
                    preview(item)
                        .frame(width: CGFloat(placement.columns) * grid.unit - grid.gap,
                               height: CGFloat(placement.rows) * grid.unit - grid.gap)
                        .offset(x: CGFloat(placement.column) * grid.unit,
                                y: CGFloat(placement.row) * grid.unit)
                }
            }
        }
        .frame(width: grid.contentSize.width, height: grid.contentSize.height, alignment: .topLeading)
        .padding(grid.surfacePadding)
    }

    @ViewBuilder private func preview(_ item: DockItem) -> some View {
        if item.kind == .spacer { Color.clear }
        else if item.kind == .separator && item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            DockDivider(verticalDock: dock.edge.vertical)
        } else if item.kind == .separator {
            VStack(spacing: 4) {
                Capsule().fill(.secondary.opacity(0.55)).frame(height: 1)
                Text(item.name).font(.caption2.weight(.medium)).lineLimit(1)
            }.padding(.horizontal, 6)
        } else if item.kind == .widget {
            Label(item.name, systemImage: item.kind.symbol)
                .font(.caption.weight(.medium)).lineLimit(1).padding(6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        } else {
            ItemIcon(item: item, size: dock.iconSize).help(item.name)
        }
    }
}
