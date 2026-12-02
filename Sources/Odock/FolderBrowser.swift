import AppKit
import SwiftUI

struct FolderBrowser: View {
    @ViewState private var directory: URL
    @ViewState private var entries: [URL] = []
    @ViewState private var failure: String?
    init(path: String) { _directory = ViewState(initialValue: URL(fileURLWithPath: path)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { directory.deleteLastPathComponent() } label: { Image(systemName: "arrow.up") }
                    .disabled(directory.path == "/").help("Parent folder")
                Text(directory.lastPathComponent.isEmpty ? "/" : directory.lastPathComponent).font(.headline).lineLimit(1)
                Spacer()
                Button("Open in Finder") { NSWorkspace.shared.open(directory) }
            }
            Divider()
            if let failure { Text(failure).foregroundStyle(.secondary).padding() }
            else if entries.isEmpty { Text("This folder is empty").foregroundStyle(.secondary).padding() }
            else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(entries, id: \.path) { url in
                            Button {
                                if Self.browsable(url) { directory = url }
                                else if !NSWorkspace.shared.open(url) { failure = "Could not open \(url.lastPathComponent)." }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 26, height: 26)
                                    Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                    if Self.browsable(url) { Image(systemName: "chevron.right").foregroundStyle(.secondary) }
                                }.padding(8).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }.frame(maxHeight: 400)
            }
        }.padding(16).frame(width: 340).background(DockTheme.panel)
        .preferredColorScheme(.dark)
        .task(id: directory) {
            do {
                entries = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles])
                    .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
                failure = nil
            } catch { entries = []; failure = error.localizedDescription }
        }
    }

    static func browsable(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]) else { return false }
        return values.isDirectory == true && values.isPackage != true
    }
}
