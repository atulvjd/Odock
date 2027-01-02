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
    case application, website, file, shortcut, widget, systemControl, separator, smartFolder, macShortcut, launchGroup, spacer
    var id: String { rawValue }
    var title: String {
        switch self {
        case .macShortcut: return "macOS Shortcut"
        case .launchGroup: return "Launch group"
        case .spacer: return "Spacer"
        case .application: return "Application"
        case .website: return "Website"
        case .file: return "File or folder"
        case .shortcut: return "Keyboard shortcut"
        case .widget: return "Live widget"
        case .systemControl: return "System control"
        case .separator: return "Separator"
        case .smartFolder: return "Smart folder"
        }
    }
    var symbol: String {
        switch self {
        case .macShortcut: return "arrow.trianglehead.2.clockwise.rotate.90"
        case .launchGroup: return "square.stack.3d.up.fill"
        case .spacer: return "arrow.left.and.right"
        case .application: return "app.fill"
        case .website: return "globe"
        case .file: return "folder.fill"
        case .shortcut: return "command"
        case .widget: return "square.grid.2x2.fill"
        case .systemControl: return "switch.2"
        case .separator: return "line.3.horizontal"
        case .smartFolder: return "folder.badge.gearshape"
        }
    }
}

enum DockItemVisibility: String, Codable, CaseIterable {
    case always, duringCalendarEvent, whenShelfHasFiles

    var title: String {
        switch self {
        case .always: return "Always"
        case .duringCalendarEvent: return "During calendar events"
        case .whenShelfHasFiles: return "When Drop Shelf has files"
        }
    }
}

struct DockContext: Equatable {
    var inCalendarEvent = false
    var shelfHasFiles = false

    func shows(_ item: DockItem) -> Bool {
        switch item.visibility ?? .always {
        case .always: return true
        case .duringCalendarEvent: return inCalendarEvent
        case .whenShelfHasFiles: return shelfHasFiles
        }
    }

    static func isDuringEvent(_ now: Date, intervals: [DateInterval]) -> Bool {
        intervals.contains { $0.start <= now && now < $0.end }
    }
}

enum SmartFolderMode: String, Codable, CaseIterable {
    case downloads, screenshots, filter

