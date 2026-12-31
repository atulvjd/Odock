import SwiftUI

@MainActor final class DeveloperState: ObservableObject {
  static let shared = DeveloperState()
  @Published var github = "Connect GitHub CLI"
  @Published var notices = ""
  @Published var git = ""
  @Published var containers = [String]()
  @Published var server = ""
  @Published var dockerMessage = ""
  @Published var running = false
  @Published var logs = ""
  private var child: Process?
  var folder: String { UserDefaults.standard.string(forKey: "repoFolder") ?? "" }
  func refreshGitHub() async {
    guard UserDefaults.standard.bool(forKey: "githubWidget") else { return }
    let prs = await LocalTool.run(
      "gh",
      [
        "search", "prs", "--review-requested=@me", "--state=open", "--limit", "12", "--json",
        "title", "--jq", ".[].title",
      ])
    guard UserDefaults.standard.bool(forKey: "githubWidget") else { return }
    github = prs.ok && prs.text.isEmpty ? "No reviews requested" : String(prs.text.prefix(800))
    let result = await LocalTool.run("gh", ["api", "notifications", "--jq", "length"])
    if UserDefaults.standard.bool(forKey: "githubWidget") {
      notices = result.ok ? result.text + " unread on first page" : "Notifications unavailable"
    }
  }
  func refreshGit() async {
    let path = folder
    guard !path.isEmpty else { return }
    let result = await LocalTool.run(
      "git",
      ["--no-optional-locks", "-c", "core.fsmonitor=false", "status", "--short", "--branch"],
      directory: path)
    if path == folder { git = String(result.text.prefix(900)) }
  }
  func refreshDocker() async {
    let result = await LocalTool.run(
      "docker", ["ps", "-a", "--format", "{{.ID}}  {{.Names}}  {{.State}}"])
    containers = result.ok ? result.text.components(separatedBy: "\n").filter { !$0.isEmpty } : []
    dockerMessage = result.ok ? "\(containers.count) containers" : String(result.text.prefix(180))
  }
  func container(_ id: String, _ action: String) {
    guard id.allSatisfy(\.isHexDigit), !id.isEmpty else { return }
    let alert = NSAlert()
    alert.messageText = "\(action.capitalized) container \(id)?"
    alert.addButton(withTitle: action.capitalized)
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    Task {
      let result = await LocalTool.run("docker", [action, id])
      if !result.ok { DockExtras.shared.status = result.text }
      await refreshDocker()
    }
  }
  func checkPort(_ port: Int) async {
    let result = await LocalTool.run("lsof", ["-nP", "-iTCP:\(port)", "-sTCP:LISTEN", "-Fp"])
    server = result.ok ? "Listening on \(port)" : "No listener detected on \(port)"
  }
  func run(_ command: String) {
    guard !running, !folder.isEmpty, !command.isEmpty else { return }
    let alert = NSAlert()
    alert.messageText = "Run this command in \(folder)?"
    alert.informativeText = command
    alert.addButton(withTitle: "Run")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/bin/zsh")
    task.currentDirectoryURL = URL(fileURLWithPath: folder)
    task.arguments = ["-lc", command]
    task.standardInput = FileHandle.nullDevice
    let pipe = Pipe()
    task.standardOutput = pipe
    task.standardError = pipe
    pipe.fileHandleForReading.readabilityHandler = { [weak self] file in
      let data = file.availableData
      if data.isEmpty {
        file.readabilityHandler = nil
        return
      }
      let chunk = String(decoding: data.suffix(2400), as: UTF8.self)
      Task { @MainActor in self?.append(chunk) }
    }
    task.terminationHandler = { [weak self] p in
      Task { @MainActor in
        self?.running = false
        self?.append("\nExit \(p.terminationStatus)")
        self?.child = nil
      }
    }
    do {
      logs = ""
      try task.run()
      child = task
      running = true
    } catch {
      pipe.fileHandleForReading.readabilityHandler = nil
      logs = error.localizedDescription
    }
  }
  func append(_ text: String) { logs = String((logs + text).suffix(2400)) }
  func stop() { if child?.isRunning == true { child?.terminate() } }
}

