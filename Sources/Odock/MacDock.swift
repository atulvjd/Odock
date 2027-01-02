import AppKit
import Combine

/// A live mirror is a separate dock. A one-time copy has no link at all.
struct MacDockLink: Codable, Equatable {
    var edgeOverride: Edge?
    var includeOthers = true
    var includeRecents = true
    var includeRunning = true
    var includeTrash = true
    var allDisplays = false
    var hiddenApps: Set<String> = []
    var leaveRoom = true

    func includes(_ item: DockItem) -> Bool {
        item.kind != .application || hiddenApps.isEmpty ||
            !hiddenApps.contains(URL(fileURLWithPath: item.target).resolvingSymlinksInPath().path)
    }
}

struct MacDockSnapshot {
    typealias Record = [String: Any]
    let edge: Edge
    let size: Double
    let zoom: Double
    let hides: Bool
    let indicators: Bool
    let bounce: Bool
    let delay: Double
    let duration: Double
    let showsRecents: Bool
    let apps: [DockItem]
    let recents: [DockItem]
    let others: [DockItem]
    let skipped: [String]

    static func load() async -> Self? {
        await Task.detached(priority: .utility) { read() }.value
    }

    private static func read() -> Self? {
        // Only read the Dock domain. Never write defaults, signal Dock, or import bookmarks.
        guard let values = UserDefaults.standard.persistentDomain(forName: "com.apple.dock") else { return nil }
        return Self(values)
    }

    init?(_ values: Record) {
        guard let pinned = values["persistent-apps"] as? [Record],
              let files = values["persistent-others"] as? [Record] else { return nil }
        func number(_ key: String, _ fallback: Double) -> Double {
            guard let n = (values[key] as? NSNumber)?.doubleValue, n.isFinite else { return fallback }
            return n
        }
        func flag(_ key: String, _ fallback: Bool) -> Bool {
            (values[key] as? NSNumber)?.boolValue ?? fallback
        }
        edge = Edge(rawValue: values["orientation"] as? String ?? "") ?? .bottom
        size = min(64, max(28, number("tilesize", 48)))
        let ratio = number("largesize", 64) / size
        zoom = flag("magnification", false) ? min(1.5, ratio > 1 ? ratio : 1.25) : 1
        hides = flag("autohide", false)
        indicators = flag("show-process-indicators", true)
        bounce = flag("launchanim", true)
        delay = min(1.5, max(0, number("autohide-delay", 0.2)))
        duration = min(1.2, max(0, number("autohide-time-modifier", 0.3)))
        showsRecents = flag("show-recents", true)
        var missing: [String] = []
        let finder = DockItem(name: "Finder", kind: .application, target: "/System/Library/CoreServices/Finder.app")
        var seen = Set([finder.target])
        func decode(_ records: [Record], recent: Bool = false) -> [DockItem] {
            var result: [DockItem] = []
            for record in records {
                let data = record["tile-data"] as? Record ?? [:]
                let type = record["tile-type"] as? String ?? ""
                let label = (data["file-label"] as? String) ?? (data["label"] as? String) ?? ""
                if type == "spacer-tile" || type == "small-spacer-tile" {
                    if !recent { result.append(DockItem(name: "", kind: .spacer, target: "")) }
                    continue
                }
                let info = (data["file-data"] ?? data["url"]) as? Record
                let raw = info?["_CFURLString"] as? String ?? data["url"] as? String ?? ""
                let url = raw.hasPrefix("/") ? URL(fileURLWithPath: raw) : URL(string: raw)
                if let url, ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
                   let host = url.host, url.user == nil, url.password == nil, !recent {
                    result.append(DockItem(name: label.isEmpty ? host : label, kind: .website, target: url.absoluteString))
                    continue
                }
                var path = url?.isFileURL == true ? url?.standardizedFileURL.path : nil
                let bundle = data["bundle-identifier"] as? String
                if let bundle, path == nil || !FileManager.default.fileExists(atPath: path ?? "") {
                    path = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)?.path
                }
                guard let path, FileManager.default.fileExists(atPath: path) else {
                    if !recent { missing.append(label.isEmpty ? "Unsupported item" : label) }
                    continue
                }
                let file = URL(fileURLWithPath: path)
                let isApp = file.pathExtension.lowercased() == "app"
                if recent && !isApp { continue }
                if isApp && !seen.insert(file.resolvingSymlinksInPath().path).inserted { continue }
                let fallback = isApp ? file.deletingPathExtension().lastPathComponent : file.lastPathComponent
                result.append(DockItem(name: label.isEmpty ? fallback : label, kind: isApp ? .application : .file, target: path))
            }
            return result
        }
        apps = [finder] + decode(pinned)
        others = decode(files)
        recents = showsRecents ? decode(values["recent-apps"] as? [Record] ?? [], recent: true) : []
        skipped = missing
        // A transient empty or incompatible read should never erase a working mirror.
        if !pinned.isEmpty && apps.count == 1 && !missing.isEmpty { return nil }
    }

    func configuration(_ link: MacDockLink, updating previous: DockConfiguration? = nil) -> DockConfiguration {
        var dock = previous ?? DockConfiguration(name: "Mac Dock", edge: edge)
        dock.macDock = link
        dock.edge = link.edgeOverride ?? edge
        dock.screenIndex = link.allDisplays ? -1 : 0
        dock.reserveEdge = link.leaveRoom && hides && dock.edge == edge ? edge : nil
        dock.iconSize = size
        dock.magnification = zoom
        dock.magnificationNeighbors = 2
        dock.showRunningIndicators = indicators
        dock.indicatorStyle = "dot"
        dock.animatesAppLaunch = bounce
        dock.automaticallyHides = hides
        dock.revealDelay = delay
        dock.animationStyle = duration == 0 ? .instant : .slide
        dock.animationDuration = max(0.1, duration)
        dock.itemGap = 2
        dock.groupSpacing = 12
        dock.fitSingleStrip = true
        dock.showOpenApps = link.includeRunning
        dock.colorMode = "system"
        dock.dockStyle = "liquidGlass"
        dock.cornerRadius = min(32, size * 0.44)
        dock.surfacePadding = 9
        var items = apps.filter(link.includes)
        let visibleRecents = recents.filter(link.includes)
        let divider = { DockItem(name: "", kind: .separator, target: "") }
        if link.includeRecents && !visibleRecents.isEmpty { items += [divider()] + visibleRecents }
        var tail = link.includeOthers ? others : []
        if link.includeTrash {
            let trash = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash").path
            if !tail.contains(where: { $0.target == trash }) {
                tail.append(DockItem(name: "Trash", kind: .file, target: trash, customSymbol: "trash", customColor: "silver"))
            }
        }
        if !tail.isEmpty { items += [divider()] + tail }
        // Preserve identity across reordering, including multiple unnamed dividers and spacers.
        var old = dock.items
        for i in items.indices {
            if let j = old.firstIndex(where: { $0.kind == items[i].kind && $0.target == items[i].target }) {
                items[i].id = old.remove(at: j).id
            }
        }
        dock.items = items
        return dock
    }
}

