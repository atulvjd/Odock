import SwiftUI
import UniformTypeIdentifiers

struct ToolsHome: View {
  @ObservedObject var store: DockStore
  @ObservedObject var extra = DockExtras.shared
  @AppStorage("ToolsSection") private var lastSection = "Workspace"
  @ViewState private var filter = ""
  private let groups: [(String, [(String, String, String)])] = [
    ("Personalize", [
      ("Workspace","rectangle.3.group","Capture a session or open a temporary dock"),
      ("Designer","square.grid.3x3","Arrange shortcuts, share themes and import presets"),
      ("Motion & icons","wand.and.stars","Adjust gestures, animations, icon packs and file drops"),
      ("Refinements","slider.horizontal.3","Tune glass, window interactions and edge behavior"),
      ("Intelligence","sparkles","Review shortcuts, Brave groups and app suggestions")]),
    ("Activity", [
      ("Dashboard","rectangle.3.group.bubble","Search files and bookmarks, view weather, music and clipboard"),
      ("System","waveform.path.ecg","Monitor performance, battery, Bluetooth and audio"),
      ("Developer","terminal","Manage projects, local servers, GitHub and Docker"),
      ("Integrations","puzzlepiece.extension","Connect repositories, deployments, SSH and custom widgets")]),
    ("Maintenance", [
      ("Protection","lock.shield","Lock your layout, preview edits and run diagnostics"),
      ("Recovery","clock.arrow.circlepath","Restore snapshots and manage iCloud synchronization")])
  ]
  private var section:String { store.safeMode ? "Protection" : lastSection }
  private var selection:Binding<String?> {
    Binding(get:{section}, set:{ if let value=$0,!store.safeMode {lastSection=value} })
  }
  var body: some View {
    HStack(spacing:0) {
      VStack(spacing:0) {
        if !store.safeMode {
          HStack {
            Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
            TextField("Find a tool",text:$filter).textFieldStyle(.plain)
            if !filter.isEmpty {Button {filter=""} label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).accessibilityLabel("Clear search")}
          }.padding(8).background(.quaternary,in:RoundedRectangle(cornerRadius:8)).padding(12)
        }
        List(selection:selection) {
          ForEach(groups.indices,id:\.self) { index in
            let group = groups[index]
            let rows = group.1.filter { row in
              store.safeMode ? row.0=="Protection" : filter.isEmpty || (row.0+" "+row.2).localizedCaseInsensitiveContains(filter)
            }
            if !rows.isEmpty {
              Section(group.0) {
                ForEach(rows,id:\.0) { row in
                  Label(row.0,systemImage:row.1).padding(.vertical,3).tag(row.0).help(row.2)
                }
              }
            }
          }
        }.listStyle(.sidebar)
        Divider()
        Label(store.safeMode ? "Safe mode" : store.layoutLocked ? "Layout locked" : "Layout editable",systemImage:store.safeMode ? "shield" : store.layoutLocked ? "lock.fill" : "lock.open").font(.caption).foregroundStyle(.secondary).padding(12)
      }.frame(width:198)
      Divider()
      VStack(alignment:.leading,spacing:0) {
        HStack(alignment:.top) {
          VStack(alignment:.leading,spacing:5){
            Text(section).font(.title.bold())
            Text(groups.flatMap{$0.1}.first{$0.0==section}?.2 ?? "").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
          }
          Spacer()
          if !store.safeMode {
            Button {store.commands["Palette"]?()} label:{Label("Search",systemImage:"command")}.help("Command Palette  ⌃⌥⌘Space")
          }
        }.padding(.horizontal,22).padding(.vertical,16)
        Divider()
        Form {
          switch section {
          case "Protection": Protection(store:store)
          case "Refinements": Refinements()
          case "Dashboard": Dashboard()
          case "Integrations": Integrations()
          case "Designer": Designer(store: store).disabled(store.layoutLocked)
          case "Motion & icons": MotionOptions()
          case "Intelligence": SmartOptions(store: store)
          case "System": SystemTools()
          case "Developer": DeveloperTools()
          case "Recovery": RecoveryOptions(store: store)
          default: WorkspacePage(store: store)
          }
        }.formStyle(.grouped).id(section)
        if !extra.status.isEmpty || store.error != nil {
          Divider()
          HStack {
            Text(store.error ?? extra.status).font(.callout).textSelection(.enabled)
            Spacer()
            Button("Dismiss") { if store.error != nil {store.error=nil} else {extra.status=""} }
          }.padding()
        }
      }
    }
  }
}

