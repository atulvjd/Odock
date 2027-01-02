import AppKit
import SwiftUI
import CryptoKit

struct GitHubUpdate: Decodable {
    struct Asset: Decodable {
        let name: String
        let browser_download_url: URL
        let size: Int
        let digest: String?

        func allowed(for tag:String) -> Bool {
            guard let digest, digest.range(of:"^sha256:[0-9a-f]{64}$", options:.regularExpression) != nil,
                  (1...268435456).contains(size), name == "Odock.dmg" else {return false}
            return browser_download_url.absoluteString == "https://github.com/atulvjd/Odock/releases/download/\(tag)/Odock.dmg"
        }

        func verify(_ file:URL) throws {
            let handle = try FileHandle(forReadingFrom:file)
            defer { try? handle.close() }
            var hash = SHA256()
            var total = 0
            while let chunk = try handle.read(upToCount:262144), !chunk.isEmpty {
                total += chunk.count
                guard total <= size else { throw URLError(.dataLengthExceedsMaximum) }
                hash.update(data:chunk)
            }
            let value = hash.finalize().map {String(format:"%02x",$0)}.joined()
            guard total == size, digest == "sha256:"+value else { throw URLError(.cannotDecodeContentData) }
        }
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
            let values = cleaned.split(separator: ".",omittingEmptySubsequences:false)
            guard values.count == 3, values.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
            let numbers = values.compactMap { Int($0) }
            return numbers.count == 3 ? numbers : nil
        }
        guard let lhs = parts(candidate), let rhs = parts(current) else { return false }
        return rhs.lexicographicallyPrecedes(lhs)
    }
    func check() {
        guard !checking, !downloading else { return }
        release = nil
        downloadedURL = nil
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
                guard update.html_url.absoluteString == "https://github.com/atulvjd/Odock/releases/tag/"+update.tag_name, Self.isNewer(update.tag_name,than:"0.0.0") else { throw URLError(.badURL) }
                release = update
                message = available ? "\(update.tag_name) is available." : "You’re up to date (\(currentVersion))."
            } catch { message = "Could not check for updates: \(error.localizedDescription)" }
        }
    }
    func download() {
        guard available,!checking,!downloading,let release,
              let asset=release.assets.first(where:{$0.allowed(for:release.tag_name)}) else {
            message="No compatible installer with a SHA-256 digest is available. Check the release notes."
            return
        }
        do {try preflight?()} catch {message="Could not back up the current layout. " + error.localizedDescription;return}
        downloadedURL=nil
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
                defer {try? FileManager.default.removeItem(at:temporary)}
                message="Verifying download…"
                try await Task.detached(priority:.utility) { try asset.verify(temporary) }.value
                let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
                let safeName = "Odock-"+release.tag_name+".dmg"
                var destination = downloads.appendingPathComponent(safeName)
                if FileManager.default.fileExists(atPath: destination.path) {
                    destination = downloads.appendingPathComponent("\(UUID().uuidString.prefix(8))-\(safeName)")
                }
                try FileManager.default.moveItem(at: temporary, to: destination)
                fraction = 1
                downloadedURL = destination
                message = "Checksum verified. Open the DMG, quit Odock, then drag the new app into Applications."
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
            Text("Odock checks the installer against GitHub’s SHA-256 digest and saves a layout backup before downloading. Installation is manual.").font(.caption).foregroundStyle(.secondary)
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
