import SwiftUI

struct ProductivityWidget: View {
    let kind: DockWidget
    let tileSize: CGSize
    var opened: (Bool) -> Void
    @ObservedObject private var store = ProductivityStore.shared
    @ViewState private var showing = false
    @ViewState private var clips = false
    private var notes: Bool { kind == .notes }
    var body: some View {
        Button { showing.toggle() } label: {
            VStack(alignment: .leading, spacing: 7) {
                Label(notes ? "QUICK NOTES" : "CLIPBOARD", systemImage: notes ? "note.text" : "doc.on.clipboard")
                    .font(.system(size: 9, weight: .semibold)).foregroundStyle(notes ? .yellow : .cyan)
                Text(notes ? "\(store.notes.count) notes" : "\(store.history.count) clips")
                    .font(.system(size: tileSize.height > 80 ? 20 : 13, weight: .semibold, design: .rounded))
                if tileSize.height > 80 {
                    Text(notes ? store.notes.first?.title ?? "Capture a thought" : store.monitoring ? "Recording text copies" : "History paused")
                        .font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(2)
                }
            }.padding(10).frame(width: tileSize.width, height: tileSize.height, alignment: .leading)
            .background((notes ? Color.yellow : Color.cyan).opacity(0.1), in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.08)))
        }.buttonStyle(.plain)
        .popover(isPresented: $showing) {
            VStack(spacing: 0) {
                if notes {
                    Picker("View", selection: $clips) {
                        Text("Notes").tag(false)
                        Text("Clipboard").tag(true)
                    }.labelsHidden().pickerStyle(.segmented).padding(12)
                }
                if notes && !clips { NotesPanel() } else { ClipboardPanel() }
            }
        }
        .onChange(of: showing) { _, value in opened(value) }
        .onDisappear { opened(false) }
    }
}

struct NotesPanel: View {
    @ObservedObject private var store = ProductivityStore.shared
    @ViewState private var selection: UUID?
    @ViewState private var search = ""
    @ViewState private var copied = false
    @ViewState private var deleting = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Quick Notes", systemImage: "note.text").font(.headline)
                Spacer()
                Button { selection = store.addNote() } label: { Label("New", systemImage: "plus") }
            }
            if let id = selection, let note = store.notes.first(where: { $0.id == id }) {
                HStack {
                    Button("All notes") { selection = nil }
                    Spacer()
                    Button(copied ? "Copied" : "Copy") { copied = store.copy(note.text) }
                    Button(role: .destructive) { deleting = true } label: { Image(systemName: "trash") }
                }
                TextEditor(text: Binding(get: { store.notes.first { $0.id == id }?.text ?? "" }, set: {
                    store.updateNote(id, text: $0); copied = false
                })).font(.body).frame(height: 290).scrollContentBackground(.hidden)
                    .padding(8).background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
                Text("Saves automatically on this Mac").font(.caption).foregroundStyle(.secondary)
            } else {
                TextField("Search notes", text: $search).textFieldStyle(.roundedBorder)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(store.notes.filter { search.isEmpty || $0.text.localizedCaseInsensitiveContains(search) }) { note in
                            Button { selection = note.id; copied = false } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(note.title).font(.callout.weight(.medium)).lineLimit(1)
                                    Text(note.modified.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(.secondary)
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
                                    .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 9))
                            }.buttonStyle(.plain)
                        }
                        if store.notes.isEmpty { Text("Click New to capture your first note.").foregroundStyle(.secondary).padding() }
                    }
                }.frame(height: 300)
            }
            if let error = store.error { Text(error).font(.caption).foregroundStyle(.orange) }
        }.padding(18).frame(width: 390).background(DockTheme.panel).preferredColorScheme(.dark)
        .confirmationDialog("Delete this note?", isPresented: $deleting) {
            Button("Delete note", role: .destructive) {
                if let selection { store.deleteNote(selection) }
                selection = nil
            }
        }
    }
}

