import SwiftUI
import AppKit

struct DockLibraryEntry: Identifiable {
    let id: String
    let category: String
    let detail: String
    let template: DockItem

    var available: Bool {
        template.kind != .application || FileManager.default.fileExists(atPath: template.target)
    }
}

enum DockLibrary {
    static var entries: [DockLibraryEntry] {
        var result: [DockLibraryEntry] = []
        func append(_ category: String, _ detail: String, _ item: DockItem) {
            result.append(DockLibraryEntry(id: category + ":" + item.target + ":" + item.name, category: category, detail: detail, template: item))
        }
        let apps = [
            "Finder|/System/Library/CoreServices/Finder.app",
            "Safari|/Applications/Safari.app",
            "Mail|/System/Applications/Mail.app",
            "Calendar|/System/Applications/Calendar.app",
            "Reminders|/System/Applications/Reminders.app",
            "Notes|/System/Applications/Notes.app",
            "Messages|/System/Applications/Messages.app",
            "FaceTime|/System/Applications/FaceTime.app",
            "Maps|/System/Applications/Maps.app",
            "Photos|/System/Applications/Photos.app",
            "Music|/System/Applications/Music.app",
            "Podcasts|/System/Applications/Podcasts.app",
            "TV|/System/Applications/TV.app",
            "Books|/System/Applications/Books.app",
            "App Store|/System/Applications/App Store.app",
            "System Settings|/System/Applications/System Settings.app",
            "Shortcuts|/System/Applications/Shortcuts.app",
            "Calculator|/System/Applications/Calculator.app",
            "Dictionary|/System/Applications/Dictionary.app",
            "Preview|/System/Applications/Preview.app",
            "TextEdit|/System/Applications/TextEdit.app",
            "QuickTime Player|/System/Applications/QuickTime Player.app",
            "Voice Memos|/System/Applications/VoiceMemos.app",
            "Clock|/System/Applications/Clock.app",
            "Weather|/System/Applications/Weather.app",
            "Stocks|/System/Applications/Stocks.app",
            "Home|/System/Applications/Home.app",
            "Contacts|/System/Applications/Contacts.app",
            "Freeform|/System/Applications/Freeform.app",
            "Passwords|/System/Applications/Passwords.app",
            "Terminal|/System/Applications/Utilities/Terminal.app",
            "Activity Monitor|/System/Applications/Utilities/Activity Monitor.app",
            "Disk Utility|/System/Applications/Utilities/Disk Utility.app",
            "Console|/System/Applications/Utilities/Console.app",
            "Keychain Access|/System/Applications/Utilities/Keychain Access.app",
            "Screenshot|/System/Applications/Utilities/Screenshot.app",
            "Digital Color Meter|/System/Applications/Utilities/Digital Color Meter.app",
            "Audio MIDI Setup|/System/Applications/Utilities/Audio MIDI Setup.app",
            "Script Editor|/System/Applications/Utilities/Script Editor.app",
            "Bluetooth File Exchange|/System/Applications/Utilities/Bluetooth File Exchange.app"
        ]
        for line in apps {
            let parts = line.components(separatedBy: "|")
            var path = parts[1]
            if !FileManager.default.fileExists(atPath: path) {
                let alternate = "/Applications/" + URL(fileURLWithPath: path).lastPathComponent
                if FileManager.default.fileExists(atPath: alternate) { path = alternate }
            }
            append("Mac apps", "Open the installed Mac app.", DockItem(name: parts[0], kind: .application, target: path))
        }
        for control in SystemControlKind.allCases {
            append("System controls", "Open the \(control.title) dock control.", DockItem(name: control.title, kind: .systemControl, target: control.rawValue))
        }
        for widget in DockWidget.allCases {
            append("Widgets", "Live tile. Edit after adding to customize its options.", DockItem(name: widget.title, kind: .widget, target: widget.rawValue, columnSpan: 3, rowSpan: 3))
        }
        let folders: [(String, FileManager.SearchPathDirectory)] = [
            ("Downloads", .downloadsDirectory), ("Documents", .documentDirectory), ("Desktop", .desktopDirectory),
            ("Pictures", .picturesDirectory), ("Music folder", .musicDirectory), ("Movies", .moviesDirectory),
            ("Applications", .applicationDirectory)
        ]
        for (name, directory) in folders {
            if let url = FileManager.default.urls(for: directory, in: .userDomainMask).first {
                append("Folders", "Browse files directly from the dock.", DockItem(name: name, kind: .file, target: url.path))
            }
        }
        append("Folders", "Browse your home folder.", DockItem(name: "Home folder", kind: .file, target: FileManager.default.homeDirectoryForCurrentUser.path))
        append("Folders", "Newest files in Downloads.", DockItem(name: "Recent Downloads", kind: .smartFolder, target: "", smartFolderMode: .downloads))
        append("Folders", "Screenshots on your Desktop.", DockItem(name: "Recent Screenshots", kind: .smartFolder, target: "", smartFolderMode: .screenshots))
        let keys: [(String, UInt16, String, Bool, Bool, Bool)] = [
            ("Copy",8,"C",true,false,false), ("Paste",9,"V",true,false,false),
            ("Cut",7,"X",true,false,false), ("Undo",6,"Z",true,false,false),
            ("Redo",6,"Z",true,false,true), ("Select all",0,"A",true,false,false),
            ("Find",3,"F",true,false,false), ("Save",1,"S",true,false,false),
            ("New document",45,"N",true,false,false), ("Open document",31,"O",true,false,false),
            ("Print",35,"P",true,false,false), ("Close window",13,"W",true,false,false),
            ("New tab",17,"T",true,false,false), ("Reopen tab",17,"T",true,false,true),
            ("Reload",15,"R",true,false,false), ("Zoom in",24,"+",true,false,false),
            ("Zoom out",27,"−",true,false,false), ("Actual size",29,"0",true,false,false),
            ("Hide app",4,"H",true,false,false), ("Minimize window",46,"M",true,false,false),
            ("Spotlight",49,"Space",true,false,false), ("Emoji picker",49,"Space",true,true,false),
            ("Full screen",3,"F",true,true,false), ("App preferences",43,",",true,false,false),
            ("Paste matching style",9,"V",true,false,true)
        ]
        for (name, code, label, command, control, shift) in keys {
            var item = DockItem(name: name, kind: .shortcut, target: "", keyCode: code, command: command, control: control, shift: shift, shortcutLabel: label)
            if name == "Paste matching style" { item.option = true }
            append("Keyboard actions", "Sends \(item.keyLabel) to the focused app. Requires Accessibility access. App support varies.", item)
        }
        for (name, widgets) in [
            ("Focus stack", ["focusTimer","notes","reminders"]),
            ("System stack", ["battery","memory","systemLoad"]),
            ("Time stack", ["clock","worldClock","monthCalendar"]),
            ("Work stack", ["events","reminders","dropShelf"])
        ] {
            append("Stacks & layout", "Switch between \(widgets.joined(separator: ", ")).", DockItem(name: name, kind: .widget, target: widgets[0], columnSpan: 3, rowSpan: 3, stackedWidgets: Array(widgets.dropFirst())))
        }
        append("Stacks & layout", "A plain line between groups.", DockItem(name: "", kind: .separator, target: ""))
        append("Stacks & layout", "Adjustable empty grid space.", DockItem(name: "Spacer", kind: .spacer, target: "", columnSpan: 1, rowSpan: 1))
        return result
    }
}

