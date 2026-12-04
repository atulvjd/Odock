import SwiftUI
import AppKit

struct WidgetStackTile: View {
    let item: DockItem
    let size: CGFloat
    let dimensions: CGSize
    var opened: (Bool) -> Void = { _ in }
    @ViewState private var index = 0

    var body: some View {
        let widgets = ([item.target] + (item.stackedWidgets ?? [])).compactMap(DockWidget.init(rawValue:))
        if widgets.count < 2 {
            WidgetTile(item: item, size: size, tileSize: dimensions, opened: opened)
        } else {
            let active = min(index, widgets.count - 1)
            let widget = widgets[active]
            VStack(spacing: 0) {
                WidgetTile(item: page(widget), size: size, tileSize: CGSize(width: dimensions.width, height: max(20, dimensions.height - 22)), opened: opened)
                    .id(widget)
                HStack {
                    pageButton("Previous widget", symbol: "chevron.left") { change(-1, count: widgets.count) }
                    Spacer(minLength: 2)
                    Text("\(active + 1)/\(widgets.count)").monospacedDigit().accessibilityLabel("\(widget.title), \(active + 1) of \(widgets.count)")
                    Spacer(minLength: 2)
                    pageButton("Next widget", symbol: "chevron.right") { change(1, count: widgets.count) }
                }.font(.caption2).padding(.horizontal, 4).frame(height: 22)
            }
            .frame(width: dimensions.width, height: dimensions.height)
            .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { value in
                let movement = value.translation
                guard abs(movement.width) > abs(movement.height) else { return }
                change(movement.width < 0 ? 1 : -1, count: widgets.count)
            })
            .background(StackScrollMonitor { direction in change(direction, count: widgets.count) })
        }
    }

    private func page(_ widget: DockWidget) -> DockItem {
        var page = item
        page.target = widget.rawValue
        if widget.rawValue != item.target { page.name = widget.title }
        return page
    }

    private func change(_ step: Int, count: Int) {
        opened(false)
        index = (min(index, count - 1) + step + count) % count
    }

    private func pageButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 20, height: 20) }
            .buttonStyle(.plain).help(title).accessibilityLabel(title)
    }
}

private struct StackScrollMonitor: NSViewRepresentable {
    var advance: (Int) -> Void
    func makeNSView(context: Context) -> ScrollView { ScrollView() }
    func updateNSView(_ view: ScrollView, context: Context) { view.advance = advance }

    final class ScrollView: NSView {
        var advance: ((Int) -> Void)?
        private var monitor: Any?
        private var distance: CGFloat = 0
        private var changedPage = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, event.window === self.window,
                      self.bounds.contains(self.convert(event.locationInWindow, from: nil)) else { return event }
                guard event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty else { return event }
                if event.phase == .began || event.phase == .mayBegin {
                    self.distance = 0
                    self.changedPage = false
                }
                guard abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return event }
                self.distance += event.scrollingDeltaX
                if !self.changedPage, abs(self.distance) >= 30 {
                    self.changedPage = true
                    self.advance?(self.distance < 0 ? 1 : -1)
                }
                return nil
            }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        deinit { if let monitor { NSEvent.removeMonitor(monitor) } }
    }
}
