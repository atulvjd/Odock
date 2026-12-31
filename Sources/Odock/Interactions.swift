import EventKit
import SwiftUI

struct IconTreatment: ViewModifier {
  let pack: String
  @AppStorage("packHue") var hue = 0.56
  @ViewBuilder func body(content: Content) -> some View {
    switch pack {
    case "Mono": content.saturation(0)
    case "Tint":
      content.saturation(0).colorMultiply(Color(hue: hue, saturation: 0.55, brightness: 1))
    case "Glass":
      content.padding(3).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12)).overlay(
        RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.25)))
    case "Minimal": content.scaleEffect(0.82).saturation(0.25)
    default: content
    }
  }
}

struct DockGesture: ViewModifier {
  var item: DockItem
  @ObservedObject var store: DockStore
  let enabled: Bool
  @AppStorage("swipeAction") var swipe = "Off"
  @AppStorage("pressAction") var press = "Off"
  func perform(_ action: String) {
    switch action {
    case "Palette": store.commands["Palette"]?()
    case "Next profile": store.cycleProfile()
    case "Tools": store.commands["Open Tools"]?()
    case "Reveal":
      if item.target.hasPrefix("/") {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.target)])
      }
    default: break
    }
  }
  @ViewBuilder func body(content: Content) -> some View {
    if enabled && (swipe != "Off" || press != "Off") {
      content.simultaneousGesture(DragGesture(minimumDistance: 32).onEnded { _ in perform(swipe) })
        .simultaneousGesture(
          LongPressGesture(minimumDuration: 0.65).onEnded { _ in perform(press) })
    } else {
      content
    }
  }
}

@MainActor enum FileRoute {
  static func send(_ files: [URL], _ item: DockItem) -> Bool {
    guard !files.isEmpty else { return false }
    if item.kind == .website, let url = URL(string: item.target),
      ["https", "http"].contains(url.scheme)
    {
      DropShelf.shared.add(files)
      NSWorkspace.shared.open(url)
      NSWorkspace.shared.activateFileViewerSelecting(files)
      return true
    }
    if item.kind == .macShortcut {
      let alert = NSAlert()
      alert.messageText = "Run “\(item.target)” with \(files.count) files?"
      alert.addButton(withTitle: "Run Shortcut")
      alert.addButton(withTitle: "Cancel")
      guard alert.runModal() == .alertFirstButtonReturn else { return false }
      let task = Process()
      task.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
      task.arguments = ["run", item.target, "-i"] + files.map(\.path)
      do {
        try task.run()
        return true
      } catch { DockExtras.shared.store?.error = error.localizedDescription }
    }
    return false
  }
}

struct MeetingRow: View {
  let event: EKEvent
  var link: URL? {
    let text = [event.url?.absoluteString, event.location, event.notes].compactMap { $0 }.joined(
      separator: " ")
    let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    return detector?.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap(
      \.url
    ).first { url in
      guard url.scheme == "https", let host = url.host else { return false }
      return [
        "zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com",
        "facetime.apple.com",
      ].contains { host == $0 || host.hasSuffix("." + $0) }
    }
  }
  var body: some View {
    VStack(alignment: .leading) {
      Text(event.title ?? "Event").lineLimit(2)
      Text(event.startDate, style: .date)
      HStack {
        Text(event.startDate, style: .time)
        if event.startDate > Date() && !event.isAllDay { Text(event.startDate, style: .relative) }
        if let link { Link("Join", destination: link).help(link.host ?? "") }
      }
    }.font(.caption2)
  }
}

struct GroupPanel: View {
  let dock: DockConfiguration
  let divider: DockItem
  @ObservedObject var store: DockStore
  private var items: [DockItem] {
    guard let i = dock.items.firstIndex(where: { $0.id == divider.id }) else { return [] }
    return Array(
      dock.items.dropFirst(i + 1).prefix(while: { $0.kind != .separator }).filter {
        $0.kind != .spacer
      })
  }
  var body: some View {
    LazyVGrid(columns: Array(repeating: GridItem(.fixed(70)), count: min(4, max(1, items.count)))) {
      ForEach(items) { item in
        Button {
          if [.widget, .systemControl, .smartFolder].contains(item.kind) {
            store.presentItem?(item)
          } else {
            store.run(item)
          }
        } label: {
          VStack {
            DockIconFace(item: item, dock: dock, hovered: false, scale: 1).frame(
              width: 48, height: 48)
            Text(item.name).font(.caption).lineLimit(1)
          }
        }.buttonStyle(.plain)
      }
    }.padding()
  }
}

struct PaletteItem: View {
  let item: DockItem
  var body: some View {
    switch item.kind {
    case .smartFolder: SmartFolderBrowser(item: item)
    case .systemControl:
      if item.target == "wifi" {
        WiFiPanel()
      } else {
        SystemControlPanel(kind: SystemControlKind(rawValue: item.target) ?? .controls)
      }
    default:
      WidgetStackTile(item: item, size: 48, dimensions: CGSize(width: 350, height: 254)).padding()
    }
  }
}

struct FilePreview: ViewModifier {
  let path: String
  func body(content: Content) -> some View {
    content.onHover { inside in
      if inside {
        DockExtras.shared.hoveredFile = path
      } else if DockExtras.shared.hoveredFile == path {
        DockExtras.shared.hoveredFile = nil
      }
    }.onDisappear {
      if DockExtras.shared.hoveredFile == path { DockExtras.shared.hoveredFile = nil }
    }.contextMenu { Button("Quick Look") { DockExtras.preview(path) } }
  }
}
