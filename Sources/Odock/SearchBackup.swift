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

enum DockSearchRank {
    static func score(query: String, name: String, metadata: String) -> Int? {
        let query = normalized(query).split(whereSeparator: \.isWhitespace)
        guard !query.isEmpty else { return 0 }
        let name = normalized(name)
        let metadata = normalized(metadata)
        let phrase = query.joined(separator: " ")
        if name == phrase { return 0 }
        if name.hasPrefix(phrase) { return 1 }
        let words = name.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        if query.allSatisfy({ term in words.contains { $0.hasPrefix(term) } }) { return 2 }
        if query.allSatisfy({ name.contains($0) }) { return 3 }
        if query.allSatisfy({ name.contains($0) || metadata.contains($0) }) { return 4 }
        return nil
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }
}

struct DockCommandSearch: View {
    private struct Match: Identifiable {
        let profileID: UUID
        let dockID: UUID
        let context: String
        let item: DockItem
        let rank: Int
        var action: String? = nil

        var id: String { action ?? "\(profileID)/\(dockID)/\(item.id)" }
        var opensSettings: Bool {
            item.kind == .widget || item.kind == .systemControl || item.kind == .smartFolder
        }
    }

    @ObservedObject var store: DockStore
    var close: () -> Void
    var edit: () -> Void
    var present: ((DockItem) -> Void)? = nil
    @ViewState private var query = ""
    @ViewState private var selection = 0
    @ViewState private var favoritesOnly = false
    @FocusState private var focused: Bool

    private var results: [Match] {
        var matches: [Match] = []
        if !favoritesOnly, let profile = store.activeProfileID {
            for name in store.commands.keys.sorted() {
                if let rank = DockSearchRank.score(query:query,name:name,metadata:"Command") {
                    let item = DockItem(name:name,kind:.macShortcut,target:"")
                    matches.append(Match(profileID:profile,dockID:profile,context:"Command",item:item,rank:query.isEmpty ? 10 : rank,action:name))
                }
            }
        }
        for profile in store.profiles {
            let docks = profile.id == store.activeProfileID ? store.docks : profile.docks
            for dock in docks {
                for item in dock.items where item.kind != .separator && item.kind != .spacer {
                    if favoritesOnly && item.favorite != true { continue }
                    let context = profile.name + " · " + dock.name
                    let searchable = [context, item.kind.title, item.target].joined(separator: " ")
                    if let rank = DockSearchRank.score(query: query, name: item.name, metadata: searchable) {
                        matches.append(Match(profileID: profile.id, dockID: dock.id, context: context, item: item, rank: rank))
                    }
                }
            }
        }
        let activeID = store.activeProfileID
        return Array(matches.enumerated().sorted { left, right in
            if left.element.rank != right.element.rank { return left.element.rank < right.element.rank }
            let leftActive = left.element.profileID == activeID
            let rightActive = right.element.profileID == activeID
            if leftActive != rightActive { return leftActive }
            let favorite = left.element.item.favorite == true
            if favorite != (right.element.item.favorite == true) { return favorite }
            return left.offset < right.offset
        }.prefix(100).map(\.element))
    }

    var body: some View {
        let matches = results
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search commands, apps, files and widgets", text: $query)
                    .textFieldStyle(.plain).font(.system(size: 16)).focused($focused)
                    .onSubmit { if matches.indices.contains(selection) { activate(matches[selection]) } }
                    .onMoveCommand { direction in
                        guard !matches.isEmpty else { return }
                        if direction == .up { selection = max(0, selection - 1) }
                        if direction == .down { selection = min(matches.count - 1, selection + 1) }
                    }
                Button {
                    favoritesOnly.toggle()
                    selection = 0
                    focused = true
                } label: {
                    Image(systemName: favoritesOnly ? "star.fill" : "star")
                        .foregroundStyle(favoritesOnly ? Color.yellow : Color.secondary)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .help(favoritesOnly ? "Show all items" : "Show favorites only")
                .accessibilityLabel(favoritesOnly ? "Show all items" : "Show favorites only")
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("Clear search")
                }
            }.padding(18).background(DockTheme.sidebar)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(Array(matches.enumerated()), id: \.element.id) { index, match in
                            Button { activate(match) } label: {
                                HStack(spacing: 12) {
                                    ItemIcon(item: match.item, size: 30)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(match.item.name).font(.body.weight(.medium)).lineLimit(1)
                                        Text(match.context).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    if match.item.favorite == true {
                                        Image(systemName: "star.fill").font(.caption).foregroundStyle(.yellow)
                                    }
                                    if selection == index {
                                        Image(systemName: match.opensSettings ? "rectangle.on.rectangle" : "return")
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(8)
                                .background(selection == index ? DockTheme.accent.opacity(0.14) : .clear,
                                            in: RoundedRectangle(cornerRadius: 9))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .id(match.id)
                        }
                        if matches.isEmpty {
                            ContentUnavailableView("No items found", systemImage: "magnifyingglass",
                                                   description: Text(favoritesOnly ? "Add favorites from an item’s menu or turn off the star filter." : "Try a different name or dock."))
                                .padding(.vertical, 20)
                        }
                    }.padding(8)
                }
                .onChange(of: selection) { _, value in if matches.indices.contains(value) { proxy.scrollTo(matches[value].id, anchor: nil) } }
                .onChange(of: favoritesOnly) { _, _ in
                    if let first = matches.first { proxy.scrollTo(first.id, anchor: .top) }
                }
                .onChange(of: query) { _, _ in
                    selection = 0
                    if let first = matches.first { proxy.scrollTo(first.id, anchor: .top) }
                }
                .onChange(of: matches.count) { _, count in selection = max(0, min(selection, count - 1)) }
            }
            Divider()
            HStack {
                Text("\(matches.count) results")
                Spacer()
                Text("↑ ↓ Select    ↵ Open    Esc Close")
            }.font(.caption).foregroundStyle(.secondary).padding(12).background(DockTheme.sidebar)
        }
        .frame(width: 600, height: 440)
        .background(DockTheme.canvas)
        .tint(DockTheme.accent)
        .preferredColorScheme(.dark)
        .onAppear { focused = true }
        .onExitCommand { close() }
    }

    private func activate(_ match: Match) {
        close()
        if let name = match.action { store.commands[name]?(); return }
        if match.opensSettings, let present { present(match.item); return }
        if match.opensSettings {
            store.switchProfile(match.profileID)
            store.selectedID = match.dockID
            edit()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { store.run(match.item) }
        }
    }
}
