import ApplicationServices
import EventKit
import SwiftUI
import UserNotifications

struct FeatureToggle: View {
  let title: String
  let key: String
  @AppStorage var value: Bool
  init(_ key: String, _ title: String) {
    self.key = key
    self.title = title
    _value = AppStorage(wrappedValue: false, "extra." + key)
  }
  var body: some View {
    Toggle(title, isOn: $value).onChange(of: value) { _, enabled in
      if key == "actions" && enabled {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
      }
      if key == "focus" && !enabled { Companion.shared.focus = false }
      if key == "workflow" && !enabled { Companion.shared.prediction = nil }
      if key == "meetings" && !enabled { Companion.shared.meeting = nil }
      if ["fit", "idle", "edge", "folders", "transitions"].contains(key) {
        DockExtras.shared.store?.changed?()
      }
    }
  }
}

struct Protection: View {
  @ObservedObject var store: DockStore
  @AppStorage("rollback") var rollback = false
  @ViewState var report = ""
  @ViewState var undoChanges = false
  var body: some View {
    Section("Preserve my layout") {
      Toggle(
        "Lock docks, items and active profile",
        isOn: Binding(get: { store.layoutLocked }, set: { store.setLock($0) }))
      Text(
        "Automatic recommendations can refresh. Unlock before switching profiles, editing or restoring a layout."
      ).font(.caption)
      Toggle("Roll back after a failed launch", isOn: $rollback).onChange(of: rollback) {
        _, enabled in
        if enabled {
          store.beginLaunch(manual: false, rollback: true)
          store.finishLaunch()
        } else {
          try? FileManager.default.removeItem(at: store.launchMarker)
        }
      }.disabled(store.safeMode)
      if let backup = store.previousImport {
        Button("Restore setup before the last import…") { DockExtras.shared.restore(backup) }
          .disabled(store.layoutLocked)
      }
      HStack {
        Button("Undo") { store.undoLayout() }.disabled(store.undoStack.isEmpty)
        Button("Redo") { store.redoLayout() }.disabled(store.redoStack.isEmpty)
        Button("Recover last working layout") { undoChanges = true }
          .disabled(!FileManager.default.fileExists(atPath: store.workingFile.path))
        Button("Import…") { store.importBackupPanel() }
      }.disabled(store.layoutLocked)
        .confirmationDialog(
          "Replace all profiles with the last working copy?", isPresented: $undoChanges
        ) {
          Button("Recover") {
            do { try store.recoverWorking() } catch { report = error.localizedDescription }
          }
        }
      Text(
        store.safeMode
          ? "Safe mode is active. Restore a trusted backup and relaunch."
          : "Hold Shift when launching to start without docks or background integrations."
      ).font(.caption)
    }
    Section("Diagnostics") {
      LabeledContent(
        "Window control", value: AXIsProcessTrusted() ? "Available" : "Accessibility required")
      LabeledContent(
        "Window previews",
        value: CGPreflightScreenCaptureAccess() ? "Available" : "Screen Recording required")
      LabeledContent(
        "Meetings",
        value: EKEventStore.authorizationStatus(for: .event) == .fullAccess
          ? "Available" : "Calendar access required")
      Button("Validate profiles and save update backup") {
        do {
          try store.protectUpdate()
          let missing = store.docks.flatMap(\.items).filter {
            [.application, .file].contains($0.kind)
              && !FileManager.default.fileExists(atPath: $0.target)
          }
          report =
            "Local configuration passed validation. "
            + (missing.isEmpty
              ? "No missing file destinations."
              : "Missing destinations — " + missing.map(\.name).joined(separator: ", "))
        } catch { report = error.localizedDescription }
      }
      Button("Check developer integrations") {
        Task {
          var rows = [String]()
          for name in ["gh", "git", "docker", "npm", "vercel"] {
            let available = [
              "/usr/local/bin/", "/opt/homebrew/bin/", "/usr/bin/",
              "/Applications/Docker.app/Contents/Resources/bin/",
            ].contains { FileManager.default.isExecutableFile(atPath: $0 + name) }
            rows.append(name + (available ? " found" : " unavailable"))
          }
          report = rows.joined(separator: " · ")
        }
      }
      if !report.isEmpty { Text(report) }
      if let message = store.error { Text(message).foregroundStyle(.orange) }
      Button("Show recovery files") {
        NSWorkspace.shared.open(store.location.deletingLastPathComponent())
      }
    }
    Section("Odock performance") { ProcessStats() }
    if !store.safeMode { Section("Preview without saving") { LayoutLab(store: store) } }
  }
}
struct ProcessStats: View {
  @ViewState var line = "Measuring…"
  static func energy() -> String {
    #if arch(arm64)
      var info = task_power_info_v2_data_t()
      var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / 4)
      let size = Int(count)
      let status = withUnsafeMutablePointer(to: &info) { p in
        p.withMemoryRebound(to: integer_t.self, capacity: size) {
          task_info(mach_task_self_, task_flavor_t(TASK_POWER_INFO_V2), $0, &count)
        }
      }
      if status == KERN_SUCCESS && info.task_energy > 0 {
        return "Kernel energy counter · \(info.task_energy) units since launch"
      }
    #endif
    return "Per-process energy counter unavailable"
  }
  var body: some View {
    Text(line).font(.callout.monospacedDigit()).task {
      var previous = clock()
      var started = ProcessInfo.processInfo.systemUptime
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(2))
        let time = ProcessInfo.processInfo.systemUptime
        let ticks = clock()
        let cpu =
          Double(ticks - previous) * 100 / Double(CLOCKS_PER_SEC) / max(0.01, time - started)
        previous = ticks
        started = time
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / 4)
        let size = Int(count)
        _ = withUnsafeMutablePointer(to: &info) { p in
          p.withMemoryRebound(to: integer_t.self, capacity: size) {
            task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
          }
        }
        line =
          String(
            format: "CPU %.1f%%  ·  %.1f MB resident  ·  %@", cpu,
            Double(info.resident_size) / 1_048_576, DockExtras.saving ? "Low power" : "Normal power"
          ) + "\n" + Self.energy()
      }
    }
  }
}
struct LayoutLab: View {
  @ObservedObject var store: DockStore
  @ViewState var preview: DockConfiguration?
  var body: some View {
    Menu(preview?.name ?? "Choose a dock") {
      ForEach(store.docks) { dock in Button(dock.name) { preview = dock } }
    }
    if let dock = preview {
      ModernDockPreview(dock: dock, displaySize: nil)
      Slider(value: Binding(get: { dock.iconSize }, set: { preview?.iconSize = $0 }), in: 22...88) {
        Text("Size")
      }
      Slider(value: Binding(get: { dock.itemGap }, set: { preview?.itemGap = $0 }), in: 0...40) {
        Text("Spacing")
      }
      Slider(
        value: Binding(get: { dock.magnification }, set: { preview?.magnification = $0 }), in: 1...2
      ) { Text("Zoom") }
      HStack {
        Button("Discard") { preview = nil }
        Button("Apply these three settings") {
          guard let index = store.docks.firstIndex(where: { $0.id == dock.id }) else { return }
          var live = store.docks[index]
          live.iconSize = dock.iconSize
          live.itemGap = dock.itemGap
          live.magnification = dock.magnification
          store.docks[index] = live
          preview = nil
        }.disabled(store.layoutLocked || dock.isMirror)
      }
    }
  }
}