    var title: String {
        switch self {
        case .downloads: return "Recent Downloads"
        case .screenshots: return "Recent Screenshots"
        case .filter: return "Filename Filter"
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
    var columnSpan: Int? = nil
    var rowSpan: Int? = nil
    var smartFolderMode: SmartFolderMode? = nil
    var smartFolderFilter: String? = nil
    var stackedWidgets: [String]? = nil
    var visibility: DockItemVisibility? = nil
    var customSymbol: String? = nil
    var customImage: Data? = nil
    var customColor: String? = nil
    var onlyInApp: String?
    var projectDirectory: String?
    var automaticItem: Bool? = nil
    var favorite: Bool? = nil
    var categoryCollapsed: Bool? = nil
    var separatorSpacing: Double? = nil
    var separatorThickness: Double? = nil
    var focusMinutes: Int? = nil
    var clockZones: [String]? = nil
    var clock24Hour: Bool? = nil
    var calendarFirstWeekday: Int? = nil
    var calendarHighlightToday: Bool? = nil
    var refreshSeconds: Double? = nil
    var keyLabel: String {
        (control ? "⌃" : "") + (option ? "⌥" : "") + (shift ? "⇧" : "") + (command ? "⌘" : "") + shortcutLabel
    }
    var isPlainDivider: Bool { kind == .separator && name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var isDockIcon: Bool { kind != .separator && kind != .spacer && kind != .widget }
}

enum DockAnimationStyle: String, Codable, CaseIterable, Identifiable {
    case slide, slideAndFade, instant
    var id: String { rawValue }
    var title: String {
        switch self {
        case .slide: return "Slide"
        case .slideAndFade: return "Slide & fade"
        case .instant: return "Instant"
        }
    }
}

struct DockDisplayOverrides: Codable, Equatable {
    var iconSize: Double?
    var offset: Double?
    var itemGap: Double?
    var zoom: Double?
    var revealDelay: Double?

    var isEmpty: Bool { iconSize == nil && offset == nil && itemGap == nil && zoom == nil && revealDelay == nil }
}

struct DockConfiguration: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var edge: Edge
    var enabled = true
    var iconSize: Double = 44
    var offset: Double = 0
    var screenIndex = 0
    var hotkeyNumber = 0
    var items: [DockItem] = []
    var gridColumns = 0
    var gridRows = 0
    var pageRows: Int? = nil
    var autoArrange = false
    var edgeGap: Double = 16
    var itemGap: Double = 8
    var groupSpacing: Double? = nil
    var dockStyle = "glass"
    var liquidGlassUsesSystemAccent = false
    var accentName = "violet"
    var backgroundOpacity: Double = 1
    var cornerRadius: Double = 20
    var magnification: Double = 1.12
    var magnificationNeighbors = 1
    var displayOverrides: [String: DockDisplayOverrides] = [:]
    var automaticallyHides = true
    var animatesAppLaunch = true
    var reserveEdge: Edge?
    var macDock: MacDockLink?
    var fitSingleStrip: Bool?
    var showOpenApps: Bool?
    var recentAppCount = 0
    var automaticSource: AutomaticSource? = nil
    var automaticPaused: Bool? = nil
    var activeSource: AutomaticSource? { enabled && !isMirror && automaticPaused != true ? automaticSource : nil }
    var surfacePadding: Double? = nil
    var hoverHighlightStrength: Double? = nil
    var controlTileOpacity: Double? = nil
    var indicatorScale: Double? = nil
    var colorMode: String? = nil
    var controlTileStyle: String? = nil
    var hoverHighlight: Bool? = nil
    var indicatorStyle: String? = nil
    var indicatorUsesAccent: Bool? = nil
    var showRunningIndicators = true
    var animationStyle: DockAnimationStyle = .slide
    var revealDelay: Double = 0.2
    var animationDuration: Double = 0.3
    var hideDelay: Double = 0.15

    func onDisplay(_ identifier: String?) -> Self {
        guard let identifier, let overrides = displayOverrides[identifier] else { return self }
        var result = self
        if let gap = overrides.itemGap { result.itemGap = max(0,min(40,gap)) }
        if let zoom = overrides.zoom { result.magnification = max(1,min(2,zoom)) }
        if let size = overrides.iconSize { result.iconSize = min(64, max(28, size)) }
        if let offset = overrides.offset { result.offset = min(400, max(-400, offset)) }
        if let delay = overrides.revealDelay { result.revealDelay = min(1.5, max(0, delay)) }
        return result
    }
}

extension DockConfiguration {
    private enum CodingKeys: String, CodingKey {
        case macDock, fitSingleStrip, showOpenApps, reserveEdge
        case automaticallyHides, animatesAppLaunch, recentAppCount, automaticSource, automaticPaused
        case groupSpacing, magnificationNeighbors, displayOverrides
        case id, name, edge, enabled, iconSize, offset, screenIndex, hotkeyNumber, items
        case surfacePadding, hoverHighlightStrength, controlTileOpacity, indicatorScale
        case colorMode, controlTileStyle, hoverHighlight, indicatorStyle, indicatorUsesAccent
        case animationStyle, revealDelay, animationDuration, hideDelay, gridColumns, gridRows, pageRows, autoArrange, edgeGap, itemGap, dockStyle, liquidGlassUsesSystemAccent, accentName, backgroundOpacity, cornerRadius, magnification, showRunningIndicators
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        reserveEdge = try values.decodeIfPresent(Edge.self, forKey: .reserveEdge)
        macDock = try values.decodeIfPresent(MacDockLink.self, forKey: .macDock)
        fitSingleStrip = try values.decodeIfPresent(Bool.self, forKey: .fitSingleStrip)
        showOpenApps = try values.decodeIfPresent(Bool.self, forKey: .showOpenApps)
        automaticPaused = try values.decodeIfPresent(Bool.self, forKey: .automaticPaused)
        automaticSource = try values.decodeIfPresent(AutomaticSource.self, forKey: .automaticSource)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        edge = try values.decode(Edge.self, forKey: .edge)
        enabled = try values.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        iconSize = try values.decodeIfPresent(Double.self, forKey: .iconSize) ?? 44
        offset = try values.decodeIfPresent(Double.self, forKey: .offset) ?? 0
        screenIndex = try values.decodeIfPresent(Int.self, forKey: .screenIndex) ?? 0
        hotkeyNumber = try values.decodeIfPresent(Int.self, forKey: .hotkeyNumber) ?? 0
        items = try values.decodeIfPresent([DockItem].self, forKey: .items) ?? []
        gridColumns = min(12, max(0, try values.decodeIfPresent(Int.self, forKey: .gridColumns) ?? 0))
        gridRows = min(12, max(0, try values.decodeIfPresent(Int.self, forKey: .gridRows) ?? 0))
        pageRows = try values.decodeIfPresent(Int.self, forKey: .pageRows).map { min(12, max(0, $0)) }
        dockStyle = try values.decodeIfPresent(String.self, forKey: .dockStyle) ?? "glass"
        liquidGlassUsesSystemAccent = try values.decodeIfPresent(Bool.self, forKey: .liquidGlassUsesSystemAccent) ?? false
        accentName = try values.decodeIfPresent(String.self, forKey: .accentName) ?? "violet"
        backgroundOpacity = min(1, max(0.1, try values.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? 1))
        cornerRadius = min(40, max(0, try values.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? 20))
        automaticallyHides = try values.decodeIfPresent(Bool.self, forKey: .automaticallyHides) ?? true
        animatesAppLaunch = try values.decodeIfPresent(Bool.self, forKey: .animatesAppLaunch) ?? true
        recentAppCount = min(6, max(0, try values.decodeIfPresent(Int.self, forKey: .recentAppCount) ?? 0))
        magnification = min(1.5, max(1, try values.decodeIfPresent(Double.self, forKey: .magnification) ?? 1.12))
        magnificationNeighbors = min(3, max(0, try values.decodeIfPresent(Int.self, forKey: .magnificationNeighbors) ?? 1))
        groupSpacing = try values.decodeIfPresent(Double.self, forKey: .groupSpacing).map { min(68, max(0, $0)) }
        displayOverrides = try values.decodeIfPresent([String: DockDisplayOverrides].self, forKey: .displayOverrides) ?? [:]
        surfacePadding = try values.decodeIfPresent(Double.self, forKey: .surfacePadding).map { min(24, max(4, $0)) }
        hoverHighlightStrength = try values.decodeIfPresent(Double.self, forKey: .hoverHighlightStrength).map { min(0.3, max(0, $0)) }
        controlTileOpacity = try values.decodeIfPresent(Double.self, forKey: .controlTileOpacity).map { min(0.3, max(0, $0)) }
        indicatorScale = try values.decodeIfPresent(Double.self, forKey: .indicatorScale).map { min(2, max(0.5, $0)) }
        colorMode = try values.decodeIfPresent(String.self, forKey: .colorMode)
        controlTileStyle = try values.decodeIfPresent(String.self, forKey: .controlTileStyle)
        hoverHighlight = try values.decodeIfPresent(Bool.self, forKey: .hoverHighlight)
        indicatorStyle = try values.decodeIfPresent(String.self, forKey: .indicatorStyle)
        indicatorUsesAccent = try values.decodeIfPresent(Bool.self, forKey: .indicatorUsesAccent)
        showRunningIndicators = try values.decodeIfPresent(Bool.self, forKey: .showRunningIndicators) ?? true
        itemGap = min(32, max(0, try values.decodeIfPresent(Double.self, forKey: .itemGap) ?? 8))
        autoArrange = try values.decodeIfPresent(Bool.self, forKey: .autoArrange) ?? false
        edgeGap = min(120, max(0, try values.decodeIfPresent(Double.self, forKey: .edgeGap) ?? 16))
        animationStyle = try values.decodeIfPresent(DockAnimationStyle.self, forKey: .animationStyle) ?? .slide
        revealDelay = min(1.5, max(0, try values.decodeIfPresent(Double.self, forKey: .revealDelay) ?? 0.2))
        animationDuration = min(1.2, max(0.1, try values.decodeIfPresent(Double.self, forKey: .animationDuration) ?? 0.3))
        hideDelay = min(1, max(0, try values.decodeIfPresent(Double.self, forKey: .hideDelay) ?? 0.15))
    }
}

// Timed hover intent, separate from rendering so rapid entry/exit is deterministic.
struct DockHoverTiming {
    private(set) var visible = false
    private var pendingSince: TimeInterval?

    mutating func revealImmediately() {
        visible = true
        pendingSince = nil
    }

    mutating func update(hovered: Bool, suspended: Bool, now: TimeInterval, revealDelay: TimeInterval, hideDelay: TimeInterval) -> Bool {
        if suspended {
            visible = false
            pendingSince = nil
        } else if hovered == visible {
            pendingSince = nil
        } else {
            if pendingSince == nil { pendingSince = now }
            let delay = hovered ? revealDelay : hideDelay
            if now - (pendingSince ?? now) + 0.000_001 >= delay {
                visible = hovered
                pendingSince = nil
            }
        }
        return visible
    }
}

enum DockMotion {
    static func hiddenOffset(edge: Edge, size: CGSize) -> CGSize {
        switch edge {
        case .left: return CGSize(width: -size.width, height: 0)
        case .right: return CGSize(width: size.width, height: 0)
        case .top: return CGSize(width: 0, height: -size.height)
        case .bottom: return CGSize(width: 0, height: size.height)
        }
    }
}

enum DockPopoverPlacement {
    static func side(for edge: Edge, anchor: CGRect, screen: CGRect, size: CGSize) -> Edge {
        let left = (Edge.left, anchor.minX - screen.minX, size.width)
        let right = (Edge.right, screen.maxX - anchor.maxX, size.width)
        let top = (Edge.top, screen.maxY - anchor.maxY, size.height)
        let bottom = (Edge.bottom, anchor.minY - screen.minY, size.height)
        let preferences: [(Edge, CGFloat, CGFloat)]
        switch edge {
        case .left: preferences = [right, left, top, bottom]
        case .right: preferences = [left, right, top, bottom]
        case .top: preferences = [bottom, top, right, left]
        case .bottom: preferences = [top, bottom, right, left]
        }
        return preferences.first { $0.1 >= $0.2 + 12 }?.0
            ?? preferences.max { $0.1 / max(1, $0.2) < $1.1 / max(1, $1.2) }?.0
            ?? edge
    }
}

enum DockVisibility {
    static func shouldShow(mouse: CGPoint, frame: CGRect, screenFrame: CGRect, edge: Edge,
                           revealed: Bool, suspended: Bool, mouseButtonDown: Bool = false) -> Bool {
        guard !suspended, revealed || !mouseButtonDown,
              mouse.x >= screenFrame.minX, mouse.x <= screenFrame.maxX,
              mouse.y >= screenFrame.minY, mouse.y <= screenFrame.maxY else { return false }
        // Hidden docks require the outermost screen point, beside their own segment.
        // Open docks include the corridor from the edge to their buttons, including
        // space reserved by the macOS menu bar or system Dock.
        switch edge {
        case .left:
            return mouse.y >= frame.minY && mouse.y <= frame.maxY &&
                (revealed ? mouse.x <= frame.maxX : mouse.x < screenFrame.minX + 1)
        case .right:
            return mouse.y >= frame.minY && mouse.y <= frame.maxY &&
                (revealed ? mouse.x >= frame.minX : mouse.x >= screenFrame.maxX - 1)
        case .top:
            return mouse.x >= frame.minX && mouse.x <= frame.maxX &&
                (revealed ? mouse.y >= frame.minY : mouse.y >= screenFrame.maxY - 1)
        case .bottom:
            return mouse.x >= frame.minX && mouse.x <= frame.maxX &&
                (revealed ? mouse.y <= frame.maxY : mouse.y < screenFrame.minY + 1)
        }
    }
}

enum DockDisplays {
    // -1 means every connected screen; nonnegative values keep existing selections.
    static func indices(selection: Int, count: Int) -> [Int] {
        guard count > 0 else { return [] }
        return selection == -1 ? Array(0..<count) : [min(max(0, selection), count - 1)]
    }

    static func displayID(_ screen: NSScreen) -> CGDirectDisplayID? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32
    }

    static func identifier(_ screen: NSScreen) -> String? {
        guard let id = displayID(screen) else { return nil }
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return String(id) }
        return CFUUIDCreateString(nil, uuid) as String
    }
}

