import AppKit
import SwiftUI

struct FolderBrowser: View {
    @ViewState private var directory: URL
    @ViewState private var entries: [URL] = []
    @ViewState private var failure: String?
    let iconSize: CGFloat
    @ViewState private var hovered: String?
    @AppStorage("folderBrowserUsesList") private var usesList = false
    init(path: String, iconSize: CGFloat) {
        self.iconSize = iconSize
        _directory = ViewState(initialValue: URL(fileURLWithPath: path))
    }

    private var cellWidth: CGFloat { iconSize + 42 }
    private var cellHeight: CGFloat { iconSize + 52 }
    private var gridHeight: CGFloat {
        min(420, usesList ? CGFloat(max(1, entries.count)) * 40 : CGFloat(max(1, (entries.count + 2) / 3)) * (cellHeight + 8))
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Button { directory.deleteLastPathComponent() } label: { Image(systemName: "chevron.left").frame(width: 24, height: 24) }
                    .disabled(directory.path == "/").help("Parent folder")
                Spacer(minLength: 0)
                VStack(spacing: 3) {
                    Text(directory.lastPathComponent.isEmpty ? "/" : directory.lastPathComponent)
                        .font(.subheadline.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                    Text("\(entries.count) items").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button { usesList.toggle() } label: {
                    Image(systemName: usesList ? "square.grid.2x2" : "list.bullet").frame(width: 24, height: 24)
                }.help(usesList ? "Show as grid" : "Show as list")
                    .accessibilityLabel(usesList ? "Show as grid" : "Show as list")
                Button { NSWorkspace.shared.open(directory) } label: {
                    Image(systemName: "arrow.up.right.square").frame(width: 24, height: 24)
                }.help("Open in Finder").accessibilityLabel("Open in Finder")
            }
            Divider()
            if Feature.on("folders") {
                Label("Drop to copy here",systemImage:"doc.on.doc").font(.caption).frame(maxWidth:.infinity).padding(8).background(.quaternary,in:RoundedRectangle(cornerRadius:8))
                  .dropDestination(for:URL.self) { urls,_ in return FileActions.copy(urls,to:directory) }
            }
            if let failure { Text(failure).font(.caption).foregroundStyle(.secondary).padding() }
            if !entries.isEmpty {
            ScrollView {
                if usesList {
                    LazyVStack(spacing: 4) {
                        ForEach(entries, id: \.path) { url in
                            Button { open(url) } label: {
                                HStack(spacing: 10) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                        .resizable().scaledToFit().frame(width: 24, height: 24)
                                    Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                    Spacer(minLength: 0)
                                }.padding(.horizontal, 8).frame(height: 36).contentShape(Rectangle())
                                    .background(hovered == url.path ? Color.primary.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 8))
                            }.buttonStyle(.plain).modifier(FilePreview(path:url.path)).onHover { hovered = $0 ? url.path : nil }
                        }
                    }
                } else {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(cellWidth), spacing: 4), count: 3), spacing: 8) {
                    ForEach(entries, id: \.path) { url in
                        Button {
                            open(url)
                        } label: {
                            tile(name: url.lastPathComponent, key: url.path) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                    .resizable().scaledToFit()
                            }
                        }.buttonStyle(.plain).modifier(FilePreview(path:url.path)).help(url.lastPathComponent)
                    }

                }
                }
            }.frame(height: gridHeight)
            }
            if entries.isEmpty && failure == nil {
                Text("This folder is empty").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: cellWidth * 3 + 8 + 28)
        .background(DockTheme.canvas)
        .tint(DockTheme.accent)
        .preferredColorScheme(.dark)
        .task(id: directory) {
            do {
                entries = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles])
                    .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
                failure = nil
            } catch { entries = []; failure = error.localizedDescription }
        }
    }

    private func open(_ url: URL) {
        if Self.browsable(url) { directory = url }
        else if NSWorkspace.shared.open(url) { DockExtras.shared.remember(DockItem(name:url.lastPathComponent,kind:.file,target:url.path)) }
        else { failure = "Could not open \(url.lastPathComponent)." }
    }

    private func tile<Icon: View>(name: String, key: String, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(spacing: 7) {
            icon().frame(width: iconSize, height: iconSize)
            Text(name).font(.system(size: min(13, max(10, iconSize * 0.28))))
                .lineLimit(2).multilineTextAlignment(.center).truncationMode(.middle)
                .frame(height: 30, alignment: .top)
        }
        .padding(.top, 8)
        .frame(width: cellWidth, height: cellHeight, alignment: .top)
        .background(hovered == key ? Color.white.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 10))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onHover { hovered = $0 ? key : nil }
    }

    static func browsable(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]) else { return false }
        return values.isDirectory == true && values.isPackage != true
    }
}
