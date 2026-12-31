import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SmartFolderEditor: View {
    @Binding var item: DockItem

    var body: some View {
        Picker("Show", selection: Binding(get: { item.smartFolderMode ?? .downloads }, set: { item.smartFolderMode = $0 })) {
            ForEach(SmartFolderMode.allCases, id: \.self) { mode in Text(mode.title).tag(mode) }
        }
        if item.smartFolderMode != nil && item.smartFolderMode != .downloads {
            HStack {
                Text(item.target.isEmpty ? "Choose a folder" : item.target).lineLimit(1).truncationMode(.middle)
                Spacer()
                Button("Choose Folder…") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    if panel.runModal() == .OK { item.target = panel.url?.path ?? "" }
                }
            }
        }
        if item.smartFolderMode == .filter {
            TextField("Filename contains (e.g. report or .pdf)", text: Binding(get: { item.smartFolderFilter ?? "" }, set: { item.smartFolderFilter = $0 }))
        }
        Text("Shows up to 30 files, newest first.").font(.caption).foregroundStyle(.secondary)
    }
}

struct SmartFolderBrowser: View {
    let item: DockItem
    @ViewState private var files: [URL] = []
    @ViewState private var error: String?
    @ViewState private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                StudioIcon(symbol: "folder.badge.gearshape", selected: true)
                Text(item.name).font(.headline)
                Spacer()
                Button { Task { await reload() } } label: { Image(systemName: "arrow.clockwise") }.help("Refresh")
            }
            if let error { Text(error).font(.caption) }
            else if !loaded { ProgressView().controlSize(.small) }
            else if files.isEmpty { Text("No matching files").foregroundStyle(.secondary) }
            else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(files, id: \.self) { url in
                            HStack {
                                Button(url.lastPathComponent) {
                                    if NSWorkspace.shared.open(url) { DockExtras.shared.remember(DockItem(name:url.lastPathComponent,kind:.file,target:url.path)) } else { error = "Could not open \(url.lastPathComponent)." }
                                }.buttonStyle(.plain).modifier(FilePreview(path:url.path)).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: {
                                    Image(systemName: "folder")
                                }.help("Reveal in Finder").accessibilityLabel("Reveal \(url.lastPathComponent) in Finder")
                            }
                        }
                    }
                }.frame(maxHeight: 300)
            }
        }.padding(14).frame(width: 340)
        .background(DockTheme.canvas)
        .tint(DockTheme.accent)
        .preferredColorScheme(.dark)
        .task { await reload() }
    }

    private func reload() async {
        let item = item
        do {
            let matches = try await Task.detached(priority: .userInitiated) { try Self.matches(item) }.value
            guard !Task.isCancelled else { return }
            files = matches
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        loaded = true
    }

    nonisolated private static func matches(_ item: DockItem) throws -> [URL] {
        let manager = FileManager.default
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .contentModificationDateKey, .addedToDirectoryDateKey, .contentTypeKey]
        let mode = item.smartFolderMode ?? .downloads
        let directory: URL
        switch mode {
        case .downloads: directory = try manager.url(for: .downloadsDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        case .screenshots:
            directory = item.target.isEmpty ? try manager.url(for: .desktopDirectory, in: .userDomainMask, appropriateFor: nil, create: false) : URL(fileURLWithPath: item.target)
        case .filter: directory = URL(fileURLWithPath: item.target)
        }
        let filter = (item.smartFolderFilter ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let entries = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
        let matches: [(URL, Date)] = entries.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else { return nil }
            switch mode {
            case .downloads: break
            case .filter:
                guard url.lastPathComponent.localizedCaseInsensitiveContains(filter) else { return nil }
            case .screenshots:
                guard values.contentType?.conforms(to: .image) == true else { return nil }
                let name = url.lastPathComponent.lowercased()
                guard name.contains("screenshot") || name.contains("screen shot") || name.hasPrefix("screencapture") else { return nil }
            }
            return (url, values.addedToDirectoryDate ?? values.contentModificationDate ?? .distantPast)
        }
        return matches.sorted { $0.1 == $1.1 ? $0.0.path < $1.0.path : $0.1 > $1.1 }.prefix(30).map(\.0)
    }
}
