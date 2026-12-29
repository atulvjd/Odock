import Foundation

enum DockNavigationDirection {
    case left, right, up, down

    var step: Int { self == .left || self == .up ? -1 : 1 }
    var horizontal: Bool { self == .left || self == .right }
}

struct DockGrid {
    struct Placement {
        let id: UUID
        let row: Int
        let column: Int
        let columns: Int
        let rows: Int
        let group: Int
    }
    let columns: Int
    let rows: Int
    let visibleRows: Int
    private let compactWidth: Bool
    private let stripAxisVertical: Bool?
    let surfacePadding: CGFloat
    let gap: CGFloat
    let unit: CGFloat
    let placements: [Placement]
    private let columnOffsets: [CGFloat]
    private let rowOffsets: [CGFloat]
    private let itemLookup: [UUID: DockItem]
    var usedColumns: Int { placements.map { $0.column + $0.columns }.max() ?? 1 }
    var contentSize: CGSize { CGSize(width: columnOffsets[compactWidth ? usedColumns : columns] - gap, height: rowOffsets[rows] - gap) }
    var panelSize: CGSize { CGSize(width: contentSize.width + 2 * surfacePadding + 12, height: contentSize.height + 2 * surfacePadding + 12) }
    var focusable: [Placement] {
        placements.filter {
            guard let item = itemLookup[$0.id] else { return false }
            return item.kind != .spacer && !item.isPlainDivider
        }
    }

    func frame(for placement: Placement) -> CGRect {
        let x = columnOffsets[placement.column]
        let y = rowOffsets[placement.row]
        return CGRect(x: x, y: y, width: columnOffsets[placement.column + placement.columns] - x - gap,
                      height: rowOffsets[placement.row + placement.rows] - y - gap)
    }

    func icon(at point: CGPoint) -> UUID? {
        let padding = min(4, gap / 2)
        return placements.first {
            itemLookup[$0.id]?.isDockIcon == true && frame(for: $0).insetBy(
                dx: stripAxisVertical == false ? -padding : 0, dy: stripAxisVertical == true ? -padding : 0
            ).contains(point)
        }?.id
    }

    func magnification(for placement: Placement, hovered: UUID?, amount: Double, neighbors: Int) -> CGFloat {
        guard itemLookup[placement.id]?.isDockIcon == true,
              let hovered, let source = placements.first(where: { $0.id == hovered }), source.group == placement.group else { return 1 }
        let distance = hypot(Double(placement.column - source.column), Double(placement.row - source.row))
        guard distance <= Double(neighbors) else { return 1 }
        return 1 + (amount - 1) * (1 - distance / Double(neighbors + 1))
    }

    struct HoverPosition {
        let offset: CGSize
        let scale: CGFloat
    }

    // Move each neighbor just enough to clear the magnified icon. The hovered
    // center stays fixed. Use spare gaps to absorb displacement further away.
    func stripPositions(hovered: UUID?, amount: Double, neighbors: Int, pointer: CGPoint? = nil) -> [UUID: HoverPosition] {
        guard let vertical = stripAxisVertical, let hovered, amount > 1,
              let center = placements.firstIndex(where: { $0.id == hovered }),
              itemLookup[hovered]?.isDockIcon == true else { return [:] }
        let size = unit - gap - 4
        let source = placements[center]
        let growth = placements.map { p -> CGFloat in
            let cells = abs((vertical ? p.row : p.column) - (vertical ? source.row : source.column))
            guard p.group == source.group, itemLookup[p.id]?.isDockIcon == true else { return 0 }
            var distance = CGFloat(cells)
            if let pointer {
                let box = frame(for: p)
                distance = abs(vertical ? box.midY - pointer.y : box.midX - pointer.x) / unit
            }
            guard distance < CGFloat(neighbors + 1), neighbors > 0 || cells == 0 else { return 0 }
            let weight = (1 + cos(.pi * distance / CGFloat(neighbors + 1))) / 2
            return (amount - 1) * size * weight
        }
        var result: [UUID: HoverPosition] = [:]
        func place(_ strength: CGFloat) -> Bool {
            for direction in [-1, 1] {
                var previous = center
                var shift: CGFloat = 0
                while placements.indices.contains(previous + direction) {
                    let index = previous + direction
                    shift = max(0, shift + (growth[previous] + growth[index]) * strength / 2 - gap - 2)
                    if shift > surfacePadding + 4 { return false }
                    let delta = CGFloat(direction) * shift
                    result[placements[index].id] = HoverPosition(
                        offset: CGSize(width: vertical ? 0 : delta, height: vertical ? delta : 0),
                        scale: 1 + growth[index] * strength / size)
                    previous = index
                }
                if shift + growth[previous] * strength / 2 > surfacePadding + 7 { return false }
            }
            result[hovered] = HoverPosition(offset: .zero, scale: 1 + growth[center] * strength / size)
            return true
        }
        if !place(1) {
            var lower: CGFloat = 0, upper: CGFloat = 1
            for _ in 0..<6 {
                let middle = (lower + upper) / 2
                if place(middle) { lower = middle } else { upper = middle }
            }
            _ = place(lower)
        }
        return result
    }

