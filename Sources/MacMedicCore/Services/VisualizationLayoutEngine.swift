import Foundation
import CoreGraphics

public enum VisualizationLayoutEngine {
    /// Bruls-Huizing-van Wijk Squarified Treemap layout.
    /// Guarantees 100% area conservation (within floating-point epsilon), non-overlapping rects, and zero NaNs.
    public static func squarifiedTreemap(
        nodes: [StorageNode],
        in bounds: CGRect,
        maxItems: Int = 36
    ) -> [TreemapRect] {
        guard bounds.width > 0, bounds.height > 0 else { return [] }

        let positive = nodes.filter { $0.sizeBytes > 0 }.sorted { $0.sizeBytes > $1.sizeBytes }
        guard !positive.isEmpty else { return [] }

        let grandTotal = positive.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }
        guard grandTotal > 0 else { return [] }

        // Group trailing tiny slivers (< 0.5% or beyond maxItems) into a single "Smaller Items" tile
        var kept: [StorageNode] = []
        var remainderBytes: UInt64 = 0
        var remainderFiles = 0
        var remainderCount = 0

        for (index, node) in positive.enumerated() {
            let fraction = Double(node.sizeBytes) / Double(grandTotal)
            if index < maxItems - 1 && (fraction >= 0.005 || index < 10) {
                kept.append(node)
            } else {
                remainderBytes &+= node.sizeBytes
                remainderFiles += node.fileCount
                remainderCount += 1
            }
        }

        if remainderBytes > 0, let firstURL = positive.first?.url {
            let parentURL = firstURL.deletingLastPathComponent()
            kept.append(StorageNode(
                id: "\(parentURL.path)/__smaller_items__",
                url: parentURL,
                name: "Smaller Items (\(remainderCount))",
                sizeBytes: remainderBytes,
                isDirectory: false,
                isPackage: false,
                category: .other,
                fileCount: remainderFiles,
                children: []
            ))
        }

        let totalArea = Double(bounds.width * bounds.height)
        let scaled: [(node: StorageNode, area: Double, fraction: Double)] = kept.map { node in
            let frac = Double(node.sizeBytes) / Double(grandTotal)
            return (node, frac * totalArea, frac)
        }

        var output: [TreemapRect] = []
        output.reserveCapacity(scaled.count)

        var remainingRect = bounds
        var cursor = 0

        while cursor < scaled.count {
            let shortSide = Double(min(remainingRect.width, remainingRect.height))
            if shortSide <= 0.0001 { break }

            var row: [(node: StorageNode, area: Double, fraction: Double)] = [scaled[cursor]]
            var rowArea = scaled[cursor].area
            cursor += 1

            while cursor < scaled.count {
                let candidate = scaled[cursor]
                let currentWorst = worstAspectRatio(rowAreas: row.map(\.area), rowSum: rowArea, shortSide: shortSide)
                let nextWorst = worstAspectRatio(rowAreas: row.map(\.area) + [candidate.area], rowSum: rowArea + candidate.area, shortSide: shortSide)
                if nextWorst <= currentWorst {
                    row.append(candidate)
                    rowArea += candidate.area
                    cursor += 1
                } else {
                    break
                }
            }

            // Lay out row along the shorter edge
            let layAlongHeight = remainingRect.width >= remainingRect.height
            if layAlongHeight {
                let stripWidth = rowArea / Double(remainingRect.height)
                var yOffset = Double(remainingRect.minY)
                for item in row {
                    let h = stripWidth > 0 ? (item.area / stripWidth) : 0
                    output.append(TreemapRect(
                        id: item.node.id,
                        node: item.node,
                        x: Double(remainingRect.minX),
                        y: yOffset,
                        width: max(0, stripWidth),
                        height: max(0, h),
                        fractionOfParent: item.fraction
                    ))
                    yOffset += h
                }
                remainingRect = CGRect(
                    x: remainingRect.minX + CGFloat(stripWidth),
                    y: remainingRect.minY,
                    width: max(0, remainingRect.width - CGFloat(stripWidth)),
                    height: remainingRect.height
                )
            } else {
                let stripHeight = rowArea / Double(remainingRect.width)
                var xOffset = Double(remainingRect.minX)
                for item in row {
                    let w = stripHeight > 0 ? (item.area / stripHeight) : 0
                    output.append(TreemapRect(
                        id: item.node.id,
                        node: item.node,
                        x: xOffset,
                        y: Double(remainingRect.minY),
                        width: max(0, w),
                        height: max(0, stripHeight),
                        fractionOfParent: item.fraction
                    ))
                    xOffset += w
                }
                remainingRect = CGRect(
                    x: remainingRect.minX,
                    y: remainingRect.minY + CGFloat(stripHeight),
                    width: remainingRect.width,
                    height: max(0, remainingRect.height - CGFloat(stripHeight))
                )
            }
        }

        return output
    }

    private static func worstAspectRatio(rowAreas: [Double], rowSum: Double, shortSide: Double) -> Double {
        guard !rowAreas.isEmpty, rowSum > 0, shortSide > 0 else { return .infinity }
        let s2 = shortSide * shortSide
        let sum2 = rowSum * rowSum
        var worst = 0.0
        for area in rowAreas where area > 0 {
            let r1 = (s2 * area) / sum2
            let r2 = sum2 / (s2 * area)
            worst = max(worst, max(r1, r2))
        }
        return worst
    }

    /// Multi-ring radial Sunburst layout starting at -π/2 (12 o'clock), sweeping clockwise up to 2π.
    public static func sunburstArcs(
        root: StorageNode,
        maxDepth: Int = 3,
        minAngleRadians: Double = 0.018
    ) -> [SunburstArc] {
        guard root.sizeBytes > 0, maxDepth >= 1 else { return [] }
        var arcs: [SunburstArc] = []

        func walk(
            children: [StorageNode],
            parentTotal: UInt64,
            depth: Int,
            startAngle: Double,
            endAngle: Double
        ) {
            guard depth <= maxDepth, parentTotal > 0 else { return }
            let span = endAngle - startAngle
            guard span > minAngleRadians else { return }

            let sorted = children.filter { $0.sizeBytes > 0 }.sorted { $0.sizeBytes > $1.sizeBytes }
            var cursor = startAngle

            for child in sorted {
                let childShare = Double(child.sizeBytes) / Double(parentTotal)
                let sweep = span * childShare
                let childEnd = min(endAngle, cursor + sweep)
                if sweep >= minAngleRadians {
                    let fracOfRoot = Double(child.sizeBytes) / Double(root.sizeBytes)
                    arcs.append(SunburstArc(
                        id: "\(depth):\(child.id)",
                        node: child,
                        depth: depth,
                        startAngleRadians: cursor,
                        endAngleRadians: childEnd,
                        fractionOfRoot: fracOfRoot
                    ))
                    if depth < maxDepth && !child.children.isEmpty {
                        let childChildrenTotal = child.children.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }
                        let denom = max(child.sizeBytes, childChildrenTotal)
                        walk(
                            children: child.children,
                            parentTotal: denom,
                            depth: depth + 1,
                            startAngle: cursor,
                            endAngle: childEnd
                        )
                    }
                }
                cursor = childEnd
            }
        }

        let childrenSum = root.children.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }
        let rootDenom = max(root.sizeBytes, childrenSum)
        let start = -Double.pi / 2.0
        walk(
            children: root.children,
            parentTotal: rootDenom,
            depth: 1,
            startAngle: start,
            endAngle: start + (2.0 * Double.pi)
        )

        return arcs
    }
}
