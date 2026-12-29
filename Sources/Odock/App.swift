import AppKit
import SwiftUI

@main
struct OdockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        Settings { SettingsView(store: delegate.store, openSearch: delegate.showSearch) }
            .commands {
                CommandGroup(after: .appInfo) {
                    Button("Navigate Dock (⌃⌥⌘D)") { delegate.navigateDock() }
                }
            }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = DockStore()
    var manager: DockWindowManager!
    private var settingsWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var searchWindow: NSWindow?
    private var updatesWindow: NSWindow?
    private var macDockMonitor: MacDockMonitor?
    private var automaticDocks: AutomaticDocks?
    private var reloadWork: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if let bundleID = Bundle.main.bundleIdentifier {
            let current = NSRunningApplication.current
            if let existing = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first(where: { app in
                guard app.processIdentifier != current.processIdentifier, !app.isTerminated else { return false }
                if let otherStart = app.launchDate, let thisStart = current.launchDate, otherStart != thisStart {
                    return otherStart < thisStart
                }
                return app.processIdentifier < current.processIdentifier
            }) {
                existing.activate(options: [])
                NSApp.terminate(nil)
                return
            }
        }
        if !UserDefaults.standard.bool(forKey: "topEdgeFoldersMigration") {
            for index in store.docks.indices { store.docks[index].edge = .top }
            UserDefaults.standard.set(true, forKey: "topEdgeFoldersMigration")
        }
        LoginController.shared.enableInitially()
        WorkspaceRules.shared.start(store)
        manager = DockWindowManager(store: store)
        manager.search = { [weak self] in self?.showSearch() }
        manager.settings = { [weak self] in self?.showSettings() }
        store.changed = { [weak self] in
            self?.reloadWork?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.manager.reload() }
            self?.reloadWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
        }
        store.editInStudio = { [weak self] id, item in
            guard let self else { return }
            self.store.selectedID = id
            self.showSettings()
            self.store.requestedItem = item
        }
        macDockMonitor = MacDockMonitor(store: store)
        automaticDocks = AutomaticDocks(store: store)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem?.button?.image = NSImage(systemSymbolName: "square.stack.3d.up", accessibilityDescription: "Odock")
        let menu = NSMenu()
        menu.addItem(withTitle: "Odock Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Search Docks (⌃⌥⌘Space)…", action: #selector(showSearch), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Navigate Dock (⌃⌥⌘D)", action: #selector(navigateDock), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Add Files to Drop Shelf…", action: #selector(addShelfFiles), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Connect Calendar for Dock Rules…", action: #selector(connectDockCalendar), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Add Dock", action: #selector(addDock), keyEquivalent: "n").target = self
        menu.addItem(withTitle: "Check for Updates…", action: #selector(showUpdates), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Next Profile (⌃⌥⌘P)", action: #selector(nextProfile), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Toggle Presentation Mode (⌃⌥⌘H)", action: #selector(togglePresentation), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Odock", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem?.menu = menu
        manager.reload()
        if !UserDefaults.standard.bool(forKey: "backgroundLaunchConfigured") {
            showSettings()
            UserDefaults.standard.set(true, forKey: "backgroundLaunchConfigured")
        }
    }

    @objc func addShelfFiles() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        if panel.runModal() == .OK { DropShelf.shared.add(panel.urls) }
    }

    @objc func connectDockCalendar() {
        NSApp.activate(ignoringOtherApps: true)
        AgendaStore.shared.connect(reminders: false)
    }

    @objc func showSearch() {
        if searchWindow?.isKeyWindow == true { return }
        let previousApp = NSWorkspace.shared.frontmostApplication
        if searchWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 440), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "Search Odock"
            window.isReleasedWhenClosed = false
            searchWindow = window
        }
        searchWindow?.contentView = NSHostingView(rootView: DockCommandSearch(store: store, close: { [weak self] in
            self?.searchWindow?.orderOut(nil)
            if previousApp?.bundleIdentifier != "com.odock.app" { previousApp?.activate(options: []) }
        }, edit: { [weak self] in self?.showSettings() }))
        searchWindow?.center()
        NSApp.activate(ignoringOtherApps: true)
        searchWindow?.makeKeyAndOrderFront(nil)
    }

    @objc func addDock() { store.addDock(); showSettings() }
    @objc func navigateDock() { manager?.toggleKeyboard() }
    @objc func showUpdates() {
        if updatesWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 490, height: 330), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "Odock Updates"
            window.contentView = NSHostingView(rootView: UpdatesPanel())
            window.isReleasedWhenClosed = false
            window.center()
            updatesWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        updatesWindow?.makeKeyAndOrderFront(nil)
        UpdateChecker.shared.check()
    }
    @objc func nextProfile() { store.cycleProfile() }
    @objc func togglePresentation() { store.presentationMode.toggle() }

    @objc func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 760), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.title = "Odock Studio"
            window.titlebarAppearsTransparent = true
            window.backgroundColor = NSColor(DockTheme.sidebar)
            window.appearance = NSAppearance(named: .darkAqua)
            window.minSize = NSSize(width: 900, height: 680)
            window.contentView = NSHostingView(rootView: SettingsView(store: store, openSearch: { [weak self] in self?.showSearch() }))
            window.isReleasedWhenClosed = false
            if !window.setFrameUsingName("OdockStudio") { window.center() }
            window.setFrameAutosaveName("OdockStudio")
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showSettings(); return true }
}
