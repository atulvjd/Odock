import Charts
import IOKit.ps
import SwiftUI

struct Forecast: Codable {
  struct Hour: Codable {
    let temperature_2m: [Double]
    let precipitation_probability: [Int]
    let time: [String]
  }
  struct Current: Codable {
    let temperature_2m: Double
    let weather_code: Int
  }
  let current: Current
  let hourly: Hour
  static func url(_ location: String) -> URL? {
    let parts = location.components(separatedBy: ",").map {
      $0.trimmingCharacters(in: .whitespaces)
    }
    guard parts.count == 2, let lat = Double(parts[0]), let lon = Double(parts[1]),
      (-90...90).contains(lat), (-180...180).contains(lon)
    else { return nil }
    return URL(
      string:
        "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code&hourly=temperature_2m,precipitation_probability&forecast_hours=6&timezone=auto"
    )
  }
  var condition: String {
    switch current.weather_code {
    case 0: return "Clear"
    case 1...3: return "Clouds"
    case 45, 48: return "Fog"
    case 71...77, 85, 86: return "Snow"
    case 95...99: return "Storm"
    default: return "Rain"
    }
  }
}
struct WeatherPanel: View {
  @AppStorage("weatherLocation") var location = ""
  @ViewState var data: Forecast?
  @ViewState var message = "Set coordinates in Dashboard"
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      if let data {
        Text("\(Int(data.current.temperature_2m.rounded()))°C · " + data.condition).font(.headline)
        ViewThatFits(in: .horizontal) {
          HStack {
            ForEach(
              0..<min(
                6, data.hourly.time.count, data.hourly.temperature_2m.count,
                data.hourly.precipitation_probability.count), id: \.self
            ) { i in
              VStack {
                Text(String(data.hourly.time[i].suffix(5)))
                Text("\(Int(data.hourly.temperature_2m[i].rounded()))°")
                Text("\(data.hourly.precipitation_probability[i])%").foregroundStyle(.cyan)
              }.font(.caption2.monospacedDigit())
            }
          }
          Text("Rain \(data.hourly.precipitation_probability.first ?? 0)%").font(.caption2)
        }
      } else {
        Text(message).font(.caption)
      }
      Link("Open-Meteo", destination: URL(string: "https://open-meteo.com/")!).font(.caption2)
    }.task(id: location) {
      data = nil
      guard let url = Forecast.url(location) else {
        message = "Choose coordinates"
        return
      }
      while !Task.isCancelled {
        do {
          message = "Updating…"
          let (bytes, _) = try await URLSession.shared.data(from: url)
          try Task.checkCancellation()
          data = try JSONDecoder().decode(Forecast.self, from: bytes)
        } catch { message = "Forecast unavailable" }
        try? await Task.sleep(for: .seconds(1800))
      }
    }
  }
}

struct NetworkPanel: View {
  @ViewState var result = "Measuring…"
  var body: some View {
    Text(result).font(.caption.monospacedDigit()).task {
      var old = ResourceReading(previous: nil)
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(DockExtras.saving ? 6 : 2))
        let new = ResourceReading(previous: old)
        let dt = max(0.01, new.id.timeIntervalSince(old.id))
        let down =
          Double(new.received >= old.received ? new.received - old.received : 0) / dt / 1024
        result = String(format: "↓ %.0f  ↑ %.0f KB/s", down, max(0, new.network - down))
        old = new
      }
    }
  }
}
struct PowerPanel: View {
  @ObservedObject var state = Companion.shared
  var body: some View {
    TimelineView(.periodic(from: .now, by: 60)) { _ in
      let battery = BatteryReading.current()
      let estimate = IOPSGetTimeRemainingEstimate()
      VStack(alignment: .leading) {
        Text(
          battery.fraction.map {
            "\(Int($0*100))% · "
              + (battery.charging ? "Charging" : battery.pluggedIn ? "Plugged in" : "Battery")
          } ?? "AC power")
        if estimate > 0 { Text("\(Int(estimate/60)) min remaining") }
        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
          let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef],
          let first = sources.first,
          let value = IOPSGetPowerSourceDescription(info, first)?.takeUnretainedValue()
            as? [String: Any]
        {
          if let mins = value["Time to Full Charge"] as? Int, mins > 0, battery.charging {
            Text("\(mins) min to full")
          }
          if let condition = value["BatteryHealth"] as? String { Text("Health · " + condition) }
        }
        if state.power.count > 1 {
          Chart(Array(state.power.enumerated()), id: \.offset) { pair in
            LineMark(x: .value("Sample", pair.offset), y: .value("Battery", pair.element * 100))
          }.chartXAxis(.hidden).chartYAxis(.hidden).frame(height: 24)
        }
      }.font(.caption)
    }
  }
}
struct PlayerPanel: View {
  let size: CGSize
  @AppStorage("musicSource") var source = "Spotify"
  @ViewState var title = "Open Music"
  @ViewState var progress = 0.0
  func music(_ command: String) {
    guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty
    else {
      title = "Open Music"
      return
    }
    guard ["playpause", "previous track", "next track", "read"].contains(command) else { return }
    let action =
      command == "read"
      ? "return {name of current track, artist of current track, player position, duration of current track}"
      : command
    var error: NSDictionary?
    let result = NSAppleScript(source: "tell application \"Music\"\n" + action + "\nend tell")?
      .executeAndReturnError(&error)
    if error != nil {
      title = "Check Music playback and Automation"
      return
    }
    if command == "read", let result, result.numberOfItems == 4 {
      title = [result.atIndex(1)?.stringValue, result.atIndex(2)?.stringValue].compactMap { $0 }
        .joined(separator: " · ")
      progress = min(
        1,
        max(0, (result.atIndex(3)?.doubleValue ?? 0) / max(1, result.atIndex(4)?.doubleValue ?? 1)))
    }
  }
  var body: some View {
    if source == "Spotify" {
      SpotifyWidget(tileSize: size)
    } else {
      VStack(spacing: 3) {
        Text(title).lineLimit(1).font(.caption)
        ProgressView(value: progress)
        HStack {
          Button {
            music("previous track")
          } label: {
            Image(systemName: "backward.fill")
          }
          Button {
            music("playpause")
          } label: {
            Image(systemName: "playpause.fill")
          }
          Button {
            music("next track")
          } label: {
            Image(systemName: "forward.fill")
          }
        }.buttonStyle(.plain)
      }.task {
        while !Task.isCancelled {
          music("read")
          try? await Task.sleep(for: .seconds(DockExtras.saving ? 10 : 3))
        }
      }
    }
  }
}

