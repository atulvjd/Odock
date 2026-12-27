import SwiftUI
import AppKit

/// The preview lives outside the saved profile until the user chooses Add or Apply.
struct MacDockStudio: View {
    @ObservedObject var store: DockStore
    var existing: DockConfiguration?
    var onDone: () -> Void
    @ObservedObject private var running = RunningApplications.shared
    @ViewState private var snapshot: MacDockSnapshot?
    @ViewState private var link: MacDockLink
    @ViewState private var live = true
    @ViewState private var loaded = false
    @ViewState private var reading = false
    @ViewState private var confirmRemoval = false
    @ViewState private var readFailed = false

    init(store: DockStore, existing: DockConfiguration? = nil, onDone: @escaping () -> Void) {
        self.store = store
        self.existing = existing
        self.onDone = onDone
        _link = ViewState(initialValue: existing?.macDock ?? MacDockLink())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                StudioIcon(symbol: "dock.rectangle", selected: true, size: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text(existing?.name ?? "Match my Mac Dock").font(.title2.weight(.semibold))
                    Text(existing == nil ? "Add a separate dock. Your Apple Dock and existing docks stay untouched." :
                            (existing?.enabled == false ? "Mirror disabled" : "Live mirror · " + store.macDockStatus))
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button { read(); if existing != nil { store.refreshMacDock() } } label: {
                    Image(systemName: "arrow.clockwise")
                }.buttonStyle(StudioButtonStyle()).help("Read Mac Dock again").accessibilityLabel("Refresh Mac Dock")
                if let existing {
                    Toggle("Enabled", isOn: Binding(get: { existing.enabled }, set: { enabled in
                        if let i = store.docks.firstIndex(where: { $0.id == existing.id }) {
                            store.docks[i].enabled = enabled
                        }
                    })).toggleStyle(.switch).controlSize(.small)
                }
            }
            if let snapshot {
                let draft = snapshot.configuration(link, updating: existing)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        MacDockRibbon(dock: draft.includingOpenApps(running.dockItems))
                        if existing == nil {
                            Picker("Mode", selection: $live) {
                                Text("Live mirror").tag(true)
                                Text("Editable copy").tag(false)
                            }.labelsHidden().pickerStyle(.segmented)
                            .onChange(of: live) { _, isLive in if !isLive { link.hiddenApps.removeAll() } }
                        }
                        Text(live ? "Follows your Mac’s item order, size, magnification, auto-hide and running indicators. Checks every 15 seconds." :
                                "Copy the current layout once. Rearrange items, add widgets and customize it independently.")
                            .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Position").fontWeight(.medium)
                                Spacer()
                                Picker("Screen edge", selection: $link.edgeOverride) {
                                    Text("Follow Mac (\(snapshot.edge.title))").tag(Edge?.none)
                                    Divider()
                                    ForEach(Edge.allCases) { edge in Text(edge.title).tag(Optional(edge)) }
                                }.labelsHidden().fixedSize()
                                Toggle("All displays", isOn: $link.allDisplays)
                            }
                            if draft.edge == snapshot.edge && snapshot.hides {
                                Toggle("Leave room for Apple’s Dock when it appears", isOn: $link.leaveRoom)
                            }
                            Divider()
                            HStack {
                                Toggle("Open apps", isOn: $link.includeRunning).frame(maxWidth: .infinity, alignment: .leading)
                                Toggle("Mac recents", isOn: $link.includeRecents).frame(maxWidth: .infinity, alignment: .leading)
                                    .help("Recent items appear when Show suggested and recent apps is enabled in macOS.")
                            }
                            HStack {
                                Toggle("Files, folders and links", isOn: $link.includeOthers).frame(maxWidth: .infinity, alignment: .leading)
                                Toggle("Trash", isOn: $link.includeTrash).frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if live {
                                Divider()
                                HStack {
                                    Text("Hide apps in Odock only").font(.callout)
                                    Spacer()
                                    if !link.hiddenApps.isEmpty {
                                        Button("Show all") { link.hiddenApps.removeAll() }.buttonStyle(.borderless)
                                    }
                                    appFilter(snapshot)
                                }
                            }
                        }.toggleStyle(.switch).controlSize(.small).modifier(StudioCard(padding: 14))
                        if !snapshot.skipped.isEmpty {
                            Label("Skipped unavailable items · " + snapshot.skipped.joined(separator: ", "), systemImage: "exclamationmark.circle")
                                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                        if readFailed {
                            Text("Couldn’t refresh the preview. Your last layout is safe.").foregroundStyle(.orange)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            } else if loaded {
                ContentUnavailableView {
                    Label("Mac Dock unavailable", systemImage: "dock.rectangle")
                } description: {
                    Text("Odock couldn’t read your Dock preferences. Your saved docks haven’t changed.")
                } actions: {
                    Button("Try again", action: read)
                }
            } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            Divider()
            HStack {
                if let existing {
                    Button("Remove mirror", role: .destructive) { confirmRemoval = true }.buttonStyle(.plain).foregroundStyle(.red)
                    Spacer()
                    Button("Stop syncing & keep items") {
                        guard let i = store.docks.firstIndex(where: { $0.id == existing.id }) else { return }
                        store.docks[i].macDock = nil
                        onDone()
                    }.buttonStyle(StudioButtonStyle())
                } else {
                    Button("Cancel", action: onDone).buttonStyle(StudioButtonStyle()).keyboardShortcut(.cancelAction)
                    Spacer()
                }
                Button(existing != nil ? "Apply changes" : live ? "Add mirror" : "Add copy") { save() }
                    .buttonStyle(StudioButtonStyle(emphasized: true))
                    .disabled(snapshot == nil || readFailed || existing?.macDock == link)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .background(DockTheme.canvas)
        .onAppear(perform: read)
        .onChange(of: existing?.macDock) { _, value in if let value { link = value } }
        .onChange(of: existing?.items) { _, _ in if existing != nil { read() } }
        .onChange(of: existing?.iconSize) { _, _ in if existing != nil { read() } }
        .onChange(of: store.macDockStatus) { _, _ in if existing != nil { read() } }
        .confirmationDialog("Remove this Odock mirror? Your Apple Dock stays unchanged.", isPresented: $confirmRemoval) {
            Button("Remove mirror", role: .destructive) {
                if let existing { store.removeDock(existing.id) }
                onDone()
            }
        }
    }

    private func appFilter(_ snapshot: MacDockSnapshot) -> some View {
        var seen = Set<String>()
        let candidates = snapshot.apps + snapshot.recents + running.dockItems
        let paths = candidates.filter { $0.kind == .application }
            .map { URL(fileURLWithPath: $0.target).resolvingSymlinksInPath().path }
            .filter { seen.insert($0).inserted }
        let hidden = link.hiddenApps
        let options = Array(paths.dropFirst()) + hidden.subtracting(paths).sorted()
        return Menu(hidden.isEmpty ? "Choose apps…" : "\(hidden.count) hidden") {
            ForEach(options, id: \.self) { path in
                let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
                Button {
                    if !link.hiddenApps.insert(path).inserted { link.hiddenApps.remove(path) }
                } label: {
                    Label(name, systemImage: hidden.contains(path) ? "eye.slash" : "eye")
                }
            }
        }.fixedSize()
    }

    private func read() {
        guard !reading else { return }
        reading = true
        Task {
            if let result = await MacDockSnapshot.load() { snapshot = result; readFailed = false }
            else { readFailed = true }
            loaded = true
            reading = false
        }
    }

    private func save() {
        guard let snapshot else { return }
        if let existing {
            guard let index = store.docks.firstIndex(where: { $0.id == existing.id }) else { return }
            store.docks[index] = snapshot.configuration(link, updating: store.docks[index])
        } else {
            var dock = snapshot.configuration(link)
            if !live { dock.macDock = nil; dock.name = "Mac Dock copy" }
            let base = dock.name
            var suffix = 2
            while store.docks.contains(where: { $0.name == dock.name }) {
                dock.name = "\(base) \(suffix)"
                suffix += 1
            }
            store.arranging = false
            store.docks.append(dock)
            store.selectedID = dock.id
        }
        onDone()
    }
}

private struct MacDockRibbon: View {
    let dock: DockConfiguration
    @ViewState private var hovered: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Label("\(dock.edge.title) edge", systemImage: dock.edge.symbol)
                Spacer()
                Text("\(Int(dock.iconSize)) pt · " + dock.magnification.formatted(.number.precision(.fractionLength(2))) + "× · " + (dock.automaticallyHides ? "Auto-hide" : "Always visible"))
                    .monospacedDigit()
            }.font(.caption.weight(.medium))
            GeometryReader { geometry in
                let size = max(1, min(48, (geometry.size.width - 20) / CGFloat(max(1, dock.items.count)) - 2))
                HStack(spacing: 2) {
                    ForEach(dock.items) { item in
                        if item.isPlainDivider {
                            Capsule().fill(.white.opacity(0.4)).frame(width: 1, height: size).frame(width: size * 0.5)
                        } else if item.kind == .spacer {
                            Color.clear.frame(width: size, height: size)
                        } else {
                            ItemIcon(item: item, size: size)
                                .scaleEffect(hovered == item.id && !reduceMotion ? dock.magnification : 1, anchor: .bottom)
                                .zIndex(hovered == item.id ? 1 : 0)
                                .onHover { inside in
                                    if inside { hovered = item.id } else if hovered == item.id { hovered = nil }
                                }
                                .accessibilityLabel(item.name)
                        }
                    }
                }
                .padding(9)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.24)))
                .animation(reduceMotion ? nil : .smooth(duration: 0.16), value: hovered)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }.frame(height: 62)
            Text(dock.items.first(where: { $0.id == hovered })?.name ?? "Preview · \(dock.items.filter { $0.kind == .application }.count) apps")
                .font(.callout.weight(.medium)).lineLimit(1)
        }.padding(14)
        .background(LinearGradient(colors: [Color(red: 0.13, green: 0.25, blue: 0.32), Color(red: 0.19, green: 0.18, blue: 0.35), Color(red: 0.10, green: 0.14, blue: 0.21)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.09)))
    }
}
