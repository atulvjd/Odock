import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct DockBackup: Codable {
    var version = 1
    var configuration: ProfileConfiguration
}

extension DockStore {
    func backupData() throws -> Data {
        var snapshot = profiles
        if let index = snapshot.firstIndex(where: { $0.id == activeProfileID }) { snapshot[index].docks = docks }
        guard let active = activeProfileID else { throw CocoaError(.fileWriteUnknown) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(DockBackup(configuration: ProfileConfiguration(profiles: snapshot, activeID: active, hideFullscreen: hideFullscreen)))
    }
    func importBackup(_ data: Data) throws {
        let backup = try JSONDecoder().decode(DockBackup.self, from: data)
        let config = backup.configuration
        guard backup.version == 1, !config.profiles.isEmpty,
              Set(config.profiles.map(\.id)).count == config.profiles.count,
              config.profiles.contains(where: { $0.id == config.activeID }) else { throw CocoaError(.fileReadCorruptFile) }
        for profile in config.profiles {
            guard Set(profile.docks.map(\.id)).count == profile.docks.count else { throw CocoaError(.fileReadCorruptFile) }
            for dock in profile.docks {
                guard (0...12).contains(dock.gridColumns), (0...12).contains(dock.gridRows),
                      (16...160).contains(dock.iconSize), (0...100).contains(dock.itemGap),
                      Set(dock.items.map(\.id)).count == dock.items.count else { throw CocoaError(.fileReadCorruptFile) }
            }
        }
        // Preserve the current setup before replacing it.
        let recovery = location.deletingLastPathComponent().appendingPathComponent("before-import-\(UUID().uuidString).json")
        try FileManager.default.createDirectory(at: location.deletingLastPathComponent(), withIntermediateDirectories: true)
        try backupData().write(to: recovery, options: .atomic)
        profilesReady = false
        profiles = config.profiles
        activeProfileID = config.activeID
        hideFullscreen = config.hideFullscreen
        arranging = false
        docks = config.profiles.first(where: { $0.id == config.activeID })!.docks
        selectedID = docks.first?.id
        profilesReady = true
        saveProfiles()
        clearHistory()
    }
    func exportBackupPanel() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Odock-backup.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try backupData().write(to: url, options: .atomic) } catch { self.error = error.localizedDescription }
    }
    func importBackupPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let alert = NSAlert()
        alert.messageText = "Replace your dock setup?"
        alert.informativeText = "This replaces all profiles and dock settings. A recovery backup of your current setup will be saved automatically. Notes, clipboard history, and login settings are separate."
        alert.addButton(withTitle: "Import")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do { try importBackup(Data(contentsOf: url)) } catch { self.error = "Import failed: \(error.localizedDescription)" }
    }
}

struct DockCommandSearch: View {
    @ObservedObject var store: DockStore
    var close: () -> Void
    var edit: () -> Void
    @ViewState private var query = ""
    @FocusState private var focused: Bool
    private var results: [(UUID, UUID, String, DockItem)] {
        var matches: [(UUID, UUID, String, DockItem)] = []
        for profile in store.profiles {
            let docks = profile.id == store.activeProfileID ? store.docks : profile.docks
            for dock in docks {
                for item in dock.items where item.kind != .separator {
                    let label = profile.name + " · " + dock.name
                    let text = item.name + " " + label + " " + item.target
                    if query.isEmpty || text.localizedCaseInsensitiveContains(query) {
                        matches.append((profile.id, dock.id, label, item))
                    }
                }
            }
        }
        return matches
    }

    var body: some View {
        VStack(alignment: .leading) {
            TextField("Search all docks…", text: $query).textFieldStyle(.roundedBorder).focused($focused)
                .onSubmit { if let first = results.first { activate(first) } }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(results.prefix(100).enumerated()), id: \.offset) { _, result in
                        Button { activate(result) } label: {
                            HStack {
                                Image(systemName: result.3.kind.symbol).frame(width: 24)
                                VStack(alignment: .leading) { Text(result.3.name); Text(result.2).font(.caption).foregroundStyle(.secondary) }
                                Spacer()
                                Text(result.3.kind == .widget || result.3.kind == .systemControl || result.3.kind == .smartFolder ? "Show in settings" : "Open").font(.caption).foregroundStyle(.secondary)
                            }.padding(8).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                    if results.isEmpty { Text("No matching items").foregroundStyle(.secondary).padding() }
                }
            }
        }.padding(20).frame(width: 560, height: 400)
        .onAppear { focused = true }.onExitCommand { close() }
    }
    private func activate(_ result: (UUID, UUID, String, DockItem)) {
        store.switchProfile(result.0)
        store.selectedID = result.1
        close()
        if result.3.kind == .widget || result.3.kind == .systemControl || result.3.kind == .smartFolder { edit() }
        else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { store.run(result.3) } }
    }
}
