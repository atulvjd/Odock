import AppKit
import SwiftUI

@MainActor
final class WebsiteIconCache {
    static let shared = WebsiteIconCache()
    private var images: [String: NSImage] = [:]
    private var pending: [String: Task<NSImage?, Never>] = [:]
    private var failed: [String: Date] = [:]

    func image(for target: String) async -> NSImage? {
        guard let url = URL(string: target.contains("://") ? target : "https://" + target),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host,
              let origin = URL(string: "\(scheme)://\(host.contains(":") ? "[\(host)]" : host)\(url.port.map { ":\($0)" } ?? "")/") else { return nil }
        let key = origin.absoluteString
        if let image = images[key] { return image }
        if let failure = failed[key], Date().timeIntervalSince(failure) < 300 { return nil }
        if let task = pending[key] { return await task.value }
        let task = Task<NSImage?, Never> {
            if let image = await Self.fetchImage(origin.appendingPathComponent("favicon.ico")) { return image }
            // Discover sites whose icons live at a different path or on their CDN.
            if let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: origin, timeoutInterval: 8)),
               let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
               data.count < 2_000_000, let html = String(data: data, encoding: .utf8) {
                for url in Self.iconLinks(html: html, base: response.url ?? origin).prefix(5) {
                    if let image = await Self.fetchImage(url) { return image }
                }
            }
            return await Self.fetchImage(origin.appendingPathComponent("apple-touch-icon.png"))
        }
        pending[key] = task
        let image = await task.value
        pending.removeValue(forKey: key)
        if let image { images[key] = image; failed.removeValue(forKey: key) }
        else { failed[key] = Date() }
        return image
    }

    private static func fetchImage(_ url: URL) async -> NSImage? {
        guard ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
              let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 8)),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              data.count <= 2_000_000 else { return nil }
        return NSImage(data: data)
    }

    static func iconLinks(html: String, base: URL) -> [URL] {
        guard let links = try? NSRegularExpression(pattern: "<link\\b[^>]*>", options: [.caseInsensitive]) else { return [] }
        let source = html as NSString
        return links.matches(in: html, range: NSRange(location: 0, length: source.length)).compactMap { match in
            let tag = source.substring(with: match.range)
            func attribute(_ name: String) -> String? {
                let pattern = "\\b" + name + "\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>]+))"
                guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                      let result = regex.firstMatch(in: tag, range: NSRange(location: 0, length: (tag as NSString).length)) else { return nil }
                for index in 1..<result.numberOfRanges where result.range(at: index).location != NSNotFound {
                    return (tag as NSString).substring(with: result.range(at: index))
                }
                return nil
            }
            guard let rel = attribute("rel")?.lowercased(),
                  rel.split(whereSeparator: { $0.isWhitespace }).contains(where: { $0 == "icon" || $0 == "apple-touch-icon" }),
                  let href = attribute("href"), let url = URL(string: href.replacingOccurrences(of: "&amp;", with: "&"), relativeTo: base)?.absoluteURL,
                  ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
            return url
        }
    }
}

struct WebsiteIcon: View {
    let target: String
    let size: CGFloat
    @ViewState private var image: NSImage?
    @ViewState private var darkBacking = false

    // Sample a small copy once when loading a light glyph on transparency.
    private static func needsContrast(_ image: NSImage) -> Bool {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8,
                                      bytesPerRow: 64, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else { return false }
        context.draw(cg, in: CGRect(x: 0, y: 0, width: 16, height: 16))
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        var alpha = 0, light = 0
        for i in stride(from: 0, to: 1024, by: 4) {
            alpha += Int(bytes[i+3])
            light += Int(min(bytes[i], bytes[i+1], bytes[i+2]))
        }
        return alpha > 0 && alpha < 60000 && light * 10 > alpha * 8
    }
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.25).fill(Color.blue.gradient)
            if let image {
                RoundedRectangle(cornerRadius: size * 0.25).fill(darkBacking ? Color(white: 0.13) : Color.white)
                Image(nsImage: image).resizable().scaledToFit().padding(size * 0.1)
            } else {
                Image(systemName: "globe").font(.system(size: size * 0.48, weight: .medium)).foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.25))
        .task(id: target) {
            image = nil
            let loaded = await WebsiteIconCache.shared.image(for: target)
            guard !Task.isCancelled else { return }
            darkBacking = loaded.map(Self.needsContrast) ?? false
            image = loaded
        }
    }
}
