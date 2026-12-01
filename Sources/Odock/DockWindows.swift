import AppKit
import SwiftUI
import Carbon

final class DockPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

struct DockStrip: View {
    let dock: DockConfiguration
    let store: DockStore
    let settings: () -> Void
    @ViewState private var hovered: UUID? = nil

    var body: some View {
        Group {
            if dock.edge.vertical { VStack(spacing: 8) { contents } }
            else { HStack(spacing: 8) { contents } }
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.23), lineWidth: 1))
        .padding(6)
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder private var contents: some View {
        ForEach(dock.items) { item in
            if item.kind == .widget {
                WidgetTile(item: item, size: dock.iconSize)
            } else {
            Button { store.run(item) } label: {
                ItemIcon(item: item, size: dock.iconSize)
                    .scaleEffect(hovered == item.id ? 1.12 : 1)
                    .frame(width: dock.iconSize + 4, height: dock.iconSize + 4)
                    .background(hovered == item.id ? Color.white.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .help(item.kind == .shortcut ? "\(item.name) · \(item.keyLabel)" : item.name)
            .onHover { hovered = $0 ? item.id : nil }
            .animation(.easeOut(duration: 0.15), value: hovered)
            }
        }
        if !dock.items.isEmpty {
            Rectangle().fill(.primary.opacity(0.13))
                .frame(width: dock.edge.vertical ? dock.iconSize - 8 : 1, height: dock.edge.vertical ? 1 : dock.iconSize - 8)
        }
        Button(action: settings) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 18, weight: .medium)).foregroundStyle(.secondary)
                .frame(width: dock.iconSize + 4, height: dock.iconSize + 4)
        }.buttonStyle(.plain).help("Configure \(dock.name)")
    }
}

@MainActor
final class DockPresentationState: ObservableObject {
    @Published var revealed = false
}

struct AnimatedDockStrip: View {
    let dock: DockConfiguration
    let store: DockStore
    let size: CGSize
    let reduceMotion: Bool
    let settings: () -> Void
    @ObservedObject var presentation: DockPresentationState

    private var animates: Bool { dock.animationStyle != .instant && !reduceMotion }

    var body: some View {
        let hidden = DockMotion.hiddenOffset(edge: dock.edge, size: size)
        Group {
            if dock.edge.vertical {
                ScrollView(.vertical, showsIndicators: false) { DockStrip(dock: dock, store: store, settings: settings) }
            } else {
                ScrollView(.horizontal, showsIndicators: false) { DockStrip(dock: dock, store: store, settings: settings) }
            }
        }
        .frame(width: size.width, height: size.height)
        .offset(x: !presentation.revealed && animates ? hidden.width : 0,
                y: !presentation.revealed && animates ? hidden.height : 0)
        .opacity(!presentation.revealed && dock.animationStyle == .slideAndFade && animates ? 0 : 1)
        .animation(animates ? .easeInOut(duration: dock.animationDuration) : nil, value: presentation.revealed)
        .clipped()
    }
}