struct WorkspacePage: View {
  @ObservedObject var store: DockStore
  @ObservedObject var extra = DockExtras.shared
  @AppStorage("sceneProject") var project = ""
  var body: some View {
    Section("Workspace") {
      Text(
        "Capture open apps and window positions. Restore matches windows in app order. Requires Accessibility."
      ).foregroundStyle(.secondary)
      HStack {
        Button("Capture workspace") { WorkspaceScene.capture() }
        Button("Restore workspace") { WorkspaceScene.restore() }
        Button(extra.scratch == nil ? "New temporary dock…" : "Remove temporary dock") {
          extra.temporary()
        }
      }
      Picker("Open with workspace", selection: $project) {
        Text("No launch group").tag("")
        ForEach(store.docks.flatMap(\.items).filter { $0.kind == .launchGroup }) {
          Text($0.name).tag($0.id.uuidString)
        }
      }
      Text("The temporary top dock lasts until you remove it or quit Odock.").font(.caption)
    }
    Section("Recently closed apps and recently opened items") {
      HStack {
        Button("Restore last Brave tab") {
          guard
            let app = NSRunningApplication.runningApplications(
              withBundleIdentifier: "com.brave.Browser"
            ).first,
            AXIsProcessTrusted()
          else {
            extra.status = "Open Brave and grant Accessibility first."
            return
          }
          app.activate(options: .activateAllWindows)
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            guard app.isActive else { return }
            for down in [true, false] {
              let key = CGEvent(keyboardEventSource: nil, virtualKey: 17, keyDown: down)
              key?.flags = [.maskCommand, .maskShift]
              key?.postToPid(app.processIdentifier)
            }
          }
        }
        Spacer()
        Button("Clear session") { extra.recent = [] }
      }
      ForEach(extra.recent) { item in Button(item.name) { store.run(item) }.buttonStyle(.link) }
      ForEach(NSDocumentController.shared.recentDocumentURLs.prefix(5), id: \.self) { url in
        Button(url.lastPathComponent) { NSWorkspace.shared.open(url) }
      }
    }
  }
}

struct MotionOptions: View {
  @AppStorage("magnetic") var magnetic = false
  @AppStorage("islands") var islands = false
  @AppStorage("floatingGroups") var floating = false
  @AppStorage("shine") var shine = false
  @AppStorage("launchStyle") var launch = "Bounce"
  @AppStorage("iconPack") var pack = "Original"
  @AppStorage("packHue") var hue = 0.56
  @AppStorage("motionCurve") var curve = "Smooth"
  @AppStorage("motionDuration") var duration = 0.18
  @AppStorage("motionBounce") var bounce = 0.15
  @AppStorage("swipeAction") var swipe = "Off"
  @AppStorage("pressAction") var press = "Off"
  @AppStorage("routeDrops") var route = false
  @AppStorage("hoverSpace") var space = false
  let actions = ["Off", "Palette", "Next profile", "Tools", "Reveal"]
  func choice(_ title: String, _ value: Binding<String>, _ options: [String]) -> some View {
    Picker(title, selection: value) { ForEach(options, id: \.self) { Text($0) } }
  }
  var body: some View {
    Section("Surface") {
      Toggle("Magnetic icons", isOn: $magnetic)
      Toggle("Follow the pointer with a glass highlight", isOn: $shine)
      Toggle("Click a divider for a floating group", isOn: $floating)
      Toggle("Show expansion buttons on widgets", isOn: $islands)
      choice("Icon treatment", $pack, ["Original", "Mono", "Glass", "Tint", "Minimal"])
      if pack == "Tint" {
        Slider(value: $hue, in: 0...1) {
          Text("Hue").foregroundStyle(Color(hue: hue, saturation: 0.8, brightness: 0.9))
        }
      }
    }
    Section("Motion") {
      choice("App launch", $launch, ["Bounce", "Pulse", "Glow", "Ripple"])
      choice("Icon movement", $curve, ["Smooth", "Spring", "Linear"])
      Slider(value: $duration, in: 0.08...0.65) { Text("Duration \(Int(duration*1000)) ms") }
      if curve == "Spring" { Slider(value: $bounce, in: 0...0.6) { Text("Bounce") } }
    }
    Section("Interactions") {
      choice("Drag across an item", $swipe, actions)
      choice("Long press", $press, actions)
      Toggle("Space previews hovered files", isOn: $space)
      Toggle("Route file drops to apps, websites and Shortcuts", isOn: $route)
      Text(
        "Websites open alongside selected files in Finder and the Drop Shelf. No automatic uploads. Shortcuts ask before running."
      ).font(.caption)
    }
  }
}