struct DockLibraryView: View {
    @ObservedObject var store: DockStore
    let dockID: UUID
    @Environment(\.dismiss) private var dismiss
    @ViewState private var query = ""
    @ViewState private var category = "All"
    @ViewState private var selectedID: String?
    private let entries = DockLibrary.entries

    private var filtered: [DockLibraryEntry] {
        entries.filter {
            (category == "All" || category == $0.category) &&
            (query.isEmpty || ($0.template.name + " " + $0.category + " " + $0.detail).localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                StudioIcon(symbol: "square.grid.2x2", selected: true, size: 38)
                Text("Dock library").font(.title2.weight(.semibold))
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(StudioButtonStyle()).keyboardShortcut(.cancelAction)
            }.padding(18).background(DockTheme.sidebar)
            Divider()
            HStack(spacing: 0) {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Search \(entries.count) items", text: $query).textFieldStyle(.plain)
                    }
                    .padding(9).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                    Picker("Category", selection: $category) {
                        Text("All").tag("All")
                        ForEach(Array(Set(entries.map(\.category))).sorted(), id: \.self) { Text($0).tag($0) }
                    }
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(filtered) { entry in
                                Button { selectedID = entry.id } label: {
                                    HStack(spacing: 10) {
                                        StudioIcon(symbol: entry.template.kind.symbol, selected: selectedID == entry.id)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(title(entry)).font(.subheadline.weight(.semibold))
                                            Text(entry.available ? entry.category : "Unavailable on this Mac")
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(7)
                                    .background(selectedID == entry.id ? DockTheme.accent.opacity(0.12) : .clear,
                                                in: RoundedRectangle(cornerRadius: 9))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(selectedID == entry.id ? [.isSelected] : [])
                            }
                        }
                    }
                }.padding(16).frame(width: 300).background(DockTheme.sidebar)
                Divider()
                if let entry = filtered.first(where: { $0.id == selectedID }) {
                    detail(entry)
                } else {
                    ContentUnavailableView(filtered.isEmpty ? "No matching items" : "Select an item",
                                           systemImage: filtered.isEmpty ? "magnifyingglass" : "square.dashed")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .frame(width: 674, height: 544)
        .background(DockTheme.canvas)
    }

    private func title(_ entry: DockLibraryEntry) -> String {
        entry.template.name.isEmpty ? "Separator" : entry.template.name
    }

    private func detail(_ entry: DockLibraryEntry) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Group {
                if entry.template.kind == .widget {
                    WidgetStackTile(item: entry.template, size: 44, dimensions: CGSize(width: 160, height: 160))
                        .allowsHitTesting(false)
                } else {
                    ItemIcon(item: entry.template, size: 72)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 178)
            .modifier(StudioCard(padding: 8))
            Text(title(entry)).font(.title2.weight(.semibold))
            Text(entry.detail).foregroundStyle(.secondary)
            if !entry.template.target.isEmpty && entry.template.kind != .widget {
                Text(entry.template.target).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Spacer()
            Button(alreadyAdded(entry) ? "Added to dock" : "Add to dock") {
                guard let index = store.docks.firstIndex(where: { $0.id == dockID }) else { return }
                var item = entry.template
                item.id = UUID()
                store.docks[index].items.append(item)
            }.buttonStyle(StudioButtonStyle(emphasized: true)).disabled(!entry.available || alreadyAdded(entry))
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func alreadyAdded(_ entry: DockLibraryEntry) -> Bool {
        guard entry.template.kind != .separator && entry.template.kind != .spacer else { return false }
        return store.docks.first(where: { $0.id == dockID })?.items.contains {
            $0.kind == entry.template.kind && $0.target == entry.template.target &&
            $0.keyCode == entry.template.keyCode && $0.command == entry.template.command &&
            $0.control == entry.template.control && $0.option == entry.template.option && $0.shift == entry.template.shift &&
            $0.stackedWidgets == entry.template.stackedWidgets
        } ?? false
    }
}
