import AppKit
import SwiftUI

@MainActor
final class RunningApplications: ObservableObject {
    static let shared = RunningApplications()
    @Published var applications = NSWorkspace.shared.runningApplications
    private var observers: [NSObjectProtocol] = []
    private init() {
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didActivateApplicationNotification] {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.applications = NSWorkspace.shared.runningApplications }
            })
        }
    }
    var dockItems: [DockItem] {
        applications.compactMap { app in
            guard app.activationPolicy == .regular, !app.isTerminated,
                  app.bundleIdentifier != Bundle.main.bundleIdentifier,
                  let file = app.bundleURL?.resolvingSymlinksInPath() else { return nil }
            return DockItem(name: app.localizedName ?? file.deletingPathExtension().lastPathComponent,
                            kind: .application, target: file.path)
        }
    }

    func application(for path: String) -> NSRunningApplication? {
        let target = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        let bundleID = Bundle(url: target)?.bundleIdentifier
        return applications.first { app in
            app.bundleURL?.resolvingSymlinksInPath() == target || (bundleID != nil && app.bundleIdentifier == bundleID)
        }
    }
}

struct ApplicationWindow: Identifiable {
    let id: Int
    let title: String
    let element: AXUIElement
}

struct ApplicationDockItem: View {
    let item: DockItem
    let dock: DockConfiguration
    let store: DockStore
    let hovered: Bool
    let scale: CGFloat
    let presentation: DockPresentationState
    @ObservedObject private var running = RunningApplications.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("launchStyle") private var launchStyle = "Bounce"
    @ViewState private var launchCount = 0
    @AppStorage("extra.peek") var peek = false
    @AppStorage("OdockPreview") private var previews = false
    @ViewState private var windowsVisible = false
    @ViewState private var windows: [ApplicationWindow] = []
    @ViewState private var failure: String?
    private var application: NSRunningApplication? { running.application(for: item.target) }
    var body: some View {
        let launchStyle = self.launchStyle
        Button { activate(modifiers: NSEvent.modifierFlags) } label: {
            DockIconFace(item: item, dock: dock, hovered: hovered, scale: scale)
                .keyframeAnimator(initialValue: 0.0, trigger: launchCount) { icon, lift in
                    if launchStyle == "Pulse" { icon.scaleEffect(1 + lift * 0.025) }
                    else if launchStyle == "Glow" { icon.shadow(color:Color.accentColor.opacity(lift/7),radius:lift) }
                    else if launchStyle == "Ripple" { icon.overlay(Circle().stroke(Color.accentColor.opacity(lift/7),lineWidth:2).scaleEffect(1+lift/14)) }
                    else { icon.offset(x: dock.edge == .left ? lift : dock.edge == .right ? -lift : 0,
                                y: dock.edge == .top ? lift : dock.edge == .bottom ? -lift : 0) }
                } keyframes: { _ in
                    CubicKeyframe(7, duration: 0.14)
                    CubicKeyframe(0, duration: 0.22)
                }
        }.buttonStyle(DockPressStyle())
        .overlay(alignment: dock.edge == .left ? .leading : dock.edge == .right ? .trailing : dock.edge == .top ? .top : .bottom) {
            if application != nil && dock.showRunningIndicators {
                Capsule()
                    .fill(dock.indicatorUsesAccent == true ? DockAppearance.accent(dock.accentName) : Color.primary.opacity(0.65))
                    .frame(width: dock.indicatorStyle == "dot" ? 4 : dock.indicatorStyle == "line" ? 14 : 6,
                           height: dock.indicatorStyle == "dot" ? 4 : 3)
                    .scaleEffect(dock.indicatorScale ?? 1)
                    .rotationEffect(.degrees(dock.edge.vertical ? 90 : 0))
                    .offset(x: dock.edge == .left ? -3 : dock.edge == .right ? 3 : 0,
                            y: dock.edge == .top ? -3 : dock.edge == .bottom ? 3 : 0).allowsHitTesting(false)
            }
        }
        .help(item.name)
        .contextMenu {
            DockItemActions(store: store, dockID: dock.id, item: item)
            Divider()
            if let application {
                WindowTiles(app: application) { message in store.error = message }
                Button("Show windows…") { loadWindows(); windowsVisible = true }
                Button("Bring to front") { application.activate(options: [.activateAllWindows]) }
                Button(application.isHidden ? "Show app" : "Hide app") {
                    store.recordLaunch?(item)
            if application.isHidden { application.unhide() } else { application.hide() }
                }
                Divider()
                Button("Quit \(item.name)") { application.terminate() }
            } else { Button("Open \(item.name)") { store.run(item) } }
        }
        .task(id: hovered) {
            guard hovered, previews || peek, !store.arranging, application != nil, !windowsVisible,
                  CGPreflightScreenCaptureAccess() || AXIsProcessTrusted() else { return }
            do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
            guard !Task.isCancelled, presentation.revealed else { return }
            if AXIsProcessTrusted() { loadWindows() }
            else { failure = "Allow Accessibility to select or arrange windows." }
            windowsVisible = true
        }
        .popover(isPresented: $windowsVisible) {
            VStack(alignment: .leading, spacing: 12) {
                HStack { Text("\(item.name) windows").font(.headline); Spacer(); Button { loadWindows() } label: { Image(systemName: "arrow.clockwise") } }
                if previews || peek, let application { LiveWindows(pid: application.processIdentifier) }
                if let failure {
                    Text(failure).font(.caption).foregroundStyle(.secondary)
                    Button("Accessibility settings…") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                    }
                } else if windows.isEmpty { Text("No windows available").foregroundStyle(.secondary) }
                else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(windows) { window in
                                Button {
                                    AXUIElementSetAttributeValue(window.element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
                                    application?.activate(options: [.activateAllWindows])
                                    let status = AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
                                    if status == .success { windowsVisible = false }
                                    else { failure = "This application did not allow the window to be raised." }
                                } label: {
                                    Label(window.title, systemImage: "macwindow").lineLimit(2).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                                }.buttonStyle(.bordered)
                                .contextMenu {
                                    if let application {
                                        WindowTiles(app: application, window: window.element) { message in
                                            store.error = message
                                            windowsVisible = false
                                        }
                                    }
                                }
                            }
                        }
                    }.frame(maxHeight: 300)
                }
            }.padding(18).frame(width: 320).background(DockTheme.panel).preferredColorScheme(.dark)
        }
        .onChange(of: windowsVisible) { _, value in presentation.setDetail(value, for: item.id) }
        .onReceive(presentation.dismissDetails) { windowsVisible = false }
        .onReceive(presentation.activations) { id in
            if id == item.id {
                presentation.releaseKeyboard?()
                activate()
            }
        }
        .onDisappear { windowsVisible = false; presentation.setDetail(false, for: item.id) }
    }
    private func activate(modifiers: NSEvent.ModifierFlags = []) {
        Feature.sound("Tink")
        if modifiers.contains(.command) {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.target)])
            return
        }
        if modifiers.contains(.option), let application, !application.isHidden {
            application.hide()
            return
        }
        if let application {
            store.recordLaunch?(item)
            if application.isHidden { application.unhide() }
            application.activate(options: [.activateAllWindows])
            if application.bundleIdentifier == "com.apple.finder" { store.run(item) }
        }
        else {
            if dock.animatesAppLaunch && !reduceMotion { launchCount += 1 }
            store.run(item)
        }
    }
    private func loadWindows() {
        windows = []
        guard let application else { failure = "The application has quit."; return }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        guard AXIsProcessTrustedWithOptions(options) else { failure = "Enable Odock in Privacy & Security → Accessibility to list and switch windows."; return }
        let element = AXUIElementCreateApplication(application.processIdentifier)
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &result) == .success,
              let values = result as? [AXUIElement] else { failure = "This app does not expose its windows through Accessibility."; return }
        windows = values.enumerated().map { index, value in
            var title: CFTypeRef?
            AXUIElementCopyAttributeValue(value, kAXTitleAttribute as CFString, &title)
            return ApplicationWindow(id: index, title: (title as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Window \(index + 1)", element: value)
        }
        failure = nil
    }
}
