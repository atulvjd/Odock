import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: DockStore
    var openSearch: () -> Void = {}
    @ObservedObject private var login = LoginController.shared
    @AppStorage("privateIcons") private var privateIcons=false
    @ViewState private var editingItem: DockItem? = nil
    @ViewState private var confirmDelete = false
    @ViewState private var gallery = false
    @ViewState private var library = false
    @ViewState private var showingUpdates = false
    @ViewState private var section = "Items"
    @ViewState private var showingMacDock = false
    @ViewState private var showingGeneral = false
    @AppStorage("StudioGridMode") private var gridMode = true
    @ViewState private var itemQuery = ""
    @ViewState private var drafts: [UUID: DockConfiguration] = [:]
    @ViewState private var screens = NSScreen.screens
    @ViewState private var previewDisplayID: String?

    private var selectedIndex: Int? { store.docks.firstIndex { $0.id == store.selectedID } }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(DockTheme.border).frame(width: 1)
            if store.safeMode || store.layoutLocked {
                ContentUnavailableView {
                    Label(store.safeMode ? "Safe mode" : "Layout locked",systemImage:"lock.shield")
                } description: {
                    Text(store.safeMode ? "Use Protection to check your saved layout or recover a working copy." : "Your docks are protected from edits. Automatic suggestions can still refresh.")
                } actions: {
                    Button("Open Protection") {
                        UserDefaults.standard.set("Protection",forKey:"ToolsSection")
                        store.commands["Open Tools"]?()
                    }.buttonStyle(.borderedProminent)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            } else if let index = selectedIndex {
                if store.docks[index].isMirror {
                    MacDockStudio(store: store, existing: store.docks[index]) { section = "Items" }
                        .id(store.docks[index].id)
                } else {
                    dockDetail(index)
                }
            } else {
                ContentUnavailableView {
                    Label("Create your first dock", systemImage: "rectangle.3.group")
                } description: {
                    Text("Choose a screen edge and add the things you use most.")
                } actions: {
                    Button("New dock") { store.addDock() }.buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DockTheme.canvas)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard !store.safeMode,!store.layoutLocked,let id = store.selectedID else { return false }
            store.insertDropped(urls, into: id)
            return !urls.isEmpty
        }
        .onReceive(store.$requestedItem.compactMap { $0 }) { item in
            section = "Items"
            editingItem = item
            DispatchQueue.main.async { store.requestedItem = nil }
        }
        .onDisappear { store.arranging = false }
        .onChange(of: store.activeProfileID) { _, _ in
            drafts.removeAll()
            showingMacDock = false
            gallery = false
            library = false
            editingItem = nil
        }
        .onChange(of: store.selectedID) { _, _ in
            itemQuery = ""
            if let i = selectedIndex, store.docks[i].isMirror { store.arranging = false }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            screens = NSScreen.screens
        }
        .tint(DockTheme.accent)
        .preferredColorScheme(.dark)
        .frame(minWidth: 900, minHeight: 680)
        .sheet(isPresented: $showingMacDock) {
            MacDockStudio(store: store) { showingMacDock = false; section = "Items" }
                .frame(width: 660, height: min(630, (NSScreen.main?.visibleFrame.height ?? 800) - 75))
        }
        .sheet(isPresented: $library) {
            if let id = store.selectedID { DockLibraryView(store: store, dockID: id) }
        }
        .sheet(isPresented: $gallery) {
            WidgetGallery { item in
                guard let index = selectedIndex, !store.docks[index].isMirror else { return }
                store.docks[index].items.append(item)
            }
        }
        .sheet(item: $editingItem) { item in
            ItemEditor(item: item) { updated in
                guard let index = selectedIndex, !store.docks[index].isMirror else { return }
                if let existing = store.docks[index].items.firstIndex(where: { $0.id == updated.id }) {
                    store.docks[index].items[existing] = updated
                } else { store.docks[index].items.append(updated) }
            }
        }
        .sheet(isPresented: $showingGeneral) {
            ScrollView { VStack(alignment: .leading, spacing: 15) {
                HStack(spacing: 10) {
                    StudioIcon(symbol: "gearshape", selected: true, size: 38)
                    Text("App settings").font(.title2.weight(.semibold))
                    Spacer()
                    Button("Done") { showingGeneral = false }.buttonStyle(StudioButtonStyle())
                }
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Hide docks in fullscreen apps", isOn: $store.hideFullscreen)
                    Toggle("Presentation mode", isOn: $store.presentationMode)
                    Text("⌃⌥⌘H toggles presentation mode. ⌃⌥⌘P switches profiles.")
                        .font(.caption).foregroundStyle(.secondary)
                }.modifier(StudioCard())
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Use local placeholders instead of requesting website icons",isOn:$privateIcons)
                    Toggle("Launch at login", isOn: Binding(get: { login.enabled }, set: { login.setEnabled($0) }))
                    if let message = login.message {
                        Text(message).font(.caption)
                        Button("Login Items settings") { login.openSettings() }
                    }
                }.modifier(StudioCard())
                Button("Open Odock Tools…") { store.commands["Open Tools"]?() }
                WorkspaceOptions(store: store)
            }
            .toggleStyle(.switch)
            .padding(20)
            .frame(width: 500) }.frame(width: 510, height: 565)
            .background(DockTheme.canvas)
            .onAppear { login.refresh() }
        }
        .sheet(isPresented: $showingUpdates) {
            VStack {
                UpdatesPanel()
                Button("Done") { showingUpdates = false }.padding(.bottom, 20)
            }
        }
        .alert("Odock", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
        } message: { Text(store.error ?? "") }
        .confirmationDialog("Delete this dock and its items?", isPresented: $confirmDelete) {
            Button("Delete dock", role: .destructive) {
                if let id = store.selectedID { store.removeDock(id) }
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                Image(systemName: "square.stack.3d.up.fill").accessibilityHidden(true)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white).frame(width: 32, height: 32)
                    .background(LinearGradient(colors: [.cyan, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(0.22)))
                Text("Odock").font(.system(size: 19, weight: .semibold))
                Spacer(minLength: 0)
            }
            .padding(.bottom, 23)

            Picker("Profile", selection: Binding(
                get: { store.activeProfileID },
                set: { if let id = $0 { store.switchProfile(id) } }
            )) {
                ForEach(store.profiles) { profile in Text(profile.name).tag(Optional(profile.id)) }
            }
            .disabled(store.layoutLocked || store.safeMode)
            .padding(.bottom, 22)

            HStack {
                Text("Docks").font(.callout.weight(.medium)).foregroundStyle(.secondary)
                Spacer()
                Menu {
                    Button("New empty dock") { store.addDock() }
                    Button("Match my Mac Dock…") { showingMacDock = true }
                    Divider()
                    ForEach(["Coding", "Study", "Media", "Everyday"], id: \.self) { name in
                        Button(name) { store.addPreset(name) }
                    }
                } label: { Image(systemName: "plus").frame(width: 20, height: 20) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Add a dock").disabled(store.layoutLocked || store.safeMode)
            }
            .padding(.bottom, 9)

            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(store.docks) { dock in
                        Button { store.selectedID = dock.id } label: {
                            HStack(spacing: 9) {
                                Image(systemName: dock.isMirror ? "link" : dock.edge.symbol)
                                    .font(.system(size: 15))
                                    .foregroundStyle(dock.id == store.selectedID ? DockTheme.accent : Color.secondary)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(dock.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                    Text(dock.enabled ? "\(dock.items.count) items · \(dock.edge.title)" : "Disabled")
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 9).padding(.vertical, 11)
                            .background(dock.id == store.selectedID ? DockTheme.accent.opacity(0.13) : .clear,
                                        in: RoundedRectangle(cornerRadius: 9))
                            .modifier(StudioRowHighlight())
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .dropDestination(for: URL.self) { urls, _ in
                            store.insertDropped(urls, into: dock.id)
                            return !urls.isEmpty
                        }
                        .contextMenu {
                            Button(dock.enabled ? "Disable dock" : "Enable dock") {
                                if let i = store.docks.firstIndex(where: { $0.id == dock.id }) { store.docks[i].enabled.toggle() }
                            }
                            Button("Duplicate dock") {
                                var copy = dock
                                copy.id = UUID()
                                copy.macDock = nil
                                copy.name += " copy"
                                copy.hotkeyNumber = 0
                                copy.enabled = false
                                for i in copy.items.indices { copy.items[i].id = UUID() }
                                store.docks.append(copy)
                                store.selectedID = copy.id
                            }
                        }
                        .disabled(store.layoutLocked || store.safeMode)
                        .accessibilityAddTraits(dock.id == store.selectedID ? [.isSelected] : [])
                    }
                }
            }
            .scrollIndicators(.hidden)

            Divider().padding(.vertical, 13)
            Button { showingMacDock = true } label: {
                Label("Match my Mac Dock", systemImage: "dock.rectangle")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.borderless).padding(.bottom, 14)
            Button {store.commands["Open Tools"]?()} label: {
                Label("Odock Tools",systemImage:"slider.horizontal.3").frame(maxWidth:.infinity,alignment:.leading)
            }.buttonStyle(.borderless).padding(.bottom,12)
            Button { showingGeneral = true } label: {
                Label("App settings", systemImage: "gearshape").frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.borderless).padding(.bottom, 12)
            HStack {
                Button { store.undoLayout() } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(store.undoStack.isEmpty || store.layoutLocked).keyboardShortcut("z", modifiers: .command)
                    .help("Undo layout change").accessibilityLabel("Undo layout change")
                Button { store.redoLayout() } label: { Image(systemName: "arrow.uturn.forward") }
                    .disabled(store.redoStack.isEmpty || store.layoutLocked).keyboardShortcut("z", modifiers: [.command, .shift])
                    .help("Redo layout change").accessibilityLabel("Redo layout change")
                Spacer()
                Menu {
                    Button("Updates") { showingUpdates = true }
                    Divider()
                    Button("Export backup…") { store.exportBackupPanel() }
                    Button("Import backup…") { store.importBackupPanel() }
                } label: { Image(systemName: "ellipsis.circle") }
                .menuIndicator(.hidden).fixedSize().help("Updates and backups").accessibilityLabel("Updates and backups")
            }.buttonStyle(.borderless)
        }
        .padding(18)
        .frame(width: 214)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(DockTheme.sidebar)
    }

    private let sections = [
        ("Items", "square.grid.2x2"), ("Layout", "rectangle.split.3x1"),
        ("Appearance", "paintbrush"), ("Behavior", "slider.horizontal.3")
    ]

    private func dockDetail(_ index: Int) -> some View {
        let dock = store.docks[index]
        let config = editableConfiguration(for: dock.id)
        let previewDock = config.wrappedValue
        let displays = eligibleDisplays(for: previewDock)
        let display = displays.first { $0.id == previewDisplayID } ?? displays.first
        let query = itemQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let visibleItems = dock.items.enumerated().filter { _, item in
            query.isEmpty || [item.name, item.kind.title, item.target].contains { $0.localizedCaseInsensitiveContains(query) }
        }
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 13) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(dock.name).font(.system(size: 24, weight: .semibold)).lineLimit(1)
                        Text("\(dock.items.count) items · \(dock.edge.title) edge · \(dock.screenIndex == -1 ? "All displays" : "Selected display")")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button(action: openSearch) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                            Text("Search")
                            Text("⌘K").foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(StudioButtonStyle())
                    .keyboardShortcut("k", modifiers: .command).help("Search all docks (⌘K)")
                    Toggle("Enabled", isOn: $store.docks[index].enabled).toggleStyle(.switch).fixedSize()
                }

                HStack(spacing: 20) {
                    ForEach(sections, id: \.0) { name, symbol in
                        Button { section = name } label: {
                            Label(name, systemImage: symbol)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(section == name ? Color.primary : Color.secondary)
                                .padding(.vertical, 12)
                                .overlay(alignment: .bottom) {
                                    if section == name { Capsule().fill(DockTheme.accent).frame(height: 2) }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(section == name ? [.isSelected] : [])
                    }
                    Spacer(minLength: 0)
                    if section == "Items" { Toggle("Arrange", isOn: $store.arranging).toggleStyle(.switch).fixedSize() }
                }
            }
            .controlSize(.small)
            .padding(.horizontal, 26).padding(.top, 24)
            .background(DockTheme.canvas)
            Rectangle().fill(DockTheme.border).frame(height: 1)
            if drafts[dock.id] != nil {
                HStack(spacing: 10) {
                    Text("Previewing changes").font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    Spacer()
                    Button("Discard") { drafts.removeValue(forKey: dock.id) }.buttonStyle(StudioButtonStyle())
                    Button("Apply to dock") { applyDraft(for: dock.id) }.buttonStyle(StudioButtonStyle(emphasized: true))
                }
                .padding(.horizontal, 24).padding(.vertical, 8)
                Divider()
            }
            GeometryReader { space in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if section != "Items" {
                            if space.size.width >= 668 {
                                HStack(alignment: .top, spacing: 14) {
                                    arrangementInspector(config)
                                        .frame(maxWidth: .infinity, alignment: .topLeading)
                                    ModernDockPreview(dock: previewDock.onDisplay(display?.id), displaySize: display?.size)
                                        .frame(width: min(260, space.size.width * 0.31))
                                }
                            } else {
                                VStack(spacing: 14) {
                                    ModernDockPreview(dock: previewDock.onDisplay(display?.id), displaySize: display?.size)
                                    arrangementInspector(config)
                                }
                            }
                        }
                        if section == "Items" {

                        VStack(alignment: .leading, spacing: 12) {
                            if let source = dock.automaticSource {
                                AutomaticDockStatus(store: store, dock: dock, source: source)
                            }
                            HStack(spacing: 14) {
                                if !dock.items.isEmpty {
                                    HStack(spacing: 8) {
                                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                                        TextField("Filter items", text: $itemQuery).textFieldStyle(.plain)
                                        if !itemQuery.isEmpty {
                                            Button { itemQuery = "" } label: { Image(systemName: "xmark.circle.fill") }
                                                .buttonStyle(.plain).accessibilityLabel("Clear item search")
                                        }
                                    }
                                    .padding(.horizontal, 11).frame(height: 32)
                                    .background(DockTheme.panel, in: RoundedRectangle(cornerRadius: 9))
                                }
                                Picker("View", selection: $gridMode) {
                                    Image(systemName: "square.grid.2x2").tag(true).accessibilityLabel("Grid")
                                    Image(systemName: "list.bullet").tag(false).accessibilityLabel("List")
                                }.labelsHidden().pickerStyle(.segmented).frame(width: 76)
                                Button { gallery = true } label: { Label("Widgets", systemImage: "square.grid.2x2") }
                                    .buttonStyle(StudioButtonStyle())
                                Menu {
                                    Button("Apps, files or folders…") {
                                        let panel = NSOpenPanel()
                                        panel.canChooseFiles = true
                                        panel.canChooseDirectories = true
                                        panel.allowsMultipleSelection = true
                                        if panel.runModal() == .OK { store.insertDropped(panel.urls, into: dock.id) }
                                    }
                                    Button("Project workspace…") { editingItem = DockItem(name: "", kind: .launchGroup, target: "") }
                                    Button("Website…") { editingItem = DockItem(name: "", kind: .website, target: "") }
                                    Button("Separator") { store.docks[index].items.append(DockItem(name: "", kind: .separator, target: "")) }
                                    Divider()
                                    Button("Browse library…") { library = true }
                                    Button("New item…") { editingItem = DockItem(name: "", kind: .application, target: "") }
                                    Button("Widget gallery…") { gallery = true }
                                    Divider()
                                    Menu("Automatic items") {
                                        ForEach(AutomaticSource.allCases, id: \.self) { source in
                                            Button(source.title) { setSource(source, for: dock.id) }
                                                .disabled(dock.automaticSource == source)
                                        }
                                        if dock.automaticSource != nil {
                                            Button("Turn off and keep items") { setSource(nil, for: dock.id) }
                                        }
                                    }
                                } label: { Label("Add item", systemImage: "plus") }
                                .menuStyle(.borderlessButton).menuIndicator(.hidden)
                                .padding(.horizontal, 12).frame(height: 32)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 9).fill(DockTheme.accent)
                                        .overlay {
                                            Label("Add item", systemImage: "plus")
                                                .font(.system(size: 12, weight: .semibold)).foregroundStyle(.black)
                                        }
                                        .allowsHitTesting(false).accessibilityHidden(true)
                                }
                                .fixedSize()
                            }
                            if dock.items.isEmpty {
                                VStack(spacing: 8) {
                                    Image(systemName: "square.dashed").font(.largeTitle).foregroundStyle(.tertiary)
                                    Text("Start with something you open every day.").foregroundStyle(.secondary)
                                }.frame(maxWidth: .infinity).padding(28)
                            } else if visibleItems.isEmpty {
                                Text("No matching items").foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity).padding(24)
                            } else {
                                LazyVGrid(columns: itemColumns(width: space.size.width, count: dock.items.count), spacing: gridMode ? 12 : 1) {
                                    ForEach(visibleItems, id: \.element.id) { _, item in
                                        StudioItemCell(store: store, dockID: dock.id, item: item, grid: gridMode) {
                                            editingItem = item
                                        }
                                    }
                                }
                                .padding(gridMode ? 0 : 6)
                                .background(gridMode ? Color.clear : DockTheme.panel, in: RoundedRectangle(cornerRadius: 16))
                                Text("Drag to reorder or move to another dock. Click an item to edit.")
                                    .font(.callout).foregroundStyle(.secondary).padding(.top, 3)
                            }
                        }
                        }
                    }.padding(.horizontal, 24).padding(.vertical, 20)
                }.id(section)
            }
        }
        .onChange(of: dock.id) { _, _ in itemQuery = "" }
        .background(DockTheme.canvas)
    }

    private func itemColumns(width: CGFloat, count: Int) -> [GridItem] {
        guard gridMode else { return [GridItem(.flexible())] }
        let capacity = max(4, Int((width - 36) / 146))
        let rows = max(1, (count + capacity - 1) / capacity)
        let columns = max(4, min(capacity, (count + rows - 1) / rows))
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: columns)
    }

    @ViewBuilder private func arrangementInspector(_ config: Binding<DockConfiguration>) -> some View {
        if section == "Layout" { layoutControls(config) }
        else if section == "Appearance" { appearanceControls(config) }
        else { motionControls(config) }
    }

    private func editableConfiguration(for id: UUID) -> Binding<DockConfiguration> {
        let fallback = store.docks.first { $0.id == id } ?? DockConfiguration(name: "", edge: .left)
        return Binding {
            let live = store.docks.first { $0.id == id } ?? fallback
            var draft = drafts[id] ?? withEdgeSettings(live)
            draft.items = live.items
            draft.enabled = live.enabled
            return draft
        } set: { draft in
            drafts[id] = draft
        }
    }

    private func withEdgeSettings(_ source: DockConfiguration) -> DockConfiguration {
        var dock = source
        let group = store.docks.first { $0.id != dock.id && $0.edge == dock.edge && $0.autoArrange }
        dock.autoArrange = dock.autoArrange || group != nil
        dock.edgeGap = group?.edgeGap ?? dock.edgeGap
        return dock
    }

    private func setSource(_ source: AutomaticSource?, for id: UUID) {
        guard let index = store.docks.firstIndex(where: { $0.id == id }) else { return }
        var dock = store.docks[index]
        if source == nil {
            for i in dock.items.indices { dock.items[i].automaticItem = nil }
        } else if dock.automaticSource != nil {
            dock.items.removeAll { $0.automaticItem == true && $0.favorite != true }
        }
        dock.automaticSource = source
        dock.automaticPaused = nil
        store.docks[index] = dock
    }

    private func applyDraft(for id: UUID) {
        guard var draft = drafts.removeValue(forKey: id),
              let index = store.docks.firstIndex(where: { $0.id == id }) else { return }
        var docks = store.docks
        draft.items = docks[index].items
        draft.enabled = docks[index].enabled
        draft.automaticSource = docks[index].automaticSource
        draft.automaticPaused = docks[index].automaticPaused
        docks[index] = draft
        for sibling in docks.indices where docks[sibling].edge == draft.edge && sibling != index {
            docks[sibling].autoArrange = draft.autoArrange
            if draft.autoArrange { docks[sibling].edgeGap = draft.edgeGap }
        }
        store.docks = docks
    }

    private func eligibleDisplays(for dock: DockConfiguration) -> [DockDisplayChoice] {
        DockDisplays.indices(selection: dock.screenIndex, count: screens.count).compactMap { index in
            guard let id = DockDisplays.identifier(screens[index]) else { return nil }
            return DockDisplayChoice(id: id, name: screens[index].localizedName, size: screens[index].visibleFrame.size)
        }
    }

    private func layoutControls(_ config: Binding<DockConfiguration>) -> some View {
        let dock = config.wrappedValue
        return VStack(alignment: .leading, spacing: 16) {
            sectionTitle("Placement", subtitle: "Choose the display and edge for this dock.")
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Name").font(.caption).foregroundStyle(.secondary)
                    TextField("Dock name", text: config.name).textFieldStyle(.roundedBorder)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Display").font(.caption).foregroundStyle(.secondary)
                    Picker("Display", selection: config.screenIndex) {
                        Text("All displays").tag(-1)
                        ForEach(Array(screens.enumerated()), id: \.offset) { i, screen in
                            Text(screen.localizedName).tag(i)
                        }
                    }.labelsHidden().frame(minWidth: 150)
                }
            }
            Picker("Screen edge", selection: Binding(get: { config.wrappedValue.edge }, set: { edge in
                var dock = config.wrappedValue
                guard dock.edge != edge else { return }
                dock.edge = edge
                config.wrappedValue = withEdgeSettings(dock)
            })) {
                ForEach(Edge.allCases) { edge in Label(edge.title, systemImage: edge.symbol).tag(edge) }
            }.pickerStyle(.segmented)
            if dock.edge != .top {
                Toggle("Leave room for Apple’s Dock", isOn: Binding(
                    get: { config.wrappedValue.reserveEdge == config.wrappedValue.edge },
                    set: { config.wrappedValue.reserveEdge = $0 ? config.wrappedValue.edge : nil }
                ))
            }
            Toggle("Auto-arrange docks on this edge", isOn: config.autoArrange)
            if dock.autoArrange {
                HStack {
                    Text("Dock gap").font(.caption)
                    StudioSlider(value: config.edgeGap, in: 0...120, step: 4).accessibilityLabel("Dock gap")
                    Text("\(Int(dock.edgeGap)) pt").font(.caption.monospacedDigit())
                }
                Text("Uses this gap between docks and centers the group. Manual offsets are ignored.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle("Fit icons in a single strip", isOn: Binding(
                get: { config.wrappedValue.fitSingleStrip == true },
                set: { config.wrappedValue.fitSingleStrip = $0 }
            ))
            if dock.fitSingleStrip == true {
                Text("Shrinks icons to fit the edge before paging. Switch off for custom columns.").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Picker("Columns", selection: config.gridColumns) {
                    Text("Auto").tag(0)
                    ForEach(1...12, id: \.self) { Text("\($0)").tag($0) }
                }
                Picker("Rows per page", selection: Binding(get: { config.wrappedValue.pageRows ?? 0 }, set: { config.wrappedValue.pageRows = $0 })) {
                    Text("Auto").tag(0)
                    ForEach(1...12, id: \.self) { Text("\($0)").tag($0) }
                }
            }.disabled(dock.fitSingleStrip == true)
            HStack {
                Text("Item gap").font(.caption)
                StudioSlider(value: config.itemGap, in: 0...32, step: 2).accessibilityLabel("Item gap")
                Text("\(Int(dock.itemGap)) pt").font(.caption.monospacedDigit())
            }
            HStack {
                Text("Group spacing").font(.caption)
                StudioSlider(value: Binding(
                    get: { config.wrappedValue.groupSpacing ?? config.wrappedValue.iconSize + 3 },
                    set: { config.wrappedValue.groupSpacing = $0 }
                ), in: 0...68, step: 1)
                    .accessibilityLabel("Group spacing")
                Text("\(Int(dock.groupSpacing ?? dock.iconSize + 3)) pt").font(.caption.monospacedDigit())
            }
            Text("Edit a divider in Items to adjust its spacing and thickness individually.")
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text("Icon size"); Spacer(); Text("\(Int(dock.iconSize)) px").foregroundStyle(.secondary) }.font(.caption)
                    StudioSlider(value: config.iconSize, in: 28...64, step: 2)
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text("Position offset"); Spacer(); Text("\(Int(dock.offset)) px").foregroundStyle(.secondary) }.font(.caption)
                    StudioSlider(value: config.offset, in: -400...400, step: 10)
                        .disabled(dock.autoArrange)
                }
            }
            DockDisplaySettings(config: config, displays: eligibleDisplays(for: dock), selection: $previewDisplayID)
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Reveal at screen edge", systemImage: "cursorarrow.rays")
                    Text("Touch the screen edge beside this dock to reveal it.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 24)
                VStack(alignment: .leading, spacing: 4) {
                    Picker("Pause hotkey", selection: config.hotkeyNumber) {
                        Text("None").tag(0)
                        ForEach(1...9, id: \.self) { number in
                            Text("⌥⌘\(number)").tag(number)
                                .disabled(store.docks.contains { $0.id != dock.id && $0.enabled && $0.hotkeyNumber == number })
                        }
                    }.frame(width: 185)
                    Text("Pause or resume hover activation.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Text("Press ⌃⌥⌘D to navigate the dock. Use arrow keys to move, Return to open, and Escape to close.")
                .font(.caption).foregroundStyle(.secondary)
        }.modifier(StudioCard())
    }

    private func appearanceControls(_ config: Binding<DockConfiguration>) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Finishes").font(.headline)
            HStack(spacing: 6) {
                ForEach(DockFinish.allCases) { finish in
                    Button {
                        var updated = config.wrappedValue
                        finish.apply(to: &updated)
                        config.wrappedValue = updated
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: finish.symbol)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(finish.swatch)
                                .frame(height: 26)
                                .frame(maxWidth: .infinity)
                                .background(finish.swatch.opacity(0.13), in: RoundedRectangle(cornerRadius: 6))
                            Text(finish.rawValue).font(.caption2.weight(.medium)).lineLimit(1)
                        }
                        .padding(5)
                        .background(DockTheme.raised, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(DockTheme.border))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Apply \(finish.rawValue) finish")
                }
            }
            Divider()
            Picker("Theme", selection: config.dockStyle) {
                Text("Frosted glass").tag("glass")
                Text("Liquid Glass").tag("liquidGlass")
                Text("Liquid Glass (Clear)").tag("liquidGlassClear")
                Text("Midnight").tag("midnight")
                Text("Prism").tag("prism")
                Text("Solid").tag("solid")
            }
            if #available(macOS 26.0, *), DockSurface.isLiquidGlass(config.wrappedValue.dockStyle) {
                Toggle("Use macOS accent color", isOn: config.liquidGlassUsesSystemAccent)
            } else {
                HStack(spacing: 9) {
                    Text("Accent color")
                    Spacer()
                    ForEach(["violet", "blue", "cyan", "green", "orange", "pink", "white"], id: \.self) { name in
                        let selected = config.wrappedValue.accentName == name
                        Button { config.wrappedValue.accentName = name } label: {
                            Circle().fill(DockAppearance.accent(name))
                                .frame(width: 16, height: 16)
                                .padding(3)
                                .overlay(Circle().strokeBorder(.primary.opacity(selected ? 0.85 : 0), lineWidth: 1.5))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(name.capitalized)
                        .accessibilityLabel(name.capitalized + " accent")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            HStack {
                Text("Background opacity").font(.caption)
                StudioSlider(value: config.backgroundOpacity, in: 0.1...1, step: 0.05)
                Text("\(Int(config.wrappedValue.backgroundOpacity * 100))%").font(.caption.monospacedDigit())
            }
            HStack {
                Text("Corner radius").font(.caption)
                StudioSlider(value: config.cornerRadius, in: 0...40, step: 2)
                Text("\(Int(config.wrappedValue.cornerRadius)) px").font(.caption.monospacedDigit())
            }
            HStack {
                Text("Hover magnification").font(.caption)
                StudioSlider(value: config.magnification, in: 1...1.5, step: 0.05).accessibilityLabel("Hover magnification")
                Text(config.wrappedValue.magnification.formatted(.number.precision(.fractionLength(2))) + "×").font(.caption.monospacedDigit())
            }
            Picker("Neighboring icons", selection: config.magnificationNeighbors) {
                Text("Hovered icon only").tag(0)
                ForEach(1...3, id: \.self) { count in Text("\(count) away").tag(count) }
            }.disabled(config.wrappedValue.magnification == 1)
            DisclosureGroup("Icon and indicator details") {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Surface padding")
                        Slider(value: Binding(get: { config.wrappedValue.surfacePadding ?? 10 }, set: { config.wrappedValue.surfacePadding = $0 }), in: 4...24, step: 1)
                        Text("\(Int(config.wrappedValue.surfacePadding ?? 10)) pt").monospacedDigit()
                    }
                    Picker("Appearance", selection: Binding(get: { config.wrappedValue.colorMode ?? "default" }, set: { config.wrappedValue.colorMode = $0 })) {
                        Text("Theme default").tag("default")
                        Text("Follow system").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    Picker("System control tiles", selection: Binding(get: { config.wrappedValue.controlTileStyle ?? "soft" }, set: { config.wrappedValue.controlTileStyle = $0 })) {
                        Text("Soft").tag("soft")
                        Text("Outline").tag("outline")
                        Text("Icons only").tag("bare")
                    }
                    Toggle("Highlight hovered icons", isOn: Binding(get: { config.wrappedValue.hoverHighlight ?? false }, set: { config.wrappedValue.hoverHighlight = $0 }))
                    if config.wrappedValue.hoverHighlight == true {
                        HStack {
                            Text("Hover strength")
                            Slider(value: Binding(get: { config.wrappedValue.hoverHighlightStrength ?? 0.09 }, set: { config.wrappedValue.hoverHighlightStrength = $0 }), in: 0...0.3, step: 0.01)
                            Text("\(Int((config.wrappedValue.hoverHighlightStrength ?? 0.09) * 100))%").monospacedDigit()
                        }
                    }
                    if (config.wrappedValue.controlTileStyle ?? "soft") == "soft" {
                        HStack {
                            Text("Control tile contrast")
                            Slider(value: Binding(get: { config.wrappedValue.controlTileOpacity ?? 0.045 }, set: { config.wrappedValue.controlTileOpacity = $0 }), in: 0...0.3, step: 0.005)
                            Text("\(Int((config.wrappedValue.controlTileOpacity ?? 0.045) * 100))%").monospacedDigit()
                        }
                    }
                    Picker("Running indicator", selection: Binding(get: { config.wrappedValue.indicatorStyle ?? "pill" }, set: { config.wrappedValue.indicatorStyle = $0 })) {
                        Text("Pill").tag("pill")
                        Text("Dot").tag("dot")
                        Text("Line").tag("line")
                    }
                    HStack {
                        Text("Indicator size")
                        Slider(value: Binding(get: { config.wrappedValue.indicatorScale ?? 1 }, set: { config.wrappedValue.indicatorScale = $0 }), in: 0.5...2, step: 0.1)
                        Text((config.wrappedValue.indicatorScale ?? 1).formatted(.number.precision(.fractionLength(1))) + "×").monospacedDigit()
                    }
                    Toggle("Use accent for running indicators", isOn: Binding(get: { config.wrappedValue.indicatorUsesAccent ?? false }, set: { config.wrappedValue.indicatorUsesAccent = $0 }))
                }.padding(.top, 10)
            }
            Toggle("Show running-app indicators", isOn: config.showRunningIndicators)
            Text("⌘-click to reveal in Finder. ⌥-click to hide an open app. Right-click to switch windows.")
                .font(.caption).foregroundStyle(.secondary)
        }.modifier(StudioCard())
    }

    private func motionControls(_ config: Binding<DockConfiguration>) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionTitle("Reveal and animation", subtitle: "Set when the dock appears and how it moves.")
            Toggle("Automatically hide and show this dock", isOn: config.automaticallyHides)
            Toggle("Animate opening apps", isOn: config.animatesAppLaunch)
            Toggle("Include other open apps", isOn: Binding(
                get: { config.wrappedValue.showOpenApps == true },
                set: { config.wrappedValue.showOpenApps = $0 }
            ))
            Picker("Recent apps", selection: config.recentAppCount) {
                Text("Off").tag(0)
                ForEach(1...6, id: \.self) { count in Text("\(count)").tag(count) }
            }
            Text("Recent apps appear after your pinned items during this Odock session.")
                .font(.caption).foregroundStyle(.secondary)
            DisclosureGroup("Animation and timing") {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Animation", selection: config.animationStyle) {
                        ForEach(DockAnimationStyle.allCases) { style in Text(style.title).tag(style) }
                    }.pickerStyle(.segmented)
                    timingSlider("Reveal delay", subtitle: "How long to stay at the screen edge before revealing.",
                                 value: config.revealDelay, range: 0...1.5)
                        .disabled(!config.wrappedValue.automaticallyHides)
                    timingSlider("Animation duration", subtitle: "Shorter is faster. Longer is a gentler rise.",
                                 value: config.animationDuration, range: 0.1...1.2)
                        .disabled(config.wrappedValue.animationStyle == .instant)
                    timingSlider("Hide delay", subtitle: "How long to wait after your pointer leaves.",
                                 value: config.hideDelay, range: 0...1)
                        .disabled(!config.wrappedValue.automaticallyHides)
                }.padding(.top, 10)
            }
            Divider()
            Button(role: .destructive) { confirmDelete = true } label: {
                Label("Delete dock", systemImage: "trash").foregroundStyle(.red)
            }.buttonStyle(.plain)
        }.modifier(StudioCard())
    }

    private func timingSlider(_ title: String, subtitle: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.callout)
                Spacer()
                Text(value.wrappedValue.formatted(.number.precision(.fractionLength(2))) + " s")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            StudioSlider(value: value, in: range, step: 0.05).accessibilityLabel(title)
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func sectionTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.headline)
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct ScreenPreview: View {
    let docks: [DockConfiguration]
    let selectedID: UUID
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [Color(red: 0.10, green: 0.13, blue: 0.21), Color(red: 0.22, green: 0.18, blue: 0.28)], startPoint: .topLeading, endPoint: .bottomTrailing))
            VStack {
                HStack(spacing: 4) {
                    ForEach(0..<3) { _ in Circle().fill(.white.opacity(0.25)).frame(width: 4, height: 4) }
                    Spacer()
                }.padding(10)
                Spacer()
                Image(systemName: "sparkle").font(.system(size: 24)).foregroundStyle(.white.opacity(0.15))
                Spacer()
            }
            ForEach(Edge.allCases) { edge in
                let matching = docks.filter { $0.enabled && $0.edge == edge }
                if !matching.isEmpty {
                    let selected = matching.contains { $0.id == selectedID }
                    RoundedRectangle(cornerRadius: 5)
                        .fill(selected ? DockTheme.accent : Color.white.opacity(0.25))
                        .frame(width: edge.vertical ? 9 : 65, height: edge.vertical ? 65 : 9)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment(edge)).padding(10)
                }
            }
        }.frame(width: 300, height: 160)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.1)))
        .shadow(color: .black.opacity(0.15), radius: 12, y: 8)
        .accessibilityLabel("Screen preview. Selected dock is shown in orange.")
    }
    private func alignment(_ edge: Edge) -> Alignment {
        switch edge { case .left: return .leading; case .right: return .trailing; case .top: return .top; case .bottom: return .bottom }
    }
}

