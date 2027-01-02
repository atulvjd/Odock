import Foundation

@main
struct ToolChecks {
  @MainActor static func main() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer {
      defaults.removePersistentDomain(forName: suite)
      try? FileManager.default.removeItem(at: dir)
    }
    let store = DockStore(location: dir.appendingPathComponent("configuration.json"))
    let tools = DockExtras(defaults: defaults)
    tools.store = store
    let artifact = dir.appendingPathComponent("test.dmg")
    let asset = GitHubUpdate.Asset(name:"Odock.dmg",browser_download_url:URL(string:"https://github.com/atulvjd/Odock/releases/download/v1.41.0/Odock.dmg")!,size:3,digest:"sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
    try Data("abc".utf8).write(to:artifact)
    precondition(asset.allowed(for:"v1.41.0") && !asset.allowed(for:"v1.42.0"))
    try asset.verify(artifact)
    try Data("abd".utf8).write(to:artifact)
    do {try asset.verify(artifact);preconditionFailure("Modified download accepted")} catch {}
    precondition(!UpdateChecker.isNewer("v99..0.0",than:"1.0.0"))
    let original = store.docks
    tools.checkpoint()
    precondition(tools.snapshots.isEmpty)
    tools.checkpoint(force: true)
    let snapshot = tools.snapshots[0]
    store.addDock()
    try store.importBackup(Data(contentsOf: snapshot))
    precondition(store.docks == original)
    for _ in 0..<32 { tools.checkpoint(force: true) }
    precondition(tools.snapshots.count == 30)
    defaults.set(true, forKey: "cloudWrite")
    defaults.set(dir.path, forKey: "cloudFolder")
    defaults.set("test", forKey: "deviceKey")
    tools.checkpoint()
    let shared = try JSONDecoder().decode(
      DockBackup.self, from: Data(contentsOf: dir.appendingPathComponent("Odock-test.json")))
    precondition(shared.configuration.profiles.first?.docks == original)
    store.addDock()
    tools.follow(dir.appendingPathComponent("Odock-test.json"))
    precondition(store.docks == original)
    store.addDock()
    let changed = try store.backupData()
    try changed.write(to: dir.appendingPathComponent("Odock-test.json"))
    store.addDock()
    let edited = store.docks
    let restarted = DockExtras(defaults:defaults)
    restarted.store = store
    restarted.pull()
    precondition(store.docks == edited && defaults.string(forKey: "cloudSource") == nil)
    var dock = DockConfiguration(name: "Web", edge: .left)
    dock.automaticSource = .brave
    dock.items = [
      "github.com", "https://news.ycombinator.com", "https://m.youtube.com",
      "https://notgithub.com",
    ].map { DockItem(name: $0, kind: .website, target: $0) }
    precondition(tools.displayed(dock) == dock)
    defaults.set(true, forKey: "groupBrave")
    let grouped = tools.displayed(dock)
    precondition(
      grouped.items.filter { $0.kind == .separator }.map(\.name) == [
        "Development", "Media", "Other",
      ])
    precondition(
      Set(grouped.items.filter { $0.kind == .website }.map(\.id)) == Set(dock.items.map(\.id)))
    dock.displayOverrides["test"] = DockDisplayOverrides(itemGap: 12, zoom: 1.5)
    precondition(
      dock.onDisplay("test").itemGap == 12 && dock.onDisplay("test").magnification == 1.5)
    precondition(dock.onDisplay("second") == dock)
    let stored = try JSONDecoder().decode(DockConfiguration.self, from: JSONEncoder().encode(dock))
    precondition(stored == dock)
    var theme = DockConfiguration(name: "Sample", edge: .right)
    theme.itemGap = 23
    Preset.apply(theme, &dock)
    precondition(dock.itemGap == 23 && dock.items.count == 4 && dock.edge == .left)
    precondition(ClipTransform.apply("Single line", "  test\n hi  ") == "test hi")
    precondition(
      ClipTransform.apply("Extract links", "go https://example.org/docs here")
        == "https://example.org/docs")
    precondition(ClipTransform.apply("Lowercase", "ABC") == "abc")
    let sample = ResourceReading(previous: ResourceReading(previous: nil))
    precondition(sample.cpu.isFinite && sample.memory.isFinite && sample.network.isFinite)
    print(
      "Passed isolated snapshots, recovery, sync export, Brave grouping, per-display layout, theme, clipboard and resource checks."
    )
    let guardStore = DockStore(location: dir.appendingPathComponent("guard/configuration.json"))
    var manual = DockConfiguration(name: "Pinned", edge: .right)
    manual.items = [DockItem(name: "Pinned", kind: .website, target: "https://example.org")]
    var dynamic = DockConfiguration(name: "Dynamic", edge: .left)
    dynamic.automaticSource = .brave
    guardStore.docks = [manual, dynamic]
    let active = guardStore.activeProfileID
    let initial = guardStore.docks
    guardStore.setLock(true)
    guardStore.docks[0].edge = .top
    guardStore.removeDock(manual.id)
    guardStore.addDock()
    guardStore.cycleProfile()
    guardStore.undoLayout()
    precondition(guardStore.docks == initial && guardStore.activeProfileID == active)
    let protectedBackup = try guardStore.backupData()
    do {
      try guardStore.importBackup(protectedBackup)
      preconditionFailure("Lock bypassed")
    } catch {}
    guardStore.applyAutomaticItems([
      .brave: [DockItem(name: "Website", kind: .website, target: "https://example.com")]
    ])
    precondition(guardStore.docks[0] == manual && guardStore.docks[1].items.count == 1)
    let reloaded = DockStore(location: guardStore.location)
    precondition(reloaded.layoutLocked && reloaded.docks == guardStore.docks)
    reloaded.setLock(false)
    let lastGood = reloaded.docks
    reloaded.beginLaunch(manual: false, rollback: true)
    reloaded.finishLaunch()
    reloaded.removeDock(manual.id)
    reloaded.undoLayout()
    precondition(reloaded.docks == lastGood)
    reloaded.removeDock(manual.id)
    reloaded.beginLaunch(manual: false, rollback: true)
    let failed = DockStore(location: guardStore.location)
    failed.beginLaunch(manual: false, rollback: true)
    precondition(!failed.safeMode && failed.docks == lastGood)
    failed.finishLaunch()
    failed.docks[0].gridColumns = -1
    precondition(failed.docks == lastGood)
    try failed.protectUpdate()
    let invalid = Data("invalid".utf8)
    let profileFile = guardStore.location.deletingLastPathComponent().appendingPathComponent(
      "profiles.json")
    try invalid.write(to: profileFile)
    let broken = DockStore(location: guardStore.location)
    broken.addDock()
    let preserved = try Data(contentsOf: profileFile)
    precondition(broken.safeMode && preserved == invalid)
    try broken.recoverWorking()
    precondition(!broken.safeMode && broken.docks == lastGood)
    let clips = ProductivityStore(directory: dir)
    clips.record("keep")
    clips.collect(clips.history[0].id, "Work")
    clips.record("remove")
    clips.expire(minutes: 5, now: Date().addingTimeInterval(600))
    precondition(clips.history.map(\.text) == ["keep"])
    precondition(
      ServiceCheck.target("file:///tmp/x") == nil
        && ServiceCheck.target("https://example.com") != nil)
    precondition(
      ServiceCheck.ssh("user@host:22") != nil && ServiceCheck.ssh("-oProxyCommand=bad") == nil)
    precondition(Forecast.url("91,0") == nil && Forecast.url("12.2,70") != nil)
    let fixture = dir.appendingPathComponent("widget.json")
    let feed = WidgetFeed(version: 1, title: "Example", value: "Test", progress: 0.4)
    try JSONEncoder().encode(feed).write(to: fixture)
    let roundtrip = try WidgetFeed.load(fixture)
    precondition(roundtrip == feed)
    try Data(#"{"version":1,"title":"Invalid","value":"Test","link":"file:///tmp"}"#.utf8).write(
      to: fixture)
    do {
      _ = try WidgetFeed.load(fixture)
      preconditionFailure("Unsafe link")
    } catch {}
    if let path = ProcessInfo.processInfo.environment["ODOCK_TEST_LAYOUT"] {
      let root = URL(fileURLWithPath: path)
      let copy = dir.appendingPathComponent("layout")
      try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: true)
      for file in ["configuration.json", "profiles.json"] {
        try FileManager.default.copyItem(
          at: root.appendingPathComponent(file), to: copy.appendingPathComponent(file))
      }
      let config = try JSONDecoder().decode(
        ProfileConfiguration.self,
        from: Data(contentsOf: copy.appendingPathComponent("profiles.json")))
      let check = DockStore(location: copy.appendingPathComponent("configuration.json"))
      precondition(
        !check.safeMode && check.activeProfileID == config.activeID
          && check.docks == config.profiles.first(where: { $0.id == config.activeID })?.docks)
      try check.protectUpdate()
      let encoded = try check.checkedBackup()
      try check.importBackup(encoded)
      let restored = try check.checkedBackup()
      precondition(encoded == restored)
      print("Existing layout passed isolated validation, update backup and exact restoration.")
    }
    print("Passed lock, dynamic refresh, undo, rollback, safe mode, expiry, URL and feed checks.")
  }
}