struct Refinements: View {
  @AppStorage("middleButton") var middle = "Off"
  @ObservedObject var state = Companion.shared
  @AppStorage("extra.trash") var trash = false
  var body: some View {
    Section("Surface and motion") {
      FeatureToggle("optics", "Glass reflections and wallpaper contrast")
      FeatureToggle("physics", "Spring magnification")
      FeatureToggle("proximity", "Illuminate nearby icons")
      FeatureToggle("transitions", "Animate refreshed recommendations")
      FeatureToggle("fit", "Fit icons to available space")
      FeatureToggle("micro", "Press and drop feedback")
      FeatureToggle("shadow", "Ambient shadows")
      FeatureToggle("sounds", "Interaction sounds")
    }
    Section("Pointer") {
      FeatureToggle("peek", "Enlarge live window previews on hover")
      FeatureToggle("wheel", "Scroll over an app to switch windows")
      Picker("Middle click", selection: $middle) {
        ForEach(["Off", "Hide", "New window", "Quit"], id: \.self) { Text($0) }
      }
      FeatureToggle("radial", "Hold an icon for a radial menu")
      FeatureToggle("folders", "Spring open folders during file drags")
      FeatureToggle("share", "Show Share in the file and website menus")
      FeatureToggle("edge", "Require at least 160 ms at the exact edge")
      FeatureToggle("idle", "Reduce polling and pause hidden widgets")
      Toggle("Enable app removal area", isOn: $trash)
      if trash {
        Text("Drop a closed app here from Finder to review removal").frame(maxWidth: .infinity)
          .padding().background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
          .dropDestination(for: URL.self) { urls, _ in
            guard urls.count == 1, let url = urls.first else { return false }
            return FileActions.uninstall(url)
          }
      }
    }
    Section("Context") {
      FeatureToggle("memory", "Remember the foremost window when switching apps")
      FeatureToggle("workflow", "Learn which app you open next")
      FeatureToggle("badges", "Show status badges reported by the Mac Dock")
      FeatureToggle("transfers", "Track partial downloads in Downloads")
      FeatureToggle("meetings", "Surface meetings starting within ten minutes")
      Button("Connect Calendar") { AgendaStore.shared.connect(reminders: false) }
      FeatureToggle("focus", "Let Focus automations hide docks")
      Text(
        "Use Open URLs in Shortcuts with odock://focus/on when Focus starts and odock://focus/off when it ends."
      ).font(.caption).textSelection(.enabled)
      FeatureToggle("power", "Keep a two-hour battery trend in memory")
      FeatureToggle("usage", "Record daily app usage locally for seven days")
      Button("Clear usage, predictions and remembered frames") { state.clear() }
    }
  }
}
