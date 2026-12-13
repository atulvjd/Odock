import AppKit
import SwiftUI

struct HoverName: NSViewRepresentable {
    let name: String
    let edge: Edge
    func makeNSView(context: Context) -> LabelAnchor { LabelAnchor() }
    func updateNSView(_ view: LabelAnchor, context: Context) { view.name = name; view.edge = edge }
    static func dismantleNSView(_ view: LabelAnchor, coordinator: ()) { view.dismiss() }

    final class LabelAnchor: NSView {
        var name = ""
        var edge: Edge = .right
        private var bubble: NSPanel?
        private var area: NSTrackingArea?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let area { removeTrackingArea(area) }
            let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
            addTrackingArea(area)
            self.area = area
        }
        override func mouseEntered(with event: NSEvent) {
            guard window?.isVisible == true, !name.isEmpty else { return }
            dismiss()
            let text = NSTextField(labelWithString: name)
            text.font = .systemFont(ofSize: 12, weight: .medium)
            text.textColor = .white
            text.lineBreakMode = .byTruncatingMiddle
            text.sizeToFit()
            let size = NSSize(width: min(320, text.frame.width + 24), height: 30)
            let cursor = NSEvent.mouseLocation
            let screen = NSScreen.screens.first { $0.frame.contains(cursor) } ?? NSScreen.main
            let visible = screen?.visibleFrame ?? NSRect(origin: .zero, size: size)
            let anchor = window?.convertToScreen(convert(bounds, to: nil)) ?? NSRect(origin: cursor, size: .zero)
            var origin: NSPoint
            switch edge {
            case .right: origin = NSPoint(x: anchor.minX - size.width - 10, y: anchor.midY - size.height / 2)
            case .left: origin = NSPoint(x: anchor.maxX + 10, y: anchor.midY - size.height / 2)
            case .top: origin = NSPoint(x: anchor.midX - size.width / 2, y: anchor.minY - size.height - 10)
            case .bottom: origin = NSPoint(x: anchor.midX - size.width / 2, y: anchor.maxY + 10)
            }
            origin.x = min(max(origin.x, visible.minX + 4), visible.maxX - size.width - 4)
            origin.y = min(max(origin.y, visible.minY + 4), visible.maxY - size.height - 4)
            let panel = NSPanel(contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.level = .popUpMenu
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.ignoresMouseEvents = true
            panel.hasShadow = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let background = NSView(frame: NSRect(origin: .zero, size: size))
            background.wantsLayer = true
            background.layer?.backgroundColor = NSColor(white: 0.12, alpha: 0.97).cgColor
            background.layer?.cornerRadius = 10
            background.layer?.borderWidth = 1
            background.layer?.borderColor = NSColor(white: 1, alpha: 0.14).cgColor
            text.frame = NSRect(x: 12, y: 7, width: size.width - 24, height: 16)
            background.addSubview(text)
            panel.contentView = background
            if let window { window.addChildWindow(panel, ordered: .above) }
            panel.orderFrontRegardless()
            bubble = panel
        }
        override func mouseExited(with event: NSEvent) { dismiss() }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if window == nil { dismiss() } }
        func dismiss() {
            if let bubble { bubble.parent?.removeChildWindow(bubble); bubble.orderOut(nil) }
            bubble = nil
        }
    }
}
