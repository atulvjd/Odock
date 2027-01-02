import Charts
import Darwin
import SwiftUI

struct ToolResult: Sendable {
  let ok: Bool
  let text: String
}

enum LocalTool {
  static func run(_ tool: String, _ args: [String], directory: String? = nil) async -> ToolResult {
    await Task.detached(priority: .utility) {
      let paths = [
        "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/usr/sbin", "/bin",
        "/Applications/Docker.app/Contents/Resources/bin",
      ]
      guard
        let path = paths.map({ $0 + "/" + tool }).first(where: {
          FileManager.default.isExecutableFile(atPath: $0)
        })
      else {
        return ToolResult(ok: false, text: "\(tool) is unavailable")
      }
      let process = Process()
      process.executableURL = URL(fileURLWithPath: path)
      process.arguments = args
      if let directory { process.currentDirectoryURL = URL(fileURLWithPath: directory) }
      var env = ProcessInfo.processInfo.environment
      env["PATH"] = paths.joined(separator: ":")
      env["GH_PROMPT_DISABLED"] = "1"
      env["GIT_TERMINAL_PROMPT"] = "0"
      process.environment = env
      let pipe = Pipe()
      process.standardInput = FileHandle.nullDevice
      process.standardOutput = pipe
      process.standardError = pipe
      do { try process.run() } catch {
        return ToolResult(ok: false, text: error.localizedDescription)
      }
      DispatchQueue.global().asyncAfter(deadline: .now() + 18) {
        if process.isRunning { process.terminate() }
      }
      // Drain the pipe without retaining unbounded CLI output.
      var data=Data()
      while true {
        let part=pipe.fileHandleForReading.availableData
        if part.isEmpty {break}
        if data.count < 512000 {data.append(part.prefix(512000-data.count))}
      }
      process.waitUntilExit()
      return ToolResult(
        ok: process.terminationStatus == 0,
        text: String(decoding: data.prefix(512000), as: UTF8.self).trimmingCharacters(
          in: .whitespacesAndNewlines))
    }.value
  }
}

struct ResourceReading: Identifiable {
  let id = Date()
  var busy: UInt64 = 0
  var ticks: UInt64 = 0
  var received: UInt64 = 0
  var bytes: UInt64 = 0
  var cpu: Double = 0
  var memory: Double = 0
  var network: Double = 0
  var thermal: Double = 0
  init(previous: Self?) {
    let host = mach_host_self()
    defer { mach_port_deallocate(mach_task_self_, host) }
    var stats = host_cpu_load_info()
    var length = mach_msg_type_number_t(MemoryLayout.size(ofValue: stats) / 4)
    let capacity = Int(length)
    _ = withUnsafeMutablePointer(to: &stats) { ptr in
      ptr.withMemoryRebound(to: integer_t.self, capacity: capacity) {
        host_statistics(host, HOST_CPU_LOAD_INFO, $0, &length)
      }
    }
    let t = stats.cpu_ticks
    busy = UInt64(t.0) + UInt64(t.1) + UInt64(t.3)
    ticks = busy + UInt64(t.2)
    var vm = vm_statistics64()
    var size = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / 4)
    let count = Int(size)
    _ = withUnsafeMutablePointer(to: &vm) { ptr in
      ptr.withMemoryRebound(to: integer_t.self, capacity: count) {
        host_statistics64(host, HOST_VM_INFO64, $0, &size)
      }
    }
    memory =
      100 * (Double(vm.active_count) + Double(vm.wire_count) + Double(vm.compressor_page_count))
      * Double(vm_kernel_page_size) / Double(ProcessInfo.processInfo.physicalMemory)
    thermal = Double(ProcessInfo.processInfo.thermalState.rawValue)
    var first: UnsafeMutablePointer<ifaddrs>?
    if getifaddrs(&first) == 0, let first {
      defer { freeifaddrs(first) }
      var cursor: UnsafeMutablePointer<ifaddrs>? = first
      while let current = cursor {
        let info = current.pointee
        cursor = info.ifa_next
        guard info.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
          String(cString: info.ifa_name).hasPrefix("en"), let raw = info.ifa_data
        else { continue }
        let net = raw.assumingMemoryBound(to: if_data.self).pointee
        received += UInt64(net.ifi_ibytes)
        bytes += UInt64(net.ifi_ibytes) + UInt64(net.ifi_obytes)
      }
    }
    if let old = previous {
      if ticks > old.ticks, busy >= old.busy {
        cpu = 100 * Double(busy - old.busy) / Double(ticks - old.ticks)
      }
      if bytes >= old.bytes {
        network = Double(bytes - old.bytes) / max(0.001, id.timeIntervalSince(old.id)) / 1024
      }
    }
  }
}

