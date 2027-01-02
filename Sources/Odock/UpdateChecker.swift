import AppKit
import SwiftUI

struct GitHubUpdate: Decodable {
    struct Asset: Decodable {
        let name: String
        let browser_download_url: URL
        let size: Int
    }
    let tag_name: String
    let html_url: URL
    let assets: [Asset]
}

@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()
    var preflight: (() throws -> Void)?
    @Published var checking = false
    @Published var fraction = 0.0
    @Published var downloading = false
    @Published var message = "Check GitHub for a newer version."
    @Published var release: GitHubUpdate?
    @Published var downloadedURL: URL?
    var currentVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0" }
    var available: Bool { release.map { Self.isNewer($0.tag_name, than: currentVersion) } ?? false }
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        func parts(_ value: String) -> [Int]? {
            let cleaned = value.hasPrefix("v") ? String(value.dropFirst()) : value
            let values = cleaned.split(separator: ".")
            guard values.count == 3 else { return nil }
            let numbers = values.compactMap { Int($0) }
            return numbers.count == 3 ? numbers : nil
        }
        guard let lhs = parts(candidate), let rhs = parts(current) else { return false }
        return rhs.lexicographicallyPrecedes(lhs)
    }
    func check() {
        guard !checking, !downloading else { return }
        checking = true
        message = "Checking GitHub…"
        Task {
            defer { checking = false }
            do {
                var request = URLRequest(url: URL(string: "https://api.github.com/repos/atulvjd/Odock/releases/latest")!)
                request.timeoutInterval = 20
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                request.setValue("Odock", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw URLError(.badServerResponse) }
                let update = try JSONDecoder().decode(GitHubUpdate.self, from: data)
                guard update.html_url.host == "github.com" else { throw URLError(.badURL) }
                release = update
                message = available ? "\(update.tag_name) is available." : "You’re up to date (\(currentVersion))."
            } catch { message = "Could not check for updates: \(error.localizedDescription)" }
        }
    }
    func download() {
        do { try preflight?() } catch { message = "Check your layout in Protection before updating. " + error.localizedDescription; return }
        guard available, !downloading, let release,
              let asset = release.assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") }),
              asset.browser_download_url.scheme == "https", asset.browser_download_url.host == "github.com",
              asset.browser_download_url.path.hasPrefix("/atulvjd/Odock/releases/download/") else {
            message = "No compatible DMG is attached to this release."; return
        }
        fraction = 0
        downloading = true
        message = "Downloading \(asset.name)…"
        Task {
            defer { downloading = false }
            do {
                let (temporary,response) = try await URLSession.shared.download(from:asset.browser_download_url,delegate:DownloadMeter { amount in
                    Task { @MainActor in self.fraction=amount }
                })
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw URLError(.badServerResponse) }
                let size = (try FileManager.default.attributesOfItem(atPath: temporary.path)[.size] as? NSNumber)?.intValue
                guard size == asset.size else { throw URLError(.cannotDecodeContentData) }
                let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
                let safeName = URL(fileURLWithPath: asset.name).lastPathComponent
                var destination = downloads.appendingPathComponent(safeName)
                if FileManager.default.fileExists(atPath: destination.path) {
                    destination = downloads.appendingPathComponent("\(UUID().uuidString.prefix(8))-\(safeName)")
                }
                try FileManager.default.moveItem(at: temporary, to: destination)
                fraction = 1
                downloadedURL = destination
                message = "Downloaded. Open the DMG, quit Odock, then drag the new app into Applications."
            } catch { message = "Download failed: \(error.localizedDescription)" }
        }
    }
}

struct UpdatesPanel: View {
    @ObservedObject private var updater = UpdateChecker.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("Odock Updates", systemImage: "arrow.down.circle").font(.title2.bold())
            Text("Installed version \(updater.currentVersion)").foregroundStyle(.secondary)
            Text(updater.message).textSelection(.enabled)
            if updater.downloading { ProgressView(value:updater.fraction) } else if updater.checking { ProgressView().controlSize(.small) }
            HStack {
                Button("Check for updates") { updater.check() }.disabled(updater.checking || updater.downloading)
                if updater.available {
                    Button("Download DMG") { updater.download() }.disabled(updater.downloading).buttonStyle(.borderedProminent)
                }
            }
            if let release = updater.release { Link("Release notes ↗", destination: release.html_url) }
            if let url = updater.downloadedURL {
                HStack {
                    Button("Open downloaded DMG") { NSWorkspace.shared.open(url) }
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                }
            }
            Text("Updates download from atulvjd/Odock on GitHub. Installation is manual; your saved configuration is kept separately from the app.").font(.caption).foregroundStyle(.secondary)
        }.padding(24).frame(width: 440).preferredColorScheme(.dark)
    }
}

private final class DownloadMeter:NSObject,URLSessionDownloadDelegate,@unchecked Sendable {
    let progress:@Sendable(Double)->Void
    init(_ progress:@escaping @Sendable(Double)->Void){ self.progress=progress }
    func urlSession(_ session:URLSession, downloadTask:URLSessionDownloadTask,didFinishDownloadingTo location:URL){}
    func urlSession(_ session:URLSession, downloadTask:URLSessionDownloadTask,didWriteData bytesWritten:Int64,totalBytesWritten:Int64,totalBytesExpectedToWrite:Int64) {
        if totalBytesExpectedToWrite>0 {progress(min(1,Double(totalBytesWritten)/Double(totalBytesExpectedToWrite)))}
    }
}
