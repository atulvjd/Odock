import AppKit
import SwiftUI

struct DockAnchoredPopover<Content: View>: NSViewRepresentable {
    @Binding var isPresented: Bool
    let edge: Edge
    let estimatedSize: CGSize
    @ViewBuilder let content: () -> Content

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> Anchor { Anchor() }

    func updateNSView(_ anchor: Anchor, context: Context) {
        let coordinator = context.coordinator
        coordinator.dismiss = { isPresented = false }
        coordinator.update = { [weak anchor, weak coordinator] in
            guard let anchor, let coordinator else { return }
            if !isPresented {
                coordinator.popover?.close()
            } else if coordinator.popover == nil, let window = anchor.window {
                let popover = NSPopover()
                popover.behavior = .transient
                popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                popover.delegate = coordinator
                popover.contentViewController = NSHostingController(rootView: content())
                coordinator.popover = popover
                let screenRect = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
                let side = window.screen.map {
                    DockPopoverPlacement.side(for: edge, anchor: screenRect, screen: $0.visibleFrame, size: estimatedSize)
                } ?? DockPopoverPlacement.side(for: edge, anchor: .zero, screen: .zero, size: estimatedSize)
                let attachment: NSRectEdge
                switch side {
                case .left: attachment = .minX
                case .right: attachment = .maxX
                case .top: attachment = .maxY
                case .bottom: attachment = .minY
                }
                popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: attachment)
            }
        }
        anchor.update = coordinator.update
        DispatchQueue.main.async { [weak coordinator] in coordinator?.update?() }
    }

    static func dismantleNSView(_ anchor: Anchor, coordinator: Coordinator) {
        anchor.update = nil
        coordinator.update = nil
        coordinator.dismiss = nil
        coordinator.popover?.close()
    }

    final class Anchor: NSView {
        var update: (() -> Void)?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { DispatchQueue.main.async { [weak self] in self?.update?() } }
        }
    }

    final class Coordinator: NSObject, NSPopoverDelegate {
        var popover: NSPopover?
        var dismiss: (() -> Void)?
        var update: (() -> Void)?

        func popoverDidClose(_ notification: Notification) {
            popover = nil
            dismiss?()
        }
    }
}