struct SmartOptions: View {
  @ObservedObject var store: DockStore
  @AppStorage("predict") var predict = false
  @AppStorage("groupBrave") var group = false
  @AppStorage("adaptive") var adaptive = false
  var body: some View {
    Section("Automatic docks") {
      Toggle("Weight frequent apps by time of day", isOn: $predict).onChange(of: predict) {
        store.refreshAutomatic?()
      }
      Toggle("Group Brave sites by category", isOn: $group).onChange(of: group) { store.changed?() }
      Toggle("Offer actions for the active app in a top dock", isOn: $adaptive).onChange(
        of: adaptive
      ) { store.changed?() }
      Button("Reset time-of-day learning") {
        for i in 0..<6 { UserDefaults.standard.removeObject(forKey: "usageHour" + String(i)) }
        store.refreshAutomatic?()
      }
    }
    Section("Review shortcuts") {
      Text(
        "Check repeated destinations, missing files and items without recorded launches. Changes are manual."
      ).foregroundStyle(.secondary)
      ForEach(store.docks.filter { !$0.isMirror && $0.activeSource == nil }) { dock in
        DisclosureGroup(dock.name) {
          ForEach(
            dock.items.filter {
              [.application, .file, .website, .macShortcut, .launchGroup].contains($0.kind)
            }
          ) { item in
            let repeated =
              dock.items.filter { $0.kind == item.kind && $0.target == item.target }.count > 1
            let missing =
              item.target.hasPrefix("/") && item.kind != .launchGroup
              && !FileManager.default.fileExists(atPath: item.target)
            let used =
              UserDefaults.standard.dictionary(forKey: "lastUsed")?[item.id.uuidString] as? Double
            HStack {
              Text(item.name)
              Spacer()
              Text(
                missing
                  ? "Missing"
                  : repeated
                    ? "Duplicate"
                    : used.map {
                      Date(timeIntervalSince1970: $0).formatted(date: .abbreviated, time: .omitted)
                    } ?? "No activity recorded"
              ).foregroundStyle(.secondary)
              Button("Review") { store.editInStudio?(dock.id, item) }
            }
          }
        }
      }
    }
  }
}

struct Designer: View {
  @ObservedObject var store: DockStore
  var body: some View {
    Section("Drag items into position or across docks") {
      ForEach(store.docks) { dock in
        VStack(alignment: .leading, spacing: 12) {
          HStack {
            Text(dock.name).font(.headline)
            Spacer()
            Text(dock.edge.title).foregroundStyle(.secondary)
            Button("Edit") {
              store.selectedID = dock.id
              store.commands["Open Settings"]?()
            }
            if !dock.isMirror {
              Menu("Share") {
                Button("Export preset…") { Preset.export(dock) }
                Button("Export theme…") { Preset.export(dock, theme: true) }
                Button("Import theme…") { Preset.load(store, dock.id) }
              }
            }
          }
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 58))]) {
            ForEach(dock.items) { item in
              let tile = VStack {
                ItemIcon(item: item, size: 32)
                Text(item.name.isEmpty ? item.kind.title : item.name).lineLimit(1).font(.caption2)
              }.frame(width: 58, height: 62)
              if dock.isMirror {
                tile
              } else {
                tile.draggable(link(item)).dropDestination(for: URL.self) { urls, _ in
                  store.insertDropped(urls, into: dock.id, before: item.id)
                  return true
                }
              }
            }
            if !dock.isMirror {
              Image(systemName: "plus").frame(width: 50, height: 50).background(
                .quaternary, in: RoundedRectangle(cornerRadius: 10)
              )
              .dropDestination(for: URL.self) { urls, _ in
                store.insertDropped(urls, into: dock.id)
                return true
              }
            }
          }
        }.padding(.vertical, 8)
      }
      Button("Import dock preset…") { Preset.load(store, nil) }
    }
  }
  func link(_ item: DockItem) -> URL {
    URL(
      string:
        "odock-item://move/\(item.id.uuidString)?profile=\(store.activeProfileID?.uuidString ?? "")"
    )!
  }
}