struct ItemEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ViewState var item: DockItem
    var save: (DockItem) -> Void
    @ViewState private var recording = false

    private var valid: Bool {
        if item.kind == .separator || item.kind == .spacer { return true }
        if item.kind == .macShortcut { return !item.name.isEmpty && !item.target.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if item.kind == .launchGroup {
            let targets = item.target.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            return !item.name.isEmpty && !targets.isEmpty && targets.allSatisfy {
                $0.hasPrefix("/") || $0.hasPrefix("~") || ["https", "http"].contains(URL(string: $0)?.scheme?.lowercased() ?? "")
            }
        }
        guard !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if item.kind == .smartFolder {
            guard item.smartFolderMode == .filter else { return true }
            return FolderBrowser.browsable(URL(fileURLWithPath: item.target))
                && !(item.smartFolderFilter ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if item.kind == .widget { return DockWidget(rawValue: item.target) != nil }
        if item.kind == .systemControl { return SystemControlKind(rawValue: item.target) != nil }
        if item.kind == .shortcut { return !recording }
        if item.kind == .website {
            let value = item.target.contains("://") ? item.target : "https://" + item.target
            guard let url = URL(string: value), let host = url.host, !host.isEmpty else { return false }
            return ["http", "https"].contains(url.scheme?.lowercased() ?? "")
        }
        return FileManager.default.fileExists(atPath: item.target)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                StudioIcon(symbol: item.kind.symbol, selected: true, size: 40)
                Text("Dock item").font(.title2.weight(.semibold))
                Spacer()
                Text(item.kind.title).font(.callout).foregroundStyle(.secondary)
            }
            .padding(20)
            .background(DockTheme.sidebar)
            Divider()
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 13) {
                        identityFields
                        destinationFields
                        if item.kind != .separator {
                            DisclosureGroup("Visibility and icon") {
                                VStack(alignment: .leading, spacing: 12) { additionalFields }
                                    .padding(.top, 10)
                            }
                        }
                    }
                    .padding(20)
                }
                Rectangle().fill(DockTheme.border).frame(width: 1)
                itemPreview
                    .padding(17)
                    .frame(width: 194)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .background(DockTheme.sidebar)
            }
            .frame(height: 440)
            Divider()
            HStack(spacing: 12) {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save item") {
                    item.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    item.target = item.target.trimmingCharacters(in: .whitespacesAndNewlines)
                    if item.kind == .separator && item.name.isEmpty { item.categoryCollapsed = false }
                    save(item)
                    dismiss()
                }
                .buttonStyle(StudioButtonStyle(emphasized: true))
                .disabled(!valid)
                .keyboardShortcut(.defaultAction)
            }.padding(16).background(DockTheme.sidebar)
        }.frame(width: 680).background(DockTheme.canvas).tint(DockTheme.accent)
    }

    private var itemPreview: some View {
        VStack(spacing: 12) {
            if item.kind == .widget {
                let width = CGFloat(item.columnSpan ?? 2) * 56 - 8
                let height = CGFloat(item.rowSpan ?? 1) * 56 - 8
                let scale = min(1, 154 / width, 154 / height)
                WidgetStackTile(item: item, size: 44, dimensions: CGSize(width: width, height: height))
                    .allowsHitTesting(false)
                    .scaleEffect(scale)
                    .frame(width: width * scale, height: height * scale)
            } else {
                ItemIcon(item: item, size: 54)
            }
            Text(item.name.isEmpty ? item.kind.title : item.name)
                .font(.headline).lineLimit(2).multilineTextAlignment(.center)
            if item.kind == .shortcut {
                Text(item.keyLabel).font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .modifier(StudioCard(padding: 10))
    }

    @ViewBuilder private var identityFields: some View {
            Picker("Type", selection: $item.kind) {
                ForEach(ActionKind.allCases) { kind in Text(kind.title).tag(kind) }
            }.pickerStyle(.menu).onChange(of: item.kind) { _, kind in
                recording = false
                item.target = kind == .widget ? DockWidget.clock.rawValue : ""
                if kind == .spacer { item.name = "Spacer" }
                if kind == .separator { item.name = ""; item.categoryCollapsed = false }
                if kind == .smartFolder && item.name.isEmpty { item.name = "Smart Folder" }
                if kind == .systemControl { item.target = SystemControlKind.controls.rawValue; item.name = "System controls" }
                if kind == .widget && item.name.isEmpty { item.name = "Clock" }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Name").font(.caption).foregroundStyle(.secondary)
                TextField(item.kind == .separator ? "Optional category label" : "e.g. My browser", text: $item.name).textFieldStyle(.roundedBorder)
            }
    }

    @ViewBuilder private var additionalFields: some View {
            if item.kind != .separator {
                HStack {
                    Button("Only in app…") { if let id = chooseApplication() { item.onlyInApp = id } }
                    if let app = item.onlyInApp {
                        Text(app).lineLimit(1)
                        Button("Any app") { item.onlyInApp = nil }
                    }
                }
                Picker("Show in dock", selection: Binding(
                    get: { item.visibility ?? .always },
                    set: { item.visibility = $0 }
                )) {
                    ForEach(DockItemVisibility.allCases, id: \.self) { rule in Text(rule.title).tag(rule) }
                }
                if item.visibility == .duringCalendarEvent {
                    Button("Connect Calendar…") { AgendaStore.shared.connect(reminders: false) }
                    Text("Uses timed calendar events. All-day and canceled events are ignored.").font(.caption).foregroundStyle(.secondary)
                } else if item.visibility == .whenShelfHasFiles {
                    Text("Use Add Files to Drop Shelf in the Odock menu when the shelf is hidden.").font(.caption).foregroundStyle(.secondary)
                }
            }
            if item.kind != .widget && item.kind != .separator && item.kind != .systemControl {
                DisclosureGroup("Custom icon") {
                    TextField("SF Symbol name (e.g. star.fill)", text: Binding(get: { item.customSymbol ?? "" }, set: { item.customSymbol = $0.isEmpty ? nil : $0 }))
                    Picker("Color", selection: Binding(get: { item.customColor ?? "default" }, set: { item.customColor = $0 == "default" ? nil : $0 })) {
                        ForEach(["default", "purple", "blue", "green", "orange", "pink"], id: \.self) { Text($0.capitalized).tag($0) }
                    }
                    HStack {
                        Button("Choose image…") {
                            let panel = NSOpenPanel()
                            panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff]
                            if panel.runModal() == .OK, let url = panel.url, let image = NSImage(contentsOf: url) {
                                let thumbnail = NSImage(size: NSSize(width: 128, height: 128))
                                thumbnail.lockFocus(); image.draw(in: NSRect(x: 0, y: 0, width: 128, height: 128)); thumbnail.unlockFocus()
                                item.customImage = thumbnail.tiffRepresentation
                            }
                        }
                        Button("Reset icon") { item.customSymbol = nil; item.customColor = nil; item.customImage = nil }
                    }
                }
            }
    }

    @ViewBuilder private var destinationFields: some View {
            if item.kind == .macShortcut {
                TextField("Exact shortcut name", text: $item.target)
                Button("Open Shortcuts") { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Shortcuts.app")) }
            } else if item.kind == .launchGroup {
                ProjectBuilder(item: $item)
                Text("One website URL, app path, file, or folder per line").font(.caption).foregroundStyle(.secondary)
                TextEditor(text: $item.target).font(.body.monospaced()).frame(height: 110)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(.secondary.opacity(0.25)))
            } else if item.kind == .spacer {
                Picker("Width", selection: Binding(get: { item.columnSpan ?? 1 }, set: { item.columnSpan = $0 })) {
                    ForEach(1...4, id: \.self) { Text("\($0) cells").tag($0) }
                }
                Picker("Height", selection: Binding(get: { item.rowSpan ?? 1 }, set: { item.rowSpan = $0 })) {
                    ForEach(1...4, id: \.self) { Text("\($0) cells").tag($0) }
                }
            } else if item.kind == .separator {
                if item.isPlainDivider {
                    Toggle("Override group spacing", isOn: Binding(get: { item.separatorSpacing != nil },
                        set: { item.separatorSpacing = $0 ? 12 : nil }))
                    if let spacing = item.separatorSpacing {
                        HStack {
                            Text("Spacing")
                            Slider(value: Binding(get: { item.separatorSpacing ?? 12 }, set: { item.separatorSpacing = $0 }),
                                   in: 0...68, step: 1).accessibilityLabel("Divider spacing")
                            Text("\(Int(spacing)) pt").monospacedDigit()
                        }
                    }
                    HStack {
                        Text("Line thickness")
                        Slider(value: Binding(get: { dividerThickness(item) }, set: { item.separatorThickness = $0 }),
                               in: 1...5, step: 0.5).accessibilityLabel("Divider line thickness")
                        Text(Double(dividerThickness(item)).formatted(.number.precision(.fractionLength(1))) + " pt").monospacedDigit()
                    }
                } else {
                    Toggle("Category collapsed", isOn: Binding(get: { item.categoryCollapsed ?? false }, set: { item.categoryCollapsed = $0 }))
                    Text("Clear the name to make this a plain divider.").font(.caption).foregroundStyle(.secondary)
                }
            } else if item.kind == .systemControl {
                Picker("Control", selection: $item.target) {
                    ForEach(SystemControlKind.allCases) { control in Text(control.title).tag(control.rawValue) }
                }.onChange(of: item.target) { old, new in
                    if item.name == SystemControlKind(rawValue: old)?.title { item.name = SystemControlKind(rawValue: new)?.title ?? "System control" }
                }
                Text("Wi-Fi includes a live switch and network connections; Sound includes output volume. Other protected controls open their macOS settings panels.")
                    .font(.caption).foregroundStyle(.secondary)
            } else if item.kind == .smartFolder {
                SmartFolderEditor(item: $item)
            } else if item.kind == .widget {
                HStack {
                    Picker("Width", selection: Binding(get: { item.columnSpan ?? 2 }, set: { item.columnSpan = $0 })) {
                        ForEach(1...4, id: \.self) { Text("\($0) cells").tag($0) }
                    }
                    Picker("Height", selection: Binding(get: { item.rowSpan ?? 1 }, set: { item.rowSpan = $0 })) {
                        ForEach(1...4, id: \.self) { Text("\($0) cells").tag($0) }
                    }
                }
                Picker("Widget", selection: $item.target) {
                    ForEach(DockWidget.allCases) { widget in Text(widget.title).tag(widget.rawValue) }
                }.onChange(of: item.target) { old, new in
                    item.stackedWidgets?.removeAll { $0 == new }
                    item.columnSpan = ["spotify", "monthCalendar"].contains(new) ? 3 : 2
                    item.rowSpan = new == "monthCalendar" ? 3 : ["spotify", "battery", "storage", "systemLoad", "notes", "clipboard", "focusTimer", "worldClock", "monthCalendar", "memory"].contains(new) ? 2 : 1
                    if item.name.isEmpty || item.name == DockWidget(rawValue: old)?.title {
                        item.name = DockWidget(rawValue: new)?.title ?? "Widget"
                    }
                }
                Menu("Stack widgets") {
                    ForEach(DockWidget.allCases.filter { $0.rawValue != item.target }) { widget in
                        let included = (item.stackedWidgets ?? []).contains(widget.rawValue)
                        Button {
                            var pages = item.stackedWidgets ?? []
                            if included { pages.removeAll { $0 == widget.rawValue } }
                            else { pages.append(widget.rawValue); item.rowSpan = max(item.rowSpan ?? 1, 2) }
                            item.stackedWidgets = pages
                        } label: { Label(widget.title, systemImage: included ? "checkmark" : "plus") }
                    }
                }
                WidgetOptionsEditor(item: $item)
                Text("Live tiles update automatically. Spotify works with the Mac app and needs Automation permission. Spotify defaults to 3×2; status cards default to 2×2.")
                    .font(.caption).foregroundStyle(.secondary)
            } else if item.kind == .shortcut {
                HStack {
                    Text("Keyboard shortcut")
                    Spacer()
                    Button(recording ? "Press a shortcut…" : item.keyLabel) { recording = true }
                        .frame(minWidth: 150)
                        .background {
                            if recording { KeyRecorder { event in
                                recording = false
                                guard event.keyCode != 53 else { return }
                                item.keyCode = event.keyCode
                                item.command = event.modifierFlags.contains(.command)
                                item.option = event.modifierFlags.contains(.option)
                                item.control = event.modifierFlags.contains(.control)
                                item.shift = event.modifierFlags.contains(.shift)
                                let special: [UInt16: String] = [49: "Space", 36: "Return", 48: "Tab", 51: "Delete", 123: "←", 124: "→", 125: "↓", 126: "↑"]
                                item.shortcutLabel = special[event.keyCode] ?? event.charactersIgnoringModifiers?.uppercased() ?? "Key \(event.keyCode)"
                            }.frame(width: 1, height: 1) }
                        }
                }
                Text("The shortcut is sent to your currently focused app. macOS will ask for Accessibility access the first time you use it.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(item.kind == .website ? "Website URL" : "Destination").font(.caption).foregroundStyle(.secondary)
                    HStack {
                        TextField(item.kind == .website ? "https://example.com" : "Choose a destination…", text: $item.target).textFieldStyle(.roundedBorder)
                        if item.kind != .website { Button("Browse…", action: browse) }
                    }
                }
            }
    }

    private func browse() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = item.kind == .file
        panel.allowsMultipleSelection = false
        if item.kind == .application { panel.allowedContentTypes = [.applicationBundle]; panel.directoryURL = URL(fileURLWithPath: "/Applications") }
        if panel.runModal() == .OK, let url = panel.url {
            item.target = url.path
            if item.name.isEmpty { item.name = url.deletingPathExtension().lastPathComponent }
        }
    }
}

