import AppKit
import SwiftUI

struct ModernDockPreview: View {
    let dock: DockConfiguration
    @Environment(\.colorScheme) private var systemColorScheme

    @ViewState private var pageIndex = 0
    @ViewState private var brightBackdrop = false

    private var displaySize: CGSize {
        let screens = NSScreen.screens
        let screen = screens.indices.contains(dock.screenIndex) ? screens[dock.screenIndex] : NSScreen.main
        let size = screen?.visibleFrame.size ?? CGSize(width: 1440, height: 900)
        return CGSize(width: max(1, size.width - 4), height: max(1, size.height - 4))
    }

    var body: some View {
        let layout = DockPages(dock: dock, limit: displaySize)
        let index = min(pageIndex, layout.pages.count - 1)
        let page = layout.pages[index]
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Label("Dock preview", systemImage: "display").font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                Button {
                    brightBackdrop.toggle()
                } label: {
                    Image(systemName: brightBackdrop ? "sun.max.fill" : "moon.fill")
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .help(brightBackdrop ? "Use a dark backdrop" : "Use a light backdrop")
                .accessibilityLabel(brightBackdrop ? "Use a dark backdrop" : "Use a light backdrop")
            }

            GeometryReader { stage in
                let width = max(1, layout.size.width - 12)
                let height = max(1, layout.size.height - 12)
                let scale = max(0, min(1, (stage.size.width - 20) / width, (stage.size.height - 20) / height))
                VStack(spacing: 0) {
                    tiles(page)
                    if layout.pages.count > 1 {
                        Spacer(minLength: 0)
                        Rectangle().fill(.primary.opacity(0.12)).frame(height: 1).padding(.horizontal, 9)
                        Text("\(index + 1)/\(layout.pages.count)")
                            .font(.caption2.monospacedDigit())
                            .frame(height: DockPages.navigationHeight - 1)
                    }
                }
                .frame(width: width, height: height, alignment: .top)
                .background(DockSurface(dock: dock))
                .environment(\.colorScheme, DockAppearance.colorScheme(for: dock, system: systemColorScheme))
                .scaleEffect(scale)
                .frame(width: width * scale, height: height * scale)
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: edgeAlignment)
            }
            .frame(height: 236)
            .background {
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(colors: brightBackdrop
                        ? [Color(red: 0.85, green: 0.92, blue: 0.86), Color(red: 0.59, green: 0.72, blue: 0.84)]
                        : [Color(red: 0.11, green: 0.26, blue: 0.25), Color(red: 0.09, green: 0.12, blue: 0.21)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.12)).allowsHitTesting(false))
            .accessibilityHidden(true)
            HStack {
                Text("\(dock.edge.title) edge").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 2)
                if layout.pages.count > 1 {
                    DockPageControls(selection: index, count: layout.pages.count) { pageIndex = $0 }
                }
            }
        }
        .modifier(StudioCard(padding: 14))
        .onChange(of: dock.id) { _, _ in pageIndex = 0 }
        .onChange(of: layout.pages.count) { _, count in pageIndex = min(pageIndex, count - 1) }
    }

    private var edgeAlignment: Alignment {
        switch dock.edge {
        case .left: return .leading
        case .right: return .trailing
        case .top: return .top
        case .bottom: return .bottom
        }
    }

    private func tiles(_ page: DockPages.Page) -> some View {
        let grid = page.grid
        return ZStack(alignment: .topLeading) {
            ForEach(page.dock.items) { item in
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