struct UsagePanel: View {
  @ObservedObject var state = Companion.shared
  @ViewState var weekly = false
  var body: some View {
    let records = weekly ? state.activity : [state.today: state.activity[state.today] ?? [:]]
    let totals = records.values.reduce(into: [String: Int]()) { acc, day in
      acc.merge(day, uniquingKeysWith: +)
    }
    VStack(alignment: .leading) {
      Button(weekly ? "Last seven days" : "Today") { weekly.toggle() }.buttonStyle(.link)
      if totals.isEmpty { Text("Enable usage in Refinements") }
      ForEach(
        totals.keys.sorted { totals[$0, default: 0] > totals[$1, default: 0] }.prefix(8), id: \.self
      ) { name in
        HStack {
          Text(name).lineLimit(1)
          Spacer()
          Text("\(totals[name,default:0]/60) min")
        }
      }
    }.font(.caption)
  }
}
struct TransferPanel: View {
  @ObservedObject var state = Companion.shared
  @ObservedObject var updates = UpdateChecker.shared
  var body: some View {
    VStack(alignment: .leading) {
      if updates.downloading { ProgressView("Odock", value: updates.fraction) }
      if state.transfers.isEmpty {
        Text(Feature.on("transfers") ? "No partial downloads" : "Enable transfer tracking")
      }
      ForEach(state.transfers, id: \.self) { Text($0).lineLimit(1) }
    }.font(.caption)
  }
}

