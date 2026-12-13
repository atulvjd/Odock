import Foundation

struct DockGrid {
    struct Placement {
        let id: UUID
        let row: Int
        let column: Int
        let columns: Int
        let rows: Int
    }
    let columns: Int
    let rows: Int
    let visibleRows: Int
    private let compactWidth: Bool
    let surfacePadding: CGFloat
    let gap: CGFloat
    let unit: CGFloat
    let placements: [Placement]
    var usedColumns: Int { placements.map { $0.column + $0.columns }.max() ?? 1 }
    var contentSize: CGSize { CGSize(width: CGFloat(compactWidth ? usedColumns : columns) * unit - gap, height: CGFloat(rows) * unit - gap) }
    var panelSize: CGSize { CGSize(width: CGFloat(compactWidth ? usedColumns : columns) * unit - gap + 2 * surfacePadding + 12, height: CGFloat(visibleRows) * unit - gap + 2 * surfacePadding + 12) }

    init(_ dock: DockConfiguration, compactWidth: Bool = false, maximumSeparatorSpan: Int? = nil) {
        self.compactWidth = compactWidth
        surfacePadding = dock.surfacePadding ?? 10
        gap = dock.itemGap
        unit = dock.iconSize + 4 + dock.itemGap
        var collapsed = false
        let visibleItems = dock.items.filter { item in
            if item.kind == .separator {
                collapsed = item.categoryCollapsed ?? false
                return true
            }
            return !collapsed
        }
        let autoColumns = dock.edge.vertical ? (visibleItems.contains { $0.kind == .widget } ? 2 : 1) : min(12, max(1, visibleItems.reduce(0) { $0 + ($1.columnSpan ?? ($1.kind == .widget ? 2 : 1)) }))
        columns = max(1, dock.gridColumns == 0 ? autoColumns : dock.gridColumns)
        let columnCount = columns
        var occupied: Set<Int> = []
        var result: [Placement] = []
        var lastRow = 1
        var categoryStart = 0
        for item in visibleItems {
            let width = item.kind == .separator && dock.edge.vertical ? min(columns, maximumSeparatorSpan ?? columns) : min(columns, max(1, item.columnSpan ?? (item.kind == .widget ? 2 : 1)))
            let height = min(4, max(1, item.rowSpan ?? 1))
            var index = categoryStart
            if item.kind == .separator && !result.isEmpty {
                index = dock.edge.vertical ? lastRow * columns : (occupied.max() ?? -1) + 1
            }
            while true {
                let row = index / columns
                let column = index % columns
                let cells = (row..<(row + height)).flatMap { r in (column..<(column + width)).map { r * columnCount + $0 } }
                if column + width <= columns && cells.allSatisfy({ !occupied.contains($0) }) {
                    occupied.formUnion(cells)
                    result.append(Placement(id: item.id, row: row, column: column, columns: width, rows: height))
                    lastRow = max(lastRow, row + height)
                    if item.kind == .separator { categoryStart = dock.edge.vertical ? (row + height) * columns : index + width }
                    break
                }
                index += 1
            }
        }
        placements = result
        rows = lastRow
        visibleRows = rows
    }
}

/// Packs whole items into fixed-column pages so the dock can stay within its screen area.
struct DockPages {
    static let navigationHeight: CGFloat = 30

    struct Page {
        let dock: DockConfiguration
        let grid: DockGrid
    }

    let pages: [Page]
    let size: CGSize

    init(dock: DockConfiguration, limit: CGSize) {
        var layout = dock
        let full = DockGrid(dock, compactWidth: true)
        let visible = Set(full.placements.map(\.id))
        let items = dock.items.filter { visible.contains($0.id) }
        layout.gridColumns = full.columns
        let rowLimit = dock.pageRows.flatMap { $0 > 0 ? $0 : nil } ?? Int.max

        let availableHeight = max(1, limit.height - Self.navigationHeight)
        let inset = 2 * full.surfacePadding + 12 - full.gap
        let columnCapacity = max(1, Int(floor((limit.width - inset) / full.unit)))
        let rowCapacity = max(1, Int(floor((availableHeight - inset) / full.unit)))

        func page(_ items: [DockItem], constrained: Bool = true) -> Page {
            var configuration = layout
            configuration.items = constrained ? items.map { item in
                var rendered = item
                let columns = item.columnSpan ?? (item.kind == .widget ? 2 : 1)
                if columns > columnCapacity { rendered.columnSpan = columnCapacity }
                if (item.rowSpan ?? 1) > rowCapacity { rendered.rowSpan = rowCapacity }
                return rendered
            } : items
            return Page(dock: configuration, grid: DockGrid(configuration, compactWidth: true,
                maximumSeparatorSpan: constrained ? columnCapacity : nil))
        }

        func fits(_ grid: DockGrid, height: CGFloat) -> Bool {
            grid.panelSize.width <= limit.width && grid.panelSize.height <= height
        }

        if full.rows <= rowLimit && fits(full, height: limit.height) {
            pages = [page(items, constrained: false)]
            size = full.panelSize
            return
        }

        var result: [Page] = []
        var pending: [DockItem] = []
        for item in items {
            let candidate = page(pending + [item])
            if !pending.isEmpty && (candidate.grid.rows > rowLimit || !fits(candidate.grid, height: availableHeight)) {
                result.append(page(pending))
                pending = []
            }
            pending.append(item)
        }
        if !pending.isEmpty || result.isEmpty { result.append(page(pending)) }
        pages = result
        let largestWidth = result.map { $0.grid.panelSize.width }.max() ?? 0
        let largestHeight = result.map { $0.grid.panelSize.height }.max() ?? 0
        size = CGSize(width: min(limit.width, max(result.count > 1 ? 82 : 0, largestWidth)),
                      height: min(limit.height, largestHeight + (result.count > 1 ? Self.navigationHeight : 0)))
    }
}
