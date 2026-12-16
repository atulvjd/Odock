import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: DockStore
    var openSearch: () -> Void = {}
    @ObservedObject private var login = LoginController.shared
    @ViewState private var editingItem: DockItem? = nil
    @ViewState private var confirmDelete = false
    @ViewState private var gallery = false
    @ViewState private var library = false
    @ViewState private var showingUpdates = false
    @ViewState private var section = "Items"
    @ViewState private var showingGeneral = false
    @ViewState private var itemQuery = ""

    private var selectedIndex: Int? { store.docks.firstIndex { $0.id == store.selectedID } }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(DockTheme.border).frame(width: 1)
            if let index = selectedIndex {
                dockDetail(index)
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
            guard let id = store.selectedID else { return false }
            store.insertDropped(urls, into: id)
            return !urls.isEmpty
        }
        .onDisappear { store.arranging = false }
        .tint(DockTheme.accent)
        .preferredColorScheme(.dark)
        .frame(minWidth: 900, minHeight: 680)
        .sheet(isPresented: $library) {
            if let id = store.selectedID { DockLibraryView(store: store, dockID: id) }
        }
        .sheet(isPresented: $gallery) {
            WidgetGallery { item in
                guard let index = selectedIndex else { return }
                store.docks[index].items.append(item)
            }
        }
        .sheet(item: $editingItem) { item in
            ItemEditor(item: item) { updated in
                guard let index = selectedIndex else { return }
                if let existing = store.docks[index].items.firstIndex(where: { $0.id == updated.id }) {
                    store.docks[index].items[existing] = updated
                } else { store.docks[index].items.append(updated) }
            }
        }
        .sheet(isPresented: $showingGeneral) {
            VStack(alignment: .leading, spacing: 15) {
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
                    Toggle("Launch at login", isOn: Binding(get: { login.enabled }, set: { login.setEnabled($0) }))
                    if let message = login.message {
                        Text(message).font(.caption)
                        Button("Login Items settings") { login.openSettings() }
                    }
                }.modifier(StudioCard())
            }
            .toggleStyle(.switch)
            .padding(20)
            .frame(width: 460)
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
                StudioIcon(symbol: "square.stack.3d.up.fill", selected: true, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Odock").font(.system(size: 21, weight: .bold))
                    Text("Workspace").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, 23)

            Picker("Profile", selection: Binding(
                get: { store.activeProfileID },
                set: { if let id = $0 { store.switchProfile(id) } }
            )) {
                ForEach(store.profiles) { profile in Text(profile.name).tag(Optional(profile.id)) }
            }
            .padding(.bottom, 22)

            HStack {
                Text("Docks").font(.subheadline.weight(.semibold))
                Spacer()
                Menu {
                    Button("New empty dock") { store.addDock() }
                    Divider()
                    ForEach(["Coding", "Study", "Media", "Everyday"], id: \.self) { name in
                        Button(name) { store.addPreset(name) }
                    }
                } label: { Image(systemName: "plus").frame(width: 20, height: 20) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Add a dock")
            }
            .padding(.bottom, 9)

            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(store.docks) { dock in
                        Button { store.selectedID = dock.id } label: {
                            HStack(spacing: 9) {
                                StudioIcon(symbol: dock.edge.symbol, selected: dock.id == store.selectedID)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(dock.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    Text(dock.enabled ? "\(dock.items.count) items · \(dock.edge.title)" : "Disabled")
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                                if dock.id == store.selectedID {
                                    Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                                        .foregroundStyle(DockTheme.accent)
                                }
                            }
                            .padding(8)
                            .background(dock.id == store.selectedID ? DockTheme.accent.opacity(0.10) : .clear,
                                        in: RoundedRectangle(cornerRadius: 11))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(dock.id == store.selectedID ? [.isSelected] : [])
                    }
                }
            }
            .scrollIndicators(.hidden)

            Divider().padding(.vertical, 13)
            Button { showingGeneral = true } label: {
                Label("App settings", systemImage: "gearshape").frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.borderless).padding(.bottom, 12)
            HStack {
                Button { store.undoLayout() } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(store.undoStack.isEmpty).keyboardShortcut("z", modifiers: .command)
                    .help("Undo layout change").accessibilityLabel("Undo layout change")
                Button { store.redoLayout() } label: { Image(systemName: "arrow.uturn.forward") }
                    .disabled(store.redoStack.isEmpty).keyboardShortcut("z", modifiers: [.command, .shift])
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
        let query = itemQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let visibleItems = dock.items.enumerated().filter { _, item in
            query.isEmpty || [item.name, item.kind.title, item.target].contains { $0.localizedCaseInsensitiveContains(query) }
        }
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 13) {
                    StudioIcon(symbol: dock.edge.symbol, selected: true, size: 48)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(dock.name).font(.system(size: 30, weight: .semibold)).lineLimit(1)
                        Text("\(dock.items.count) items · \(dock.edge.title) edge · \(dock.screenIndex == -1 ? "All displays" : "Selected display")")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button(action: openSearch) {
                        Label("Search", systemImage: "magnifyingglass").padding(.horizontal, 4)
                    }
                    .buttonStyle(StudioButtonStyle())
                    .keyboardShortcut("k", modifiers: .command).help("Search all docks (⌘K)")
                    Toggle("Enabled", isOn: $store.docks[index].enabled).toggleStyle(.switch).fixedSize()
                }

                HStack(spacing: 6) {
                    ForEach(sections, id: \.0) { name, symbol in
                        Button { section = name } label: {
                            Label(name, systemImage: symbol)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(section == name ? DockTheme.accent : Color.secondary)
                                .padding(.horizontal, 12).padding(.vertical, 9)
                                .background(section == name ? DockTheme.accent.opacity(0.12) : .clear,
                                            in: RoundedRectangle(cornerRadius: 9))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(section == name ? [.isSelected] : [])
                    }
                    Spacer(minLength: 0)
                    if section == "Items" { Toggle("Arrange", isOn: $store.arranging).toggleStyle(.switch).fixedSize() }
                }
            }
            .padding(.horizontal, 25).padding(.vertical, 21)
            .background(DockTheme.sidebar)
            Rectangle().fill(DockTheme.border).frame(height: 1)
            GeometryReader { space in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if section == "Layout" || section == "Appearance" {
                            if space.size.width >= 668 {
                                HStack(alignment: .top, spacing: 14) {
                                    arrangementInspector(index)
                                        .frame(maxWidth: .infinity, alignment: .topLeading)
                                    ModernDockPreview(dock: dock)
                                        .frame(width: min(260, space.size.width * 0.31))
                                }
                            } else {
                                VStack(spacing: 14) {
                                    ModernDockPreview(dock: dock)
                                    arrangementInspector(index)
                                }
                            }
                        }
                        if section == "Behavior" { motionControls(index) }
                        if section == "Items" {

                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text("Dock items").font(.headline)
                                Spacer()
                                Menu {
                                    Button("Browse library…") { library = true }
                                    Button("New item…") { editingItem = DockItem(name: "", kind: .application, target: "") }
                                    Button("Widget gallery…") { gallery = true }
                                } label: { Label("Add item", systemImage: "plus") }
                                .fixedSize()
                            }
                            if !dock.items.isEmpty {
                                HStack(spacing: 8) {
                                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                                    TextField("Find an item", text: $itemQuery).textFieldStyle(.plain)
                                    if !itemQuery.isEmpty {
                                        Button { itemQuery = "" } label: { Image(systemName: "xmark.circle.fill") }
                                            .buttonStyle(.plain).accessibilityLabel("Clear item search")
                                    }
                                }
                                .padding(9)
                                .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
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
                                LazyVStack(spacing: 0) {
                                    ForEach(visibleItems, id: \.element.id) { itemIndex, item in
                                        HStack(spacing: 12) {
                                            ItemIcon(item: item, size: 25).frame(width: 35, height: 35)
                                                .background(DockTheme.raised, in: RoundedRectangle(cornerRadius: 8))
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(item.name.isEmpty ? item.kind.title : item.name).fontWeight(.medium)
                                                Text(item.kind == .shortcut ? item.keyLabel : item.kind.title)
                                                    .font(.caption).foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            Button { editingItem = item } label: { Image(systemName: "pencil").frame(width: 24, height: 24) }
                                                .help("Edit item").accessibilityLabel("Edit item")
                                            Menu {
                                                Button("Duplicate") {
                                                    var copy = item
                                                    copy.id = UUID()
                                                    copy.name = item.name + " copy"
                                                    store.docks[index].items.insert(copy, at: itemIndex + 1)
                                                }
                                                Button("Move earlier") { store.docks[index].items.swapAt(itemIndex, itemIndex - 1) }
                                                    .disabled(itemIndex == 0)
                                                Button("Move later") { store.docks[index].items.swapAt(itemIndex, itemIndex + 1) }
                                                    .disabled(itemIndex == dock.items.count - 1)
                                                Divider()
                                                Button("Remove item", role: .destructive) { store.docks[index].items.removeAll { $0.id == item.id } }
                                            } label: { Image(systemName: "ellipsis.circle").frame(width: 24, height: 24) }
                                            .menuIndicator(.hidden).fixedSize().accessibilityLabel("Item actions")
                                        }.buttonStyle(.borderless).padding(.vertical, 8)
                                        if item.id != visibleItems.last?.element.id { Divider().padding(.leading, 47) }
                                    }
                                }
                            }
                        }.modifier(StudioCard())
                        }
                        if section == "Behavior" {
                            Button("Delete dock", role: .destructive) { confirmDelete = true }.buttonStyle(.borderless)
                        }
                    }.padding(.horizontal, 24).padding(.vertical, 20)
                }.id(section)
            }
        }
        .onChange(of: dock.id) { _, _ in itemQuery = "" }
        .background(DockTheme.canvas)
    }

    @ViewBuilder private func arrangementInspector(_ index: Int) -> some View {
        if section == "Layout" { layoutControls(index) }
        else { appearanceControls(index) }
    }

    private func layoutControls(_ index: Int) -> some View {
        let dock = store.docks[index]
        return VStack(alignment: .leading, spacing: 16) {
            sectionTitle("Placement", subtitle: "Choose the display and edge for this dock.")
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Name").font(.caption).foregroundStyle(.secondary)
                    TextField("Dock name", text: $store.docks[index].name).textFieldStyle(.roundedBorder)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Display").font(.caption).foregroundStyle(.secondary)
                    Picker("Display", selection: $store.docks[index].screenIndex) {
                        Text("All displays").tag(-1)
                        ForEach(Array(NSScreen.screens.enumerated()), id: \.offset) { i, screen in
                            Text(screen.localizedName).tag(i)
                        }
                    }.labelsHidden().frame(minWidth: 150)
                }
            }
            Picker("Screen edge", selection: $store.docks[index].edge) {
                ForEach(Edge.allCases) { edge in Label(edge.title, systemImage: edge.symbol).tag(edge) }
            }.pickerStyle(.segmented)
            Toggle("Auto-arrange docks on this edge", isOn: Binding(
                get: { store.docks.contains { $0.edge == dock.edge && $0.autoArrange } },
                set: { value in
                    for i in store.docks.indices where store.docks[i].edge == dock.edge { store.docks[i].autoArrange = value }
                }))
            if store.docks.contains(where: { $0.edge == dock.edge && $0.autoArrange }) {
                HStack {
                    Text("Dock gap").font(.caption)
                    Slider(value: Binding(get: { store.docks.first { $0.edge == dock.edge && $0.autoArrange }?.edgeGap ?? 16 }, set: { value in
                        for i in store.docks.indices where store.docks[i].edge == dock.edge { store.docks[i].edgeGap = value }
                    }), in: 0...120, step: 4)
                    Text("\(Int(store.docks.first { $0.edge == dock.edge && $0.autoArrange }?.edgeGap ?? 16)) px").font(.caption.monospacedDigit())
                }
                Text("Uses this gap between docks and centers the group. Manual offsets are ignored.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Picker("Columns", selection: $store.docks[index].gridColumns) {
                    Text("Auto").tag(0)
                    ForEach(1...12, id: \.self) { Text("\($0)").tag($0) }
                }
                Picker("Rows per page", selection: Binding(get: { store.docks[index].pageRows ?? 0 }, set: { store.docks[index].pageRows = $0 })) {
                    Text("Auto").tag(0)
                    ForEach(1...12, id: \.self) { Text("\($0)").tag($0) }
                }
            }
            HStack {
                Text("Item gap").font(.caption)
                Slider(value: $store.docks[index].itemGap, in: 0...32, step: 2)
                Text("\(Int(dock.itemGap)) px").font(.caption.monospacedDigit())
            }
            Text("The dock keeps your columns. Use Auto to fit as many rows on each page as the display allows.").font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text("Icon size"); Spacer(); Text("\(Int(dock.iconSize)) px").foregroundStyle(.secondary) }.font(.caption)
                    Slider(value: $store.docks[index].iconSize, in: 28...64, step: 2)
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text("Position offset"); Spacer(); Text("\(Int(dock.offset)) px").foregroundStyle(.secondary) }.font(.caption)
                    Slider(value: $store.docks[index].offset, in: -400...400, step: 10)
                        .disabled(store.docks.contains { $0.edge == dock.edge && $0.autoArrange })
                }
            }
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Reveal at screen edge", systemImage: "cursorarrow.rays")
                    Text("Touch the screen edge beside this dock to reveal it.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 24)
                VStack(alignment: .leading, spacing: 4) {
                    Picker("Pause hotkey", selection: $store.docks[index].hotkeyNumber) {
                        Text("None").tag(0)
                        ForEach(1...9, id: \.self) { number in
                            Text("⌥⌘\(number)").tag(number)
                                .disabled(store.docks.contains { $0.id != dock.id && $0.enabled && $0.hotkeyNumber == number })
                        }
                    }.frame(width: 185)
                    Text("Pause or resume hover activation.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }.modifier(StudioCard())
    }

    private func appearanceControls(_ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Appearance").font(.headline)
            HStack(spacing: 6) {
                ForEach(DockFinish.allCases) { finish in
                    Button {
                        var updated = store.docks[index]
                        finish.apply(to: &updated)
                        store.docks[index] = updated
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
            Picker("Theme", selection: $store.docks[index].dockStyle) {
                Text("Frosted glass").tag("glass")
                Text("Liquid Glass").tag("liquidGlass")
                Text("Liquid Glass (Clear)").tag("liquidGlassClear")
                Text("Midnight").tag("midnight")
                Text("Prism").tag("prism")
                Text("Solid").tag("solid")
            }
            if #available(macOS 26.0, *), DockSurface.isLiquidGlass(store.docks[index].dockStyle) {
                Toggle("Use macOS accent color", isOn: $store.docks[index].liquidGlassUsesSystemAccent)
            } else {
                Picker("Accent color", selection: $store.docks[index].accentName) {
                    ForEach(["violet", "blue", "cyan", "green", "orange", "pink", "white"], id: \.self) { name in
                        Text(name.capitalized).tag(name)
                    }
                }
            }
            HStack {
                Text("Background opacity").font(.caption)
                Slider(value: $store.docks[index].backgroundOpacity, in: 0.1...1, step: 0.05)
                Text("\(Int(store.docks[index].backgroundOpacity * 100))%").font(.caption.monospacedDigit())
            }
            HStack {
                Text("Corner radius").font(.caption)
                Slider(value: $store.docks[index].cornerRadius, in: 0...40, step: 2)
                Text("\(Int(store.docks[index].cornerRadius)) px").font(.caption.monospacedDigit())
            }
            HStack {
                Text("Hover magnification").font(.caption)
                Slider(value: $store.docks[index].magnification, in: 1...1.5, step: 0.05)
                Text(store.docks[index].magnification.formatted(.number.precision(.fractionLength(2))) + "×").font(.caption.monospacedDigit())
            }
            DisclosureGroup("Icon and indicator details") {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Surface padding")
                        Slider(value: Binding(get: { store.docks[index].surfacePadding ?? 10 }, set: { store.docks[index].surfacePadding = $0 }), in: 4...24, step: 1)
                        Text("\(Int(store.docks[index].surfacePadding ?? 10)) pt").monospacedDigit()
                    }
                    Picker("Appearance", selection: Binding(get: { store.docks[index].colorMode ?? "default" }, set: { store.docks[index].colorMode = $0 })) {
                        Text("Theme default").tag("default")
                        Text("Follow system").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    Picker("System control tiles", selection: Binding(get: { store.docks[index].controlTileStyle ?? "soft" }, set: { store.docks[index].controlTileStyle = $0 })) {
                        Text("Soft").tag("soft")
                        Text("Outline").tag("outline")
                        Text("Icons only").tag("bare")
                    }
                    Toggle("Highlight hovered icons", isOn: Binding(get: { store.docks[index].hoverHighlight ?? false }, set: { store.docks[index].hoverHighlight = $0 }))
                    if store.docks[index].hoverHighlight == true {
                        HStack {
                            Text("Hover strength")
                            Slider(value: Binding(get: { store.docks[index].hoverHighlightStrength ?? 0.09 }, set: { store.docks[index].hoverHighlightStrength = $0 }), in: 0...0.3, step: 0.01)
                            Text("\(Int((store.docks[index].hoverHighlightStrength ?? 0.09) * 100))%").monospacedDigit()
                        }
                    }
                    if (store.docks[index].controlTileStyle ?? "soft") == "soft" {
                        HStack {
                            Text("Control tile contrast")
                            Slider(value: Binding(get: { store.docks[index].controlTileOpacity ?? 0.045 }, set: { store.docks[index].controlTileOpacity = $0 }), in: 0...0.3, step: 0.005)
                            Text("\(Int((store.docks[index].controlTileOpacity ?? 0.045) * 100))%").monospacedDigit()
                        }
                    }
                    Picker("Running indicator", selection: Binding(get: { store.docks[index].indicatorStyle ?? "pill" }, set: { store.docks[index].indicatorStyle = $0 })) {
                        Text("Pill").tag("pill")
                        Text("Dot").tag("dot")
                        Text("Line").tag("line")
                    }
                    HStack {
                        Text("Indicator size")
                        Slider(value: Binding(get: { store.docks[index].indicatorScale ?? 1 }, set: { store.docks[index].indicatorScale = $0 }), in: 0.5...2, step: 0.1)
                        Text((store.docks[index].indicatorScale ?? 1).formatted(.number.precision(.fractionLength(1))) + "×").monospacedDigit()
                    }
                    Toggle("Use accent for running indicators", isOn: Binding(get: { store.docks[index].indicatorUsesAccent ?? false }, set: { store.docks[index].indicatorUsesAccent = $0 }))
                }.padding(.top, 10)
            }
            Toggle("Show running-app indicators", isOn: $store.docks[index].showRunningIndicators)
            Text("Right-click a running app for its windows, Hide, and Quit. Liquid Glass uses the native material on macOS 26 and later. Clear shows more of the background. Earlier versions use frosted glass.")
                .font(.caption).foregroundStyle(.secondary)
        }.modifier(StudioCard())
    }

    private func motionControls(_ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionTitle("Reveal and animation", subtitle: "Set when the dock appears and how it moves.")
            Toggle("Automatically hide and show this dock", isOn: $store.docks[index].automaticallyHides)
            Toggle("Animate opening apps", isOn: $store.docks[index].animatesAppLaunch)
            Picker("Recent apps", selection: $store.docks[index].recentAppCount) {
                Text("Off").tag(0)
                ForEach(1...6, id: \.self) { count in Text("\(count)").tag(count) }
            }
            Text("Recent apps appear after your pinned items during this Odock session.")
                .font(.caption).foregroundStyle(.secondary)
            DisclosureGroup("Animation and timing") {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Animation", selection: $store.docks[index].animationStyle) {
                        ForEach(DockAnimationStyle.allCases) { style in Text(style.title).tag(style) }
                    }.pickerStyle(.segmented)
                    timingSlider("Reveal delay", subtitle: "How long to stay at the screen edge before revealing.",
                                 value: $store.docks[index].revealDelay, range: 0...1.5)
                        .disabled(!store.docks[index].automaticallyHides)
                    timingSlider("Animation duration", subtitle: "Shorter is faster. Longer is a gentler rise.",
                                 value: $store.docks[index].animationDuration, range: 0.1...1.2)
                        .disabled(store.docks[index].animationStyle == .instant)
                    timingSlider("Hide delay", subtitle: "How long to wait after your pointer leaves.",
                                 value: $store.docks[index].hideDelay, range: 0...1)
                        .disabled(!store.docks[index].automaticallyHides)
                }.padding(.top, 10)
            }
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
            Slider(value: value, in: range, step: 0.05).accessibilityLabel(title)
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
                Toggle("Category collapsed", isOn: Binding(get: { item.categoryCollapsed ?? false }, set: { item.categoryCollapsed = $0 }))
                .disabled(item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Text("Leave the name empty for a plain divider.").font(.caption).foregroundStyle(.secondary)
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
