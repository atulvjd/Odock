import SwiftUI
import AppKit

extension DockStore {
    func insertDropped(_ urls: [URL], into dockID: UUID, before itemID: UUID? = nil) {
        guard let index = docks.firstIndex(where: { $0.id == dockID }) else { return }
        var updated = docks
        var items = updated[index].items
        var insertion = itemID.flatMap { id in items.firstIndex { $0.id == id } } ?? items.count
        for url in urls {
            if url.scheme == "odock-item" {
                if let profile = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "profile" })?.value,
                   profile != activeProfileID?.uuidString { continue }
                guard let id = UUID(uuidString: url.lastPathComponent), itemID != id,
                      let sourceDock = updated.firstIndex(where: { $0.items.contains { $0.id == id } }) else { continue }
                if sourceDock == index {
                    guard let source = items.firstIndex(where: { $0.id == id }) else { continue }
                    let moving = items.remove(at: source)
                    if source < insertion { insertion -= 1 }
                    items.insert(moving, at: insertion)
                } else {
                    guard let source = updated[sourceDock].items.firstIndex(where: { $0.id == id }),
                          !items.contains(where: { $0.id == id }) else { continue }
                    let moving = updated[sourceDock].items.remove(at: source)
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

    func resizeWidget(_ itemID: UUID, dockID: UUID, columns: Int, rows: Int) {
        guard let dock = docks.firstIndex(where: { $0.id == dockID }),
              let item = docks[dock].items.firstIndex(where: { $0.id == itemID && $0.kind == .widget }) else { return }
        var updated = docks[dock].items[item]
        updated.columnSpan = min(4, max(1, columns))
        updated.rowSpan = min(4, max(1, rows))
        docks[dock].items[item] = updated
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