struct KeyRecorder: NSViewRepresentable {
    var received: (NSEvent) -> Void
    func makeNSView(context: Context) -> CaptureView {
        let view = CaptureView()
        view.received = received
        return view
    }
    func updateNSView(_ nsView: CaptureView, context: Context) { nsView.received = received }
    final class CaptureView: NSView {
        var received: ((NSEvent) -> Void)?
        override var acceptsFirstResponder: Bool { true }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.window?.makeFirstResponder(self)
            }
        }
        override func keyDown(with event: NSEvent) { received?(event) }
        override func performKeyEquivalent(with event: NSEvent) -> Bool { received?(event); return true }
    }
}

struct WidgetOptionsEditor: View {
    @Binding var item: DockItem
    var body: some View {
        switch item.target {
        case "focusTimer":
            Stepper("Focus duration: \(item.focusMinutes ?? 25) minutes", value: Binding(get: { item.focusMinutes ?? 25 }, set: { item.focusMinutes = $0 }), in: 1...180)
            Text("Each timer has its own session. Changing the duration resets that timer.").font(.caption).foregroundStyle(.secondary)
        case "worldClock":
            ForEach(0..<3, id: \.self) { index in
                Picker("City \(index + 1)", selection: Binding(get: { zones[index] }, set: { value in
                    var updated = zones
                    updated[index] = value
                    item.clockZones = updated
                })) {
                    ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { zone in
                        Text(zone.replacingOccurrences(of: "_", with: " ")).tag(zone)
                    }
                }.pickerStyle(.menu)
            }
            Toggle("24-hour clock", isOn: Binding(get: { item.clock24Hour ?? true }, set: { item.clock24Hour = $0 }))
        case "monthCalendar":
            Picker("Week starts on", selection: Binding(get: { item.calendarFirstWeekday ?? 0 }, set: { item.calendarFirstWeekday = $0 == 0 ? nil : $0 })) {
                Text("System default").tag(0)
                Text("Sunday").tag(1)
                Text("Monday").tag(2)
                Text("Saturday").tag(7)
            }
            Toggle("Highlight today", isOn: Binding(get: { item.calendarHighlightToday ?? true }, set: { item.calendarHighlightToday = $0 }))
        case "memory":
            Picker("Refresh interval", selection: Binding(get: { item.refreshSeconds ?? 2 }, set: { item.refreshSeconds = $0 })) {
                ForEach([1.0, 2, 5, 10, 30], id: \.self) { seconds in
                    Text("Every \(Int(seconds)) seconds").tag(seconds)
                }
            }
        default: EmptyView()
        }
    }
    private var zones: [String] {
        let defaults = ["Europe/London", "America/New_York", "Asia/Tokyo"]
        return (0..<3).map { index in
            guard let saved = item.clockZones, saved.indices.contains(index) else { return defaults[index] }
            return saved[index]
        }
    }
}

