import SwiftUI
import UniformTypeIdentifiers

/// Only values are accepted from the widget file. It never supplies commands.
struct WidgetFeed: Codable, Equatable {
  var version: Int
  var title: String
  var value: String
  var progress: Double?
  var link: URL?
  static func load(_ url: URL) throws -> Self {
    let meta = try url.resourceValues(forKeys: [
      .fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey,
    ])
    guard meta.isRegularFile == true, meta.isSymbolicLink != true, (meta.fileSize ?? 65537) <= 65536
    else { throw CocoaError(.fileReadTooLarge) }
    let widget = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    guard widget.version == 1, widget.title.count <= 64, widget.value.count <= 512,
      (0...1).contains(widget.progress ?? 0),
      widget.link.map({ $0.scheme == "https" && $0.host != nil && $0.user == nil }) ?? true
    else { throw CocoaError(.fileReadCorruptFile) }
    return widget
  }
}
struct FeedView: View {
  @AppStorage("widgetFeed") var file = ""
  @ViewState var feed: WidgetFeed?
  var body: some View {
    VStack(alignment: .leading) {
      if let feed {
        Text(feed.title).font(.caption.bold()).lineLimit(1)
        if let url = feed.link {
          Link(feed.value, destination: url).help(url.absoluteString)
        } else {
          Text(feed.value).lineLimit(2)
        }
        if let progress = feed.progress { ProgressView(value: progress) }
      } else {
        Text(file.isEmpty ? "Choose a JSON file in Integrations" : "Invalid or unavailable feed")
          .font(.caption)
      }
    }.task(id: file) {
      while !Task.isCancelled {
        feed = file.isEmpty ? nil : try? WidgetFeed.load(URL(fileURLWithPath: file))
        try? await Task.sleep(for: .seconds(DockExtras.saving ? 120 : 30))
      }
    }
  }
}