struct ClipboardPanel: View {
    @AppStorage("clipTTL") private var minutes=0
    @ViewState private var collection="All"
    @ViewState private var snippet=""
    let collections=["Snippets","Work","Personal"]
    @ObservedObject private var store = ProductivityStore.shared
    @ViewState private var search = ""
    @ViewState private var copiedID: UUID?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Clipboard History", systemImage: "doc.on.clipboard").font(.headline)
                Spacer()
                Toggle("Capture", isOn: Binding(get: { store.monitoring }, set: { store.setMonitoring($0) })).toggleStyle(.switch).labelsHidden().help("Pause or enable clipboard history")
            }
            Toggle("Include PNG images up to 2 MB", isOn: $store.captureImages)
            Text("50 clips in memory, including up to 10 images. Unmarked sensitive content may be captured. Clearing also removes pins.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Picker("Expire unpinned",selection:$minutes) {
                    ForEach([0,5,30,60,1440],id:\.self){Text($0==0 ? "Never":"\($0) min").tag($0)}
                }.onChange(of:minutes){store.expire(minutes:minutes)}
                Picker("View",selection:$collection){ForEach(["All"]+collections,id:\.self){Text($0)}}
            }
            HStack {
                TextField("New session snippet",text:$snippet)
                Button("Pin"){
                    store.record(snippet)
                    if let clip=store.history.first(where:{$0.text==snippet && $0.png==nil}) {store.collect(clip.id,"Snippets");snippet="";collection="Snippets"}
                }.disabled(snippet.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }
            TextField("Search copied text", text: $search).textFieldStyle(.roundedBorder)
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(store.history.filter { (collection=="All" || $0.collection==collection) && (search.isEmpty || $0.text.localizedCaseInsensitiveContains(search)) }) { entry in
                        HStack(alignment: .top) {
                            Button {
                                if store.reuse(entry) { copiedID = entry.id }
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    if let data = entry.png, let image = NSImage(data: data) {
                                        Image(nsImage: image).resizable().scaledToFit().frame(height: 64)
                                    } else { Text(entry.text).lineLimit(3).font(.callout) }
                                    if entry.uses > 0 { Text("Reused \(entry.uses)×").font(.caption2) }
                                    Text(copiedID == entry.id ? "Copied · Paste with ⌘V" : entry.date.formatted(date: .omitted, time: .shortened))
                                        .font(.caption2).foregroundStyle(.secondary)
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.buttonStyle(.plain)
                            if entry.png == nil {
                                Menu {
                                    ForEach(["Clean text","Uppercase","Lowercase","Extract links","Single line"],id:\.self) { name in
                                        Button(name) {
                                            let value = ClipTransform.apply(name,entry.text)
                                            if !value.isEmpty && store.copy(value) { copiedID = entry.id }
                                        }
                                    }
                                } label: { Image(systemName:"textformat") }.menuStyle(.borderlessButton).fixedSize()
                            }
                            Menu { ForEach(collections,id:\.self){ name in Button(name){store.collect(entry.id,name)} } } label:{ Image(systemName:"folder") }.menuStyle(.borderlessButton).fixedSize()
                            Button { store.pin(entry.id) } label: {
                                Image(systemName: entry.pinned ? "pin.fill" : "pin")
                            }.buttonStyle(.borderless).help(entry.pinned ? "Unpin" : "Pin")
                            Button { store.removeEntry(entry.id) } label: { Image(systemName: "xmark") }.buttonStyle(.borderless).help("Remove clip")
                        }.padding(10).background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 9))
                    }
                    if store.history.isEmpty {
                        Text(store.monitoring ? "Copy some text to start your history." : "Enable Capture to collect future text copies.")
                            .foregroundStyle(.secondary).padding()
                    }
                }
            }.frame(height: 280)
            HStack {
                Text(store.monitoring ? "Capturing" : "Paused").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Clear history", role: .destructive) { store.clearHistory() }.disabled(store.history.isEmpty)
            }
        }.padding(18).frame(width: 400).background(DockTheme.panel).preferredColorScheme(.dark)
    }
}