struct ResourceGraphs: View {
  @ViewState var history: [ResourceReading] = []
  var compact = false
  var body: some View {
    VStack(spacing: compact ? 1 : 10) {
      graph("CPU", \.cpu, "%", .blue)
      graph("RAM", \.memory, "%", .purple)
      if !compact {
        graph("Network", \.network, " KB/s", .green)
        graph("Thermal", \.thermal, " / 3", .orange)
      }
    }.task {
      while !Task.isCancelled {
        history = Array(history.suffix(59)) + [ResourceReading(previous: history.last)]
        try? await Task.sleep(for: .seconds(DockExtras.saving ? 8 : 2))
      }
    }
  }
  func graph(
    _ label: String, _ key: KeyPath<ResourceReading, Double>, _ unit: String, _ color: Color
  ) -> some View {
    HStack(spacing: 4) {
      Text(label).font(.caption)
      Chart(history) { sample in
        LineMark(x: .value("Time", sample.id), y: .value(label, sample[keyPath: key]))
          .foregroundStyle(color)
      }.chartXAxis(.hidden).chartYAxis(.hidden).frame(height: compact ? 12 : 32)
      Text(String(format: "%.0f", history.last?[keyPath: key] ?? 0) + unit).font(
        .caption.monospacedDigit())
    }
  }
}

struct SystemTools: View {
  @AppStorage("economy") var economy = false
  @AppStorage("sharingFocus") var sharing = false
  @ViewState var bluetooth = ""
  @ViewState var volume = 40.0
  @ViewState var player = "Music"
  var body: some View {
    Section("Activity") {
      ResourceGraphs()
      Text(
        "Thermal pressure ranges from nominal (0) to critical (3). RAM estimates active, wired and compressed memory."
      ).font(.caption)
      Toggle("Reduce polling and preview updates", isOn: $economy)
      Toggle("Hide docks during display mirroring or detected sharing sessions", isOn: $sharing)
      Text("Some meeting apps are undetectable. Use ⌃⌥⌘H for manual presentation mode.").font(
        .caption)
    }
    Section("AirPods") {
      HStack {
        Button("Read Bluetooth batteries") { Task { await readBatteries() } }
        Button("Connect or disconnect…") {
          NSWorkspace.shared.open(SystemControlKind.bluetooth.settingsURL)
        }
      }
      if !bluetooth.isEmpty { Text(bluetooth) }
    }
    Section("Player volume") {
      Picker("App", selection: $player) {
        Text("Music").tag("Music")
        Text("Spotify").tag("Spotify")
      }
      Slider(value: $volume, in: 0...100, step: 1) { Text("\(Int(volume))%") }
      Button("Apply to \(player)") {
        guard
          NSRunningApplication.runningApplications(
            withBundleIdentifier: player == "Music" ? "com.apple.Music" : "com.spotify.client"
          ).first != nil
        else {
          DockExtras.shared.status = "Open \(player) first"
          return
        }
        var error: NSDictionary?
        NSAppleScript(
          source: "tell application \"\(player)\" to set sound volume to \(Int(volume))")?
          .executeAndReturnError(&error)
        DockExtras.shared.status =
          error?[NSAppleScript.errorMessage] as? String ?? "Player volume updated"
      }
    }
  }
  func readBatteries() async {
    bluetooth = "Reading…"
    let result = await LocalTool.run("system_profiler", ["SPBluetoothDataType", "-json"])
    guard
      let root = try? JSONSerialization.jsonObject(with: Data(result.text.utf8)) as? [String: Any],
      let devices = root["SPBluetoothDataType"] as? [[String: Any]]
    else {
      bluetooth = "Bluetooth data unavailable"
      return
    }
    var rows: [String] = []
    for info in devices {
      for device in info["device_connected"] as? [[String: Any]] ?? [] {
        for (name, value) in device {
          let fields = value as? [String: Any] ?? [:]
          let values = fields.keys.sorted().filter { $0.contains("battery") }.map { key in
            key.replacingOccurrences(of: "device_batteryLevel", with: "") + " "
              + String(describing: fields[key]!)
          }
          if !values.isEmpty { rows.append(name + "  " + values.joined(separator: " · ")) }
        }
      }
    }
    bluetooth =
      rows.isEmpty ? "No connected device reports battery levels." : rows.joined(separator: "\n")
  }
}