private struct AutomaticDockStatus: View {
    @ObservedObject var store: DockStore
    let dock: DockConfiguration
    let source: AutomaticSource

    var body: some View {
        HStack(spacing: 12) {
            StudioIcon(symbol: dock.activeSource == nil ? "pause.fill" : "arrow.triangle.2.circlepath", selected: true, size: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(source.title).font(.headline)
                Text(dock.activeSource == nil ? "Updates paused" : store.refreshStatus[source] ?? "Waiting for first refresh")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if source == .brave {
                Button("Choose History…", action: chooseHistory).buttonStyle(StudioButtonStyle())
            }
            Button { store.refreshAutomatic?() } label: { Image(systemName: "arrow.clockwise") }
                .disabled(dock.activeSource == nil).help("Refresh now").accessibilityLabel("Refresh now")
            Button {
                if let index = store.docks.firstIndex(where: { $0.id == dock.id }) {
                    store.docks[index].automaticPaused = dock.automaticPaused != true
                }
            } label: { Image(systemName: dock.automaticPaused == true ? "play.fill" : "pause.fill") }
            .help(dock.automaticPaused == true ? "Resume updates" : "Pause updates")
            .accessibilityLabel(dock.automaticPaused == true ? "Resume updates" : "Pause updates")
        }
        .buttonStyle(StudioButtonStyle())
        .modifier(StudioCard(padding: 12))
        .help("Updates every 5 minutes. Star an item to keep it pinned.")
    }

    private func chooseHistory() {
        let panel = NSOpenPanel()
        panel.directoryURL = UsageRanking.braveRoot
        panel.message = "Select the file named History inside your Brave profile folder (Default or Profile 1, for example)."
        guard panel.runModal() == .OK, let file = panel.url else { return }
        guard file.lastPathComponent == "History",
              let data = try? file.bookmarkData(options: .minimalBookmark) else {
            store.refreshStatus[source] = "Select a readable Brave History file."
            return
        }
        UserDefaults.standard.set(data, forKey: "OdockBraveHistoryBookmark")
        store.refreshAutomatic?()
    }
}
