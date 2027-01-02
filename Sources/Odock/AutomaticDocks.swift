import AppKit
import CoreServices
import SQLite3
import Combine

enum AutomaticSource: String, Codable, CaseIterable {
    case brave, apps

    var title: String { self == .brave ? "Brave history" : "Frequent apps" }
    var limit: Int { self == .brave ? 5 : 8 }

    func merge(_ ranked: [DockItem], into existing: [DockItem]) -> [DockItem] {
        let pinned = existing.filter { $0.automaticItem != true || $0.favorite == true }
        var seen = Set(pinned.map(\.target))
        var result = pinned
        for candidate in ranked where seen.insert(candidate.target).inserted {
            guard result.count < pinned.count + limit else { break }
            var item = existing.first { $0.automaticItem == true && $0.target == candidate.target } ?? candidate
            item.automaticItem = true
            result.append(item)
        }
        return result
    }
}

enum UsageRanking {
    static let braveRoot = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/BraveSoftware/Brave-Browser")

    static func historyFile() throws -> URL {
        if let bookmark = UserDefaults.standard.data(forKey: "OdockBraveHistoryBookmark") {
            var stale = false
            return try URL(resolvingBookmarkData: bookmark, options: [.withoutUI], bookmarkDataIsStale: &stale)
        }
        let data = try Data(contentsOf: braveRoot.appendingPathComponent("Local State"))
        let state = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let profile = state?["profile"] as? [String: Any]
        let name = profile?["last_used"] as? String ?? "Default"
        guard !name.contains("/"), name != ".." else { throw CocoaError(.fileReadCorruptFile) }
        return braveRoot.appendingPathComponent(name).appendingPathComponent("History")
    }

    static func websites(at file: URL, now: Date = Date()) throws -> [DockItem] {
        do {
            return try readHistory(file, now: now, singleFile: false)
        } catch {
            // A file picker grant can cover History without its SQLite journal.
            // Only use this fallback for an explicitly chosen, readable file.
            guard UserDefaults.standard.data(forKey: "OdockBraveHistoryBookmark") != nil else { throw error }
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            let header = try handle.read(upToCount: 100)
            guard let header, header.count == 100, header[18] == 1, header[19] == 1 else { throw error }
            let result = try readHistory(file, now: now, singleFile: true)
            try handle.seek(toOffset: 0)
            guard try handle.read(upToCount: 100) == header else { throw CocoaError(.fileReadUnknown) }
            return result
        }
    }

