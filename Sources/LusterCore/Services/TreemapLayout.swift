import CoreGraphics
import Foundation

/// Pure-Swift Squarified Treemap layout algorithm (Bruls, Huizing, van Wijk)
/// producing balanced, non-overlapping proportional tiles inside any `CGRect`.
public enum TreemapLayout {
    private struct Entry {
        let id: String
        let node: SpaceNode?
        let label: String
        let sizeBytes: Int64
        let colorIndex: Int
        let isOther: Bool
    }

    public static func layout(
        nodes: [SpaceNode],
        in bounds: CGRect,
        maxTiles: Int = 14
    ) -> [TreemapTile] {
        guard bounds.width > 2, bounds.height > 2 else { return [] }
        let sorted = nodes.filter { $0.sizeBytes > 0 }.sorted { $0.sizeBytes > $1.sizeBytes }
        guard !sorted.isEmpty else { return [] }

        var entries: [Entry] = []
        let primary = Array(sorted.prefix(maxTiles))
        for (idx, n) in primary.enumerated() {
            entries.append(
                Entry(
                    id: n.id.uuidString,
                    node: n,
                    label: n.name,
                    sizeBytes: n.sizeBytes,
                    colorIndex: idx % 6,
                    isOther: false
                )
            )
        }
        if sorted.count > maxTiles {
            let tail = sorted.dropFirst(maxTiles)
            let otherSum = tail.reduce(Int64(0)) { $0 + $1.sizeBytes }
            if otherSum > 0 {
                entries.append(
                    Entry(
                        id: "treemap-other-tail",
                        node: nil,
                        label: "Other (\(tail.count))",
                        sizeBytes: otherSum,
                        colorIndex: 6,
                        isOther: true
                    )
                )
            }
        }

        let totalBytes = Double(entries.reduce(Int64(0)) { $0 + $1.sizeBytes })
        guard totalBytes > 0 else { return [] }

        let totalArea = Double(bounds.width * bounds.height)
        let weighted: [(Entry, Double)] = entries.map { ($0, (Double($0.sizeBytes) / totalBytes) * totalArea) }

        var output: [TreemapTile] = []
        squarify(remaining: weighted, rect: bounds, output: &output)
        return output
    }

    private static func squarify(
        remaining: [(Entry, Double)],
        rect: CGRect,
        output: inout [TreemapTile]
    ) {
        guard !remaining.isEmpty, rect.width > 0.5, rect.height > 0.5 else { return }

        var idx = 0
        var currentRect = rect

        while idx < remaining.count && currentRect.width > 0.5 && currentRect.height > 0.5 {
            let shortSide = Double(min(currentRect.width, currentRect.height))
            var row: [(Entry, Double)] = [remaining[idx]]
            idx += 1

            while idx < remaining.count {
                let candidate = row + [remaining[idx]]
                if worstAspectRatio(row: candidate, shortSide: shortSide) <= worstAspectRatio(row: row, shortSide: shortSide) {
                    row = candidate
                    idx += 1
                } else {
                    break
                }
            }

            currentRect = placeRow(row, in: currentRect, output: &output)
        }
    }

    private static func worstAspectRatio(row: [(Entry, Double)], shortSide: Double) -> Double {
        let areas = row.map(\.1)
        guard let maxA = areas.max(), let minA = areas.min(), minA > 0, shortSide > 0 else {
            return .greatestFiniteMagnitude
        }
        let sum = areas.reduce(0, +)
        let s2 = shortSide * shortSide
        let sum2 = sum * sum
        return max((s2 * maxA) / sum2, sum2 / (s2 * minA))
    }

    private static func placeRow(
        _ row: [(Entry, Double)],
        in rect: CGRect,
        output: inout [TreemapTile]
    ) -> CGRect {
        let rowArea = row.reduce(0.0) { $0 + $1.1 }
        guard rowArea > 0 else { return rect }

        let horizontal = rect.width >= rect.height
        if horizontal {
            // Vertical strip on left edge of `rect`
            let stripWidth = min(rect.width, CGFloat(rowArea / Double(rect.height)))
            var y = rect.minY
            for (entry, area) in row {
                let h = stripWidth > 0 ? min(rect.maxY - y, CGFloat(area / Double(stripWidth))) : 0
                let tileRect = CGRect(x: rect.minX, y: y, width: stripWidth, height: max(0, h))
                output.append(
                    TreemapTile(
                        id: entry.id,
                        node: entry.node,
                        label: entry.label,
                        sizeBytes: entry.sizeBytes,
                        rect: tileRect,
                        colorIndex: entry.colorIndex,
                        isOther: entry.isOther
                    )
                )
                y += h
            }
            return CGRect(
                x: rect.minX + stripWidth,
                y: rect.minY,
                width: max(0, rect.width - stripWidth),
                height: rect.height
            )
        } else {
            // Horizontal strip on top edge of `rect`
            let stripHeight = min(rect.height, CGFloat(rowArea / Double(rect.width)))
            var x = rect.minX
            for (entry, area) in row {
                let w = stripHeight > 0 ? min(rect.maxX - x, CGFloat(area / Double(stripHeight))) : 0
                let tileRect = CGRect(x: x, y: rect.minY, width: max(0, w), height: stripHeight)
                output.append(
                    TreemapTile(
                        id: entry.id,
                        node: entry.node,
                        label: entry.label,
                        sizeBytes: entry.sizeBytes,
                        rect: tileRect,
                        colorIndex: entry.colorIndex,
                        isOther: entry.isOther
                    )
                )
                x += w
            }
            return CGRect(
                x: rect.minX,
                y: rect.minY + stripHeight,
                width: rect.width,
                height: max(0, rect.height - stripHeight)
            )
        }
    }
}
