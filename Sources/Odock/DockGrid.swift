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
    let surfacePadding: CGFloat
    let gap: CGFloat
    let unit: CGFloat
    let placements: [Placement]
    var contentSize: CGSize { CGSize(width: CGFloat(columns) * unit - gap, height: CGFloat(rows) * unit - gap) }
    var panelSize: CGSize { CGSize(width: CGFloat(columns) * unit - gap + 2 * surfacePadding + 12, height: CGFloat(visibleRows) * unit - gap + 2 * surfacePadding + 12) }

    init(_ dock: DockConfiguration) {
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
            let width = item.kind == .separator && dock.edge.vertical ? columns : min(columns, max(1, item.columnSpan ?? (item.kind == .widget ? 2 : 1)))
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
        visibleRows = dock.gridRows == 0 ? rows : max(rows, dock.gridRows)
    }
}