extension DockConfiguration {
    var isMirror: Bool { macDock != nil }

    // An auto-hidden system Dock doesn't reserve its expanded area in visibleFrame.
    // Subtract space already reserved by macOS instead of stacking two insets.
    func usableFrame(screen: CGRect, visible: CGRect) -> CGRect {
        guard reserveEdge == edge else { return visible }
        let clearance = min(iconSize * magnification + 26, (edge.vertical ? screen.width : screen.height) / 3)
        var frame = visible
        switch edge {
        case .bottom:
            let amount = max(0, screen.minY + clearance - visible.minY)
            frame.origin.y += amount
            frame.size.height -= amount
        case .left:
            let amount = max(0, screen.minX + clearance - visible.minX)
            frame.origin.x += amount
            frame.size.width -= amount
        case .right:
            frame.size.width -= max(0, visible.maxX - (screen.maxX - clearance))
        case .top: break
        }
        return frame.width > 0 && frame.height > 0 ? frame : visible
    }

    /// Running applications are temporary and are never written to a profile or backup.
    func includingOpenApps(_ running: [DockItem]) -> Self {
        guard showOpenApps == true, !running.isEmpty else { return self }
        var seen = Set(items.filter { $0.kind == .application }.map {
            URL(fileURLWithPath: $0.target).resolvingSymlinksInPath().path
        })
        let extra = running.filter {
            macDock?.includes($0) != false && seen.insert(URL(fileURLWithPath: $0.target).resolvingSymlinksInPath().path).inserted
        }
        guard !extra.isEmpty else { return self }
        var result = self
        let insertion = fitSingleStrip == true ? items.firstIndex(where: \.isPlainDivider) ?? items.count : items.count
        result.items.insert(contentsOf: extra, at: insertion)
        return result
    }
}

@MainActor
final class MacDockMonitor {
    private var observers = Set<AnyCancellable>()
    init(store: DockStore) {
        Timer.publish(every: 15, tolerance: 2, on: .main, in: .default).autoconnect()
            .sink { [weak store] _ in store?.refreshMacDock() }.store(in: &observers)
        store.$savedDocks.map { $0.filter { $0.enabled && $0.isMirror }.map(\.id) }
            .removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak store] _ in store?.refreshMacDock() }.store(in: &observers)
        store.$activeProfileID.dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak store] _ in store?.refreshMacDock() }.store(in: &observers)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main).sink { [weak store] _ in store?.refreshMacDock() }
            .store(in: &observers)
    }
}