@MainActor enum Preset {
  static func export(_ dock: DockConfiguration, theme: Bool = false) {
    var output = DockConfiguration(name: "Theme", edge: .bottom)
    if theme { apply(dock, &output) } else { output = dock }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.json]
    panel.nameFieldStringValue = output.name + ".json"
    panel.message =
      theme ? "Save appearance and spacing." : "This file includes paths, links and shortcut names."
    if panel.runModal() == .OK, let url = panel.url {
      do { try JSONEncoder().encode(output).write(to: url, options: .atomic) } catch {
        DockExtras.shared.status = error.localizedDescription
      }
    }
  }
  static func apply(_ a: DockConfiguration, _ b: inout DockConfiguration) {
    b.dockStyle = a.dockStyle
    b.accentName = a.accentName
    b.backgroundOpacity = a.backgroundOpacity
    b.cornerRadius = a.cornerRadius
    b.itemGap = a.itemGap
    b.groupSpacing = a.groupSpacing
    b.liquidGlassUsesSystemAccent = a.liquidGlassUsesSystemAccent
  }
  static func load(_ store: DockStore, _ id: UUID?) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.json]
    panel.message = "Choose a trusted Odock file."
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      var dock = try JSONDecoder().decode(DockConfiguration.self, from: Data(contentsOf: url))
      guard (0...12).contains(dock.gridColumns), (0...12).contains(dock.gridRows),
        (16...160).contains(dock.iconSize), (0...100).contains(dock.itemGap)
      else { throw CocoaError(.fileReadCorruptFile) }
      if let id, let i = store.docks.firstIndex(where: { $0.id == id }) {
        apply(dock, &store.docks[i])
      } else if id == nil {
        dock.id = UUID()
        dock.hotkeyNumber = 0
        dock.automaticSource = nil
        dock.macDock = nil
        dock.enabled = false
        for i in dock.items.indices { dock.items[i].id = UUID() }
        store.docks.append(dock)
        DockExtras.shared.status = "Imported disabled. Review items before enabling."
      }
    } catch { DockExtras.shared.status = error.localizedDescription }
  }
}

struct RecoveryOptions: View {
  @ObservedObject var store: DockStore
  @ObservedObject var extra = DockExtras.shared
  @AppStorage("snapshots") var snapshots = false
  @AppStorage("cloudWrite") var cloud = false
  @AppStorage("cloudSource") var source = ""
  @AppStorage("cloudFolder") var folder = ""
  var body: some View {
    Section("Snapshots") {
      Toggle("Keep up to 30 automatic snapshots", isOn: $snapshots).onChange(of: snapshots) {
        if snapshots { extra.checkpoint(force: true) }
      }
      Button("Save snapshot now") { extra.checkpoint(force: true) }
      ForEach(extra.snapshots, id: \.self) { url in
        HStack {
          Text(url.lastPathComponent).font(.caption.monospaced())
          Spacer()
          Button("Restore") { extra.restore(url) }
        }
      }
    }
    Section("Sync folder") {
      Text(
        "Choose an iCloud Drive folder on each Mac. Publish all profiles, paths and links from one Mac. Other Macs can follow that copy or import it once."
      )
      if !source.isEmpty {
        Text("Following " + source).font(.caption)
        Button("Stop following") { source = "" }
      } else {
        Button("Follow a trusted Mac’s file…") {
          let panel = NSOpenPanel()
          panel.allowedContentTypes = [.json]
          guard panel.runModal() == .OK, let url = panel.url else { return }
          let alert = NSAlert()
          alert.messageText = "Automatically replace profiles from this file?"
          alert.informativeText =
            "Only follow a private file you control. Anyone who can write to it can change shortcuts and links. Publishing stops. A local recovery copy is kept before each import."
          alert.addButton(withTitle: "Follow")
          alert.addButton(withTitle: "Cancel")
          if alert.runModal() == .alertFirstButtonReturn { extra.follow(url) }
        }
      }
      Button("Choose folder…") {
        let p = NSOpenPanel()
        p.canChooseFiles = false
        p.canChooseDirectories = true
        if p.runModal() == .OK, let url = p.url {
          cloud = false
          folder = url.path
          if UserDefaults.standard.string(forKey: "deviceKey") == nil {
            UserDefaults.standard.set(UUID().uuidString, forKey: "deviceKey")
          }
        }
      }
      if !folder.isEmpty {
        Text(folder).font(.caption)
        Toggle("Publish changes", isOn: $cloud).onChange(of: cloud) {
          if cloud {
            source = ""
            extra.checkpoint()
          }
        }
        Button("Import from another Mac…") { store.importBackupPanel() }
      }
    }
  }
}
