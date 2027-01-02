import AppKit
import SwiftUI

struct IconActions: ViewModifier {
  let item: DockItem
  @ObservedObject var store: DockStore
  @ObservedObject var presentation: DockPresentationState
  let distance: CGFloat
  let targeted: Bool
  @AppStorage("extra.transitions") var transitions = false
  @AppStorage("extra.badges") var badges = false
  @AppStorage("extra.radial") var radial = false
  @AppStorage("extra.proximity") var proximity = false
  @AppStorage("extra.micro") var micro = false
  @AppStorage("extra.wheel") var wheel = false
  @AppStorage("middleButton") var middle = "Off"
  @Environment(\.accessibilityReduceMotion) var reduced
  @ViewState var menu = false
  @ViewState var appeared = false
  @ViewState var pressed = false
  @ViewBuilder func body(content: Content) -> some View {
    if item.isDockIcon && !store.arranging
      && (transitions || radial || micro || proximity || badges || wheel || middle != "Off")
    {
      content
        .background {
          if proximity {
            RoundedRectangle(cornerRadius: 14).fill(
              .white.opacity(0.2 * max(0, 1 - distance / 110)))
          }
        }
        .background {
          if item.kind == .application && (wheel || middle != "Off") {
            WindowInput(item: item, store: store, wheel: wheel, middle: middle)
          }
        }
        .scaleEffect(reduced ? 1 : pressed ? 0.9 : appeared ? 1 : 0.72)
        .opacity(appeared ? 1 : 0.3)
        .onAppear {
          if transitions && Companion.shared.changes.contains(item.id) && !reduced {
            withAnimation(.spring(duration: 0.34, bounce: 0.24)) { appeared = true }
          } else {
            appeared = true
          }
        }
        .onChange(of: targeted) { _, value in
          if micro { withAnimation(.spring(duration: 0.2)) { pressed = value } }
        }
        .onLongPressGesture(
          minimumDuration: 0.52, maximumDistance: 9, perform: { if radial { menu = true } },
          onPressingChanged: { value in
            if micro { withAnimation(.spring(duration: 0.22)) { pressed = value } }
          }
        )
        .popover(isPresented: $menu) {
          RadialPanel(item: item, store: store, close: { menu = false })
        }
        .onChange(of: menu) { _, value in presentation.setDetail(value, for: item.id) }
        .onReceive(presentation.dismissDetails) { menu = false }
        .overlay(alignment: .topTrailing) {
          if badges && item.kind == .application { StatusBadge(path: item.target) }
        }
    } else {
      content
    }
  }
}
struct StatusBadge: View {
  let path: String
  @ObservedObject var state = Companion.shared
  var body: some View {
    if let value = state.badges[path] {
      Text(value).font(.caption2.bold()).padding(4).foregroundStyle(.white).background(
        .red, in: Capsule()
      ).allowsHitTesting(false)
    }
  }
}
struct RadialPanel: View {
  let item: DockItem
  @ObservedObject var store: DockStore
  let close: () -> Void
  func action(_ title: String, _ icon: String, _ angle: Double, run: @escaping () -> Void)
    -> some View
  {
    Button {
      close()
      run()
    } label: {
      Image(systemName: icon).frame(width: 40, height: 40).background(
        .regularMaterial, in: Circle())
    }.buttonStyle(.plain).help(title).accessibilityLabel(title).offset(
      x: cos(angle) * 66, y: sin(angle) * 66)
  }
  var body: some View {
    ZStack {
      ItemIcon(item: item, size: 42)
      action("Open", "arrow.up.forward", -.pi / 2) {
        if item.kind == .systemControl || item.kind == .smartFolder {
          store.presentItem?(item)
        } else {
          store.run(item)
        }
      }
      action("Find in palette", "magnifyingglass", 0) { store.commands["Palette"]?() }
      if item.target.hasPrefix("/") {
        action("Show in Finder", "folder", .pi) {
          NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.target)])
        }
      } else {
        action("Settings", "gearshape", .pi) { store.commands["Open Settings"]?() }
      }
      if [.file, .website].contains(item.kind),
        let url = item.kind == .file ? URL(fileURLWithPath: item.target) : URL(string: item.target)
      {
        ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }.offset(y: 66)
      } else {
        action("Tools", "wrench", .pi / 2) { store.commands["Open Tools"]?() }
      }
    }.frame(width: 196, height: 196)
  }
}
struct WindowInput: NSViewRepresentable {
  let item: DockItem
  let store: DockStore
  let wheel: Bool
  let middle: String
  func makeNSView(context: Context) -> Sensor { Sensor() }
  func updateNSView(_ view: Sensor, context: Context) { view.input = self }
  static func dismantleNSView(_ view: Sensor, coordinator: ()) { view.stop() }
  final class Sensor: NSView {
    var input: WindowInput?
    var observer: Any?
    var next = Date.distantPast
    var order: [AXUIElement] = []
    var index = 0
    func stop() {
      if let observer {
        NSEvent.removeMonitor(observer)
        self.observer = nil
      }
    }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      stop()
      guard window != nil else { return }
      observer = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .otherMouseDown]) {
        [weak self] event in
        guard let self, let input = self.input, event.window === self.window,
          self.bounds.contains(self.convert(event.locationInWindow, from: nil))
        else { return event }
        let app = RunningApplications.shared.application(for: input.item.target)
        if event.type == .otherMouseDown {
          guard event.buttonNumber == 2, input.middle != "Off" else { return event }
          if input.middle == "Quit" {
            app?.terminate()
          } else if input.middle == "Hide" {
            app?.hide()
          } else if let app, AXIsProcessTrusted() {
            app.activate(options: [])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
              guard app.isActive else { return }
              for down in [true, false] {
                let key = CGEvent(keyboardEventSource: nil, virtualKey: 45, keyDown: down)
                key?.flags = .maskCommand
                key?.postToPid(app.processIdentifier)
              }
            }
          } else if app == nil {
            input.store.run(input.item)
          } else {
            input.store.error = "Allow Accessibility to create a window."
          }
          return nil
        }
        guard input.wheel, let app, abs(event.scrollingDeltaY) > 0 else { return event }
        guard self.next < Date(), event.momentumPhase.isEmpty else { return nil }
        self.next = Date().addingTimeInterval(0.28)
        guard AXIsProcessTrusted() else {
          input.store.error = "Window switching requires Accessibility."
          return nil
        }
        let windows = WorkspaceScene.windows(app)
        guard !windows.isEmpty else { return nil }
        if self.order.count != windows.count
          || !windows.allSatisfy({ w in self.order.contains(where: { CFEqual($0, w) }) })
        {
          self.order = windows
          self.index = 0
        }
        self.index =
          (self.index + (event.scrollingDeltaY > 0 ? 1 : -1) + windows.count) % windows.count
        let w = self.order[self.index]
        AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        app.activate(options: [])
        AXUIElementPerformAction(w, kAXRaiseAction as CFString)
        return nil
      }
    }
  }
}

