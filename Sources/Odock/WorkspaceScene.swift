import AppKit

@MainActor enum WorkspaceScene {
  struct Window: Codable {
    let path: String
    let index: Int
    let frame: CGRect
  }
  static func windows(_ app: NSRunningApplication) -> [AXUIElement] {
    let process = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(process, 0.25)
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(process, kAXWindowsAttribute as CFString, &value)
    return value as? [AXUIElement] ?? []
  }
  static func read<T>(_ key: String, _ type: AXValueType, _ window: AXUIElement, _ output: inout T)
    -> Bool
  {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(window, key as CFString, &value) == .success, let value,
      CFGetTypeID(value) == AXValueGetTypeID()
    else { return false }
    return withUnsafeMutablePointer(to: &output) { AXValueGetValue(value as! AXValue, type, $0) }
  }
  static func allowed() -> Bool {
    if AXIsProcessTrustedWithOptions(
      [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    {
      return true
    }
    DockExtras.shared.status = "Allow Accessibility to capture and restore windows."
    return false
  }
  static func capture() {
    guard allowed() else { return }
    var result: [Window] = []
    for app in NSWorkspace.shared.runningApplications
    where app.activationPolicy == .regular && app != .current {
      guard let path = app.bundleURL?.path else { continue }
      for (index, window) in windows(app).enumerated() {
        var point = CGPoint.zero
        var size = CGSize.zero
        if read(kAXPositionAttribute, .cgPoint, window, &point),
          read(kAXSizeAttribute, .cgSize, window, &size)
        {
          result.append(Window(path: path, index: index, frame: CGRect(origin: point, size: size)))
        }
      }
    }
    guard !result.isEmpty else {
      DockExtras.shared.status = "No accessible windows"
      return
    }
    UserDefaults.standard.set(try? JSONEncoder().encode(result), forKey: "scene")
    DockExtras.shared.status = "Saved \(result.count) window positions"
  }
  static func restore() {
    guard let data = UserDefaults.standard.data(forKey: "scene"),
      let scene = try? JSONDecoder().decode([Window].self, from: data)
    else {
      DockExtras.shared.status = "Capture a workspace first"
      return
    }
    guard allowed() else { return }
    if let id = UserDefaults.standard.string(forKey: "sceneProject"),
      let item = DockExtras.shared.store?.docks.flatMap(\.items).first(where: {
        $0.id.uuidString == id && $0.kind == .launchGroup
      })
    {
      DockExtras.shared.store?.run(item)
    }
    Task {
      var count = 0
      for (path, saved) in Dictionary(grouping: scene, by: \.path) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        guard
          let app = try? await NSWorkspace.shared.openApplication(
            at: URL(fileURLWithPath: path), configuration: config)
        else { continue }
        var list = windows(app)
        for _ in 0..<8 where list.count < saved.count {
          try? await Task.sleep(for: .milliseconds(300))
          list = windows(app)
        }
        for spec in saved where list.indices.contains(spec.index) {
          let window = list[spec.index]
          var point = spec.frame.origin
          var size = spec.frame.size
          guard let p = AXValueCreate(.cgPoint, &point), let s = AXValueCreate(.cgSize, &size)
          else { continue }
          if AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, p) == .success,
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, s) == .success
          {
            count += 1
          }
        }
      }
      DockExtras.shared.status = "Restored \(count) of \(scene.count) windows"
    }
  }
}
