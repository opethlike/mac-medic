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

    // MARK: - Keyboard Navigation & Accessibility Helpers

    /// Returns true only when a storage node is a non-package directory with children
    /// and is not a synthetic grouped "Smaller Items" tile.
    public static func isDrillable(_ node: StorageNode) -> Bool {
        node.isDirectory
            && !node.isPackage
            && !node.children.isEmpty
            && !node.id.hasSuffix("__smaller_items__")
    }

    /// Computes the next or previous `StorageNode` in a treemap layout with safe wrap-around.
    public static func nextTreemapNode(
        in rects: [TreemapRect],
        currentID: String?,
        step: Int
    ) -> StorageNode? {
        guard !rects.isEmpty else { return nil }
        guard let currentID,
              let index = rects.firstIndex(where: { $0.node.id == currentID }) else {
            return step >= 0 ? rects.first?.node : rects.last?.node
        }
        let count = rects.count
        let nextIndex = ((index + step) % count + count) % count
        return rects[nextIndex].node
    }

    /// Computes the next or previous sibling `StorageNode` at the same sunburst ring depth.
    public static func nextSunburstSibling(
        in arcs: [SunburstArc],
        currentID: String?,
        step: Int
    ) -> StorageNode? {
        guard !arcs.isEmpty else { return nil }
        guard let currentID,
              let currentArc = arcs.first(where: { $0.node.id == currentID }) else {
            let depthOne = arcs
                .filter { $0.depth == 1 }
                .sorted { $0.startAngleRadians < $1.startAngleRadians }
            let fallback = depthOne.isEmpty
                ? arcs.sorted {
                    $0.depth == $1.depth
                        ? $0.startAngleRadians < $1.startAngleRadians
                        : $0.depth < $1.depth
                }
                : depthOne
            return step >= 0 ? fallback.first?.node : fallback.last?.node
        }

        let sameDepth = arcs
            .filter { $0.depth == currentArc.depth }
            .sorted { $0.startAngleRadians < $1.startAngleRadians }
        guard !sameDepth.isEmpty else { return nil }
        guard let index = sameDepth.firstIndex(where: { $0.id == currentArc.id }) else {
            return step >= 0 ? sameDepth.first?.node : sameDepth.last?.node
        }
        let count = sameDepth.count
        let nextIndex = ((index + step) % count + count) % count
        return sameDepth[nextIndex].node
    }

    /// Moves between sunburst rings (`deltaDepth > 0` for outer child ring, `deltaDepth < 0` for inner parent ring).
    public static func stepSunburstDepth(
        in arcs: [SunburstArc],
        currentID: String?,
        deltaDepth: Int
    ) -> StorageNode? {
        guard !arcs.isEmpty else { return nil }
        guard let currentID,
              let currentArc = arcs.first(where: { $0.node.id == currentID }) else {
            let depthOne = arcs
                .filter { $0.depth == 1 }
                .sorted { $0.startAngleRadians < $1.startAngleRadians }
            return depthOne.first?.node ?? arcs.first?.node
        }
        guard deltaDepth != 0 else { return currentArc.node }

        let targetDepth = currentArc.depth + deltaDepth
        let candidates = arcs
            .filter { $0.depth == targetDepth }
            .sorted { $0.startAngleRadians < $1.startAngleRadians }
        guard !candidates.isEmpty else { return currentArc.node }

        let epsilon = 1e-6
        if deltaDepth > 0 {
            let childArcs = candidates.filter {
                $0.startAngleRadians >= currentArc.startAngleRadians - epsilon
                    && $0.endAngleRadians <= currentArc.endAngleRadians + epsilon
            }
            return childArcs.first?.node ?? currentArc.node
        } else {
            let midAngle = (currentArc.startAngleRadians + currentArc.endAngleRadians) / 2.0
            if let parentArc = candidates.first(where: {
                midAngle >= $0.startAngleRadians - epsilon
                    && midAngle <= $0.endAngleRadians + epsilon
            }) {
                return parentArc.node
            }
            return candidates.min(by: { lhs, rhs in
                let lhsMid = (lhs.startAngleRadians + lhs.endAngleRadians) / 2.0
                let rhsMid = (rhs.startAngleRadians + rhs.endAngleRadians) / 2.0
                return abs(lhsMid - midAngle) < abs(rhsMid - midAngle)
            })?.node ?? currentArc.node
        }
    }

    /// Shared VoiceOver accessibility label describing name, size, share percentage, item count, and basket status.
    public static func accessibilityLabel(
        for node: StorageNode,
        fractionOfParent: Double,
        isInBasket: Bool = false
    ) -> String {
        let sizeText = ByteFormatterHelper.formatBytes(node.sizeBytes)
        let pct = max(0.0, min(100.0, fractionOfParent * 100.0))
        let pctText: String
        if pct >= 10.0 {
            pctText = String(format: "%.0f%%", pct)
        } else if pct >= 1.0 {
            pctText = String(format: "%.1f%%", pct)
        } else if pct > 0.0 {
            pctText = "<1%"
        } else {
            pctText = "0%"
        }

        let itemWord = node.fileCount == 1 ? "item" : "items"
        var parts = [
            node.name,
            sizeText,
            pctText,
            "\(node.fileCount) \(itemWord)"
        ]
        if isInBasket {
            parts.append("in cleanup basket")
        }
        return parts.joined(separator: ", ")
    }

    /// Shared VoiceOver accessibility hint for storage nodes.
    public static func accessibilityHint(for node: StorageNode) -> String {
        isDrillable(node)
            ? "Press Return or Space to open folder"
            : "Inspect item details in sidebar"
    }
}