@MainActor
final class DockStore: ObservableObject {
    @Published var previousImport: URL?
    @Published var layoutLocked = false
    @Published var safeMode = false
    private var refreshingSuggestions = false
    @Published private(set) var savedDocks: [DockConfiguration] = []
    var docks: [DockConfiguration] {
        get { savedDocks }
        set {
        let oldValue = savedDocks
        if !loading && (safeMode || (layoutLocked && !refreshingSuggestions) || !LayoutValidation.valid(newValue)) {
            error = safeMode ? "Safe mode protects your saved docks." : layoutLocked ? "Unlock the layout in Tools → Protection before editing." : "Invalid dock dimensions or duplicate item IDs."
            return
        }
        if !loading && !restoringHistory && oldValue != newValue {
            undoStack.append(oldValue)
            if undoStack.count > 50 { undoStack.removeFirst() }
            redoStack.removeAll()
        }
        savedDocks = newValue
        save()
        }
    }
    @Published private(set) var undoStack: [[DockConfiguration]] = []
    @Published private(set) var redoStack: [[DockConfiguration]] = []
    private var restoringHistory = false
    @Published var refreshStatus: [AutomaticSource: String] = [:]
    var refreshAutomatic: (() -> Void)?

    func applyAutomaticItems(_ ranked: [AutomaticSource: [DockItem]]) {
        var updated = docks
        for index in updated.indices where updated[index].enabled {
            guard let source = updated[index].activeSource, let items = ranked[source], !items.isEmpty else { continue }
            updated[index].items = source.merge(items, into: updated[index].items)
        }
        guard updated != docks else { return }
        restoringHistory = true
        refreshingSuggestions = true
        docks = updated
        refreshingSuggestions = false
        restoringHistory = false
    }
    @Published var macDockStatus = ""
    private var checkingMacDock = false

