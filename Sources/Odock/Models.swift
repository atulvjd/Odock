import AppKit
import SwiftUI

// Resolve the property-wrapper type explicitly: some SDKs also export a State macro.
typealias ViewState<Value> = SwiftUI.State<Value>

enum Edge: String, Codable, CaseIterable, Identifiable {
    case left, right, top, bottom
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .left: return "sidebar.left"
        case .right: return "sidebar.right"
        case .top: return "rectangle.topthird.inset.filled"
        case .bottom: return "rectangle.bottomthird.inset.filled"
        }
    }
    var vertical: Bool { self == .left || self == .right }
}

enum ActionKind: String, Codable, CaseIterable, Identifiable {
    case application, website, file, shortcut
    var id: String { rawValue }
    var title: String {
        switch self {
        case .application: return "Application"
        case .website: return "Website"
        case .file: return "File or folder"
        case .shortcut: return "Keyboard shortcut"
        }
    }
    var symbol: String {
        switch self {
        case .application: return "app.fill"
        case .website: return "globe"
        case .file: return "folder.fill"
        case .shortcut: return "command"
        }
    }
}

struct DockItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var kind: ActionKind
    var target: String
    var keyCode: UInt16 = 0
    var command = true
    var option = false
    var control = false
    var shift = false
    var shortcutLabel: String = "A"
    var keyLabel: String {
        (control ? "⌃" : "") + (option ? "⌥" : "") + (shift ? "⇧" : "") + (command ? "⌘" : "") + shortcutLabel
    }
}

struct DockConfiguration: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var edge: Edge
    var enabled = true
    var autoHide = false
    var iconSize: Double = 44
    var offset: Double = 0
    var screenIndex = 0
    var hotkeyNumber = 0
    var items: [DockItem] = []
}

@MainActor
final class DockStore: ObservableObject {
    @Published var docks: [DockConfiguration] = [] { didSet { save() } }
    @Published var selectedID: UUID?
    @Published var error: String?
    var changed: (() -> Void)?
    private let location: URL

    init(location: URL? = nil) {
        self.location = location ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Odock/configuration.json")
        if FileManager.default.fileExists(atPath: self.location.path) {
            do { docks = try JSONDecoder().decode([DockConfiguration].self, from: Data(contentsOf: self.location)) }
            catch { self.error = "Could not read saved docks: \(error.localizedDescription). Your saved file has been preserved." }
        } else {
            docks = [DockConfiguration(name: "Everyday", edge: .left, hotkeyNumber: 1, items: [
                DockItem(name: "Finder", kind: .application, target: "/System/Library/CoreServices/Finder.app"),
                DockItem(name: "Safari", kind: .application, target: "/Applications/Safari.app"),
                DockItem(name: "Downloads", kind: .file, target: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path),
                DockItem(name: "Spotlight", kind: .shortcut, target: "", keyCode: 49, shortcutLabel: "Space")
            ])]
        }
        selectedID = docks.first?.id
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: location.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(docks).write(to: location, options: .atomic)
        } catch { self.error = "Could not save docks: \(error.localizedDescription)" }
        changed?()
    }

    func addDock() {
        let edge = Edge.allCases.first { edge in !docks.contains { $0.edge == edge } } ?? .right
        let dock = DockConfiguration(name: "\(edge.title) dock", edge: edge)
        docks.append(dock)
        selectedID = dock.id
    }

    func removeDock(_ id: UUID) {
        docks.removeAll { $0.id == id }
        selectedID = docks.first?.id
    }

    func run(_ item: DockItem) {
        if item.kind == .shortcut {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            guard AXIsProcessTrustedWithOptions(options) else {
                error = "Enable Odock in System Settings → Privacy & Security → Accessibility, then try the shortcut again."
                return
            }
            var flags: CGEventFlags = []
            if item.command { flags.insert(.maskCommand) }
            if item.option { flags.insert(.maskAlternate) }
            if item.control { flags.insert(.maskControl) }
            if item.shift { flags.insert(.maskShift) }
            let source = CGEventSource(stateID: .hidSystemState)
            let down = CGEvent(keyboardEventSource: source, virtualKey: item.keyCode, keyDown: true)
            let up = CGEvent(keyboardEventSource: source, virtualKey: item.keyCode, keyDown: false)
            down?.flags = flags
            up?.flags = flags
            down?.post(tap: .cghidEventTap)
            up?.post(tap: .cghidEventTap)
        } else {
            let url: URL?
            if item.kind == .website {
                let value = item.target.contains("://") ? item.target : "https://" + item.target
                url = URL(string: value)
            } else { url = URL(fileURLWithPath: item.target) }
            guard let url else { error = "Invalid destination for \(item.name)."; return }
            if !NSWorkspace.shared.open(url) { error = "Could not open \(item.name). Check its destination in dock settings." }
        }
    }
}

struct ItemIcon: View {
    let item: DockItem
    var size: CGFloat = 32
    var body: some View {
        Group {
            if item.kind == .application || item.kind == .file {
                Image(nsImage: NSWorkspace.shared.icon(forFile: item.target)).resizable().scaledToFit()
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.25).fill(item.kind == .website ? Color.blue.gradient : Color.orange.gradient)
                    Image(systemName: item.kind.symbol).font(.system(size: size * 0.48, weight: .medium)).foregroundStyle(.white)
                }
            }
        }.frame(width: size, height: size)
    }
}
