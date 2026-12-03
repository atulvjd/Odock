import Foundation

enum DockEdgeArrangement {
    struct Slot { let origin: CGFloat; let length: CGFloat }
    static func distribute(lengths: [CGFloat], available: CGFloat, minimumGap: CGFloat) -> [Slot] {
        guard !lengths.isEmpty, available > 0 else { return [] }
        let count = CGFloat(lengths.count)
        let gap = min(max(0, minimumGap), max(0, (available - count) / max(1, count - 1)))
        let limit = max(1, (available - gap * max(0, count - 1)) / count)
        let fitted = lengths.map { min(max(1, $0), limit) }
        var cursor = max(0, (available - fitted.reduce(0, +) - gap * max(0, count - 1)) / 2)
        return fitted.map { length in
            let slot = Slot(origin: cursor, length: length)
            cursor += length + gap
            return slot
        }
    }
}
