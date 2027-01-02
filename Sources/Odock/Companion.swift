import Combine
import EventKit
import SwiftUI
import UserNotifications

enum Feature {
  static func on(_ key: String) -> Bool { UserDefaults.standard.bool(forKey: "extra." + key) }
  static func sound(_ name: String) {
    guard on("sounds") else { return }
    NSSound(named: name)?.play()
  }
}

@MainActor final class Companion: ObservableObject {
  static let shared = Companion()
  @Published var focus = false
  @Published var meeting: EKEvent?
  @Published var prediction: String?
  @Published var badges: [String: String] = [:]
  @Published var transfers: [String] = []
  @Published var activity: [String: [String: Int]] = [:]
  @Published var power: [Double] = []
  @Published var failures = ""
  @Published var changes: Set<UUID> = []
  private var lastItems: [UUID: String] = [:]
  private var observations = Set<AnyCancellable>()
  private var lastApp: String?
  private var lastPoll = Date.distantPast
  private var remembered: [String: CGRect] = [:]
  private let defaults = UserDefaults.standard
  private var lastActivity = Date()
  weak var store: DockStore?
  var today: String { Calendar.current.startOfDay(for: Date()).timeIntervalSince1970.description }
  func start(_ store: DockStore) {
    self.store = store
    activity = defaults.dictionary(forKey: "localMinutes") as? [String: [String: Int]] ?? [:]
    if let data = defaults.data(forKey: "rememberedFrames") {
      remembered = (try? JSONDecoder().decode([String: CGRect].self, from: data)) ?? [:]
    }
    let center = NSWorkspace.shared.notificationCenter
    for name in [
      NSWorkspace.didActivateApplicationNotification,
      NSWorkspace.didDeactivateApplicationNotification,
      NSWorkspace.didLaunchApplicationNotification,
    ] {
      center.publisher(for: name).receive(on: RunLoop.main).sink { [weak self] note in
        guard let self,
          let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
          app.activationPolicy == .regular, let path = app.bundleURL?.path
        else { return }
        if name == NSWorkspace.didActivateApplicationNotification { self.learn(path) }
        if Feature.on("memory") && AXIsProcessTrusted() {
          if name == NSWorkspace.didDeactivateApplicationNotification { self.saveFrame(app, path) }
          if name == NSWorkspace.didLaunchApplicationNotification {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { self.restoreFrame(app, path) }
          }
        }
      }.store(in: &observations)
    }
    store.$savedDocks.sink { [weak self] docks in
      guard let self else { return }
      let latest = Dictionary(
        docks.flatMap(\.items).map { ($0.id, $0.target) }, uniquingKeysWith: { a, _ in a })
      if !self.lastItems.isEmpty && Feature.on("transitions") {
        self.changes = Set(latest.keys.filter { latest[$0] != self.lastItems[$0] })
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.changes = [] }
      }
      self.lastItems = latest
    }.store(in: &observations)
    Timer.publish(every: 5, on: .main, in: .common).autoconnect().sink { [weak self] _ in
      self?.tick()
    }.store(in: &observations)
    tick()
  }
  func learn(_ path: String) {
    guard Feature.on("workflow") else {
      prediction = nil
      lastApp = nil
      return
    }
    var table = defaults.dictionary(forKey: "workflowTable") as? [String: [String: Int]] ?? [:]
    if let lastApp, lastApp != path {
      table[lastApp, default: [:]][path, default: 0] += 1
      defaults.set(table, forKey: "workflowTable")
    }
    lastApp = path
    prediction =
      table[path]?.filter { FileManager.default.fileExists(atPath: $0.key) }.max(by: {
        $0.value < $1.value
      })?.key
  }
  func saveFrame(_ app: NSRunningApplication, _ path: String) {
    guard let window = WorkspaceScene.windows(app).first else { return }
    var p = CGPoint.zero
    var s = CGSize.zero
    guard WorkspaceScene.read(kAXPositionAttribute, .cgPoint, window, &p),
      WorkspaceScene.read(kAXSizeAttribute, .cgSize, window, &s), s.width > 60, s.height > 60
    else { return }
    remembered[path] = CGRect(origin: p, size: s)
    defaults.set(try? JSONEncoder().encode(remembered), forKey: "rememberedFrames")
  }
  func restoreFrame(_ app: NSRunningApplication, _ path: String) {
    guard Feature.on("memory"), let frame = remembered[path], let screen = NSScreen.screens.first,
      NSScreen.screens.contains(where: {
        CGRect(
          x: $0.frame.minX, y: screen.frame.maxY - $0.frame.maxY, width: $0.frame.width,
          height: $0.frame.height
        ).contains(CGPoint(x: frame.midX, y: frame.midY))
      }),
      let window = WorkspaceScene.windows(app).first
    else { return }
    var p = frame.origin
    var s = frame.size
    if let position = AXValueCreate(.cgPoint, &p), let size = AXValueCreate(.cgSize, &s) {
      AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
      AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, size)
    }
  }
  func tick() {
    let now = Date()
    let ttl = defaults.integer(forKey: "clipTTL")
    if ttl > 0 { ProductivityStore.shared.expire(minutes: ttl, now: now) }
    defer { lastActivity = now }
    if Feature.on("usage"),
      CGEventSource.secondsSinceLastEventType(
        .combinedSessionState, eventType: .init(rawValue: UInt32.max) ?? .mouseMoved) < 90,
      let app = NSWorkspace.shared.frontmostApplication, app.activationPolicy == .regular,
      let name = app.localizedName
    {
      var records = activity.filter {
        now.timeIntervalSince1970 - (Double($0.key) ?? 0) < 7 * 86400
      }
      records[today, default: [:]][name, default: 0] += min(
        6, max(0, Int(now.timeIntervalSince(lastActivity).rounded())))
      activity = records
      defaults.set(records, forKey: "localMinutes")
    }
    if Feature.on("badges"), AXIsProcessTrusted() {
      refreshBadges()
    } else if !badges.isEmpty {
      badges = [:]
    }
    if Feature.on("transfers") {
      let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
      let files =
        (try? FileManager.default.contentsOfDirectory(
          at: dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
      transfers = files.filter { ["crdownload", "download", "part"].contains($0.pathExtension) }
        .prefix(20).map {
          $0.lastPathComponent + " · "
            + ByteCountFormatter.string(
              fromByteCount: Int64((try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0),
              countStyle: .file)
        }
    } else if !transfers.isEmpty {
      transfers = []
    }
    guard now.timeIntervalSince(lastPoll) >= 60 else { return }
    lastPoll = now
    if Feature.on("power"), let level = BatteryReading.current().fraction {
      power = Array(power.suffix(119)) + [level]
    }
    if Feature.on("meetings"), EKEventStore.authorizationStatus(for: .event) == .fullAccess {
      AgendaStore.shared.refresh()
      meeting = AgendaStore.shared.appointments.first {
        !$0.isAllDay && $0.endDate > now && $0.startDate.timeIntervalSince(now) < 600
          && MeetingRow(event: $0).link != nil
      }
    } else {
      meeting = nil
    }
    if Feature.on("actions") && defaults.bool(forKey: "githubWidget") {
      Task { await checkActions() }
    }
  }
  func refreshBadges() {
    guard
      let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
        .first
    else { return }
    let root = AXUIElementCreateApplication(dock.processIdentifier)
    AXUIElementSetMessagingTimeout(root, 0.2)
    func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
      var value: CFTypeRef?
      AXUIElementCopyAttributeValue(element, name as CFString, &value)
      return value
    }
    var result: [String: String] = [:]
    for list in attribute(root, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
      for tile in attribute(list, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
        guard let status = attribute(tile, "AXStatusLabel") as? String, !status.isEmpty,
          let url = attribute(tile, "AXURL") as? URL
        else { continue }
        result[url.path] = String(status.prefix(5))
      }
    }
    if result != badges { badges = result }
  }
  func checkActions() async {
    let folder = DeveloperState.shared.folder
    guard !folder.isEmpty else {
      failures = "Choose a project first"
      return
    }
    let result = await LocalTool.run(
      "gh",
      [
        "run", "list", "--limit", "1", "--json", "name,status,conclusion,databaseId", "--jq",
        ".[] | [.databaseId,.status,.conclusion,.name] | @tsv",
      ], directory: folder)
    failures = result.text.isEmpty ? "No workflow runs" : String(result.text.prefix(200))
    let fields = result.text.components(separatedBy: "\t")
    if result.ok, fields.count >= 4, fields[2] == "failure",
      defaults.string(forKey: "lastFailure") != fields[0]
    {
      defaults.set(fields[0], forKey: "lastFailure")
      let content = UNMutableNotificationContent()
      content.title = "GitHub Actions failed"
      content.body = fields[3]
      try? await UNUserNotificationCenter.current().add(
        UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
  }
  func clear() {
    for key in ["workflowTable", "localMinutes", "rememberedFrames"] {
      defaults.removeObject(forKey: key)
    }
    lastApp = nil
    prediction = nil
    activity = [:]
    remembered = [:]
    power = []
  }
}