@MainActor enum FileActions {
  static func uninstall(_ url: URL) -> Bool {
    let app = url.resolvingSymlinksInPath().standardizedFileURL
    let dirs = [
      URL(fileURLWithPath: "/Applications"),
      FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
    ]
    guard url.isFileURL, app.pathExtension == "app",
      dirs.contains(where: { $0.path == app.deletingLastPathComponent().path }),
      let id = Bundle(url: app)?.bundleIdentifier, id != "com.odock.app",
      !id.hasPrefix("com.apple."),
      NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
    else {
      DockExtras.shared.status = "Choose a closed third-party app directly in Applications."
      return false
    }
    let alert = NSAlert()
    alert.messageText = "Move \(app.lastPathComponent) to Trash?"
    alert.informativeText = app.path + "\nDocuments, settings and dock shortcuts are kept."
    alert.addButton(withTitle: "Cancel")
    alert.addButton(withTitle: "Move to Trash")
    guard alert.runModal() == .alertSecondButtonReturn else { return false }
    NSWorkspace.shared.recycle([app]) { _, error in
      Task { @MainActor in
        DockExtras.shared.status = error?.localizedDescription ?? "Moved to Trash"
      }
    }
    return true
  }
  static func copy(_ files: [URL], to folder: URL) -> Bool {
    guard !files.isEmpty,
      files.allSatisfy({
        $0.isFileURL && (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
      })
    else { return false }
    Task {
      let message = await Task.detached { () -> String in
        var failures = 0
        for file in files {
          do {
            try FileManager.default.copyItem(
              at: file, to: folder.appendingPathComponent(file.lastPathComponent))
          } catch { failures += 1 }
        }
        return failures == 0
          ? "Files copied" : "\(failures) files could not be copied. Existing files were kept."
      }.value
      DockExtras.shared.status = message
    }
    return true
  }
}
