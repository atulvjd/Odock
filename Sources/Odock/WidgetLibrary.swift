import SwiftUI
import AppKit
import EventKit

@MainActor final class AgendaStore: ObservableObject {
    static let shared = AgendaStore()
    let events = EKEventStore()
    @Published var appointments: [EKEvent] = []
    @Published var tasks: [EKReminder] = []
    @Published var message = "Connect to show your data"
    func connect(reminders: Bool) {
        Task {
            do {
                let granted = try await (reminders ? events.requestFullAccessToReminders() : events.requestFullAccessToEvents())
                guard granted else { message = "Access denied. Enable access in System Settings."; return }
                message = ""
                refresh()
            } catch { message = error.localizedDescription }
        }
    }
    private var eventIntervals: [DateInterval] = []
    private var nextContextRefresh = Date.distantPast

    func inCalendarEvent(at now: Date) -> Bool {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            nextContextRefresh = .distantPast
            return false
        }
        if now >= nextContextRefresh {
            let predicate = events.predicateForEvents(
                withStart: now.addingTimeInterval(-86400),
                end: now.addingTimeInterval(86400), calendars: nil
            )
            eventIntervals = events.events(matching: predicate).compactMap { event in
                guard !event.isAllDay, event.status != .canceled, event.endDate > event.startDate else { return nil }
                return DateInterval(start: event.startDate, end: event.endDate)
            }
            nextContextRefresh = now.addingTimeInterval(30)
        }
        return DockContext.isDuringEvent(now, intervals: eventIntervals)
    }

    func refresh() {
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess {
            let predicate = events.predicateForEvents(withStart: Date(), end: Date().addingTimeInterval(7 * 86400), calendars: nil)
            appointments = events.events(matching: predicate).sorted { $0.startDate < $1.startDate }
        }
        if EKEventStore.authorizationStatus(for: .reminder) == .fullAccess {
            events.fetchReminders(matching: events.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)) { values in
                Task { @MainActor in self.tasks = (values ?? []).sorted { ($0.dueDateComponents?.date ?? .distantFuture) < ($1.dueDateComponents?.date ?? .distantFuture) } }
            }
        }
    }
    func complete(_ task: EKReminder) {
        task.isCompleted = true
        do { try events.save(task, commit: true); refresh() }
        catch { task.isCompleted = false; message = error.localizedDescription }
    }
}

@MainActor final class DropShelf: ObservableObject {
    static let shared = DropShelf()
    @Published var files: [URL] = []
    func add(_ urls: [URL]) {
        for url in urls where url.isFileURL && FileManager.default.fileExists(atPath: url.path) && !files.contains(url) { files.append(url) }
    }
}

struct ShelfDragSource: NSViewRepresentable {
    var urls: [URL]
    func makeNSView(context: Context) -> Source { Source() }
    func updateNSView(_ view: Source, context: Context) { view.urls = urls }
    final class Source: NSView, NSDraggingSource {
        var urls: [URL] = []
        override func mouseDown(with event: NSEvent) { }
        override func mouseDragged(with event: NSEvent) {
            let items = urls.map { url -> NSDraggingItem in
                let item = NSDraggingItem(pasteboardWriter: url as NSURL)
                item.setDraggingFrame(NSRect(x: 0, y: 0, width: 40, height: 40), contents: NSWorkspace.shared.icon(forFile: url.path))
                return item
            }
            if !items.isEmpty { beginDraggingSession(with: items, event: event, source: self) }
        }
        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }
    }
}

