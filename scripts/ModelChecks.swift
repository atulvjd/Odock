import Foundation

@main
struct ModelChecks {
    @MainActor static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("odock-check-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("configuration.json")
        let store = DockStore(location: file)
        precondition(store.docks.count == 1 && store.selectedID == store.docks[0].id, "First launch must select the starter dock")
        for _ in 0..<3 { store.addDock() }
        precondition(Set(store.docks.map(\.edge)).count == 4, "New docks should fill unused screen edges")
        store.docks[1].items = [
            DockItem(name: "Website", kind: .website, target: "https://example.com"),
            DockItem(name: "Shortcut", kind: .shortcut, target: "", keyCode: 8, option: true, shift: true, shortcutLabel: "C")
        ]
        store.docks[1].autoHide = true
        store.docks[1].iconSize = 60
        store.docks[1].offset = 120
        store.docks[2].enabled = false
        let restored = DockStore(location: file)
        precondition(restored.docks == store.docks, "All dock and action settings must survive a save and reload")
        precondition(restored.docks[1].items[1].keyLabel == "⌥⇧⌘C", "Shortcut labels must preserve their modifiers")
        for id in restored.docks.map(\.id) { restored.removeDock(id) }
        precondition(restored.docks.isEmpty && restored.selectedID == nil, "Deleting the final dock should clear selection")
        precondition(DockStore(location: file).docks.isEmpty, "An intentionally empty setup must stay empty after restart")
        let invalid = Data("invalid-json".utf8)
        try invalid.write(to: file)
        let broken = DockStore(location: file)
        precondition(broken.error != nil, "Unreadable settings should report an error")
        let preserved = try Data(contentsOf: file)
        precondition(preserved == invalid, "Unreadable settings must be preserved")
        print("Passed: starter setup, four edges, action persistence, shortcut modifiers, dock removal, empty setup, corrupt-file preservation.")
    }
}
