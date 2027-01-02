import Carbon
import Combine
import CryptoKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor final class DockExtras: ObservableObject {
  static let shared = DockExtras()
  weak var store: DockStore?
  @Published var scratch: DockConfiguration?
  @Published var recent: [DockItem] = []
  @Published var sharing = false
  @Published var status = ""

  private var spaceKey: EventHotKeyRef?
  var hoveredFile: String? {
    didSet {
      if let key = spaceKey {
        UnregisterEventHotKey(key)
        spaceKey = nil
      }
      if hoveredFile != nil && defaults.bool(forKey: "hoverSpace") {
        RegisterEventHotKey(
          UInt32(kVK_Space), 0, EventHotKeyID(signature: 0x4F44_4F43, id: 1010),
          GetApplicationEventTarget(), 0, &spaceKey)
      }
    }
  }

  private var subscriptions = Set<AnyCancellable>()

  private var nextPull = Date.distantPast
  private var lastRemote: Data?
  private var lastLocal: Data?
  private var lastSnapshot = Date.distantPast
  private var lastBucket = -1
  let defaults: UserDefaults
  init(defaults: UserDefaults = .standard) { self.defaults = defaults }
  static var saving: Bool {
    UserDefaults.standard.bool(forKey: "economy") || ProcessInfo.processInfo.isLowPowerModeEnabled
  }
  func start(_ store: DockStore) {
    self.store = store
    store.$savedDocks.dropFirst().debounce(for: .seconds(2), scheduler: RunLoop.main).sink {
      [weak self] _ in
      self?.checkpoint()
    }.store(in: &subscriptions)
    NSWorkspace.shared.notificationCenter.publisher(
      for: NSWorkspace.didTerminateApplicationNotification
    )
    .receive(on: RunLoop.main).sink { [weak self] note in
      guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
        app.activationPolicy == .regular, let url = app.bundleURL
      else { return }
      self?.remember(
        DockItem(
          name: app.localizedName ?? url.lastPathComponent, kind: .application, target: url.path))
    }.store(in: &subscriptions)
    store.recordLaunch = { [weak self] item in
      self?.remember(item)
      var usage = UserDefaults.standard.dictionary(forKey: "lastUsed") as? [String: Double] ?? [:]
      usage[item.id.uuidString] = Date().timeIntervalSince1970
      UserDefaults.standard.set(usage, forKey: "lastUsed")
    }
    Timer.publish(every: 5, on: .main, in: .common).autoconnect().sink { [weak self] _ in
      self?.tick()
    }.store(in: &subscriptions)
    tick()
  }
  static func preview(_ path: String) {
    guard path.hasPrefix("/") else { return }
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/qlmanage")
    task.arguments = ["-p", path]
    task.standardOutput = FileHandle.nullDevice
    try? task.run()
  }
  func remember(_ item: DockItem) {
    guard [.application, .file, .website].contains(item.kind) else { return }
    recent.removeAll { $0.target == item.target }
    recent.insert(item, at: 0)
    recent = Array(recent.prefix(20))
  }
  private func fingerprint(_ data: Data) -> Data { Data(SHA256.hash(data:data)) }

  func follow(_ url: URL) {
    defaults.removeObject(forKey:"syncLocalDigest")
    defaults.removeObject(forKey:"syncRemoteDigest")
    defaults.set(false, forKey: "cloudWrite")
    defaults.set(url.path, forKey: "cloudSource")
    lastRemote = nil
    lastLocal = try? store?.backupData()
    pull()
  }
  func pull() {
    guard let store, !store.layoutLocked, !store.safeMode, let path = defaults.string(forKey: "cloudSource"), path.hasPrefix("/"),
      !defaults.bool(forKey: "cloudWrite"), !store.arranging, store.draggingItemID == nil,
      NSApp?.modalWindow == nil, NSApp?.windows.contains(where: { $0.attachedSheet != nil }) != true
    else { return }
    let file = URL(fileURLWithPath: path)
    do {
      let attrs = try file.resourceValues(forKeys: [
        .isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey,
      ])
      guard attrs.isRegularFile == true, attrs.isSymbolicLink != true,
        (attrs.fileSize ?? 0) < 32_000_000
      else { throw CocoaError(.fileReadCorruptFile) }
      let data = try Data(contentsOf: file)
      guard data != lastRemote else { return }
      let local = try store.backupData()
      // Compare both copies across restarts. Timestamps alone miss concurrent edits.
      let remoteDigest = fingerprint(data)
      let localDigest = fingerprint(local)
      let baseline = lastLocal.map(fingerprint) ?? defaults.data(forKey:"syncLocalDigest")
      if defaults.data(forKey:"syncRemoteDigest") == remoteDigest {
        lastRemote=data
        return
      }
      let localChanged = local != data && baseline != localDigest
      if localChanged {
        defaults.removeObject(forKey: "cloudSource")
        status = "Sync paused to protect local changes. Review the remote copy in Recovery."
        return
      }
      if data != local { try store.importBackup(data) }
      lastLocal = try store.backupData()
      lastRemote = data
      defaults.set(remoteDigest,forKey:"syncRemoteDigest")
      defaults.set(lastLocal.map(fingerprint),forKey:"syncLocalDigest")
      status = "Synced from " + file.lastPathComponent
    } catch { status = "Sync unavailable. " + error.localizedDescription }
  }
  func tick() {
    if Date() > nextPull {
      nextPull = Date().addingTimeInterval(Self.saving ? 180 : 45)
      pull()
    }
    let hour = Calendar.current.component(.hour, from: Date()) / 4
    if lastBucket != hour {
      lastBucket = hour
      if defaults.bool(forKey: "predict") { store?.refreshAutomatic?() }
    }
    let hide =
      defaults.bool(forKey: "sharingFocus")
      && (NSScreen.screens.contains {
        guard let n = $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        else { return false }
        return CGDisplayIsInMirrorSet(n.uint32Value) != 0
      }
        || NSWorkspace.shared.runningApplications.contains {
          ["screencaptureui", "screensharingagent", "screencapture"].contains(
            $0.executableURL?.lastPathComponent.lowercased() ?? "")
        })
    if sharing != hide {
      sharing = hide
      store?.changed?()
    }
  }
  func temporary() {
    if scratch != nil {
      scratch = nil
    } else {
      let panel = NSOpenPanel()
      panel.canChooseDirectories = true
      panel.allowsMultipleSelection = true
      guard panel.runModal() == .OK else { return }
      let items = panel.urls.map {
        DockItem(
          name: $0.lastPathComponent, kind: $0.pathExtension == "app" ? .application : .file,
          target: $0.path)
      }
      var dock = DockConfiguration(name: "Temporary", edge: .top, items: items)
      dock.autoArrange = true
      scratch = dock
    }
    store?.changed?()
  }
  private let adaptiveID = UUID()
  var adaptiveDock: DockConfiguration? {
    guard defaults.bool(forKey: "adaptive"), let app = WorkspaceRules.shared.activeID else {
      return nil
    }
    let actions: [(String, UInt16, Bool, String)]
    switch app {
    case "com.apple.finder":
      actions = [
        ("New folder", 45, true, "folder.badge.plus"),
        ("Go to folder", 5, true, "arrow.right.folder"), ("Get Info", 34, false, "info.circle"),
      ]
    case "com.brave.Browser", "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox":
      actions = [
        ("New tab", 17, false, "plus.square"), ("Address bar", 37, false, "link"),
        ("Restore tab", 17, true, "arrow.uturn.backward"),
      ]
    case "com.microsoft.VSCode", "com.microsoft.VSCodeInsiders":
      actions = [
        ("Quick open", 35, false, "magnifyingglass"), ("Commands", 35, true, "terminal"),
        ("Search project", 3, true, "doc.text.magnifyingglass"),
      ]
    default: return nil
    }
    let items = actions.map { name, key, shift, symbol in
      DockItem(
        name: name, kind: .shortcut, target: "", keyCode: key, shift: shift, customSymbol: symbol,
        onlyInApp: app)
    }
    return DockConfiguration(
      id: adaptiveID, name: "App actions", edge: .top, items: items, autoArrange: true)
  }
  func displayed(_ dock: DockConfiguration) -> DockConfiguration {
    var copy = dock
    if defaults.bool(forKey: "groupBrave"), dock.activeSource == .brave {
      let groups = Dictionary(grouping: dock.items) { Self.category($0.target) }
      copy.items = groups.keys.sorted().flatMap { name -> [DockItem] in
        let group = groups[name] ?? []
        return [DockItem(name: name, kind: .separator, target: "")] + group
      }
    }
    return copy
  }
  static func category(_ target: String) -> String {
    let host =
      URL(string: target.contains("://") ? target : "https://" + target)?.host?.lowercased() ?? ""
    for (name, domains) in [
      (
        "Development", ["github.com", "gitlab.com", "stackoverflow.com", "vercel.com", "localhost"]
      ), ("Media", ["youtube.com", "spotify.com", "netflix.com"]),
      ("Social", ["x.com", "reddit.com", "instagram.com", "linkedin.com"]),
      ("Work", ["google.com", "notion.so", "slack.com", "figma.com"]),
    ] {
      if domains.contains(where: { host == $0 || host.hasSuffix("." + $0) }) { return name }
    }
    return "Other"
  }
  private var directory: URL? {
    store?.location.deletingLastPathComponent().appendingPathComponent("Snapshots")
  }
  var snapshots: [URL] {
    guard let directory else { return [] }
    return
      ((try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil))
      ?? [])
      .filter {
        $0.pathExtension == "json" && $0.lastPathComponent.hasPrefix("Dock-")
          && (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
      }.sorted { $0.lastPathComponent > $1.lastPathComponent }
  }
  func checkpoint(force: Bool = false) {
    guard let store, let directory, store.profilesReady,
      force || defaults.bool(forKey: "snapshots") || defaults.bool(forKey: "cloudWrite")
    else { return }
    do {
      let data = try store.backupData()
      if force
        || (defaults.bool(forKey: "snapshots") && Date().timeIntervalSince(lastSnapshot) > 60)
      {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(
          "Dock-\(Date().ISO8601Format())-\(UUID().uuidString.prefix(4)).json")
        try data.write(to: url, options: .atomic)
        lastSnapshot = Date()
        for old in snapshots.dropFirst(30) { try FileManager.default.removeItem(at: old) }
        status = "Snapshot saved"
      }
      if defaults.bool(forKey: "cloudWrite"), let path = defaults.string(forKey: "cloudFolder"),
        path.hasPrefix("/"), FileManager.default.fileExists(atPath: path)
      {
        let url = URL(fileURLWithPath: path).appendingPathComponent(
          "Odock-\(defaults.string(forKey:"deviceKey") ?? "Local").json")
        if (try? Data(contentsOf: url)) != data { try data.write(to: url, options: .atomic) }
      }
    } catch { status = error.localizedDescription }
  }
  func restore(_ url: URL) {
    let alert = NSAlert()
    alert.messageText = "Replace all profiles with this snapshot?"
    alert.informativeText = "Import only trusted files. A recovery copy will be saved."
    alert.addButton(withTitle: "Restore")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    do {
      try store?.importBackup(Data(contentsOf: url))
      status = "Restored"
    } catch { status = error.localizedDescription }
  }
}
