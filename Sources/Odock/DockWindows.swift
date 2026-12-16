import AppKit
import SwiftUI
import Carbon

final class DockPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

struct DockStrip: View {
    let dock: DockConfiguration
    let grid: DockGrid
    @ObservedObject var store: DockStore
    let settings: () -> Void
    var folderChanged: (Bool) -> Void = { _ in }
    @ViewState private var folder: DockItem? = nil
    @ViewState private var hovered: UUID? = nil
    @ViewState private var dropBefore: UUID?
    @ViewState private var dropAtEnd = false

    var body: some View {
        ZStack(alignment: .topLeading) { contents }
        .frame(width: grid.contentSize.width, height: grid.contentSize.height, alignment: .topLeading)
        .padding(grid.surfacePadding)
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            store.insertDropped(urls, into: dock.id)
            dropBefore = nil
            dropAtEnd = false
            return !urls.isEmpty
        } isTargeted: { dropAtEnd = $0 }
        .overlay(alignment: .bottom) {
            if dropAtEnd && dropBefore == nil {
                Text(dock.items.isEmpty ? "Drop here" : "Drop at end").font(.caption2.bold())
                    .padding(5).foregroundStyle(.black).background(DockTheme.accent, in: Capsule()).allowsHitTesting(false)
            }
        }
        .contextMenu {
            Button("Edit dock in Settings", action: settings)
            Button(store.arranging && store.selectedID == dock.id ? "Finish arranging" : "Arrange dock") {
                if store.arranging && store.selectedID == dock.id { store.arranging = false }
                else { store.selectedID = dock.id; store.arranging = true }
            }
        }
        .onChange(of: folder?.id) { _, value in folderChanged(value != nil) }
        .onDisappear { folderChanged(false) }
    }

    private var folderAttachmentEdge: SwiftUI.Edge {
        switch dock.edge {
        case .left: return .trailing
        case .right: return .leading
        case .top: return .bottom
        case .bottom: return .top
        }
    }

    @ViewBuilder private var contents: some View {
        ForEach(dock.items) { item in
            if let placement = grid.placements.first(where: { $0.id == item.id }) {
            Group {
            if item.kind == .spacer {
                Color.clear.contentShape(Rectangle()).accessibilityHidden(true)
            } else if item.kind == .separator && item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                DockDivider(verticalDock: dock.edge.vertical)
            } else if item.kind == .separator {
                Button { store.toggleCategory(item.id, dockID: dock.id) } label: {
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
            } else if item.kind == .widget {
                WidgetStackTile(item: item, size: dock.iconSize, dimensions: CGSize(width: CGFloat(placement.columns) * grid.unit - grid.gap, height: CGFloat(placement.rows) * grid.unit - grid.gap), opened: folderChanged)
            } else if item.kind == .systemControl {
                SystemControlTile(item: item, size: dock.iconSize, tileStyle: dock.controlTileStyle ?? "soft", tileOpacity: dock.controlTileOpacity ?? 0.045, opened: folderChanged)
            } else if item.kind == .application {
                ApplicationDockItem(item: item, dock: dock, store: store, opened: folderChanged)
            } else {
            Button {
                if item.kind == .smartFolder || (item.kind == .file && FolderBrowser.browsable(URL(fileURLWithPath: item.target))) { folder = item }
                else { store.run(item) }
            } label: {
                DockIconFace(item: item, dock: dock, hovered: hovered == item.id)
            }
            .buttonStyle(DockPressStyle())
            .help(item.kind == .shortcut ? "\(item.name) · \(item.keyLabel)" : item.name)
            .onHover { hovered = $0 ? item.id : nil }
        .popover(item: Binding(
                get: { folder?.id == item.id ? folder : nil },
                set: { if folder?.id == item.id { folder = $0 } }
            ), arrowEdge: folderAttachmentEdge) { selected in
            if selected.kind == .smartFolder { SmartFolderBrowser(item: selected) }
            else { FolderBrowser(path: selected.target, iconSize: dock.iconSize) }
        }
            }
            }
            .background { if !item.name.isEmpty && !store.arranging { HoverName(name: item.name, edge: dock.edge) } }
            .accessibilityLabel(item.name)
            .frame(width: CGFloat(placement.columns) * grid.unit - grid.gap, height: CGFloat(placement.rows) * grid.unit - grid.gap)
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
                store.insertDropped(urls, into: dock.id, before: item.id)
                dropBefore = nil
                return !urls.isEmpty
            } isTargeted: { targeted in
                if targeted { dropBefore = item.id }
                else if dropBefore == item.id { dropBefore = nil }
            }
            .overlay(alignment: .topLeading) {
                if dropBefore == item.id {
                    RoundedRectangle(cornerRadius: 10).stroke(DockTheme.accent, lineWidth: 2)
                        .overlay(alignment: .top) {
                            Text("Insert before").font(.system(size: 9, weight: .bold)).padding(4).foregroundStyle(.black).background(DockTheme.accent, in: Capsule())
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
            .offset(x: CGFloat(placement.column) * grid.unit, y: CGFloat(placement.row) * grid.unit)
            }
        }

    }
}

@MainActor
final class DockPresentationState: ObservableObject {
    @Published var revealed = false
    var folderOpen = false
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

    private var animates: Bool { dock.animationStyle != .instant && !reduceMotion }

    var body: some View {
        let page = layout.pages[pageIndex]
        let hidden = DockMotion.hiddenOffset(edge: dock.edge, size: layout.size)
        VStack(spacing: 0) {
            DockStrip(dock: page.dock, grid: page.grid, store: store, settings: settings,
                      folderChanged: { presentation.folderOpen = $0 })
                .id(pageIndex)
                .transition(.opacity)

            if layout.pages.count > 1 {
                Spacer(minLength: 0)
                Rectangle().fill(.primary.opacity(0.12)).frame(height: 1).padding(.horizontal, 9)
                DockPageControls(selection: pageIndex, count: layout.pages.count) { next in
                    presentation.folderOpen = false
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) { pageIndex = next }
                }
                .frame(height: DockPages.navigationHeight - 1)
            }
        }
        .frame(width: max(1, layout.size.width - 12), height: max(1, layout.size.height - 12), alignment: .top)
        .background(DockSurface(dock: dock))
        .padding(6)
        .frame(width: layout.size.width, height: layout.size.height)
        .environment(\.colorScheme, DockAppearance.colorScheme(for: dock, system: systemColorScheme))
        .offset(x: !presentation.revealed && animates ? hidden.width : 0,
                y: !presentation.revealed && animates ? hidden.height : 0)
        .opacity(!presentation.revealed && dock.animationStyle == .slideAndFade && animates ? 0 : 1)
        .animation(animates ? .easeInOut(duration: dock.animationDuration) : nil, value: presentation.revealed)
        .clipped()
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
    private var presentations: [DockInstance: DockPresentationState] = [:]
    private var hoverTiming: [DockInstance: DockHoverTiming] = [:]
    private var pendingHide: [DockInstance: DispatchWorkItem] = [:]
    private var manuallyHidden: Set<UUID> = []
    private var timer: Timer?
    private var fullscreenDisplays: Set<CGDirectDisplayID> = []
    private var nextFullscreenCheck: TimeInterval = 0
    private var contextTimer: Timer?
    private var contextHiddenItems: [UUID: Set<UUID>] = [:]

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
            let hidden = Set(dock.items.filter { $0.kind != .separator && !context.shows($0) }.map(\.id))
            if !hidden.isEmpty { result[dock.id] = hidden }
        }
        return result
    }
    private var hotkeys: [EventHotKeyRef] = []
    private var hotkeyDocks: [UInt32: UUID] = [:]
    private var eventHandler: EventHandlerRef?
    private var renderedArrangementMode = false
    private var recentApps: [DockItem] = []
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
            MainActor.assumeIsolated { self?.updateVisibility() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        contextTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let arrangingChanged = self.renderedArrangementMode != self.store.arranging &&
                    self.store.docks.contains { $0.enabled && $0.recentAppCount > 0 }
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
        renderedArrangementMode = store.arranging
        pendingHide.values.forEach { $0.cancel() }
        pendingHide.removeAll()
        panels.values.forEach { $0.orderOut(nil) }
        panels.removeAll()
        frames.removeAll()
        screenFrames.removeAll()
        presentations.removeAll()
        hoverTiming.removeAll()
        hotkeys.forEach { UnregisterEventHotKey($0) }
        hotkeys.removeAll()
        hotkeyDocks.removeAll()
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }
        for (key, identifier) in [(UInt32(35), UInt32(1000)), (UInt32(4), UInt32(1001)), (UInt32(49), UInt32(1002))] {
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(key, UInt32(cmdKey | optionKey | controlKey), EventHotKeyID(signature: 0x4F444F43, id: identifier), GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { hotkeys.append(ref) }
            else { store.error = "A profile or presentation hotkey is already in use." }
        }
        contextHiddenItems = hiddenItems()
        let active = store.docks.filter(\.enabled).compactMap { dock -> DockConfiguration? in
            var displayed = dock
            let hidden = contextHiddenItems[dock.id] ?? []
            displayed.items.removeAll { hidden.contains($0.id) }
            if !store.arranging && dock.recentAppCount > 0 {
                let pinned = Set(dock.items.filter { $0.kind == .application }.map {
                    URL(fileURLWithPath: $0.target).resolvingSymlinksInPath().path
                })
                displayed.items.append(contentsOf: recentApps.filter { !pinned.contains($0.target) }.prefix(dock.recentAppCount))
            }
            return displayed.items.isEmpty && !hidden.isEmpty ? nil : displayed
        }
        for dock in active {
            if dock.hotkeyNumber > 0 && dock.hotkeyNumber <= 9 {
                let codes: [UInt32] = [18, 19, 20, 21, 23, 22, 26, 28, 25]
                let identifier = UInt32(hotkeyDocks.count + 1)
                var ref: EventHotKeyRef?
                let status = RegisterEventHotKey(codes[dock.hotkeyNumber - 1], UInt32(cmdKey | optionKey), EventHotKeyID(signature: 0x4F444F43, id: identifier), GetApplicationEventTarget(), 0, &ref)
                if status == noErr, let ref { hotkeys.append(ref); hotkeyDocks[identifier] = dock.id }
                else { store.error = "The hotkey ⌥⌘\(dock.hotkeyNumber) for \(dock.name) is already in use. Choose another hotkey." }
            }
            for screenIndex in DockDisplays.indices(selection: dock.screenIndex, count: screens.count) {
            let instance = DockInstance(dockID: dock.id, screenIndex: screenIndex)
            let screen = screens[screenIndex]
            let siblings = active.filter { $0.edge == dock.edge && DockDisplays.indices(selection: $0.screenIndex, count: screens.count).contains(screenIndex) }
            let rect = screen.visibleFrame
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
                DockPages(dock: sibling, limit: CGSize(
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
            presentations[instance] = presentation
            }
        }
        updateVisibility()
    }

    private func toggle(_ identifier: UInt32) {
        if identifier == 1002 { search?(); return }
        if identifier == 1000 { store.cycleProfile(); return }
        if identifier == 1001 { store.presentationMode.toggle(); updateVisibility(); return }
        guard let id = hotkeyDocks[identifier] else { return }
        if manuallyHidden.contains(id) { manuallyHidden.remove(id) } else { manuallyHidden.insert(id) }
        updateVisibility()
    }

    private func updateVisibility() {
        if store.draggingItemID != nil && NSEvent.pressedMouseButtons == 0 { store.draggingItemID = nil }
        let mouse = NSEvent.mouseLocation
        let now = ProcessInfo.processInfo.systemUptime
        if store.hideFullscreen && now >= nextFullscreenCheck {
            fullscreenDisplays = FullscreenDetection.activeDisplayIDs()
            nextFullscreenCheck = now + 0.25
        }
        let fullscreen = store.hideFullscreen ? fullscreenDisplays : []
        for (instance, panel) in panels {
            guard let dock = store.docks.first(where: { $0.id == instance.dockID && $0.enabled }),
                  let frame = frames[instance],
                  let screenFrame = screenFrames[instance], let presentation = presentations[instance] else { continue }
            var timing = hoverTiming[instance] ?? DockHoverTiming()
            let hovered = !dock.automaticallyHides || store.draggingItemID != nil || (store.arranging && store.selectedID == dock.id) || DockVisibility.shouldShow(mouse: mouse, frame: frame, screenFrame: screenFrame,
                edge: dock.edge, revealed: timing.visible, suspended: false,
                mouseButtonDown: NSEvent.pressedMouseButtons != 0)
            let screen = NSScreen.screens.indices.contains(instance.screenIndex) ? NSScreen.screens[instance.screenIndex] : nil
            let displayID = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32
            let suppressed = store.presentationMode || (displayID.map { fullscreen.contains($0) } ?? false)
            if suppressed { presentation.folderOpen = false }
            let show = timing.update(hovered: hovered || (presentation.folderOpen && timing.visible), suspended: manuallyHidden.contains(dock.id) || suppressed, now: now,
                                     revealDelay: dock.automaticallyHides ? dock.revealDelay : 0, hideDelay: dock.hideDelay)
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