enum ServiceCheck {
  static func target(_ text: String) -> URL? {
    guard let url = URL(string: text), let host = url.host, url.user == nil, url.password == nil,
      url.scheme == "https"
        || (url.scheme == "http" && ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host))
    else { return nil }
    return url
  }
  static func status(_ text: String) async -> String {
    guard let url = target(text) else { return "Choose an HTTPS URL or localhost." }
    var request = URLRequest(
      url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
    request.httpMethod = "HEAD"
    let session = URLSession(configuration: .ephemeral)
    defer { session.finishTasksAndInvalidate() }
    let start = ProcessInfo.processInfo.systemUptime
    do {
      let (_, response) = try await session.data(for: request)
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      return "HTTP \(code)  ·  \(Int((ProcessInfo.processInfo.systemUptime-start)*1000)) ms"
    } catch { return error.localizedDescription }
  }
  static func ssh(_ text: String) -> URL? {
    guard let url = URL(string: "ssh://" + text), let host = url.host, !host.hasPrefix("-"),
      url.password == nil, url.path.isEmpty, url.query == nil, url.fragment == nil,
      text.range(
        of: "^[a-zA-Z0-9_][a-zA-Z0-9_.-]*(@[a-zA-Z0-9][a-zA-Z0-9.-]*)?(:[0-9]{1,5})?$",
        options: .regularExpression) != nil,
      (1...65535).contains(url.port ?? 22)
    else { return nil }
    return url
  }
}
struct Integrations: View {
  @ObservedObject var companion = Companion.shared
  @ObservedObject var dev = DeveloperState.shared
  @AppStorage("repoFolder") var folder = ""
  @AppStorage("repoList") var repos = ""
  @AppStorage("sshDestination") var ssh = ""
  @AppStorage("widgetFeed") var file = ""
  @AppStorage("healthAddress") var endpoint = ""
  @AppStorage("extra.health") var monitor = false
  @AppStorage("githubWidget") var connected = false
  @ViewState var health = ""
  @ViewState var output = ""
  @ViewState var ports: [Int] = []
  @ViewState var busy = false
  func inspect(_ tool: String, _ args: [String], local: Bool = true) {
    busy = true
    output = "Checking…"
    Task {
      let result = await LocalTool.run(tool, args, directory: local ? folder : nil)
      output =
        result.text.isEmpty
        ? (result.ok ? "No results" : "Check tool setup") : String(result.text.prefix(2500))
      busy = false
    }
  }
  var body: some View {
    Section("Project switcher") {
      Button("Add a trusted repository…") {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        if panel.runModal() == .OK, let url = panel.url, !url.path.contains("\n") {
          let old = folder
          folder = url.path
          repos = Set(([old, folder] + repos.components(separatedBy: "\n")).filter { !$0.isEmpty })
            .sorted().joined(separator: "\n")
          Task { await dev.refreshGit() }
        }
      }.disabled(dev.running)
      ForEach(repos.components(separatedBy: "\n").filter { !$0.isEmpty }, id: \.self) { path in
        Button {
          folder = path
          Task { await dev.refreshGit() }
        } label: {
          Label(path, systemImage: path == folder ? "checkmark.circle.fill" : "folder")
        }.disabled(dev.running)
      }
      Text(dev.git).font(.caption.monospaced()).lineLimit(4)
      if !folder.isEmpty {
        Text(folder).font(.caption)
        HStack {
          Button("npm updates") { inspect("npm", ["outdated", "--ignore-scripts", "--depth=0"]) }
          Button("Vercel deployments") { inspect("vercel", ["list", "--no-color"]) }
          Link("Vercel", destination: URL(string: "https://vercel.com/dashboard")!)
        }.disabled(busy)
        Text("Uses your installed CLIs, linked Vercel project and configured npm registry.").font(
          .caption)
      }
      if !output.isEmpty { Text(output).font(.caption.monospaced()).textSelection(.enabled) }
    }
    Section("GitHub Actions") {
      if connected {
        FeatureToggle("actions", "Watch the latest run and notify on failure")
        Button("Check latest run") { Task { await companion.checkActions() } }
        Text(companion.failures).textSelection(.enabled)
      } else {
        Text("Enable GitHub CLI in Developer and select a repository.")
      }
    }
    Section("Local servers") {
      Button("List listening TCP ports") {
        Task {
          let result = await LocalTool.run("lsof", ["-nP", "-iTCP", "-sTCP:LISTEN", "-Fn"])
          ports = Array(
            Set(
              result.text.split(separator: "\n").filter { $0.hasPrefix("n") }.compactMap {
                Int($0.split(separator: ":").last ?? "")
              })
          ).sorted()
        }
      }
      ForEach(ports, id: \.self) { port in
        Link("localhost:\(port)", destination: URL(string: "http://localhost:\(port)")!)
      }
    }
    Section("Service health") {
      TextField("Your service’s HTTPS health URL", text: $endpoint)
      Button("Check response") { Task { health = await ServiceCheck.status(endpoint) } }
      Toggle("Repeat every minute while this view is open", isOn: $monitor)
      Text(health).task(id: monitor) {
        while monitor && !Task.isCancelled {
          try? await Task.sleep(for: .seconds(60))
          guard !Task.isCancelled else { return }
          health = await ServiceCheck.status(endpoint)
        }
      }
      Text("Sends HEAD requests. Use an endpoint you manage and omit secrets.").font(.caption)
    }
    Section("SSH") {
      TextField("user@host or user@host:port", text: $ssh)
      Button("Open SSH in Terminal") {
        if let url = ServiceCheck.ssh(ssh), !NSWorkspace.shared.open(url) {
          DockExtras.shared.status = "No SSH handler installed."
        }
      }.disabled(ServiceCheck.ssh(ssh) == nil)
    }
    Section("Custom widget SDK") {
      Button("Select local widget JSON…") {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
          _ = try WidgetFeed.load(url)
          file = url.path
        } catch { DockExtras.shared.status = error.localizedDescription }
      }
      FeedView()
      if !file.isEmpty { Button("Disconnect") { file = "" } }
    }
  }
}