struct UtilityWidget: View {
    let kind: String
    let dimensions: CGSize
    @ObservedObject private var agenda = AgendaStore.shared
    @ObservedObject private var shelf = DropShelf.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(kind == "dropShelf" ? "DROP SHELF" : kind == "reminders" ? "REMINDERS" : "NEXT 7 DAYS").font(.caption.bold())
            if kind == "dropShelf" {
                Text("\(shelf.files.count) files · Drop files here").font(.caption2)
                ScrollView {
                    ForEach(shelf.files, id: \.self) { url in
                        HStack {
                            Text(url.lastPathComponent).lineLimit(1).font(.caption2).onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
                            Button { shelf.files.removeAll { $0 == url } } label: { Image(systemName: "xmark") }
                        }
                    }
                }
                Text("Drag all files").font(.caption).frame(maxWidth: .infinity).padding(5).background(.purple.opacity(0.3)).overlay { ShelfDragSource(urls: shelf.files) }
                Button("Clear shelf") { shelf.files = [] }.font(.caption2)
            } else {
                let reminders = kind == "reminders"
                Button("Connect / Refresh") { agenda.connect(reminders: reminders) }.font(.caption2)
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if reminders {
                            ForEach(agenda.tasks, id: \.calendarItemIdentifier) { task in
                                Button { agenda.complete(task) } label: { Label(task.title ?? "Reminder", systemImage: "circle").font(.caption2) }.buttonStyle(.plain)
                            }
                            if agenda.tasks.isEmpty { Text("No tasks loaded").font(.caption2) }
                        } else {
                            ForEach(agenda.appointments, id: \.eventIdentifier) { event in
                                VStack(alignment: .leading) { Text(event.title ?? "Event"); Text(event.startDate, style: .date); Text(event.startDate, style: .time).foregroundStyle(.secondary) }.font(.caption2)
                            }
                            if agenda.appointments.isEmpty { Text("No upcoming events loaded").font(.caption2) }
                        }
                        Text(agenda.message).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }.padding(10).frame(width: dimensions.width, height: dimensions.height).background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 13))
        .dropDestination(for: URL.self) { urls, _ in guard kind == "dropShelf" else { return false }; shelf.add(urls); return true }
        .onAppear { agenda.refresh() }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in if kind != "dropShelf" { agenda.refresh() } }
    }
}

struct WidgetGallery: View {
    var add: (DockItem) -> Void
    @Environment(\.dismiss) private var dismiss
    @ViewState private var previewID = UUID()
    @ViewState private var selected = DockWidget.clock
    @ViewState private var width = 3
    @ViewState private var height = 2
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                StudioIcon(symbol: "rectangle.split.2x2", selected: true, size: 38)
                Text("Widget gallery").font(.title2.weight(.semibold))
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(StudioButtonStyle()).keyboardShortcut(.cancelAction)
            }.padding(18).background(DockTheme.sidebar)
            Divider()
            HStack(spacing: 0) {
                List(DockWidget.allCases, selection: $selected) { widget in
                    Text(widget.title).padding(.vertical, 4).tag(widget)
                }
                .scrollContentBackground(.hidden)
                .background(DockTheme.sidebar)
                .frame(width: 194)
                Divider()
                VStack(alignment: .leading, spacing: 14) {
                    Text(selected.title).font(.title2.bold())
                    WidgetTile(item: item, size: 44, tileSize: CGSize(width: width * 56 - 8, height: height * 56 - 8))
                        .allowsHitTesting(false)
                        .frame(maxWidth: .infinity, minHeight: 218)
                        .modifier(StudioCard(padding: 8))
                    Picker("Width", selection: $width) { Text("Compact").tag(2); Text("Medium").tag(3); Text("Wide").tag(4) }
                    Picker("Height", selection: $height) { Text("Short").tag(1); Text("Standard").tag(2); Text("Tall").tag(3); Text("Large").tag(4) }
                    Spacer(minLength: 0)
                    Button("Add widget") { add(item); dismiss() }.buttonStyle(StudioButtonStyle(emphasized: true))
                }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.frame(width: 600, height: 536).background(DockTheme.canvas)
    }
    private var item: DockItem { DockItem(id: previewID, name: selected.title, kind: .widget, target: selected.rawValue, columnSpan: width, rowSpan: height) }
}

extension DockStore {
    func addPreset(_ name: String) {
        let targets: [String]
        switch name {
        case "Coding": targets = ["focusTimer", "systemLoad", "notes"]
        case "Study": targets = ["focusTimer", "reminders", "monthCalendar"]
        case "Media": targets = ["spotify", "dropShelf", "battery"]
        default: targets = ["clock", "events", "reminders", "dropShelf"]
        }
        var dock = DockConfiguration(name: name, edge: .top)
        dock.gridColumns = 6
        dock.items = targets.map { DockItem(name: DockWidget(rawValue: $0)?.title ?? $0, kind: .widget, target: $0, columnSpan: 3, rowSpan: 3) }
        docks.append(dock)
        selectedID = dock.id
    }
}