struct SearchPanel: View {
  @ViewState var query = ""
  @ViewState var matches: [URL] = []
  @ViewState var links: [URL] = []
  @ViewState var status = ""
  var body: some View {
    TextField("Search apps, files and Brave bookmarks", text: $query).onSubmit { find() }
    HStack {
      Button("Search") { find() }
      Button("All dock commands") { DockExtras.shared.store?.commands["Palette"]?() }
    }
    Text(status).font(.caption)
    ForEach(matches, id: \.self) { url in
      Button(url.lastPathComponent) { NSWorkspace.shared.open(url) }.help(url.path)
    }
    ForEach(links, id: \.self) { url in
      Link(url.host ?? url.absoluteString, destination: url).help(url.absoluteString)
    }
  }
  func find() {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !term.isEmpty, !term.hasPrefix("-") else { return }
    status = "Searching…"
    Task {
      let result = await LocalTool.run("mdfind", ["-name", term])
      guard query.trimmingCharacters(in: .whitespacesAndNewlines) == term else { return }
      matches =
        result.ok
        ? result.text.split(separator: "\n").prefix(16).map { URL(fileURLWithPath: String($0)) }
        : []
      links = []
      if Feature.on("bookmarks") {
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
          "Library/Application Support/BraveSoftware/Brave-Browser/Default/Bookmarks")
        if let data = try? Data(contentsOf: file),
          let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let roots = root["roots"] as? [String: Any]
        {
          @MainActor func walk(_ node: [String: Any]) {
            if let value = node["url"] as? String, let url = URL(string: value),
              ["http", "https"].contains(url.scheme),
              (value + (node["name"] as? String ?? "")).localizedCaseInsensitiveContains(term),
              links.count < 12
            {
              links.append(url)
            }
            for child in node["children"] as? [[String: Any]] ?? [] { walk(child) }
          }
          for case let node as [String: Any] in roots.values { walk(node) }
        }
      }
      status = "\(matches.count) local results · \(links.count) bookmarks"
    }
  }
}
struct StoragePanel: View {
  nonisolated static func largeFiles(in url: URL) -> [URL] {
    let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey]
    guard
      let list = FileManager.default.enumerator(
        at: url, includingPropertiesForKeys: keys,
        options: [.skipsHiddenFiles, .skipsPackageDescendants])
    else { return [URL]() }
    var large: [URL: Int] = [:]
    for case let file as URL in list {
      guard let meta = try? file.resourceValues(forKeys: Set(keys)), meta.isRegularFile == true,
        meta.isSymbolicLink != true, let size = meta.fileSize, size >= 100_000_000
      else { continue }
      large[file] = size
      if large.count > 12, let smallest = large.min(by: { $0.value < $1.value }) {
        large.removeValue(forKey: smallest.key)
      }
    }
    return large.keys.sorted { large[$0, default: 0] > large[$1, default: 0] }
  }
  @ViewState var files: [URL] = []
  @ViewState var busy = false
  var body: some View {
    Button(busy ? "Analyzing…" : "Find large files in folder…") {
      let panel = NSOpenPanel()
      panel.canChooseDirectories = true
      panel.canChooseFiles = false
      guard panel.runModal() == .OK, let url = panel.url else { return }
      busy = true
      Task {
        files = await Task.detached(priority: .utility) {
          Self.largeFiles(in: url)
        }.value
        busy = false
      }
    }.disabled(busy)
    Text("Largest 12 regular files over 100 MB. Click to reveal in Finder.").font(.caption)
    ForEach(files, id: \.self) { url in
      let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
      Button(
        url.lastPathComponent + " · "
          + ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
      ) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }
  }
}

struct Dashboard: View {
  @ObservedObject var state = Companion.shared
  @AppStorage("weatherLocation") var location = ""
  @AppStorage("musicSource") var source = "Spotify"
  @ViewState var draft = ""
  var body: some View {
    Section("Up next") {
      if let path = state.prediction {
        Button("Open " + URL(fileURLWithPath: path).lastPathComponent) {
          NSWorkspace.shared.open(URL(fileURLWithPath: path))
        }
      }
      if let meeting = state.meeting { MeetingRow(event: meeting) }
      if state.prediction == nil && state.meeting == nil {
        Text("Enable meeting awareness or workflow prediction in Refinements.")
      }
    }
    Section("Universal search") {
      FeatureToggle("bookmarks", "Include Brave bookmarks from the default profile")
      SearchPanel()
    }
    Section("Now playing") {
      Picker("Source", selection: $source) {
        Text("Spotify").tag("Spotify")
        Text("Music").tag("Music")
      }
      PlayerPanel(size: CGSize(width: 300, height: 130)).frame(height: 130)
    }
    Section("Weather") {
      TextField("Latitude, longitude", text: $draft)
      Text("Coordinates are sent to Open-Meteo for the forecast.").font(.caption)
      HStack {
        Button("Use coordinates") { location = draft }.disabled(Forecast.url(draft) == nil)
        Button("Disconnect") {
          location = ""
          draft = ""
        }
      }
      WeatherPanel()
    }
    Section("Power and traffic") {
      PowerPanel()
      NetworkPanel()
      TransferPanel()
    }
    Section("Storage") { StoragePanel() }
    Section("App usage") { UsagePanel() }
    Section("Clipboard") { ClipboardPanel() }
  }
}
struct LivePanel: View {
  let kind: DockWidget
  let size: CGSize
  @ObservedObject var state = Companion.shared
  var body: some View {
    switch kind {
    case .player: PlayerPanel(size: size)
    case .forecast: WeatherPanel()
    case .traffic: NetworkPanel()
    case .power: PowerPanel()
    case .usage: UsagePanel()
    case .transfers: TransferPanel()
    case .feed: FeedView()
    default:
      if let event = state.meeting {
        MeetingRow(event: event)
      } else if let path = state.prediction {
        Button(URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent) {
          NSWorkspace.shared.open(URL(fileURLWithPath: path))
        }
      } else {
        Text("No suggestions").font(.caption)
      }
    }
  }
}
