import AppKit
import SwiftUI

struct ModernDockPreview: View {
    let dock: DockConfiguration
    let displaySize: CGSize?
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewState private var pageIndex = 0
    @ViewState private var brightBackdrop = false
    @ViewState private var pointer: CGPoint?
    @ViewState private var hovered: UUID?
    @ViewState private var folder: UUID?
    @ViewState private var folderIDs: Set<UUID> = []
    @ViewState private var revealed = true
    @ViewState private var replay = 0
    @ViewState private var expanded = false

    private var availableSize: CGSize {
        let size = displaySize ?? CGSize(width: 1440, height: 900)
        return CGSize(width: max(1, size.width - 4), height: max(1, size.height - 4))
    }

    var body: some View {
        previewCard(expanded: false)
            .sheet(isPresented: $expanded) {
                previewCard(expanded: true)
                    .frame(width: min(780, (NSScreen.main?.visibleFrame.width ?? 1000) - 100))
                    .padding(16)
                    .background(DockTheme.canvas)
            }
    }

    private func previewCard(expanded: Bool) -> some View {
        let layout = DockPages(dock: dock, limit: availableSize)
        let index = min(pageIndex, layout.pages.count - 1)
        let page = layout.pages[index]
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Label("Dock preview", systemImage: "display").font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                Button {
                    folder = nil
                    hovered = nil
                    self.expanded.toggle()
                } label: {
                    Image(systemName: expanded ? "xmark" : "arrow.up.left.and.arrow.down.right")
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .help(expanded ? "Close preview" : "Expand preview")
                .accessibilityLabel(expanded ? "Close preview" : "Expand preview")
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
                let rendered = CGSize(width: width * scale, height: height * scale)
                let movement = previewOffset(stage: stage.size, rendered: rendered)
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
                .frame(width: rendered.width, height: rendered.height)
                .modifier(DockRevealEffect(dock: dock, size: CGSize(width: rendered.width + 10, height: rendered.height + 10),
                                           revealed: revealed, reduceMotion: reduceMotion))
                .offset(x: dock.edge.vertical ? 0 : movement, y: dock.edge.vertical ? -movement : 0)
                .allowsHitTesting(revealed)
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: edgeAlignment)
            }
            .frame(height: expanded ? max(220, min(820, (NSScreen.main?.visibleFrame.height ?? 800) - 270)) : (dock.edge.vertical ? 310 : 200))
            .background {
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(colors: brightBackdrop
                        ? [Color(red: 0.90, green: 0.91, blue: 0.93), Color(red: 0.67, green: 0.72, blue: 0.81)]
                        : [Color(red: 0.23, green: 0.26, blue: 0.32), Color(red: 0.11, green: 0.12, blue: 0.15)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.12)).allowsHitTesting(false))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            HStack {
                Text(page.dock.items.first { $0.id == hovered }?.name ?? "\(dock.edge.title) edge")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 2)
                if layout.pages.count > 1 {
                    DockPageControls(selection: index, count: layout.pages.count) {
                        folder = nil
                        hovered = nil
                        pageIndex = $0
                    }
                }
            }
            Button {
                folder = nil
                hovered = nil
                var reset = Transaction(animation: nil)
                reset.disablesAnimations = true
                withTransaction(reset) { revealed = false }
                replay += 1
            } label: {
                Label("Try reveal", systemImage: "play")
            }.buttonStyle(StudioButtonStyle())
        }
        .modifier(StudioCard(padding: 14))
        .onChange(of: dock.id) { _, _ in pageIndex = 0; folder = nil; hovered = nil; replay = 0; revealed = true }
        .onChange(of: layout.pages.count) { _, count in pageIndex = min(pageIndex, count - 1) }
        .onChange(of: self.expanded) { _, _ in hovered = nil; folder = nil }
        .task(id: dock.items) {
            folderIDs = Set(dock.items.filter { item in
                item.kind == .smartFolder || (item.kind == .file && FolderBrowser.browsable(URL(fileURLWithPath: item.target)))
            }.map(\.id))
        }
        .task(id: replay) {
            guard replay > 0 else { return }
            let delay = dock.automaticallyHides ? dock.revealDelay : 0
            do { try await Task.sleep(for: .seconds(max(0.06, delay))) }
            catch { return }
            revealed = true
        }
    }

    private func previewOffset(stage: CGSize, rendered: CGSize) -> CGFloat {
        guard !dock.autoArrange else { return 0 }
        let vertical = dock.edge.vertical
        let previewLength = vertical ? stage.height : stage.width
        let coverage = vertical ? rendered.height : rendered.width
        let extent = max(0, (previewLength - coverage - 20) / 2)
        let normalized = dock.offset * previewLength / max(1, vertical ? availableSize.height : availableSize.width)
        return min(extent, max(-extent, normalized))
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
        let positions = grid.stripPositions(hovered: reduceMotion ? nil : hovered,
                                            amount: dock.magnification, neighbors: dock.magnificationNeighbors, pointer: pointer)
        return ZStack(alignment: .topLeading) {
            ForEach(page.dock.items) { item in
                if let placement = grid.placements.first(where: { $0.id == item.id }) {
                    let box = grid.frame(for: placement)
                    let shift = positions[item.id]?.offset ?? .zero
                    let scale = positions[item.id]?.scale ?? grid.magnification(for: placement, hovered: hovered,
                                                   amount: dock.magnification, neighbors: dock.magnificationNeighbors)
                    preview(item, scale: scale, dock: page.dock)
                        .frame(width: box.width, height: box.height)
                        .contentShape(Rectangle())
                        .offset(shift)
                        .animation(reduceMotion ? nil : .smooth(duration: 0.18), value: shift)
                        .offset(x: box.minX, y: box.minY)
                        .zIndex(hovered == item.id ? 2 : scale > 1 ? 1 : 0)
                }
            }
        }
        .frame(width: grid.contentSize.width, height: grid.contentSize.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .modifier(DockHoverTracking(grid: grid, hovered: $hovered, pointer: dock.fitSingleStrip == true ? $pointer : nil))
        .padding(grid.surfacePadding)
    }

    @ViewBuilder private func preview(_ item: DockItem, scale: CGFloat, dock: DockConfiguration) -> some View {
        if item.kind == .spacer { Color.clear }
        else if item.isPlainDivider {
            DockDivider(verticalDock: dock.edge.vertical, thickness: dividerThickness(item))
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
        } else if folderIDs.contains(item.id) {
            Button {
                folder = folder == item.id ? nil : item.id
            } label: {
                DockIconFace(item: item, dock: dock, hovered: hovered == item.id, scale: scale, selected: folder == item.id)
            }
            .buttonStyle(DockPressStyle())
            .help("Preview \(item.name)")
            .accessibilityLabel("Preview \(item.name)")
            .background {
                DockAnchoredPopover(isPresented: Binding(get: { folder == item.id },
                    set: { if !$0 && folder == item.id { folder = nil } }),
                    edge: dock.edge, estimatedSize: CGSize(width: 185, height: 145)) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(item.name).font(.headline)
                        Text("Sample contents").font(.caption).foregroundStyle(.secondary)
                        Label("Documents", systemImage: "folder")
                        Label("Example file", systemImage: "doc")
                    }.padding(14).frame(width: 185, alignment: .leading)
                }
            }
        } else {
            DockIconFace(item: item, dock: dock, hovered: hovered == item.id, scale: scale).help(item.name)
        }
    }
}
