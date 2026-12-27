import SwiftUI
import AppKit

enum DockDocumentDrop {
    static func accepts(_ files: [URL], on item: DockItem) -> Bool {
        guard item.kind == .application, !files.isEmpty else { return false }
        return files.allSatisfy { url in
            guard url.isFileURL, url.pathExtension.lowercased() != "app",
                  let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return false }
            return values.isRegularFile == true && values.isSymbolicLink != true
        }
    }
}

extension DockStore {
    @discardableResult
    func openDocuments(_ files: [URL], using item: DockItem) -> Bool {
        guard DockDocumentDrop.accepts(files, on: item) else { return false }
        let app = URL(fileURLWithPath: item.target)
        NSWorkspace.shared.open(files, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) {
            [weak self] _, failure in
            if let failure {
                Task { @MainActor in self?.error = "Could not open with \(item.name). \(failure.localizedDescription)" }
            }
        }
        return true
    }


    func insertDropped(_ urls: [URL], into dockID: UUID, before itemID: UUID? = nil) {
        guard let index = docks.firstIndex(where: { $0.id == dockID }) else { return }
        guard !docks[index].isMirror else {
            error = "This dock follows macOS. Stop syncing to edit its items."
            return
        }
        var updated = docks
        var items = updated[index].items
        var insertion = itemID.flatMap { id in items.firstIndex { $0.id == id } } ?? items.count
        for url in urls {
            if url.scheme == "odock-item" {
                if let profile = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "profile" })?.value,
                   profile != activeProfileID?.uuidString { continue }
                guard let id = UUID(uuidString: url.lastPathComponent), itemID != id,
                      let sourceDock = updated.firstIndex(where: { $0.items.contains { $0.id == id } }) else { continue }
                guard !updated[sourceDock].isMirror else { continue }
                if sourceDock == index {
                    guard let source = items.firstIndex(where: { $0.id == id }) else { continue }
                    let moving = items.remove(at: source)
                    if source < insertion { insertion -= 1 }
                    items.insert(moving, at: insertion)
                } else {
                    guard let source = updated[sourceDock].items.firstIndex(where: { $0.id == id }),
                          !items.contains(where: { $0.id == id }) else { continue }
                    var moving = updated[sourceDock].items.remove(at: source)
                    moving.automaticItem = nil
                    items.insert(moving, at: insertion)
                }
                insertion += 1
            } else {
                let kind: ActionKind
                let target: String
                let name: String
                if url.isFileURL {
                    guard FileManager.default.fileExists(atPath: url.path) else { continue }
                    kind = url.pathExtension.lowercased() == "app" ? .application : .file
                    target = url.path
                    name = kind == .application ? url.deletingPathExtension().lastPathComponent : url.lastPathComponent
                } else {
                    guard ["https", "http"].contains(url.scheme?.lowercased() ?? ""), let host = url.host else { continue }
                    kind = .website; target = url.absoluteString; name = host
                }
                guard !items.contains(where: { $0.kind == kind && $0.target == target }) else { continue }
                items.insert(DockItem(name: name, kind: kind, target: target), at: insertion)
                insertion += 1
            }
            updated[index].items = items
        }
        if updated != docks { docks = updated }
        draggingItemID = nil
    }

    func toggleFavorite(_ id: UUID, in dockID: UUID) {
        guard let dock = docks.firstIndex(where: { $0.id == dockID }),
              let index = docks[dock].items.firstIndex(where: { $0.id == id }) else { return }
        let favorite = docks[dock].items[index].favorite == true
        docks[dock].items[index].favorite = favorite ? nil : true
    }

    func moveItem(_ id: UUID, from source: UUID, to destination: UUID) {
        guard source != destination,
              let from = docks.firstIndex(where: { $0.id == source }),
              let to = docks.firstIndex(where: { $0.id == destination }),
              let index = docks[from].items.firstIndex(where: { $0.id == id }),
              !docks[from].isMirror, !docks[to].isMirror,
              !docks[to].items.contains(where: { $0.id == id }) else { return }
        var updated = docks
        var item = updated[from].items.remove(at: index)
        item.automaticItem = nil
        updated[to].items.append(item)
        docks = updated
    }

    func resizeWidget(_ itemID: UUID, dockID: UUID, columns: Int, rows: Int) {
        guard let dock = docks.firstIndex(where: { $0.id == dockID }),
              let item = docks[dock].items.firstIndex(where: { $0.id == itemID && $0.kind == .widget }) else { return }
        var updated = docks[dock].items[item]
        updated.columnSpan = min(4, max(1, columns))
        updated.rowSpan = min(4, max(1, rows))
        docks[dock].items[item] = updated
    }
}

struct DockItemActions: View {
    let store: DockStore
    let dockID: UUID
    let item: DockItem
    var inStudio = false

    var body: some View {
        if item.kind == .application {
            Button("Open files with \(item.name)…") {
                let panel = NSOpenPanel()
                panel.allowsMultipleSelection = true
                panel.prompt = "Open with \(item.name)"
                NSApp.activate(ignoringOtherApps: true)
                if panel.runModal() == .OK && !store.openDocuments(panel.urls, using: item) {
                    store.error = "Select regular documents to open with \(item.name)."
                }
            }
        }
        if item.kind == .application || item.kind == .file {
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.target)])
            }
        }
        if [.website, .file, .application].contains(item.kind) {
            Button(item.kind == .website ? "Copy Link" : "Copy Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.target, forType: .string)
            }
        }
        if let dock = store.docks.first(where: { $0.id == dockID }), !dock.isMirror {
            if dock.items.contains(where: { $0.id == item.id }) {
                if !inStudio, let edit = store.editInStudio {
                    Button("Edit in Studio…") { edit(dockID, item) }
                }
                if item.kind != .separator && item.kind != .spacer {
                    Button(item.favorite == true ? "Remove from Favorites" : "Add to Favorites") {
                        store.toggleFavorite(item.id, in: dockID)
                    }
                }
                if store.docks.contains(where: { $0.id != dockID && !$0.isMirror }) {
                    Menu("Move to Dock") {
                        ForEach(store.docks.filter { $0.id != dockID && !$0.isMirror }) { other in
                            Button(other.name) { store.moveItem(item.id, from: dockID, to: other.id) }
                        }
                    }
                }
            } else if item.kind == .application {
                Button("Keep in Dock") {
                    store.insertDropped([URL(fileURLWithPath: item.target)], into: dockID)
                }
            }
        }
    }
}

struct WidgetResizeHandle: View {
    let columns: Int
    let rows: Int
    let unit: CGFloat
    let commit: (Int, Int) -> Void
    @ViewState private var translation: CGSize = .zero
    var body: some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .font(.system(size: 10, weight: .bold)).padding(5)
            .background(.purple, in: RoundedRectangle(cornerRadius: 5))
            .offset(translation)
            .gesture(DragGesture(minimumDistance: 2)
                .onChanged { translation = $0.translation }
                .onEnded { value in
                    translation = .zero
                    commit(columns + Int((value.translation.width / unit).rounded()), rows + Int((value.translation.height / unit).rounded()))
                })
            .help("Drag to resize this widget in grid cells")
            .accessibilityLabel("Resize widget")
    }
}