    func refreshMacDock() {
        guard !layoutLocked,!safeMode,!checkingMacDock, docks.contains(where: { $0.enabled && $0.isMirror }),
              !arranging, draggingItemID == nil else { return }
        checkingMacDock = true
        let profile = activeProfileID
        Task {
            let result = await MacDockSnapshot.load()
            checkingMacDock = false
            guard activeProfileID == profile else { refreshMacDock(); return }
            guard !arranging, draggingItemID == nil else { return }
            guard let snapshot = result else {
                macDockStatus = "Mac Dock unavailable. Keeping the last working layout."
                return
            }
            updateMirrors(from: snapshot)
            let message = "Checked " + Date().formatted(date: .omitted, time: .shortened)
            if macDockStatus != message { macDockStatus = message }
        }
    }

    func updateMirrors(from snapshot: MacDockSnapshot) {
        let refreshed = docks.map { dock -> DockConfiguration in
            guard dock.enabled, let link = dock.macDock else { return dock }
            return snapshot.configuration(link, updating: dock)
        }
        guard refreshed != docks else { return }
        restoringHistory = true
        docks = refreshed
        restoringHistory = false
    }

    func clearHistory() { undoStack = []; redoStack = [] }
    func undoLayout() {
        guard !layoutLocked,!safeMode,let previous = undoStack.popLast() else { return }
        redoStack.append(docks); restoringHistory = true; docks = previous; restoringHistory = false
        if !docks.contains(where: { $0.id == selectedID }) { selectedID = docks.first?.id }
    }
    func redoLayout() {
        guard !layoutLocked,!safeMode,let next = redoStack.popLast() else { return }
        undoStack.append(docks); restoringHistory = true; docks = next; restoringHistory = false
        if !docks.contains(where: { $0.id == selectedID }) { selectedID = docks.first?.id }
    }
    var editInStudio: ((UUID, DockItem) -> Void)?
    @Published var requestedItem: DockItem?
    @Published var selectedID: UUID?
    @Published var arranging = false
    @Published var draggingItemID: UUID?
    @Published var profiles: [DockProfile] = []
    @Published var activeProfileID: UUID?
    @Published var hideFullscreen = false { didSet { saveProfiles() } }
    @Published var presentationMode = false
    var profilesReady = false
    private var loading = true
    @Published var error: String?
    var changed: (() -> Void)?
    let location: URL