    private static func readHistory(_ file: URL, now: Date, singleFile: Bool) throws -> [DockItem] {
        var database: OpaquePointer?
        let location = singleFile ? file.absoluteString + "?immutable=1" : file.path
        let flags = SQLITE_OPEN_READONLY | (singleFile ? SQLITE_OPEN_URI : 0)
        let status = sqlite3_open_v2(location, &database, flags, nil)
        defer { sqlite3_close(database) }
        guard status == SQLITE_OK else { throw CocoaError(.fileReadNoPermission) }
        sqlite3_busy_timeout(database, 1000)
        let sql = """
        SELECT urls.url, visits.visit_time FROM visits JOIN urls ON urls.id = visits.url
        WHERE visits.visit_time >= ? AND urls.hidden = 0
        AND (visits.transition & 255) NOT IN (3,4,9,10)
        ORDER BY visits.visit_time DESC LIMIT 30000
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw CocoaError(.fileReadCorruptFile)
        }
        defer { sqlite3_finalize(statement) }
        let days = 30.0
        let cutoff = (now.timeIntervalSince1970 + 11644473600 - days * 86400) * 1_000_000
        sqlite3_bind_int64(statement, 1, Int64(cutoff))
        var visits: [String: Set<Int64>] = [:]
        var origins: [String: String] = [:]
        let excluded: Set<String> = ["accounts","login","auth","signin","sso","checkout","payments","pay","secure"]
        var step = sqlite3_step(statement)
        while step == SQLITE_ROW {
            defer { step = sqlite3_step(statement) }
            guard let bytes = sqlite3_column_text(statement, 0),
                  let url = URL(string: String(cString: bytes)), url.scheme == "https",
                  let host = url.host?.lowercased(), host.contains("."), url.port == nil,
                  let first = host.split(separator: ".").first, !excluded.contains(String(first)),
                  host.last?.isLetter == true, !host.hasSuffix(".local") else { continue }
            let key = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
            // Count each site once per 15 minutes so page reloads don't dominate.
            visits[key, default: []].insert(sqlite3_column_int64(statement, 1) / 900_000_000)
            if origins[key] == nil { origins[key] = "https://" + host + "/" }
        }
        guard step == SQLITE_DONE else { throw CocoaError(.fileReadUnknown) }
        let names = ["mail.google.com":"Gmail", "chatgpt.com":"ChatGPT", "youtube.com":"YouTube",
                     "github.com":"GitHub", "dailyobjects.com":"DailyObjects"]
        return visits.keys.sorted { lhs, rhs in
            let a = visits[lhs] ?? [], b = visits[rhs] ?? []
            if a.count != b.count { return a.count > b.count }
            if a.max() != b.max() { return (a.max() ?? 0) > (b.max() ?? 0) }
            return lhs < rhs
        }.prefix(40).compactMap { host in
            guard let origin = origins[host] else { return nil }
            return DockItem(name: names[host] ?? host, kind: .website, target: origin)
        }
    }

    static func applications(usage: [String: Int]) -> [DockItem] {
        let manager = FileManager.default
        let directories = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                           manager.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path]
        var paths = Set(usage.keys)
        for directory in directories {
            let files = try? manager.contentsOfDirectory(at: URL(fileURLWithPath: directory), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
            for file in files ?? [] where file.pathExtension == "app" { paths.insert(file.path) }
        }
        var scores: [String: Double] = [:]
        for path in paths where manager.fileExists(atPath: path) && path.hasSuffix(".app") {
            guard let bundle = Bundle(path: path), bundle.bundleIdentifier != "com.odock.app" else { continue }
            let metadata = MDItemCreate(nil, path as CFString)
            let launches = metadata.flatMap { MDItemCopyAttribute($0, "kMDItemUseCount" as CFString) as? NSNumber }?.doubleValue ?? 0
            let switches = usage[path] ?? 0
            if launches > 0 || switches > 0 {
                scores[path] = log2(1 + launches) + 2 * log2(1 + Double(switches))
            }
        }
        return scores.keys.sorted { a, b in
            scores[a] == scores[b] ? a < b : scores[a, default: 0] > scores[b, default: 0]
        }.prefix(40).map { path in
            DockItem(name: URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent,
                     kind: .application, target: path)
        }
    }
}

@MainActor
final class AutomaticDocks {
    private let store: DockStore
    private var timer: Timer?
    private var observers = Set<AnyCancellable>()
    private var refreshing = false
    private var pending = false
    private let usageKey = "OdockDailyAppCounts"

    init(store: DockStore) {
        self.store = store
        store.refreshAutomatic = { [weak self] in self?.refresh() }
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        timer?.tolerance = 15
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] note in
                guard let self, self.sources.contains(.apps),
                      let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      app.activationPolicy == .regular, app.bundleIdentifier != "com.odock.app",
                      let path = app.bundleURL?.path else { return }
                if UserDefaults.standard.bool(forKey:"predict") {
                    let key = "usageHour" + String(Calendar.current.component(.hour,from:Date()) / 4)
                    var weights = UserDefaults.standard.dictionary(forKey:key) as? [String:Int] ?? [:]
                    weights[path,default:0] += 1
                    UserDefaults.standard.set(weights,forKey:key)
                }
                var counts = self.dailyCounts()
                counts[self.today, default: [:]][path, default: 0] += 1
                UserDefaults.standard.set(counts, forKey: self.usageKey)
            }.store(in: &observers)
        store.$savedDocks.map { docks in docks.compactMap(\.activeSource) }
            .removeDuplicates().dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }.store(in: &observers)
        store.$activeProfileID.dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }.store(in: &observers)
        refresh()
    }

    private var sources: Set<AutomaticSource> {
        Set(store.docks.compactMap(\.activeSource))
    }

    private var today: String { String(Int(Date().timeIntervalSince1970 / 86400)) }

    private func dailyCounts() -> [String: [String: Int]] {
        let counts = UserDefaults.standard.dictionary(forKey: usageKey) as? [String: [String: Int]] ?? [:]
        let day = Int(today) ?? 0
        return counts.filter { (day - 29...day).contains(Int($0.key) ?? -1) }
    }

    private func refresh() {
        guard !sources.isEmpty else { return }
        guard !refreshing else { pending = true; return }
        refreshing = true
        let requested = sources
        let profile = store.activeProfileID
        var usage: [String: Int] = [:]
        if requested.contains(.apps) {
            for counts in dailyCounts().values {
                for (path, count) in counts { usage[path, default: 0] += count }
            }
        }
        if UserDefaults.standard.bool(forKey:"predict") {
            let key = "usageHour" + String(Calendar.current.component(.hour,from:Date()) / 4)
            for (path,count) in UserDefaults.standard.dictionary(forKey:key) as? [String:Int] ?? [:] {
                if usage[path] != nil { usage[path,default:0] += 4 * min(100,count) }
            }
        }
        let counts = usage
        Task {
            let ranked = await Task.detached(priority: .utility) {
                var results: [AutomaticSource: [DockItem]] = [:]
                if requested.contains(.apps) { results[.apps] = UsageRanking.applications(usage: counts) }
                if requested.contains(.brave) {
                    do {
                        results[.brave] = try UsageRanking.websites(at: UsageRanking.historyFile())
                    } catch {
                        let failure = error as NSError
                        NSLog("Odock history refresh failed (%@ %ld)", failure.domain, failure.code)
                    }
                }
                return results
            }.value
            if profile == store.activeProfileID && !store.arranging && store.draggingItemID == nil {
                for source in requested {
                    if let items = ranked[source], !items.isEmpty {
                        store.refreshStatus[source] = "Updated " + Date().formatted(date: .omitted, time: .shortened)
                    } else if ranked[source] == nil {
                        store.refreshStatus[source] = "History unavailable. Choose Brave’s History file to reconnect."
                    } else {
                        store.refreshStatus[source] = "No recent results. Keeping previous items."
                    }
                }
                store.applyAutomaticItems(ranked)
            }
            refreshing = false
            if pending { pending = false; refresh() }
        }
    }
}
