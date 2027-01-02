import SwiftUI
import ScreenCaptureKit

enum WindowTile: String, CaseIterable {
    case left = "Left half", right = "Right half", middle = "Center third", first = "Left third", last = "Right third"
    case upperLeft = "Top left", upperRight = "Top right", lowerLeft = "Bottom left", lowerRight = "Bottom right"
    case maximize = "Fill display", next = "Next display"

    func frame(_ bounds: CGRect) -> CGRect {
        let col: CGFloat = [.right,.upperRight,.lowerRight].contains(self) ? 0.5 : self == .middle ? 1/3 : self == .last ? 2/3 : 0
        let row: CGFloat = [.lowerLeft,.lowerRight].contains(self) ? 0.5 : 0
        let width: CGFloat = [.middle,.first,.last].contains(self) ? 1/3 : [.maximize,.next].contains(self) ? 1 : 0.5
        let height: CGFloat = [.upperLeft,.upperRight,.lowerLeft,.lowerRight].contains(self) ? 0.5 : 1
        return CGRect(x: bounds.minX + bounds.width * col, y: bounds.minY + bounds.height * row,
                      width: bounds.width * width, height: bounds.height * height).integral.insetBy(dx: 4, dy: 4)
    }

    @MainActor func apply(_ app: NSRunningApplication, window: AXUIElement? = nil) -> String? {
        guard AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary)
        else { return "Allow Accessibility for Odock and try again." }
        let process = AXUIElementCreateApplication(app.processIdentifier)
        var focused: CFTypeRef?
        AXUIElementCopyAttributeValue(process, kAXFocusedWindowAttribute as CFString, &focused)
        guard let target = window ?? (focused.flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil }),
              let main = NSScreen.screens.first else { return "No focused window." }
        var point = CGPoint.zero, value: CFTypeRef?
        if AXUIElementCopyAttributeValue(target, kAXPositionAttribute as CFString, &value) == .success,
           let value, CFGetTypeID(value) == AXValueGetTypeID() {
            AXValueGetValue(value as! AXValue, .cgPoint, &point)
        }
        let screens = NSScreen.screens
        let current = screens.firstIndex { $0.frame.contains(CGPoint(x: point.x+10,y: main.frame.maxY-point.y-10)) } ?? 0
        let visible = screens[self == .next ? (current+1)%screens.count : current].visibleFrame
        var rect = frame(CGRect(x: visible.minX,y: main.frame.maxY-visible.maxY,width: visible.width,height: visible.height))
        guard let pos = AXValueCreate(.cgPoint,&rect.origin), let size = AXValueCreate(.cgSize,&rect.size) else { return "Invalid frame." }
        AXUIElementSetAttributeValue(target,kAXMinimizedAttribute as CFString,kCFBooleanFalse)
        AXUIElementSetAttributeValue(target,kAXPositionAttribute as CFString,pos)
        let resized = AXUIElementSetAttributeValue(target,kAXSizeAttribute as CFString,size)
        let moved = AXUIElementSetAttributeValue(target,kAXPositionAttribute as CFString,pos)
        app.activate(options: [])
        AXUIElementPerformAction(target,kAXRaiseAction as CFString)
        return resized == .success && moved == .success ? nil : "This window does not support that layout."
    }
}

struct WindowTiles: View {
    let app: NSRunningApplication
    var window: AXUIElement?
    let result: (String?) -> Void
    var body: some View {
        Menu("Arrange window") {
            ForEach(WindowTile.allCases, id: \.self) { tile in
                Button(tile.rawValue) { result(tile.apply(app, window: window)) }
                    .disabled(tile == .next && NSScreen.screens.count < 2)
            }
        }
    }
}

struct LiveWindows: View {
    let pid: pid_t
    @ViewState private var peek:CGWindowID?
    @AppStorage("extra.peek") var enlarge = false
    @ViewState private var frames: [CGWindowID: CGImage] = [:]
    @ViewState private var titles: [CGWindowID: String] = [:]
    var body: some View {
        VStack {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(frames.keys.sorted(), id: \.self) { key in
                    if let image = frames[key] {
                        Image(decorative: image, scale: 1).resizable().scaledToFit()
                            .frame(width: 195,height: 118).clipShape(RoundedRectangle(cornerRadius: 8))
                            .onHover { inside in if enlarge { peek = inside ? key : nil } }
                            .overlay(alignment:.center) { if peek == key { RoundedRectangle(cornerRadius:8).stroke(Color.accentColor,lineWidth:2).allowsHitTesting(false) } }
                            .help(titles[key] ?? "")
                    }
                }
            }
        }.frame(height: frames.isEmpty ? 0 : 122)
        if enlarge,let peek,let image = frames[peek] { Image(decorative:image,scale:1).resizable().scaledToFit().frame(width:278,height:180) }
        }
        .task(id: pid) {
            guard CGPreflightScreenCaptureAccess() else { return }
            while !Task.isCancelled {
                do {
                    let content = try await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:true)
                    var images: [CGWindowID:CGImage] = [:]
                    for window in content.windows.filter({ $0.owningApplication?.processID == pid && $0.windowLayer == 0 && $0.frame.width > 60 && $0.frame.height > 40 }).prefix(6) {
                        try Task.checkCancellation()
                        let cfg = SCStreamConfiguration()
                        cfg.width = enlarge ? 700 : 390
                        cfg.height = min(700,max(1,Int(CGFloat(cfg.width) * window.frame.height / window.frame.width)))
                        cfg.showsCursor = false
                        if let image = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: cfg) {
                            images[window.windowID] = image
                            titles[window.windowID] = window.title
                        }
                    }
                    frames = images
                    try await Task.sleep(for:.seconds(DockExtras.saving ? 4 : 1))
                } catch { break }
            }
        }
    }
}
