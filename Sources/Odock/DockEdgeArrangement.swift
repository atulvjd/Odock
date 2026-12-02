import Foundation

enum DockEdgeArrangement {
    struct Slot { let origin: CGFloat; let length: CGFloat }
    static func distribute(lengths: [CGFloat], available: CGFloat, minimumGap: CGFloat) -> [Slot] {
        guard !lengths.isEmpty, available > 0 else { return [] }
        let count = CGFloat(lengths.count)
        let minimum = min(max(0, minimumGap), available / (2 * (count + 1)))
        let limit = max(1, (available - minimum * (count + 1)) / count)
        let fitted = lengths.map { min(max(1, $0), limit) }
        let gap = max(0, (available - fitted.reduce(0, +)) / (count + 1))
        var cursor = gap
        return fitted.map { length in
            let slot = Slot(origin: cursor, length: length)
            cursor += length + gap
            return slot
        }
    }
}
