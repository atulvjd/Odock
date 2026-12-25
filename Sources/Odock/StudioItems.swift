import SwiftUI
import AppKit

struct StudioItemCell: View {
    @ObservedObject var store: DockStore
    let dockID: UUID
    let item: DockItem
    let grid: Bool
    let edit: () -> Void
    @ViewState private var hovered = false
    @ViewState private var targeted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var title: String { item.name.isEmpty ? item.kind.title : item.name }
    private var subtitle: String {
        if item.kind == .shortcut { return item.keyLabel }
        if item.kind == .website { return URL(string: item.target)?.host ?? item.kind.title }
        if item.kind == .widget { return "Widget · \(item.columnSpan ?? 1) × \(item.rowSpan ?? 1)" }
        return item.kind.title
    }
    private var index: Int? {
        store.docks.first(where: { $0.id == dockID })?.items.firstIndex { $0.id == item.id }
    }

    var body: some View {
        Group {
            if grid {
                Button(action: edit) {
                    VStack(spacing: 7) {
                        icon.frame(height: 51)
                        Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    }
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity).frame(height: 112)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) {
                    HStack {
                        favorite
                        Spacer()
                        actions
                    }.padding(5)
                }
            } else {
                HStack(spacing: 10) {
                    Button(action: edit) {
                        HStack(spacing: 12) {
                            icon.frame(width: 38)
                            Text(title).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(subtitle).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    favorite
                    actions
                }.padding(.horizontal, 10).frame(height: 52)
            }
        }
        .background {
            let shape = RoundedRectangle(cornerRadius: grid ? 16 : 10, style: .continuous)
            shape.fill(grid ? DockTheme.panel : .clear)
                .overlay(shape.fill(.white.opacity(hovered ? 0.055 : 0)))
                .overlay(shape.strokeBorder(targeted ? DockTheme.accent : grid ? DockTheme.border : .clear, lineWidth: targeted ? 2 : 1))
        }
        .overlay(alignment: .leading) {
            if targeted { Capsule().fill(DockTheme.accent).frame(width: 3).padding(.vertical, 10) }
        }
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
        .contextMenu { commands }
        .help("\(title) · Click to edit, drag to move")
        .draggable(URL(string: "odock-item://move/\(item.id.uuidString)?profile=\(store.activeProfileID?.uuidString ?? "")")!)
        .dropDestination(for: URL.self) { urls, _ in
            store.insertDropped(urls, into: dockID, before: item.id)
            return !urls.isEmpty
        } isTargeted: { targeted = $0 }
    }

    @ViewBuilder private var icon: some View {
        if item.isPlainDivider {
            Capsule().fill(.secondary.opacity(0.6)).frame(width: grid ? 46 : 28, height: 2)
        } else {
            ItemIcon(item: item, size: grid ? 44 : 32)
                .shadow(color: .black.opacity(0.22), radius: 3, y: 2)
                .scaleEffect(grid && hovered && !reduceMotion ? 1.06 : 1)
        }
    }

    @ViewBuilder private var favorite: some View {
        if item.kind != .separator && item.kind != .spacer {
            Button { store.toggleFavorite(item.id, in: dockID) } label: {
                Image(systemName: item.favorite == true ? "star.fill" : "star")
                    .font(.system(size: 11)).frame(width: 23, height: 23)
                    .foregroundStyle(item.favorite == true ? Color.yellow : Color.secondary)
            }.buttonStyle(.plain)
                .help(item.favorite == true ? "Unpin favorite" : "Pin as favorite")
                .accessibilityLabel(item.favorite == true ? "Unpin favorite" : "Pin as favorite")
                .opacity(item.favorite == true || hovered ? 1 : 0.42)
        }
    }

    private var actions: some View {
        Menu { commands } label: {
            Image(systemName: "ellipsis").frame(width: 24, height: 23)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Item actions")
    }

    @ViewBuilder private var commands: some View {
        Button("Edit…", action: edit)
        if [.application, .website, .file].contains(item.kind) {
            Button("Open") { store.run(item) }
        }
        DockItemActions(store: store, dockID: dockID, item: item, inStudio: true)
        Divider()
        Button("Duplicate") { change { items, i in
            var copy = items[i]
            copy.id = UUID()
            copy.automaticItem = nil
            if !copy.name.isEmpty { copy.name += " copy" }
            items.insert(copy, at: i + 1)
        } }
        Button("Move earlier") { change { items, i in if i > 0 { items.swapAt(i, i - 1) } } }
            .disabled(index == 0)
        Button("Move later") { change { items, i in if i + 1 < items.count { items.swapAt(i, i + 1) } } }
            .disabled(store.docks.first(where: { $0.id == dockID })?.items.last?.id == item.id)
        Divider()
        Button("Remove item", role: .destructive) { change { items, i in items.remove(at: i) } }
    }

    private func change(_ action: (inout [DockItem], Int) -> Void) {
        guard let i = index, let d = store.docks.firstIndex(where: { $0.id == dockID }) else { return }
        var items = store.docks[d].items
        action(&items, i)
        store.docks[d].items = items
    }
}