    func focus(from id: UUID, toward direction: DockNavigationDirection) -> UUID? {
        guard let current = placements.first(where: { $0.id == id }) else { return focusable.first?.id }
        let origin = frame(for: current)
        return focusable.compactMap { candidate -> (id: UUID, score: CGFloat)? in
            let destination = frame(for: candidate)
            let dx = destination.midX - origin.midX
            let dy = destination.midY - origin.midY
            let along = (direction.horizontal ? dx : dy) * CGFloat(direction.step)
            guard along > 0 else { return nil }
            let across = abs(direction.horizontal ? dy : dx)
            return (candidate.id, along + across * 2)
        }.min { $0.score < $1.score }?.id
    }

    init(_ dock: DockConfiguration, compactWidth: Bool = false, maximumSeparatorSpan: Int? = nil, separatorLimit: CGFloat? = nil) {
        self.compactWidth = compactWidth
        stripAxisVertical = dock.fitSingleStrip == true ? dock.edge.vertical : nil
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
        if dock.fitSingleStrip == true {
            columns = dock.edge.vertical ? 1 : max(1, visibleItems.reduce(0) {
                $0 + min(12, max(1, $1.columnSpan ?? ($1.kind == .widget ? 2 : 1)))
            })
        } else {
            columns = max(1, dock.gridColumns == 0 ? autoColumns : dock.gridColumns)
        }
        let columnCount = columns
        var occupied: Set<Int> = []
        var result: [Placement] = []
        var lastRow = 1
        var categoryStart = 0
        var group = 0
        for item in visibleItems {
            let width = item.kind == .separator && dock.edge.vertical ? min(columns, maximumSeparatorSpan ?? columns) : min(columns, max(1, item.columnSpan ?? (item.kind == .widget ? 2 : 1)))
            let height = min(4, max(1, item.rowSpan ?? 1))
            var index = dock.fitSingleStrip == true && !dock.edge.vertical
                ? (result.last.map { $0.column + $0.columns } ?? 0) : categoryStart
            if item.kind == .separator && !result.isEmpty && dock.fitSingleStrip != true {
                index = dock.edge.vertical ? lastRow * columns : (occupied.max() ?? -1) + 1
            }
            while true {
                let row = index / columns
                let column = index % columns
                let cells = (row..<(row + height)).flatMap { r in (column..<(column + width)).map { r * columnCount + $0 } }
                if column + width <= columns && cells.allSatisfy({ !occupied.contains($0) }) {
                    occupied.formUnion(cells)
                    result.append(Placement(id: item.id, row: row, column: column, columns: width, rows: height, group: group))
                    lastRow = max(lastRow, row + height)
                    if item.kind == .separator {
                        categoryStart = dock.edge.vertical ? (row + height) * columns : index + width
                        group += 1
                    }
                    break
                }
                index += 1
            }
        }
        placements = result
        rows = lastRow
        visibleRows = rows
        let items = Dictionary(visibleItems.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        itemLookup = items
        let cellSize = CGFloat(dock.iconSize + 4)
        let vertical = dock.edge.vertical
        var columns = Array(repeating: cellSize, count: columnCount)
        var rowSizes = Array(repeating: cellSize, count: lastRow)
        let dividerTracks = Dictionary(grouping: result.filter {
            items[$0.id]?.isPlainDivider == true && (vertical ? $0.rows : $0.columns) == 1
        }, by: { vertical ? $0.row : $0.column })
        for (index, dividers) in dividerTracks {
            let shared = result.contains { placement in
                let start = vertical ? placement.row : placement.column
                let span = vertical ? placement.rows : placement.columns
                return (start..<(start + span)).contains(index) && !dividers.contains { $0.id == placement.id }
            }
            let size = dividers.map { divider -> CGFloat in
                guard let item = items[divider.id], let spacing = item.separatorSpacing ?? dock.groupSpacing else { return cellSize }
                let requested = CGFloat(min(68, max(0, spacing)))
                let thickness = CGFloat(min(5, max(1, item.separatorThickness ?? 1)))
                let desired = shared ? cellSize + requested : thickness + requested
                return max(shared ? cellSize : thickness, min(desired, separatorLimit ?? desired))
            }.max() ?? cellSize
            if vertical { rowSizes[index] = size } else { columns[index] = size }
        }
        columnOffsets = Self.offsets(for: columns, gap: dock.itemGap)
        rowOffsets = Self.offsets(for: rowSizes, gap: dock.itemGap)
    }

    private static func offsets(for sizes: [CGFloat], gap: CGFloat) -> [CGFloat] {
        var positions: [CGFloat] = [0]
        for size in sizes { positions.append(positions[positions.count - 1] + size + gap) }
        return positions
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

    func jump(to query: String, startingAt page: Int) -> (page: Int, id: UUID)? {
        guard !query.isEmpty else { return nil }
        for offset in pages.indices {
            let index = (page + offset) % pages.count
            if let match = pages[index].dock.items.first(where: {
                $0.kind != .spacer && !$0.isPlainDivider &&
                    $0.name.range(of: query, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil
            }) {
                return (index, match.id)
            }
        }
        return nil
    }

    init(dock: DockConfiguration, limit: CGSize) {
        var layout = dock
        if dock.fitSingleStrip == true {
            // Fit independently for each display and each shared-edge slot. Never change the saved size.
            let first = DockGrid(dock, compactWidth: true)
            let length = dock.edge.vertical ? first.panelSize.height : first.panelSize.width
            let budget = dock.edge.vertical ? limit.height : limit.width
            if length > budget {
                var low = min(24, dock.iconSize), high = dock.iconSize
                while high - low >= 1 {
                    let middle = ceil((low + high) / 2)
                    layout.iconSize = middle
                    let trial = DockGrid(layout, compactWidth: true)
                    if (dock.edge.vertical ? trial.panelSize.height : trial.panelSize.width) <= budget {
                        low = middle
                    } else { high = middle - 1 }
                }
                layout.iconSize = low
            }
        }
        let full = DockGrid(layout, compactWidth: true)
        let visible = Set(full.placements.map(\.id))
        let items = dock.items.filter { visible.contains($0.id) }
        layout.gridColumns = full.columns
        let rowLimit = dock.fitSingleStrip == true ? Int.max : dock.pageRows.flatMap { $0 > 0 ? $0 : nil } ?? Int.max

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
            let separatorLimit = (dock.edge.vertical ? availableHeight : limit.width) - 2 * full.surfacePadding - 12
            return Page(dock: configuration, grid: DockGrid(configuration, compactWidth: true,
                maximumSeparatorSpan: constrained ? columnCapacity : nil, separatorLimit: constrained ? separatorLimit : nil))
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
