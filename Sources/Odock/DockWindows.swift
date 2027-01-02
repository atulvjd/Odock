import AppKit
import SwiftUI
import Carbon
import Combine

final class DockPanel: NSPanel {
    var keyboardHandler: ((NSEvent) -> Bool)?
    override var canBecomeKey: Bool { keyboardHandler != nil }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && keyboardHandler?(event) == true { return }
        super.sendEvent(event)
    }
}

enum DockKeyInput {
    case type(String)
    case move(DockNavigationDirection), tab(Int), page(Int), activate, cancel
}

struct DockStrip: View {
    let dock: DockConfiguration
    let grid: DockGrid
    @ObservedObject var store: DockStore
    let settings: () -> Void
    @ObservedObject var presentation: DockPresentationState
    @ViewState private var detail: DockItem?
    @ViewState private var pointer: CGPoint?
    @ViewState private var hovered: UUID? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("extra.idle") var idle = false
    @AppStorage("extra.proximity") var proximity = false
    @AppStorage("extra.optics") var optics = false
    @AppStorage("extra.physics") var physics = false
    @AppStorage("extra.folders") var folders = false
    @AppStorage("extra.share") var share = false
    @AppStorage("magnetic") private var magnetic = false
    @AppStorage("shine") private var shine = false
    @AppStorage("islands") private var islands = false
    @AppStorage("floatingGroups") private var floating = false
    @AppStorage("iconPack") private var iconPack = "Original"
    @AppStorage("motionDuration") private var duration = 0.18
    @AppStorage("motionBounce") private var bounce = 0.15
    @AppStorage("motionCurve") private var curve = "Smooth"
    @AppStorage("routeDrops") private var routeDrops = false
    @ViewState private var dropBefore: UUID?
    @ViewState private var dropAtEnd = false

    var body: some View {
        ZStack(alignment: .topLeading) { contents }
        .frame(width: grid.contentSize.width, height: grid.contentSize.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .modifier(DockHoverTracking(grid: grid, hovered: $hovered, pointer: dock.fitSingleStrip == true || magnetic || shine || optics || proximity || physics ? $pointer : nil))
        .background {
            if shine || optics, hovered != nil, !reduceMotion, let pointer {
                RadialGradient(colors:[.white.opacity(0.21),.clear],center:UnitPoint(x:pointer.x/max(grid.contentSize.width,1),y:pointer.y/max(grid.contentSize.height,1)),startRadius:0,endRadius:86)
                    .clipShape(RoundedRectangle(cornerRadius:dock.cornerRadius)).allowsHitTesting(false)
            }
        }
        .padding(grid.surfacePadding)
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            dropBefore = nil
            dropAtEnd = false
            guard !dock.isMirror else { return false }
            store.insertDropped(urls, into: dock.id)
            return !urls.isEmpty
        } isTargeted: { dropAtEnd = $0 }
        .overlay(alignment: .bottom) {
            if !dock.isMirror && dropAtEnd && dropBefore == nil {
                Text(dock.items.isEmpty ? "Drop here" : "Drop at end").font(.caption2.bold())
                    .padding(5).foregroundStyle(.black).background(DockTheme.accent, in: Capsule()).allowsHitTesting(false)
            }
        }
        .contextMenu {
            Button("Edit in Studio…", action: settings)
            if dock.isMirror {
                Button("Refresh Mac Dock") { store.refreshMacDock() }
            } else {
                Button("Add apps, files or folders…") {
                    let panel = NSOpenPanel()
                    panel.canChooseFiles = true
                    panel.canChooseDirectories = true
                    panel.allowsMultipleSelection = true
                    NSApp.activate(ignoringOtherApps: true)
                    if panel.runModal() == .OK { store.insertDropped(panel.urls, into: dock.id) }
                }
                if dock.activeSource != nil {
                    Button("Refresh now") { store.refreshAutomatic?() }
                }
                Divider()
                Button(store.arranging && store.selectedID == dock.id ? "Finish arranging" : "Arrange dock") {
                    if store.arranging && store.selectedID == dock.id { store.arranging = false }
                    else { store.selectedID = dock.id; store.arranging = true }
                }
            }
        }
        .onChange(of:presentation.revealed) { _,visible in
            if !visible { hovered = nil; pointer = nil }
        }
        .onChange(of:hovered) { old,new in
            if let item = dock.items.first(where:{ $0.id == new && $0.kind == .file }) {
                DockExtras.shared.hoveredFile = item.target
            } else if dock.items.contains(where:{ $0.id == old && $0.kind == .file }) {
                DockExtras.shared.hoveredFile = nil
            }
        }
        .onChange(of: detail?.id) { old, new in
            if let old { presentation.setDetail(false, for: old) }
            if let new { Feature.sound("Tink"); presentation.setDetail(true, for: new) }
        }
        .onReceive(presentation.dismissDetails) { detail = nil }
        .onReceive(presentation.activations) { id in
            if let item = dock.items.first(where: { $0.id == id }) { activate(item, fromKeyboard: true) }
        }
        .onDisappear {
            if dock.items.contains(where:{ $0.id == hovered && $0.kind == .file }) { DockExtras.shared.hoveredFile = nil }
            if let detail { presentation.setDetail(false, for: detail.id) }
        }
    }

