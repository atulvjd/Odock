import UniformTypeIdentifiers
import SwiftUI
import Combine

@MainActor final class WorkspaceRules: ObservableObject {
    static let shared = WorkspaceRules()
    @Published var rules = UserDefaults.standard.dictionary(forKey:"OdockAppProfiles") as? [String:String] ?? [:] {
        didSet { UserDefaults.standard.set(rules,forKey:"OdockAppProfiles") }
    }
    @Published var activeID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    private var subscription: AnyCancellable?
    func start(_ store: DockStore) {
        subscription = NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didActivateApplicationNotification)
            .compactMap { ($0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier }
            .filter { $0 != Bundle.main.bundleIdentifier }
            .debounce(for:.milliseconds(350),scheduler:DispatchQueue.main)
            .sink { [weak store] id in
                self.activeID = id
                guard let store, !store.arranging, store.draggingItemID == nil, NSApp.modalWindow == nil,
                      !NSApp.windows.contains(where: { $0.attachedSheet != nil }) else { return }
                if let profile = self.rules[id].flatMap(UUID.init(uuidString:)) { store.switchProfile(profile) }
                if UserDefaults.standard.bool(forKey:"adaptive") || store.docks.contains(where: { $0.items.contains { $0.onlyInApp != nil } }) { store.changed?() }
            }
    }
}

struct WorkspaceOptions: View {
    @ObservedObject var store: DockStore
    @ObservedObject private var rules = WorkspaceRules.shared
    @AppStorage("OdockPreview") private var preview = false
    @AppStorage("OdockWallpaper") private var tint = false
    @ViewState private var profile: UUID?
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Toggle("Tint glass from the main wallpaper",isOn:$tint)
            Toggle("Preview windows on hover",isOn:$preview)
            if preview {
                Text("Previews use Screen Recording. Selecting and tiling windows uses Accessibility. Images stay in memory while open.").font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("Screen Recording…") { _ = CGRequestScreenCaptureAccess() }
                    Button("Accessibility…") { _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary) }
                }
            }
            Divider()
            Text("Switch profiles when an app becomes active").font(.headline)
            HStack {
                Picker("Profile",selection:$profile) {
                    ForEach(store.profiles) { Text($0.name).tag(Optional($0.id)) }
                }
                Button("Choose app…") {
                    if let id = chooseApplication(), let profile { rules.rules[id] = profile.uuidString }
                }
            }.onAppear { profile = store.activeProfileID }
            ForEach(rules.rules.keys.sorted(),id:\.self) { key in
                HStack {
                    Text(key).lineLimit(1)
                    Spacer()
                    Text(store.profiles.first { $0.id.uuidString == rules.rules[key] }?.name ?? "Missing")
                    Button("Remove") { rules.rules[key] = nil }
                }
            }
        }.modifier(StudioCard())
    }
}

@MainActor func chooseApplication() -> String? {
    let panel = NSOpenPanel()
    panel.directoryURL = URL(fileURLWithPath:"/Applications")
    panel.allowedContentTypes = [.applicationBundle]
    guard panel.runModal() == .OK, let url = panel.url else { return nil }
    return Bundle(url:url)?.bundleIdentifier
}

struct ProjectBuilder: View {
    @Binding var item: DockItem
    var body: some View {
        HStack {
            Button("Add files or apps…") {
                let panel = NSOpenPanel()
                panel.allowsMultipleSelection = true
                panel.canChooseDirectories = true
                if panel.runModal() == .OK { append(panel.urls.map(\.path)) }
            }
            Button("Use open apps") {
                append(RunningApplications.shared.dockItems.map(\.target))
            }
            Button("Project in VS Code…") {
                let panel = NSOpenPanel()
                panel.canChooseFiles = false
                panel.canChooseDirectories = true
                if panel.runModal() == .OK, let url = panel.url {
                    item.projectDirectory = url.path
                    if item.name.isEmpty { item.name = url.lastPathComponent }
                    append([url.path])
                }
            }
        }
        if let path = item.projectDirectory {
            HStack { Text(path).lineLimit(1).truncationMode(.middle); Button("Detach editor") { item.projectDirectory = nil } }
        }
    }
    private func append(_ targets:[String]) {
        var lines = item.target.components(separatedBy:"\n").filter { !$0.isEmpty }
        for path in targets where !lines.contains(path) { lines.append(path) }
        item.target = lines.joined(separator:"\n")
    }
}