struct DeveloperTools: View {
  @ObservedObject var state = DeveloperState.shared
  @AppStorage("repoFolder") var folder = ""
  @AppStorage("githubWidget") var github = false
  @AppStorage("serverPort") var port = 3000
  @AppStorage("userScript") var script = ""
  @AppStorage("devCommand") var dev = "npm run dev"
  @AppStorage("projectGroup") var group = ""
  @ObservedObject var extra = DockExtras.shared
  var body: some View {
    Section("Local project") {
      Button(folder.isEmpty ? "Choose trusted project…" : folder) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        if panel.runModal() == .OK, let url = panel.url {
          folder = url.path
          Task { await state.refreshGit() }
        }
      }.disabled(state.running)
      if !folder.isEmpty {
        Text(state.git).font(.caption.monospaced()).textSelection(.enabled)
        Button("Refresh Git status") { Task { await state.refreshGit() } }
        TextField("Server port", value: $port, format: .number.grouping(.never))
        HStack {
          Text(state.server)
          Button("Check port") { Task { await state.checkPort(port) } }
          if let url = URL(string: "http://localhost:\(port)"), (1...65535).contains(port) {
            Link("Open localhost", destination: url)
          }
        }
        TextField("Dev server command", text: $dev)
        TextField("Saved shell command", text: $script)
        Text("Commands are stored locally in plain text. Keep secrets out of these fields.").font(
          .caption)
        HStack {
          Button("Start server") { state.run(dev) }.disabled(state.running)
          Button("Run saved command") { state.run(script) }.disabled(
            state.running || script.isEmpty)
          Button("Stop process") { state.stop() }.disabled(!state.running)
        }
        Picker("Environment", selection: $group) {
          Text("Open project in Finder").tag("")
          ForEach((extra.store?.docks ?? []).flatMap(\.items).filter { $0.kind == .launchGroup }) {
            Text($0.name).tag($0.id.uuidString)
          }
        }
        Button("Open environment and start server") {
          if let item = extra.store?.docks.flatMap(\.items).first(where: {
            $0.id.uuidString == group && $0.kind == .launchGroup
          }) {
            extra.store?.run(item)
          } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: folder))
          }
          state.run(dev)
        }.disabled(state.running)
        if !state.logs.isEmpty {
          Text(state.logs).font(.caption.monospaced()).textSelection(.enabled)
        }
      }
    }
    Section("GitHub") {
      Toggle("Use signed-in GitHub CLI for reviews and notifications", isOn: $github)
      if github {
        Button("Refresh GitHub") { Task { await state.refreshGitHub() } }
        Text(state.github)
        Text(state.notices)
        Link(
          "Open review requests",
          destination: URL(string: "https://github.com/pulls/review-requested")!)
        Link("Open notifications", destination: URL(string: "https://github.com/notifications")!)
      }
    }
    Section("Docker") {
      Button("List containers") { Task { await state.refreshDocker() } }
      Text(state.dockerMessage)
      ForEach(state.containers, id: \.self) { line in
        HStack {
          Text(line).font(.caption.monospaced())
          Spacer()
          if let id = line.split(separator: " ").first {
            ForEach(["start", "stop", "restart"], id: \.self) { action in
              Button(action.capitalized) { state.container(String(id), action) }
            }
          }
        }
      }
    }
  }
}

struct DeveloperWidget: View {
  let kind: DockWidget
  @ObservedObject var state = DeveloperState.shared
  @AppStorage("githubWidget") var github = false
  var body: some View {
    Button {
      if kind == .github && github {
        NSWorkspace.shared.open(URL(string: "https://github.com/notifications")!)
      } else {
        DockExtras.shared.store?.commands["Open Tools"]?()
      }
    } label: {
      VStack(alignment: .leading, spacing: 3) {
        Text(kind == .github ? "GitHub" : "Project").bold()
        Text(
          kind == .github
            ? (github ? state.github : "Connect in Tools")
            : (state.git.isEmpty ? "Choose project" : state.git)
        ).lineLimit(2)
        Text(kind == .github ? (github ? state.notices : "") : state.server).foregroundStyle(
          .secondary)
      }.font(.caption2)
    }.buttonStyle(.plain).task(id: github) {
      while !Task.isCancelled {
        if kind == .github {
          await state.refreshGitHub()
        } else {
          await state.refreshGit()
          let port = UserDefaults.standard.integer(forKey: "serverPort")
          await state.checkPort(port > 0 ? port : 3000)
        }
        try? await Task.sleep(for: .seconds(DockExtras.saving ? 600 : kind == .github ? 180 : 30))
      }
    }
  }
}