    init(location: URL? = nil) {
        self.location = location ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Odock/configuration.json")
        if FileManager.default.fileExists(atPath: self.location.path) {
            do { docks = try JSONDecoder().decode([DockConfiguration].self, from: Data(contentsOf: self.location)) }
            catch { self.error = "Could not read saved docks: \(error.localizedDescription). Your saved file has been preserved." }
        } else {
            docks = [DockConfiguration(name: "Everyday", edge: .top, hotkeyNumber: 1, items: [
                DockItem(name: "Finder", kind: .application, target: "/System/Library/CoreServices/Finder.app"),
                DockItem(name: "Safari", kind: .application, target: "/Applications/Safari.app"),
                DockItem(name: "Downloads", kind: .file, target: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path),
                DockItem(name: "Spotlight", kind: .shortcut, target: "", keyCode: 49, shortcutLabel: "Space")
            ])]
        }
        loadProfiles()
        layoutLocked = FileManager.default.fileExists(atPath:safetyFolder.appendingPathComponent("locked").path)
        if error != nil || !LayoutValidation.valid(docks) { safeMode = true; docks = [] }
        selectedID = docks.first?.id
        loading = false
    }

    private func save() {
        guard !loading,!safeMode else { return }
        do {
            try FileManager.default.createDirectory(at: location.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(docks).write(to: location, options: .atomic)
        } catch { self.error = "Could not save docks: \(error.localizedDescription)" }
        saveProfiles()
        changed?()
    }

    func addDock() {
        guard !layoutLocked,!safeMode else {error="Unlock or recover your layout in Tools → Protection.";return}
        let edge = Edge.allCases.first { edge in !docks.contains { $0.edge == edge } } ?? .right
        let dock = DockConfiguration(name: "\(edge.title) dock", edge: edge)
        docks.append(dock)
        selectedID = dock.id
    }

    func removeDock(_ id: UUID) {
        guard !layoutLocked,!safeMode else {return}
        docks.removeAll { $0.id == id }
        selectedID = docks.first?.id
    }

    func toggleCategory(_ itemID: UUID, dockID: UUID) {
        guard let dockIndex = docks.firstIndex(where: { $0.id == dockID }),
              let itemIndex = docks[dockIndex].items.firstIndex(where: { $0.id == itemID && $0.kind == .separator }) else { return }
        docks[dockIndex].items[itemIndex].categoryCollapsed = !(docks[dockIndex].items[itemIndex].categoryCollapsed ?? false)
    }

    var commands: [String: () -> Void] = [:]
    var presentItem: ((DockItem)->Void)?
    var recordLaunch: ((DockItem)->Void)?
    func run(_ item: DockItem) {
        if item.kind == .shortcut,let required = item.onlyInApp, NSWorkspace.shared.frontmostApplication?.bundleIdentifier != required {
            error = "Switch to the shortcut’s target app first."
            return
        }
        recordLaunch?(item)
        guard item.kind != .separator && item.kind != .widget && item.kind != .systemControl else { return }
        if item.kind == .spacer { return }
        if item.kind == .macShortcut {
            var components = URLComponents()
            components.scheme = "shortcuts"
            components.host = "run-shortcut"
            components.queryItems = [URLQueryItem(name: "name", value: item.target)]
            guard let url = components.url, NSWorkspace.shared.open(url) else {
                error = "Could not open Shortcuts."
                return
            }
            return
        }
        if item.kind == .launchGroup {
            let destinations = item.target.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            var failed: [String] = []
            if let path = item.projectDirectory, path.hasPrefix("/"), destinations.contains(path) {
                let editor = ["com.microsoft.VSCode","com.microsoft.VSCodeInsiders"].compactMap {
                    NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)
                }.first
                if let editor {
                    NSWorkspace.shared.open([URL(fileURLWithPath:path)], withApplicationAt:editor, configuration:.init()) {
                        [weak self] _, failure in
                        if let failure { Task { @MainActor in self?.error = failure.localizedDescription } }
                    }
                } else { failed.append("Install VS Code or VS Code Insiders") }
            }
            for destination in destinations {
                let url = destination.hasPrefix("/") || destination.hasPrefix("~")
                    ? URL(fileURLWithPath: NSString(string: destination).expandingTildeInPath)
                    : URL(string: destination)
                guard let url, url.isFileURL || ["https", "http"].contains(url.scheme?.lowercased() ?? "") else {
                    failed.append(destination)
                    continue
                }
                if !NSWorkspace.shared.open(url) { failed.append(destination) }
            }
            if !failed.isEmpty { error = "Could not open: " + failed.joined(separator: ", ") }
            return
        }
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
            if let data = item.customImage, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().scaledToFit()
            } else if item.customSymbol != nil || item.customColor != nil {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.25).fill(iconColor)
                    Image(systemName: item.customSymbol?.isEmpty == false ? item.customSymbol! : item.kind.symbol).font(.system(size: size * 0.48)).foregroundStyle(.white)
                }
            } else if item.kind == .application || item.kind == .file {
                Image(nsImage: NSWorkspace.shared.icon(forFile: item.target)).resizable().scaledToFit()
            } else if item.kind == .website {
                WebsiteIcon(target: item.target, size: size)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.25).fill(tileColor.gradient)
                        .overlay(RoundedRectangle(cornerRadius: size * 0.25).strokeBorder(.white.opacity(0.19)))
                    Image(systemName: tileSymbol).font(.system(size: size * 0.48, weight: .medium)).foregroundStyle(.white)
                }
            }
        }.frame(width: size, height: size)
    }
    private var tileSymbol: String {
        if item.kind == .systemControl { return SystemControlKind(rawValue: item.target)?.symbol ?? item.kind.symbol }
        if item.kind == .widget {
            let symbols = ["clock":"clock", "calendar":"calendar", "uptime":"timer", "battery":"battery.75",
                           "spotify":"music.note", "weather":"cloud.sun.fill", "notes":"note.text", "clipboard":"clipboard",
                           "reminders":"list.bullet", "systemLoad":"cpu", "memory":"memorychip", "focusTimer":"moon.fill",
                           "dropShelf":"tray.fill", "worldClock":"globe", "monthCalendar":"calendar",
                           "storage":"internaldrive.fill", "events":"calendar.badge.clock"]
            return symbols[item.target] ?? item.kind.symbol
        }
        return item.kind.symbol
    }
    private var tileColor: Color {
        switch item.kind {
        case .systemControl: return Color(red: 0.19, green: 0.49, blue: 0.86)
        case .widget: return .teal
        case .macShortcut, .shortcut: return .indigo
        case .launchGroup: return .purple
        case .smartFolder: return .blue
        default: return .gray
        }
    }
    private var iconColor: Color {
        switch item.customColor { case "silver": return .gray; case "blue": return .blue; case "green": return .green; case "orange": return .orange; case "pink": return .pink; default: return .purple }
    }
}