    @ViewBuilder private var contents: some View {
        let positions = grid.stripPositions(hovered: reduceMotion || store.arranging ? nil : hovered,
                                            amount: dock.magnification, neighbors: dock.magnificationNeighbors, pointer: pointer)
        ForEach(dock.items) { item in
            if let placement = grid.placements.first(where: { $0.id == item.id }) {
            let box = grid.frame(for: placement)
            let shift = displacement(box, item, positions[item.id]?.offset ?? .zero)
            let scale = store.arranging || reduceMotion ? 1 : positions[item.id]?.scale ?? grid.magnification(for: placement, hovered: hovered,
                amount: dock.magnification, neighbors: dock.magnificationNeighbors)
            Group {
            if item.kind == .spacer {
                Color.clear.contentShape(Rectangle()).accessibilityHidden(true)
            } else if item.isPlainDivider {
                DockDivider(verticalDock: dock.edge.vertical, thickness: dividerThickness(item))
                    .frame(width:box.width,height:box.height).contentShape(Rectangle())
                    .onTapGesture { if floating { detail = item } }
            } else if item.kind == .separator {
                Button { if floating || dock.activeSource == .brave { detail = item } else { store.toggleCategory(item.id, dockID: dock.id) } } label: {
                if dock.edge.vertical {
                    VStack(spacing: 5) {
                        Rectangle().fill(.white.opacity(0.25)).frame(height: 1)
                        Label(item.name, systemImage: item.categoryCollapsed == true ? "chevron.right" : "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                    }.padding(4)
                } else {
                    HStack(spacing: 5) {
                        Rectangle().fill(.white.opacity(0.25)).frame(width: 1)
                        Label(item.name, systemImage: item.categoryCollapsed == true ? "chevron.right" : "chevron.down").font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary).lineLimit(2)
                    }.padding(4)
                }
                }.buttonStyle(.plain)
                .help(item.categoryCollapsed == true ? "Expand category" : "Collapse category")
            } else if item.kind == .widget && idle && !presentation.revealed {
                Color.clear
            } else if item.kind == .widget {
                WidgetStackTile(item: item, size: dock.iconSize, dimensions: box.size,
                                opened: { presentation.setDetail($0, for: item.id) })
            } else if item.kind == .systemControl {
                SystemControlTile(item: item, dock: dock, scale: scale, hovered: hovered == item.id, presentation: presentation)
            } else if item.kind == .application {
                ApplicationDockItem(item: item, dock: dock, store: store, hovered: hovered == item.id, scale: scale,
                                    presentation: presentation)
            } else {
                Button { activate(item) } label: {
                    DockIconFace(item: item, dock: dock, hovered: hovered == item.id,
                                 scale: scale, selected: detail?.id == item.id)
                }
                .buttonStyle(DockPressStyle())
                .contextMenu {
                    if share, item.kind == .website || item.kind == .file,let url = item.kind == .file ? URL(fileURLWithPath:item.target) : URL(string:item.target) {
                        ShareLink(item:url) { Label("Share",systemImage:"square.and.arrow.up") }
                    }
                    if item.kind == .file { Button("Quick Look") { DockExtras.preview(item.target) } }
                    DockItemActions(store: store, dockID: dock.id, item: item)
                    if !dock.isMirror {
                        Divider()
                        Button("Arrange dock") {
                            store.selectedID = dock.id
                            store.arranging = true
                        }
                    }
                }
                .help(item.kind == .shortcut ? "\(item.name) · \(item.keyLabel)" : item.name)
            }
            }
            .modifier(IconTreatment(pack:item.isDockIcon ? iconPack : "Original"))
            .background { if !item.name.isEmpty && !store.arranging { HoverName(name: item.name, edge: dock.edge) } }
            .accessibilityLabel(item.name)
            .accessibilityAddTraits(presentation.focusedItem == item.id ? [.isSelected] : [])
            .frame(width: box.width, height: box.height)
            .contentShape(Rectangle())
            .background {
                if item.kind == .file || item.kind == .smartFolder || item.kind == .widget || item.kind == .separator {
                    DockAnchoredPopover(isPresented: Binding(
                        get: { detail?.id == item.id },
                        set: { if !$0 && detail?.id == item.id { detail = nil } }
                    ), edge: dock.edge, estimatedSize: detailSize(for: item)) {
                        detailContents(for: item)
                    }
                }
            }
            .overlay {
                if presentation.focusedItem == item.id {
                    RoundedRectangle(cornerRadius: 9).strokeBorder(.background, lineWidth: 4)
                        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(DockTheme.accent, lineWidth: 2))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .overlay {
                if store.arranging && store.selectedID == dock.id {
                    RoundedRectangle(cornerRadius: 10).fill(DockTheme.accent.opacity(0.10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(DockTheme.accent.opacity(0.65), style: StrokeStyle(lineWidth: 1, dash: [4])))
                        .onDrag {
                            store.draggingItemID = item.id
                            return NSItemProvider(object: URL(string: "odock-item://move/\(item.id.uuidString)?profile=\(store.activeProfileID?.uuidString ?? "")")! as NSURL)
                        }
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                dropBefore = nil
                Feature.sound("Pop")
                if routeDrops && !store.arranging && urls.allSatisfy({ $0.isFileURL }) {
                    if item.kind == .application && store.openDocuments(urls,using:item) { return true }
                    if item.kind == .website || item.kind == .macShortcut { return FileRoute.send(urls,item) }
                }
                if dock.isMirror { return store.openDocuments(urls, using: item) }
                store.insertDropped(urls, into: dock.id, before: item.id)
                return !urls.isEmpty
            } isTargeted: { targeted in
                if targeted,folders,!store.arranging,item.kind == .file,FolderBrowser.browsable(URL(fileURLWithPath:item.target)) {
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.55) {
                        if dropBefore == item.id && NSEvent.pressedMouseButtons != 0 { detail = item }
                    }
                }
                if targeted && (!dock.isMirror || item.kind == .application) { dropBefore = item.id }
                else if dropBefore == item.id { dropBefore = nil }
            }
            .overlay(alignment: .topLeading) {
                if dropBefore == item.id {
                    RoundedRectangle(cornerRadius: 10).stroke(DockTheme.accent, lineWidth: 2)
                        .overlay(alignment: .top) {
                            Text(dock.isMirror || (routeDrops && [.website,.application,.macShortcut].contains(item.kind) && !store.arranging) ? "Open" : "Insert before").font(.system(size: 9, weight: .bold)).padding(4).foregroundStyle(.black).background(DockTheme.accent, in: Capsule())
                        }.allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if store.arranging && store.selectedID == dock.id && item.kind == .widget {
                    WidgetResizeHandle(columns: item.columnSpan ?? 2, rows: item.rowSpan ?? 1, unit: grid.unit) { columns, rows in
                        store.resizeWidget(item.id, dockID: dock.id, columns: columns, rows: rows)
                    }
                }
            }
            .overlay(alignment:.topTrailing) {
                if islands && item.kind == .widget && !store.arranging {
                    Button { detail = item } label: { Image(systemName:"arrow.up.left.and.arrow.down.right").padding(5).background(.regularMaterial,in:Circle()) }.buttonStyle(.plain)
                }
            }
            .modifier(IconActions(item:item,store:store,presentation:presentation,distance:pointer.map{hypot($0.x-box.midX,$0.y-box.midY)} ?? 500,targeted:dropBefore == item.id))
            .modifier(DockGesture(item:item,store:store,enabled:!store.arranging))
            .offset(shift)
            .animation(reduceMotion ? nil : motion, value: shift)
            .offset(x: box.minX, y: box.minY)
            .zIndex(hovered == item.id ? 2 : scale > 1 ? 1 : 0)
            }
        }

    }

    private var motion: Animation {
        if physics { return .interactiveSpring(response:0.22,dampingFraction:0.79) }
        switch curve {
        case "Spring": return .spring(duration:duration,bounce:bounce)
        case "Linear": return .linear(duration:duration)
        default: return .smooth(duration:duration)
        }
    }
    private func displacement(_ box:CGRect,_ item:DockItem,_ initial:CGSize) -> CGSize {
        guard magnetic, hovered == item.id, item.isDockIcon, let pointer, !reduceMotion, !store.arranging else { return initial }
        return CGSize(width:initial.width + (pointer.x-box.midX)*0.12,height:initial.height + (pointer.y-box.midY)*0.12)
    }
    private func activate(_ item: DockItem, fromKeyboard: Bool = false) {
        switch item.kind {
        case .application, .systemControl, .spacer: return
        case .separator:
            if !item.isPlainDivider { store.toggleCategory(item.id, dockID: dock.id) }
        case .widget, .smartFolder: detail = detail?.id == item.id ? nil : item
        default:
            if item.kind == .file && (item.target == FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash").path || (!fromKeyboard && NSEvent.modifierFlags.contains(.command))) {
                store.run(item)
            } else if item.kind == .file && FolderBrowser.browsable(URL(fileURLWithPath: item.target)) {
                detail = detail?.id == item.id ? nil : item
            } else if fromKeyboard {
                presentation.releaseKeyboard?()
                DispatchQueue.main.async { store.run(item) }
            } else {
                store.run(item)
            }
        }
    }

    private func detailSize(for item: DockItem) -> CGSize {
        if item.kind == .widget { return CGSize(width: 354, height: 254) }
        if item.kind == .smartFolder { return CGSize(width: 340, height: 370) }
        return CGSize(width: 3 * (dock.iconSize + 42) + 36, height: 490)
    }

    @ViewBuilder private func detailContents(for item: DockItem) -> some View {
        if item.kind == .separator { GroupPanel(dock:dock,divider:item,store:store) } else if item.kind == .widget {
            VStack(alignment: .leading, spacing: 10) {
                Text(item.name).font(.headline)
                WidgetStackTile(item: item, size: dock.iconSize,
                                dimensions: CGSize(width: 326, height: item.rowSpan == 1 ? 110 : 206))
            }.padding(14).background(DockTheme.canvas).preferredColorScheme(.dark)
        } else if item.kind == .smartFolder {
            SmartFolderBrowser(item: item)
        } else {
            FolderBrowser(path: item.target, iconSize: dock.iconSize)
        }
    }
}

@MainActor
final class DockPresentationState: ObservableObject {
    @Published var revealed = false
    @Published var keyboardActive = false
    @Published var focusedItem: UUID?
    private(set) var openDetails: Set<UUID> = []
    let keys = PassthroughSubject<DockKeyInput, Never>()
    let activations = PassthroughSubject<UUID, Never>()
    let dismissDetails = PassthroughSubject<Void, Never>()
    var releaseKeyboard: (() -> Void)?

    func setDetail(_ open: Bool, for item: UUID) {
        if open { openDetails.insert(item) }
        else { openDetails.remove(item) }
    }

    func closeDetails() {
        dismissDetails.send()
        openDetails.removeAll()
    }
}

struct AnimatedDockStrip: View {
    @Environment(\.colorScheme) private var systemColorScheme
    let dock: DockConfiguration
    let store: DockStore
    let layout: DockPages
    let reduceMotion: Bool
    let settings: () -> Void
    @ObservedObject var presentation: DockPresentationState
    @ViewState private var pageIndex = 0
    @ViewState private var prefix = ""
    @ViewState private var lastTyped: TimeInterval = 0

    var body: some View {
        let page = layout.pages[pageIndex]
        VStack(spacing: 0) {
            DockStrip(dock: page.dock, grid: page.grid, store: store, settings: settings,
                      presentation: presentation)
                .id(pageIndex)
                .transition(.opacity)

            if layout.pages.count > 1 {
                Spacer(minLength: 0)
                Rectangle().fill(.primary.opacity(0.12)).frame(height: 1).padding(.horizontal, 9)
                DockPageControls(selection: pageIndex, count: layout.pages.count) { next in
                    changePage(next, step: 1)
                }
                .frame(height: DockPages.navigationHeight - 1)
            }
        }
        .frame(width: max(1, layout.size.width - 12), height: max(1, layout.size.height - 12), alignment: .top)
        .background(DockSurface(dock: dock))
        .padding(6)
        .frame(width: layout.size.width, height: layout.size.height)
        .environment(\.colorScheme, DockAppearance.colorScheme(for: dock, system: systemColorScheme))
        .modifier(DockRevealEffect(dock: dock, size: layout.size, revealed: presentation.revealed, reduceMotion: reduceMotion))
        .clipped()
        .onChange(of: presentation.keyboardActive, initial: true) { _, active in
            prefix = ""
            presentation.focusedItem = active ? page.grid.focusable.first?.id : nil
            if active && presentation.focusedItem == nil,
               let next = layout.pages.indices.first(where: { !layout.pages[$0].grid.focusable.isEmpty }) {
                changePage(next, step: 1)
            }
        }
        .onReceive(presentation.keys, perform: handle)
    }

    private func changePage(_ next: Int, step: Int) {
        presentation.closeDetails()
        let focusable = layout.pages[next].grid.focusable
        presentation.focusedItem = presentation.keyboardActive ? (step < 0 ? focusable.last?.id : focusable.first?.id) : nil
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) { pageIndex = next }
    }

    private func advancePage(_ step: Int, wrapping: Bool = false) {
        let count = layout.pages.count
        for distance in 1...count {
            let target = pageIndex + step * distance
            if !wrapping && !layout.pages.indices.contains(target) { return }
            let index = (target + count) % count
            if !layout.pages[index].grid.focusable.isEmpty {
                changePage(index, step: step)
                return
            }
        }
    }

    private func handle(_ input: DockKeyInput) {
        guard presentation.keyboardActive else { return }
        if !presentation.openDetails.isEmpty {
            if case .cancel = input { presentation.closeDetails() }
            return
        }
        let grid = layout.pages[pageIndex].grid
        if case .type(let text) = input {
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastTyped > 0.85 { prefix = "" }
            lastTyped = now
            let candidate = prefix + text
            if let match = layout.jump(to: candidate, startingAt: pageIndex) {
                prefix = candidate
                if match.page != pageIndex { changePage(match.page, step: 1) }
                presentation.focusedItem = match.id
            } else {
                NSSound.beep()
            }
            return
        }
        prefix = ""
        switch input {
        case .type: break
        case .cancel: presentation.releaseKeyboard?()
        case .activate:
            if let item = presentation.focusedItem { presentation.activations.send(item) }
        case .page(let step): advancePage(step)
        case .tab(let step):
            let items = grid.focusable.map(\.id)
            if let id = presentation.focusedItem, let index = items.firstIndex(of: id), items.indices.contains(index + step) {
                presentation.focusedItem = items[index + step]
            } else { advancePage(step, wrapping: true) }
        case .move(let direction):
            if let id = presentation.focusedItem, let next = grid.focus(from: id, toward: direction) {
                presentation.focusedItem = next
            } else if presentation.focusedItem == nil, let first = grid.focusable.first {
                presentation.focusedItem = first.id
            } else if direction.horizontal != dock.edge.vertical {
                advancePage(direction.step)
            }
        }
    }
}

struct DockPageControls: View {
    let selection: Int
    let count: Int
    let select: (Int) -> Void

    var body: some View {
        HStack(spacing: 2) {
            button(-1, symbol: "chevron.left", title: "Previous page")
            Text("\(selection + 1)/\(count)")
                .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.65).foregroundStyle(.secondary)
                .accessibilityLabel("Page \(selection + 1) of \(count)")
            button(1, symbol: "chevron.right", title: "Next page")
        }
    }

    private func button(_ step: Int, symbol: String, title: String) -> some View {
        let available = (0..<count).contains(selection + step)
        return Button { select(selection + step) } label: {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
                .frame(minWidth: 16, idealWidth: 22).frame(height: 24).contentShape(Rectangle())
        }
        .buttonStyle(DockPressStyle())
        .disabled(!available)
        .opacity(available ? 1 : 0.35)
        .help(title).accessibilityLabel(title)
    }
}

private struct DockInstance: Hashable {
    let dockID: UUID
    let screenIndex: Int
}

@MainActor
final class DockWindowManager {
    let store: DockStore
    var search: (() -> Void)?
    var settings: () -> Void = {}
    private var panels: [DockInstance: DockPanel] = [:]
    private var frames: [DockInstance: NSRect] = [:]
    private var screenFrames: [DockInstance: NSRect] = [:]
    private var configurations: [DockInstance: DockConfiguration] = [:]
    private var presentations: [DockInstance: DockPresentationState] = [:]
    private var hoverTiming: [DockInstance: DockHoverTiming] = [:]
    private var pendingHide: [DockInstance: DispatchWorkItem] = [:]
    private var manuallyHidden: Set<UUID> = []
    private var timer: Timer?
    private var fullscreenDisplays: Set<CGDirectDisplayID> = []
    private var nextFullscreenCheck: TimeInterval = 0
    private var economy = DockExtras.saving
    private var previousUpdate: TimeInterval = 0
    private var contextTimer: Timer?
    private var contextHiddenItems: [UUID: Set<UUID>] = [:]
    private var keyboardInstance: DockInstance?
    private weak var previousKeyWindow: NSWindow?
    private var previousFrontApp: pid_t?
    private var dismissedKeyboardDock: DockInstance?

    private func hiddenItems() -> [UUID: Set<UUID>] {
        let needsCalendar = store.docks.contains { dock in
            dock.enabled && dock.items.contains { $0.visibility == .duringCalendarEvent }
        }
        let context = DockContext(
            inCalendarEvent: needsCalendar && AgendaStore.shared.inCalendarEvent(at: Date()),
            shelfHasFiles: !DropShelf.shared.files.isEmpty
        )
        var result: [UUID: Set<UUID>] = [:]
        for dock in store.docks where dock.enabled {
            guard !store.arranging || store.selectedID != dock.id else { continue }
            let hidden = Set(dock.items.filter { $0.kind != .separator && (!context.shows($0) || ($0.onlyInApp != nil && $0.onlyInApp != WorkspaceRules.shared.activeID)) }.map(\.id))
            if !hidden.isEmpty { result[dock.id] = hidden }
        }
        return result
    }
    private var hotkeys: [EventHotKeyRef] = []
    private var hotkeyDocks: [UInt32: UUID] = [:]
    private var eventHandler: EventHandlerRef?
    private var renderedArrangementMode = false
    private var recentApps: [DockItem] = []
    private var runningObserver: AnyCancellable?
    private var appObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?

    init(store: DockStore) {
        self.store = store
        var handler: EventHandlerRef?
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return noErr }
            var identifier = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            let manager = Unmanaged<DockWindowManager>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { manager.toggle(identifier.id) }
            return noErr
        }, 1, &event, pointer, &handler)
        eventHandler = handler
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        runningObserver = RunningApplications.shared.$applications
            .map { apps in Set(apps.filter { $0.activationPolicy == .regular && !$0.isTerminated }.map(\.processIdentifier)) }
            .removeDuplicates().dropFirst()
            .debounce(for: .milliseconds(200), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, !self.store.arranging, self.store.docks.contains(where: { $0.enabled && $0.showOpenApps == true }) else { return }
                self.reload()
            }
        if let app = NSWorkspace.shared.frontmostApplication { recordRecent(app) }
        appObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            MainActor.assumeIsolated {
                guard let self, let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      self.recordRecent(app), !self.store.arranging, self.store.docks.contains(where: { $0.enabled && $0.recentAppCount > 0 }) else { return }
                self.reload()
            }
        }
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let now = ProcessInfo.processInfo.systemUptime
                if self.idleMode && !self.hoverTiming.values.contains(where:{$0.visible}) && now-self.previousUpdate < 0.05 {return}
                if self.economy && now - self.previousUpdate < 0.04 { return }
                self.previousUpdate = now
                self.updateVisibility()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        contextTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.economy = DockExtras.saving
                self.smartEdge = Feature.on("edge")
                self.springFolders = Feature.on("folders")
                self.idleMode = Feature.on("idle")
                let arrangingChanged = self.renderedArrangementMode != self.store.arranging &&
                    self.store.docks.contains { $0.enabled && ($0.recentAppCount > 0 || $0.showOpenApps == true) }
                guard arrangingChanged || self.hiddenItems() != self.contextHiddenItems else { return }
                self.reload()
            }
        }
    }

    @discardableResult
    private func recordRecent(_ app: NSRunningApplication) -> Bool {
        guard app.activationPolicy == .regular, app.bundleIdentifier != Bundle.main.bundleIdentifier,
              let path = app.bundleURL?.resolvingSymlinksInPath().path,
              recentApps.first?.target != path else { return false }
        let item = recentApps.first { $0.target == path }
            ?? DockItem(name: app.localizedName ?? URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent,
                        kind: .application, target: path)
        recentApps.removeAll { $0.target == path }
        recentApps.insert(item, at: 0)
        if recentApps.count > 30 { recentApps.removeLast() }
        return true
    }

    func reload() {
        DockExtras.shared.hoveredFile = nil
        stopKeyboard()
        renderedArrangementMode = store.arranging
        pendingHide.values.forEach { $0.cancel() }
        pendingHide.removeAll()
        panels.values.forEach { $0.orderOut(nil) }
        panels.removeAll()
        frames.removeAll()
        screenFrames.removeAll()
        configurations.removeAll()
        presentations.removeAll()
        hoverTiming.removeAll()
        hotkeys.forEach { UnregisterEventHotKey($0) }
        hotkeys.removeAll()
        hotkeyDocks.removeAll()
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }
        let globalHotkeys = [(kVK_ANSI_P, 1000), (kVK_ANSI_H, 1001), (kVK_Space, 1002), (kVK_ANSI_D, 1003)]
        for (key, identifier) in globalHotkeys {
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(key), UInt32(cmdKey | optionKey | controlKey), EventHotKeyID(signature: 0x4F444F43, id: UInt32(identifier)), GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { hotkeys.append(ref) }
            else if identifier == 1003 { store.error = "The dock navigation shortcut ⌃⌥⌘D is already in use." }
            else { store.error = "A profile, presentation, or search hotkey is already in use." }
        }
        contextHiddenItems = hiddenItems()
        let running = store.docks.contains { $0.enabled && $0.showOpenApps == true } && !store.arranging
            ? RunningApplications.shared.dockItems : []
        let scratch = [DockExtras.shared.scratch, DockExtras.shared.adaptiveDock].compactMap { $0 }
        let active = (store.safeMode ? [] : store.docks + scratch).filter(\.enabled).compactMap { dock -> DockConfiguration? in
            var displayed = store.arranging ? dock : DockExtras.shared.displayed(dock)
            let hidden = contextHiddenItems[dock.id] ?? []
            displayed.items.removeAll { hidden.contains($0.id) }
            displayed = displayed.includingOpenApps(running)
            if !store.arranging && dock.recentAppCount > 0 {
                let pinned = Set(displayed.items.filter { $0.kind == .application }.map {
                    URL(fileURLWithPath: $0.target).resolvingSymlinksInPath().path
                })
                displayed.items.append(contentsOf: recentApps.filter { !pinned.contains($0.target) }.prefix(dock.recentAppCount))
            }
            return displayed.items.isEmpty && !hidden.isEmpty ? nil : displayed
        }
        hasMirror = active.contains(where: \.isMirror)
        let displayIdentifiers = screens.map(DockDisplays.identifier)
        for configuredDock in active {
            if configuredDock.hotkeyNumber > 0 && configuredDock.hotkeyNumber <= 9 {
                let codes: [UInt32] = [18, 19, 20, 21, 23, 22, 26, 28, 25]
                let identifier = UInt32(hotkeyDocks.count + 1)
                var ref: EventHotKeyRef?
                let status = RegisterEventHotKey(codes[configuredDock.hotkeyNumber - 1], UInt32(cmdKey | optionKey), EventHotKeyID(signature: 0x4F444F43, id: identifier), GetApplicationEventTarget(), 0, &ref)
                if status == noErr, let ref { hotkeys.append(ref); hotkeyDocks[identifier] = configuredDock.id }
                else { store.error = "The hotkey ⌥⌘\(configuredDock.hotkeyNumber) for \(configuredDock.name) is already in use. Choose another hotkey." }
            }
            for screenIndex in DockDisplays.indices(selection: configuredDock.screenIndex, count: screens.count) {
                let instance = DockInstance(dockID: configuredDock.id, screenIndex: screenIndex)
                let screen = screens[screenIndex]
                let dock = configuredDock.onDisplay(displayIdentifiers[screenIndex])
                let siblings = active.filter { $0.edge == dock.edge && DockDisplays.indices(selection: $0.screenIndex, count: screens.count).contains(screenIndex) }
                    .map { $0.onDisplay(displayIdentifiers[screenIndex]) }
                let rect = dock.usableFrame(screen: screen.frame, visible: screen.visibleFrame)
                let vertical = dock.edge.vertical
                let available = vertical ? rect.height : rect.width
                let crossLimit = max(1, (vertical ? rect.width : rect.height) - 4)
                let automatic = siblings.first(where: \.autoArrange)
                let gap: CGFloat = automatic?.edgeGap ?? 8
                // Reserve space for a pager so a large dock can keep every item reachable.
                let desired = siblings.map { sibling -> CGFloat in
                    let size = DockGrid(sibling, compactWidth: true).panelSize
                    return vertical ? size.height + DockPages.navigationHeight : max(82, size.width)
                }
                let budgets = DockEdgeArrangement.distribute(lengths: desired, available: available, minimumGap: gap)
                guard let index = siblings.firstIndex(where: { $0.id == dock.id }), budgets.indices.contains(index) else { continue }
                let layouts = zip(siblings, budgets).map { sibling, budget in
                    var fitted = sibling
                    if Feature.on("fit") {
                        while fitted.iconSize > 22 {
                            let s = DockGrid(fitted,compactWidth:true).panelSize
                            if (vertical ? s.height : s.width) <= budget.length { break }
                            fitted.iconSize -= 1
                        }
                    }
                    return DockPages(dock: fitted, limit: CGSize(
                        width: vertical ? crossLimit : budget.length,
                        height: vertical ? budget.length : crossLimit
                    ))
                }
                let usedLengths = layouts.map { vertical ? $0.size.height : $0.size.width }
                let slots = DockEdgeArrangement.distribute(lengths: usedLengths, available: available, minimumGap: gap)
                // Use the actual packed sizes for placement. Each size already fits its budget.
                let layout = layouts[index]
                let slot = slots[index]
                let lower = index > 0 ? slots[index - 1].origin + slots[index - 1].length + gap / 2 : 0
                let upper = index + 1 < slots.count ? slots[index + 1].origin - slot.length - gap / 2 : available - slot.length
                let position = automatic != nil ? slot.origin : min(max(slot.origin + dock.offset, min(lower, slot.origin)), max(upper, slot.origin))
                let short = vertical ? layout.size.width : layout.size.height
                let long = vertical ? layout.size.height : layout.size.width
                let frame: NSRect
                switch dock.edge {
                case .left: frame = NSRect(x: rect.minX + 4, y: rect.minY + position, width: short, height: long)
                case .right: frame = NSRect(x: rect.maxX - short - 4, y: rect.minY + position, width: short, height: long)
                case .top: frame = NSRect(x: rect.minX + position, y: rect.maxY - short - 4, width: long, height: short)
                case .bottom: frame = NSRect(x: rect.minX + position, y: rect.minY + 4, width: long, height: short)
                }
                let panel = DockPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
                panel.title = dock.name
                panel.isFloatingPanel = true
                panel.level = .floating
                panel.backgroundColor = .clear
                panel.isOpaque = false
                panel.hasShadow = true
                panel.hidesOnDeactivate = false
                panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                let presentation = DockPresentationState()
                let content = AnimatedDockStrip(dock: dock, store: store, layout: layout,
                    reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
                    settings: { [weak self] in
                    self?.store.selectedID = dock.id
                    self?.settings()
                }, presentation: presentation)
                panel.contentView = NSHostingView(rootView: content)
                panel.setFrame(frame, display: true)
                panels[instance] = panel
                frames[instance] = frame
                screenFrames[instance] = screen.frame
                configurations[instance] = dock
                presentations[instance] = presentation
            }
        }
        updateVisibility()
    }

    private func toggle(_ identifier: UInt32) {
        if identifier == 1010, let path = DockExtras.shared.hoveredFile { DockExtras.preview(path); return }
        if identifier == 1003 { toggleKeyboard(); return }
        if identifier == 1002 { search?(); return }
        if identifier == 1000 { store.cycleProfile(); return }
        if identifier == 1001 { store.presentationMode.toggle(); updateVisibility(); return }
        guard let id = hotkeyDocks[identifier] else { return }
        if manuallyHidden.contains(id) { manuallyHidden.remove(id) } else { manuallyHidden.insert(id) }
        updateVisibility()
    }

    func toggleKeyboard() {
        if keyboardInstance != nil {
            stopKeyboard(dismiss: true)
            updateVisibility()
            return
        }
        guard !store.presentationMode else { return }
        let mouse = NSEvent.mouseLocation
        let screens = NSScreen.screens
        let candidates = panels.keys.filter { instance in
            guard let dock = configurations[instance],
                  dock.items.contains(where: { $0.kind != .spacer && !$0.isPlainDivider }),
                  screens.indices.contains(instance.screenIndex) else { return false }
            let display = DockDisplays.displayID(screens[instance.screenIndex])
            return !store.hideFullscreen || display.map { !fullscreenDisplays.contains($0) } ?? true
        }
        let near = candidates.filter { screenFrames[$0]?.contains(mouse) == true }
        let eligible = near.isEmpty ? candidates : near
        let target = eligible.first { frames[$0]?.contains(mouse) == true }
            ?? eligible.first { $0.dockID == store.selectedID }
            ?? eligible.min { distance(to: frames[$0], from: mouse) < distance(to: frames[$1], from: mouse) }
        guard let target, let panel = panels[target], let presentation = presentations[target] else { return }
        keyboardInstance = target
        dismissedKeyboardDock = nil
        previousKeyWindow = NSApp.keyWindow
        previousFrontApp = NSWorkspace.shared.frontmostApplication?.processIdentifier
        presentation.releaseKeyboard = { [weak self] in self?.stopKeyboard(dismiss: true) }
        panel.keyboardHandler = { [weak presentation] event in
            guard let presentation, event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return false }
            let input: DockKeyInput
            switch Int(event.keyCode) {
            case kVK_LeftArrow: input = .move(.left)
            case kVK_RightArrow: input = .move(.right)
            case kVK_UpArrow: input = .move(.up)
            case kVK_DownArrow: input = .move(.down)
            case kVK_Tab: input = .tab(event.modifierFlags.contains(.shift) ? -1 : 1)
            case kVK_PageUp: input = .page(-1)
            case kVK_PageDown: input = .page(1)
            case kVK_Return, kVK_ANSI_KeypadEnter, kVK_Space: input = .activate
            case kVK_Escape: input = .cancel
            default:
                guard let text = event.characters, text.count == 1,
                      let character = text.first, character.isLetter || character.isNumber else { return false }
                input = .type(text)
            }
            if !presentation.openDetails.isEmpty, event.keyCode != UInt16(kVK_Escape) { return false }
            if event.isARepeat {
                switch input {
                case .activate, .cancel, .type: return true
                default: break
                }
            }
            presentation.keys.send(input)
            return true
        }
        updateVisibility()
        panel.makeKeyAndOrderFront(nil)
        presentation.keyboardActive = true
    }

    private func distance(to frame: NSRect?, from point: CGPoint) -> CGFloat {
        guard let frame else { return .infinity }
        return hypot(max(0, frame.minX - point.x, point.x - frame.maxX),
                     max(0, frame.minY - point.y, point.y - frame.maxY))
    }

    private func stopKeyboard(dismiss: Bool = false, restore: Bool = true) {
        guard let instance = keyboardInstance else { return }
        keyboardInstance = nil
        if dismiss && configurations[instance]?.automaticallyHides == true { dismissedKeyboardDock = instance }
        if let presentation = presentations[instance] {
            presentation.keyboardActive = false
            presentation.focusedItem = nil
            presentation.releaseKeyboard = nil
            presentation.closeDetails()
        }
        if let panel = panels[instance] {
            if panel.isKeyWindow { panel.resignKey() }
            panel.keyboardHandler = nil
        }
        if restore && previousKeyWindow?.isVisible == true { previousKeyWindow?.makeKey() }
        previousKeyWindow = nil
        previousFrontApp = nil
    }

    private var previousDragCount: Int?
    private var draggingFiles = false
    private var smartEdge = false
    private var springFolders = false
    private var idleMode = false
    private var hasMirror = false

    private func updateVisibility() {
        let pressed = NSEvent.pressedMouseButtons != 0
        if store.draggingItemID != nil && !pressed { store.draggingItemID = nil }
        // Check the drag pasteboard only during a drag. A stale file URL from an
        // earlier drag must not trigger the dock when a scrollbar is pulled.
        if (hasMirror || springFolders) && pressed {
            let drag = NSPasteboard(name: .drag)
            let count = drag.changeCount
            if let previousDragCount, count != previousDragCount {
                draggingFiles = drag.availableType(from: [.fileURL]) != nil
            }
            previousDragCount = count
        } else {
            previousDragCount = nil
            draggingFiles = false
        }
        let mouse = NSEvent.mouseLocation
        let now = ProcessInfo.processInfo.systemUptime
        if store.hideFullscreen && now >= nextFullscreenCheck {
            fullscreenDisplays = FullscreenDetection.activeDisplayIDs()
            nextFullscreenCheck = now + 0.25
        }
        let fullscreen = store.hideFullscreen ? fullscreenDisplays : []
        if let instance = keyboardInstance, let panel = panels[instance],
           presentations[instance]?.keyboardActive == true, !panel.isKeyWindow,
           presentations[instance]?.openDetails.isEmpty == true {
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            if (front != previousFrontApp && front != ProcessInfo.processInfo.processIdentifier)
                || (NSApp.keyWindow != nil && NSApp.keyWindow !== panel) {
                stopKeyboard(restore: false)
            } else {
                panel.makeKey()
            }
        }
        for (instance, panel) in panels {
            guard let dock = configurations[instance],
                  let frame = frames[instance],
                  let screenFrame = screenFrames[instance], let presentation = presentations[instance] else { continue }
            var timing = hoverTiming[instance] ?? DockHoverTiming()
            let hovered = !dock.automaticallyHides || store.draggingItemID != nil || (store.arranging && store.selectedID == dock.id) || DockVisibility.shouldShow(mouse: mouse, frame: frame, screenFrame: screenFrame,
                edge: dock.edge, revealed: timing.visible, suspended: false,
                mouseButtonDown: pressed && !((dock.isMirror || springFolders) && draggingFiles))
            let screen = NSScreen.screens.indices.contains(instance.screenIndex) ? NSScreen.screens[instance.screenIndex] : nil
            let displayID = screen.flatMap(DockDisplays.displayID)
            let suppressed = Companion.shared.focus || DockExtras.shared.sharing || store.presentationMode || (displayID.map { fullscreen.contains($0) } ?? false)
            if suppressed {
                if instance == keyboardInstance { stopKeyboard() }
                if !presentation.openDetails.isEmpty { presentation.closeDetails() }
            }
            let keyboard = instance == keyboardInstance
            if keyboard { timing.revealImmediately() }
            let dismissed = instance == dismissedKeyboardDock
            if dismissed && !DockVisibility.shouldShow(mouse: mouse, frame: frame, screenFrame: screenFrame, edge: dock.edge, revealed: true, suspended: false) {
                dismissedKeyboardDock = nil
            }
            let show = timing.update(hovered: hovered || keyboard || (!presentation.openDetails.isEmpty && timing.visible),
                                     suspended: suppressed || (!keyboard && (manuallyHidden.contains(dock.id) || dismissed)), now: now,
                                     revealDelay: dock.automaticallyHides ? max(dock.revealDelay,smartEdge && !draggingFiles ? 0.16 : 0) : 0, hideDelay: dock.hideDelay)
            hoverTiming[instance] = timing
            if show {
                pendingHide.removeValue(forKey: instance)?.cancel()
                panel.ignoresMouseEvents = false
                if !panel.isVisible {
                    panel.orderFrontRegardless()
                    panel.contentView?.layoutSubtreeIfNeeded()
                    // Start after the hidden content has had a layout pass.
                    DispatchQueue.main.async { [weak self, weak presentation] in
                        guard let self, let presentation,
                              self.presentations[instance] === presentation,
                              self.hoverTiming[instance]?.visible == true else { return }
                        presentation.revealed = true
                    }
                } else if !presentation.revealed {
                    presentation.revealed = true
                }
            } else if presentation.revealed {
                presentation.revealed = false
                panel.ignoresMouseEvents = true
                let duration = dock.animationStyle == .instant || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : dock.animationDuration
                if duration == 0 { panel.orderOut(nil) }
                else {
                    let work = DispatchWorkItem { [weak self, weak panel, weak presentation] in
                        guard let self, let presentation,
                              self.presentations[instance] === presentation,
                              self.hoverTiming[instance]?.visible == false else { return }
                        panel?.orderOut(nil)
                        self.pendingHide.removeValue(forKey: instance)
                    }
                    pendingHide[instance] = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
                }
            }
        }
    }
}
