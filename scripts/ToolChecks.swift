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
    tools.pull()
    precondition(defaults.string(forKey: "cloudSource") == nil)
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
  }
}