@MainActor
final class DockWindowManager {
    let store: DockStore
    var settings: () -> Void = {}
    private var panels: [UUID: DockPanel] = [:]
    private var frames: [UUID: NSRect] = [:]
    private var screenFrames: [UUID: NSRect] = [:]
    private var presentations: [UUID: DockPresentationState] = [:]
    private var hoverTiming: [UUID: DockHoverTiming] = [:]
    private var pendingHide: [UUID: DispatchWorkItem] = [:]
    private var manuallyHidden: Set<UUID> = []
    private var timer: Timer?
    private var hotkeys: [EventHotKeyRef] = []
    private var hotkeyDocks: [UInt32: UUID] = [:]
    private var eventHandler: EventHandlerRef?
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
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateVisibility() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func reload() {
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
        let active = store.docks.filter(\.enabled)
        for dock in active {
            let screenIndex = min(max(0, dock.screenIndex), screens.count - 1)
            let screen = screens[screenIndex]
            let siblings = active.filter { $0.edge == dock.edge && min(max(0, $0.screenIndex), screens.count - 1) == screenIndex }
            let available = dock.edge.vertical ? screen.visibleFrame.height : screen.visibleFrame.width
            func length(_ value: DockConfiguration) -> CGFloat {
                let base = CGFloat(value.items.count + 1) * (value.iconSize + 12) + 32
                return base + (value.edge.vertical ? 0 : CGFloat(value.items.filter { $0.kind == .widget }.count) * (value.iconSize * 1.6 + 16))
            }
            let total = siblings.reduce(CGFloat(0)) { $0 + min(length($1), available / CGFloat(siblings.count) - 12) } + CGFloat(max(0, siblings.count - 1)) * 8
            let preceding = siblings.prefix { $0.id != dock.id }.reduce(CGFloat(0)) { $0 + min(length($1), available / CGFloat(siblings.count) - 12) + 8 }
            let long = max(60, min(length(dock), available / CGFloat(siblings.count) - 12))
            let hasWidgets = dock.items.contains { $0.kind == .widget }
            let short = dock.edge.vertical && hasWidgets ? dock.iconSize * 2.6 + 52 : dock.iconSize + 36
            let rect = screen.visibleFrame
            let centered = (available - total) / 2 + preceding + dock.offset
            var frame: NSRect
            switch dock.edge {
            case .left: frame = NSRect(x: rect.minX + 4, y: rect.minY + centered, width: short, height: long)
            case .right: frame = NSRect(x: rect.maxX - short - 4, y: rect.minY + centered, width: short, height: long)
            case .top: frame = NSRect(x: rect.minX + centered, y: rect.maxY - short - 4, width: long, height: short)
            case .bottom: frame = NSRect(x: rect.minX + centered, y: rect.minY + 4, width: long, height: short)
            }
            frame.origin.x = max(rect.minX, min(frame.origin.x, rect.maxX - frame.width))
            frame.origin.y = max(rect.minY, min(frame.origin.y, rect.maxY - frame.height))
            let panel = DockPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.isFloatingPanel = true
            panel.level = .floating
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = true
            panel.hidesOnDeactivate = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let presentation = DockPresentationState()
            let content = AnimatedDockStrip(dock: dock, store: store, size: frame.size,
                reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
                settings: { [weak self] in
                self?.store.selectedID = dock.id
                self?.settings()
            }, presentation: presentation)
            panel.contentView = NSHostingView(rootView: content)
            panel.setFrame(frame, display: true)
            panels[dock.id] = panel
            frames[dock.id] = frame
            screenFrames[dock.id] = screen.frame
            presentations[dock.id] = presentation
            if dock.hotkeyNumber > 0 && dock.hotkeyNumber <= 9 {
                let codes: [UInt32] = [18, 19, 20, 21, 23, 22, 26, 28, 25]
                let identifier = UInt32(hotkeyDocks.count + 1)
                var ref: EventHotKeyRef?
                let status = RegisterEventHotKey(codes[dock.hotkeyNumber - 1], UInt32(cmdKey | optionKey), EventHotKeyID(signature: 0x4F444F43, id: identifier), GetApplicationEventTarget(), 0, &ref)
                if status == noErr, let ref { hotkeys.append(ref); hotkeyDocks[identifier] = dock.id }
                else { store.error = "The hotkey ⌥⌘\(dock.hotkeyNumber) for \(dock.name) is already in use. Choose another hotkey." }
            }
        }
        updateVisibility()
    }

    private func toggle(_ identifier: UInt32) {
        guard let id = hotkeyDocks[identifier] else { return }
        if manuallyHidden.contains(id) { manuallyHidden.remove(id) } else { manuallyHidden.insert(id) }
        updateVisibility()
    }

    private func updateVisibility() {
        let mouse = NSEvent.mouseLocation
        let now = ProcessInfo.processInfo.systemUptime
        for dock in store.docks where dock.enabled {
            guard let panel = panels[dock.id], let frame = frames[dock.id],
                  let screenFrame = screenFrames[dock.id], let presentation = presentations[dock.id] else { continue }
            var timing = hoverTiming[dock.id] ?? DockHoverTiming()
            let hovered = DockVisibility.shouldShow(mouse: mouse, frame: frame, screenFrame: screenFrame,
                edge: dock.edge, revealed: timing.visible, suspended: false,
                mouseButtonDown: NSEvent.pressedMouseButtons != 0)
            let show = timing.update(hovered: hovered, suspended: manuallyHidden.contains(dock.id), now: now,
                                     revealDelay: dock.revealDelay, hideDelay: dock.hideDelay)
            hoverTiming[dock.id] = timing
            if show {
                pendingHide.removeValue(forKey: dock.id)?.cancel()
                panel.ignoresMouseEvents = false
                if !panel.isVisible {
                    panel.orderFrontRegardless()
                    panel.contentView?.layoutSubtreeIfNeeded()
                    // Start after the hidden content has had a layout pass.
                    DispatchQueue.main.async { [weak self, weak presentation] in
                        guard let self, let presentation,
                              self.presentations[dock.id] === presentation,
                              self.hoverTiming[dock.id]?.visible == true else { return }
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
                              self.presentations[dock.id] === presentation,
                              self.hoverTiming[dock.id]?.visible == false else { return }
                        panel?.orderOut(nil)
                        self.pendingHide.removeValue(forKey: dock.id)
                    }
                    pendingHide[dock.id] = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
                }
            }
        }
    }
}
