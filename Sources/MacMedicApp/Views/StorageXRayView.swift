import SwiftUI
import MacMedicCore

// MARK: - Storage X-Ray Workbench

struct StorageXRayView: View {
    let store: MedicStore
    @Bindable var storage: StorageStore
    @State private var hoveredStorageNode: StorageNode?

    private var basketNodeIDs: Set<String> {
        Set(storage.cleanupBasket.map(\.id))
    }

    var body: some View {
        VStack(spacing: 0) {
            topControlBar
            Rectangle()
                .fill(MedicTheme.hairline)
                .frame(height: 1)

            if storage.isScanningStorage && storage.storageScanResult == nil {
                scanningPlaceholder
            } else if let result = storage.storageScanResult, let activeRoot = storage.currentDrillNode {
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            breadcrumbBar(result: result, activeRoot: activeRoot)
                            Rectangle()
                                .fill(MedicTheme.hairline.opacity(0.7))
                                .frame(height: 1)

                            Group {
                                switch storage.storageVisualMode {
                                case .treemap:
                                    TreemapCanvasView(
                                        rootNode: activeRoot,
                                        basketNodeIDs: basketNodeIDs,
                                        hoveredNode: $hoveredStorageNode,
                                        selectedNode: $storage.selectedStorageNode,
                                        onDrillDown: { store.drillIntoStorageNode($0) }
                                    )
                                case .sunburst:
                                    SunburstCanvasView(
                                        rootNode: activeRoot,
                                        canStepUp: storage.breadcrumbStack.count > 1,
                                        basketNodeIDs: basketNodeIDs,
                                        hoveredNode: $hoveredStorageNode,
                                        selectedNode: $storage.selectedStorageNode,
                                        onDrillDown: { store.drillIntoStorageNode($0) },
                                        onStepUp: { store.stepUpStorageLevel() }
                                    )
                                case .categories:
                                    StorageCategorySpectrumView(
                                        result: result,
                                        basketNodeIDs: basketNodeIDs,
                                        selectedNodeID: storage.selectedStorageNode?.id,
                                        onSelectNode: { storage.selectedStorageNode = $0 }
                                    )
                                case .largeFiles:
                                    StorageLargeFilesView(store: store, storage: storage, files: result.largeFiles)
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipped()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()

                        if storage.storageVisualMode != .largeFiles {
                            Rectangle()
                                .fill(MedicTheme.hairline)
                                .frame(width: 1)

                            StorageInspectorSidebar(
                                store: store,
                                storage: storage,
                                node: hoveredStorageNode ?? storage.selectedStorageNode ?? activeRoot,
                                isLiveHoverPreview: hoveredStorageNode != nil,
                                parentSizeBytes: max(1, activeRoot.sizeBytes)
                            )
                            .frame(width: 292)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if !storage.cleanupBasket.isEmpty {
                        CleanupBasketTrayView(store: store, storage: storage)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            } else {
                emptyScanView
            }
        }
        .background(MedicTheme.canvasBG)
        .onChange(of: storage.breadcrumbStack.map(\.id)) {
            if hoveredStorageNode != nil {
                hoveredStorageNode = nil
            }
        }
        .onChange(of: storage.scanRevision) {
            if hoveredStorageNode != nil {
                hoveredStorageNode = nil
            }
        }
    }

    // MARK: - Top Control Bar

    private var topControlBar: some View {
        HStack(spacing: 12) {
            // Quick Folder Target Presets (horizontally scrollable on narrow windows so labels never crush)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    presetPill(
                        "Home",
                        icon: "house.fill",
                        url: FileManager.default.homeDirectoryForCurrentUser
                    )
                    .fixedSize(horizontal: true, vertical: false)
                    presetPill(
                        "Downloads",
                        icon: "arrow.down.circle.fill",
                        url: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
                    )
                    .fixedSize(horizontal: true, vertical: false)
                    presetPill(
                        "Library",
                        icon: "books.vertical.fill",
                        url: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
                    )
                    .fixedSize(horizontal: true, vertical: false)

                    StorageStudioPillButton(
                        title: "Folder…",
                        icon: "folder.badge.plus",
                        isActive: false
                    ) {
                        store.pickStorageFolderWithPanel()
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 8)

            // Bespoke 4-Mode Visual Switcher
            HStack(spacing: 3) {
                ForEach(StorageVisualMode.allCases) { mode in
                    StorageModeTabPill(
                        title: mode.rawValue,
                        icon: iconForVisualMode(mode),
                        isActive: storage.storageVisualMode == mode
                    ) {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            storage.storageVisualMode = mode
                        }
                    }
                }
            }
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                    .fill(Color.black.opacity(0.24))
                    .overlay(
                        RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                            .fill(MedicTheme.surfaceBG.opacity(0.45))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                    .strokeBorder(MedicTheme.hairline, lineWidth: 1)
            )

            // Tactile Rescan Button
            StorageIconButton(
                systemName: "arrow.clockwise",
                isSpinning: storage.isScanningStorage,
                helpText: "Rescan target folder"
            ) {
                store.startStorageScan(at: storage.storageTargetURL)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .background(MedicTheme.sidebarBG.opacity(0.55))
    }

    private func presetPill(_ title: String, icon: String, url: URL) -> some View {
        let isCurrent = storage.storageTargetURL.standardizedFileURL.path == url.standardizedFileURL.path
        return StorageStudioPillButton(title: title, icon: icon, isActive: isCurrent) {
            store.startStorageScan(at: url)
        }
    }

    private func iconForVisualMode(_ mode: StorageVisualMode) -> String {
        switch mode {
        case .treemap: return "square.grid.2x2.fill"
        case .sunburst: return "circle.circle.fill"
        case .categories: return "chart.bar.xaxis"
        case .largeFiles: return "clock.badge.exclamationmark"
        }
    }

    // MARK: - Breadcrumb Navigation Bar

    private func breadcrumbBar(result: StorageScanResult, activeRoot: StorageNode) -> some View {
        HStack(spacing: 8) {
            if storage.breadcrumbStack.count > 1 {
                StorageStudioPillButton(
                    title: "Up",
                    icon: "arrow.up.left",
                    isActive: false,
                    isCompact: true
                ) {
                    store.stepUpStorageLevel()
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(Array(storage.breadcrumbStack.enumerated()), id: \.element.id) { idx, node in
                        let isLast = idx == storage.breadcrumbStack.count - 1
                        if idx > 0 {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(MedicTheme.textSecondary.opacity(0.7))
                        }
                        StorageBreadcrumbPill(
                            title: node.name,
                            isCurrent: isLast
                        ) {
                            store.jumpToBreadcrumb(index: idx)
                        }
                    }
                }
                .padding(.vertical, 1)
            }

            Spacer(minLength: 8)

            if storage.isScanningStorage {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                    Text("Scanning \(storage.storageProgress.scannedFiles.formatted()) files…")
                        .font(.system(size: 11.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(MedicTheme.textSecondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(MedicTheme.surfaceBG.opacity(0.85))
                )
            } else {
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(MedicTheme.emerald)
                            .frame(width: 6, height: 6)
                        Text(ByteFormatterHelper.formatBytes(activeRoot.sizeBytes))
                            .font(.system(size: 11.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.textPrimary)
                    }
                    Text("·")
                        .foregroundStyle(MedicTheme.textSecondary.opacity(0.6))
                    Text("\(result.totalScannedFiles.formatted()) files")
                        .font(.system(size: 11.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(MedicTheme.textSecondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(MedicTheme.surfaceBG.opacity(0.75))
                        .overlay(
                            Capsule()
                                .strokeBorder(MedicTheme.hairline, lineWidth: 1)
                        )
                )
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .background(MedicTheme.canvasBG.opacity(0.9))
    }

    // MARK: - Loading & Empty States

    private var scanningPlaceholder: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(MedicTheme.emerald.opacity(0.12))
                    .frame(width: 68, height: 68)
                Circle()
                    .strokeBorder(MedicTheme.emerald.opacity(0.32), lineWidth: 1)
                    .frame(width: 68, height: 68)
                ProgressView()
                    .controlSize(.large)
            }
            Text("Mapping Storage X-Ray…")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(MedicTheme.textPrimary)
            Text("\(storage.storageProgress.scannedFiles.formatted()) files · \(ByteFormatterHelper.formatBytes(storage.storageProgress.bytesTallied))")
                .font(.system(size: 12.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(MedicTheme.emerald)
            if !storage.storageProgress.currentDirectory.isEmpty {
                Text(storage.storageProgress.currentDirectory)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(MedicTheme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 420)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyScanView: some View {
        VStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [MedicTheme.surfaceBG, MedicTheme.panelBG],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 64, height: 64)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(MedicTheme.hairline, lineWidth: 1)
                    )
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(MedicTheme.emerald)
            }

            VStack(spacing: 4) {
                Text("Map Disk Space Visually")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(MedicTheme.textPrimary)
                Text("Explore folders as an anodized treemap or sunburst and collect clutter in your Cleanup Basket.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(MedicTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }

            HStack(spacing: 10) {
                MedicActionButton("Scan Home Folder", icon: "house.fill", tone: .primary) {
                    store.startStorageScan(at: FileManager.default.homeDirectoryForCurrentUser)
                }
                MedicActionButton("Choose Folder…", icon: "folder", tone: .subtle) {
                    store.pickStorageFolderWithPanel()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - View A: Dimensional Squarified Treemap Canvas

struct TreemapCanvasView: View {
    let rootNode: StorageNode
    let basketNodeIDs: Set<String>
    @Binding var hoveredNode: StorageNode?
    @Binding var selectedNode: StorageNode?
    let onDrillDown: (StorageNode) -> Void

    var body: some View {
        GeometryReader { geo in
            let horizontalPad: CGFloat = 16
            let topPad: CGFloat = 14
            let legendHeight: CGFloat = 38
            let insetRect = CGRect(
                x: horizontalPad,
                y: topPad,
                width: max(10, geo.size.width - horizontalPad * 2),
                height: max(10, geo.size.height - topPad - legendHeight)
            )
            let rects = VisualizationLayoutEngine.squarifiedTreemap(
                nodes: rootNode.children,
                in: insetRect,
                maxItems: 36
            )

            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    if rects.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "folder")
                                .font(.system(size: 26, weight: .medium))
                                .foregroundStyle(MedicTheme.textSecondary)
                            Text("No visible items inside \(rootNode.name)")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(MedicTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Canvas { ctx, _ in
                            let currentHoveredID = hoveredNode?.id
                            let currentSelectedID = selectedNode?.id
                            let hasActiveHover = currentHoveredID != nil

                            for tile in rects {
                                let r = tile.cgRect.insetBy(dx: 2.2, dy: 2.2)
                                guard r.width > 1.5 && r.height > 1.5 else { continue }

                                let cornerRadius = min(MedicTheme.radiusMD, min(r.width, r.height) * 0.28)
                                let path = Path(roundedRect: r, cornerRadius: cornerRadius)
                                let baseColor = MedicTheme.color(for: tile.node.category)
                                let isHovered = currentHoveredID == tile.node.id
                                let isSelected = currentSelectedID == tile.node.id
                                let isFocused = isHovered || isSelected
                                let isBasketed = basketNodeIDs.contains(tile.node.id)
                                let hoverDim: Double = (hasActiveHover && !isHovered) ? 0.84 : 1.0

                                // 1. Rich top-to-bottom anodized base gradient
                                let topAlpha = (isHovered ? 0.96 : (isSelected ? 0.92 : 0.86)) * hoverDim
                                let bottomAlpha = (isHovered ? 0.74 : (isSelected ? 0.68 : 0.60)) * hoverDim
                                ctx.fill(
                                    path,
                                    with: .linearGradient(
                                        Gradient(colors: [
                                            baseColor.opacity(topAlpha),
                                            baseColor.opacity(bottomAlpha)
                                        ]),
                                        startPoint: CGPoint(x: r.midX, y: r.minY),
                                        endPoint: CGPoint(x: r.midX, y: r.maxY)
                                    )
                                )

                                // 2. Tactile anodized sheen (specular top lift -> subtle bottom depth)
                                ctx.fill(
                                    path,
                                    with: .linearGradient(
                                        Gradient(stops: [
                                            .init(color: Color.white.opacity(isHovered ? 0.28 : 0.18), location: 0.0),
                                            .init(color: Color.white.opacity(isHovered ? 0.06 : 0.02), location: 0.36),
                                            .init(color: Color.black.opacity(isHovered ? 0.10 : 0.22), location: 1.0)
                                        ]),
                                        startPoint: CGPoint(x: r.midX, y: r.minY),
                                        endPoint: CGPoint(x: r.midX, y: r.maxY)
                                    )
                                )

                                // 3. Subtle radial upper-left bloom on larger tiles
                                if r.width > 95 && r.height > 54 {
                                    ctx.fill(
                                        path,
                                        with: .radialGradient(
                                            Gradient(colors: [
                                                Color.white.opacity(isHovered ? 0.14 : 0.08),
                                                Color.clear
                                            ]),
                                            center: CGPoint(x: r.minX + r.width * 0.22, y: r.minY + r.height * 0.16),
                                            startRadius: 2,
                                            endRadius: max(r.width, r.height) * 0.72
                                        )
                                    )
                                }

                                // 4. Crisp inset highlight bevel stroke
                                let insetR = r.insetBy(dx: 0.75, dy: 0.75)
                                if insetR.width > 2 && insetR.height > 2 {
                                    let bevelPath = Path(roundedRect: insetR, cornerRadius: max(1, cornerRadius - 0.75))
                                    ctx.stroke(
                                        bevelPath,
                                        with: .linearGradient(
                                            Gradient(colors: [
                                                Color.white.opacity(isFocused ? 0.56 : 0.34),
                                                Color.white.opacity(0.06),
                                                Color.black.opacity(0.32)
                                            ]),
                                            startPoint: CGPoint(x: insetR.midX, y: insetR.minY),
                                            endPoint: CGPoint(x: insetR.midX, y: insetR.maxY)
                                        ),
                                        lineWidth: 1.0
                                    )
                                }

                                // 5. Basket staging rim + top-right indicator dot
                                if isBasketed && !isFocused {
                                    ctx.stroke(
                                        path,
                                        with: .color(MedicTheme.medicalRed.opacity(0.92)),
                                        lineWidth: 1.75
                                    )
                                }

                                // 6. Crisp white spotlight ring on hover / selection
                                if isFocused {
                                    ctx.stroke(
                                        path,
                                        with: .color(Color.white.opacity(isHovered ? 0.28 : 0.18)),
                                        lineWidth: 4.0
                                    )
                                    ctx.stroke(
                                        path,
                                        with: .color(Color.white.opacity(isHovered ? 0.98 : 0.90)),
                                        lineWidth: 1.85
                                    )
                                } else if !isBasketed {
                                    ctx.stroke(
                                        path,
                                        with: .color(Color.black.opacity(0.36)),
                                        lineWidth: 0.9
                                    )
                                }

                                // 7. Crisp clipped typography & percentage share pill
                                ctx.drawLayer { layer in
                                    layer.clip(to: path)

                                    // Optional top-right basket badge on larger tiles
                                    var topRightReserved: CGFloat = 0
                                    if isBasketed && r.width > 92 && r.height > 44 {
                                        let badgeW: CGFloat = 18
                                        let badgeH: CGFloat = 18
                                        let badgeRect = CGRect(
                                            x: r.maxX - badgeW - 7,
                                            y: r.minY + 7,
                                            width: badgeW,
                                            height: badgeH
                                        )
                                        let badgePath = Path(ellipseIn: badgeRect)
                                        layer.fill(badgePath, with: .color(MedicTheme.medicalRed))
                                        layer.stroke(badgePath, with: .color(Color.white.opacity(0.85)), lineWidth: 1.0)
                                        let checkMark = Text("✓")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(Color.white)
                                        layer.draw(checkMark, at: CGPoint(x: badgeRect.midX, y: badgeRect.midY), anchor: .center)
                                        topRightReserved = badgeW + 10
                                    }

                                    if r.width > 120 && r.height > 52 {
                                        let padX: CGFloat = 10
                                        let maxNameW = max(20, r.width - padX * 2 - topRightReserved)

                                        let nameText = Text(tile.node.name)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundStyle(Color.white)
                                        let nameShadow = Text(tile.node.name)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundStyle(Color.black.opacity(0.32))

                                        layer.draw(
                                            nameShadow,
                                            in: CGRect(x: r.minX + padX, y: r.minY + 9, width: maxNameW, height: 17)
                                        )
                                        layer.draw(
                                            nameText,
                                            in: CGRect(x: r.minX + padX, y: r.minY + 8, width: maxNameW, height: 17)
                                        )

                                        let sizeString = ByteFormatterHelper.formatBytes(tile.node.sizeBytes)
                                        let sizeText = Text(sizeString)
                                            .font(.system(size: 11, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(Color.white.opacity(0.92))
                                        let resolvedSize = layer.resolve(sizeText)
                                        let sizeMetrics = resolvedSize.measure(in: CGSize(width: r.width - padX * 2, height: 18))

                                        let row2Y = r.minY + 28
                                        layer.draw(
                                            resolvedSize,
                                            at: CGPoint(x: r.minX + padX, y: row2Y),
                                            anchor: .topLeading
                                        )

                                        // Percentage share pill beside size
                                        let pctVal = tile.fractionOfParent * 100.0
                                        let pctString: String
                                        if pctVal >= 10 {
                                            pctString = String(format: "%.0f%%", pctVal)
                                        } else if pctVal >= 1 {
                                            pctString = String(format: "%.1f%%", pctVal)
                                        } else {
                                            pctString = "<1%"
                                        }

                                        let pctText = Text(pctString)
                                            .font(.system(size: 10, weight: .bold))
                                            .monospacedDigit()
                                            .foregroundStyle(Color.white.opacity(0.96))
                                        let resolvedPct = layer.resolve(pctText)
                                        let pctMetrics = resolvedPct.measure(in: CGSize(width: 60, height: 16))

                                        let pillX = r.minX + padX + sizeMetrics.width + 6
                                        let pillW = pctMetrics.width + 10
                                        let pillH: CGFloat = 16
                                        let pillRect = CGRect(x: pillX, y: row2Y - 1, width: pillW, height: pillH)

                                        if pillRect.maxX <= r.maxX - 8 {
                                            let pillPath = Path(roundedRect: pillRect, cornerRadius: pillH / 2)
                                            layer.fill(pillPath, with: .color(Color.black.opacity(0.32)))
                                            layer.stroke(pillPath, with: .color(Color.white.opacity(0.24)), lineWidth: 0.75)
                                            layer.draw(
                                                resolvedPct,
                                                at: CGPoint(x: pillRect.midX, y: pillRect.midY),
                                                anchor: .center
                                            )
                                        }

                                        // Subtle bottom metadata on large tiles
                                        if r.width > 170 && r.height > 88 {
                                            let isDrillable = tile.node.isDirectory && !tile.node.isPackage && !tile.node.children.isEmpty
                                            let metaLabel = isDrillable
                                                ? "\(tile.node.fileCount.formatted()) items · Double-click to open"
                                                : "\(tile.node.fileCount.formatted()) items"
                                            let metaText = Text(metaLabel)
                                                .font(.system(size: 10, weight: .medium))
                                                .monospacedDigit()
                                                .foregroundStyle(Color.white.opacity(0.68))
                                            layer.draw(
                                                metaText,
                                                in: CGRect(x: r.minX + padX, y: r.maxY - 20, width: r.width - padX * 2, height: 14)
                                            )
                                        }
                                    } else if r.width >= 74 && r.height >= 36 {
                                        let maxLabelW = max(12, r.width - 14 - topRightReserved)
                                        let nameText = Text(tile.node.name)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(Color.white)
                                        let sizeText = Text(ByteFormatterHelper.formatBytes(tile.node.sizeBytes))
                                            .font(.system(size: 10.5, weight: .medium))
                                            .monospacedDigit()
                                            .foregroundStyle(Color.white.opacity(0.86))

                                        layer.draw(
                                            nameText,
                                            in: CGRect(x: r.minX + 7, y: r.minY + 6, width: maxLabelW, height: 15)
                                        )
                                        layer.draw(
                                            sizeText,
                                            in: CGRect(x: r.minX + 7, y: r.minY + 21, width: max(12, r.width - 14), height: 14)
                                        )
                                    } else if r.width >= 48 && r.height >= 22 {
                                        let compactSize = Text(ByteFormatterHelper.formatBytes(tile.node.sizeBytes))
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(Color.white.opacity(0.85))
                                        layer.draw(
                                            compactSize,
                                            in: CGRect(x: r.minX + 5, y: r.minY + 4, width: r.width - 10, height: 14)
                                        )
                                    }
                                }
                            }
                        }
                        .contentShape(Rectangle())
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let pt):
                                let newNode = rects.first(where: { $0.cgRect.contains(pt) })?.node
                                StorageHoverDeduplicator.apply(newNode, to: &hoveredNode)
                            case .ended:
                                StorageHoverDeduplicator.apply(nil, to: &hoveredNode)
                            }
                        }
                        .onTapGesture { location in
                            if let hit = rects.first(where: { $0.cgRect.contains(location) }) {
                                if selectedNode?.id == hit.node.id
                                    && hit.node.isDirectory
                                    && !hit.node.isPackage
                                    && !hit.node.children.isEmpty {
                                    onDrillDown(hit.node)
                                } else {
                                    selectedNode = hit.node
                                }
                            }
                        }
                        .simultaneousGesture(
                            TapGesture(count: 2).onEnded {
                                if let sel = selectedNode,
                                   sel.isDirectory,
                                   !sel.isPackage,
                                   !sel.children.isEmpty {
                                    onDrillDown(sel)
                                }
                            }
                        )
                    }
                }

                // Sleek Category Legend Strip (clipped/scrollable so narrow windows never push the canvas over the Inspector)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(FileCategory.allCases.filter { $0 != .other }) { cat in
                            HStack(spacing: 5) {
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [MedicTheme.color(for: cat), MedicTheme.color(for: cat).opacity(0.72)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .frame(width: 9, height: 9)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5)
                                    )
                                Text(shortLegendTitle(for: cat))
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(MedicTheme.textSecondary)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                        }

                        if geo.size.width >= 640 {
                            Text("·")
                                .foregroundStyle(MedicTheme.textSecondary.opacity(0.45))
                            Text("Double-click folder to open")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(MedicTheme.textSecondary.opacity(0.75))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .padding(.horizontal, 18)
                }
                .frame(width: geo.size.width, height: legendHeight)
            }
        }
    }

    private func shortLegendTitle(for category: FileCategory) -> String {
        switch category {
        case .applications: return "Apps"
        case .developerAndCaches: return "Dev & Caches"
        case .media: return "Media"
        case .archivesAndInstallers: return "Installers"
        case .documentsAndCode: return "Docs & Code"
        case .containersAndData: return "App Data"
        case .other: return "Other"
        }
    }
}

// MARK: - View B: Dimensional Radial Sunburst Canvas

struct SunburstCanvasView: View {
    let rootNode: StorageNode
    let canStepUp: Bool
    let basketNodeIDs: Set<String>
    @Binding var hoveredNode: StorageNode?
    @Binding var selectedNode: StorageNode?
    let onDrillDown: (StorageNode) -> Void
    let onStepUp: () -> Void

    var body: some View {
        let arcs = VisualizationLayoutEngine.sunburstArcs(root: rootNode, maxDepth: 3, minAngleRadians: 0.02)

        HStack(spacing: 14) {
            GeometryReader { geo in
                let side = max(160, min(geo.size.width, geo.size.height) - 24)
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                let innerHubRadius = max(62, min(94, side * 0.215))
                let ringStep = max(24, (side * 0.485 - innerHubRadius) / 3.0)
                let outerRadius = innerHubRadius + ringStep * 3.0

                ZStack {
                    Canvas { ctx, _ in
                        let currentHoveredID = hoveredNode?.id
                        let currentSelectedID = selectedNode?.id
                        let hasHover = currentHoveredID != nil

                        // Ambient studio halo behind rings
                        let haloRect = CGRect(
                            x: center.x - outerRadius - 10,
                            y: center.y - outerRadius - 10,
                            width: (outerRadius + 10) * 2,
                            height: (outerRadius + 10) * 2
                        )
                        ctx.fill(
                            Path(ellipseIn: haloRect),
                            with: .radialGradient(
                                Gradient(colors: [
                                    Color.white.opacity(0.05),
                                    Color.white.opacity(0.015),
                                    Color.clear
                                ]),
                                center: center,
                                startRadius: innerHubRadius * 0.6,
                                endRadius: outerRadius + 10
                            )
                        )

                        // Subtle concentric guide tracks
                        for ring in 1...3 {
                            let trackR = innerHubRadius + CGFloat(ring) * ringStep
                            let trackRect = CGRect(
                                x: center.x - trackR,
                                y: center.y - trackR,
                                width: trackR * 2,
                                height: trackR * 2
                            )
                            ctx.stroke(
                                Path(ellipseIn: trackRect),
                                with: .color(Color.white.opacity(0.045)),
                                lineWidth: 0.75
                            )
                        }

                        // Multi-ring radial gradient arcs
                        for arc in arcs {
                            let r0 = innerHubRadius + CGFloat(arc.depth - 1) * ringStep + 2.5
                            let r1 = innerHubRadius + CGFloat(arc.depth) * ringStep - 2.5
                            guard r1 > r0 + 1 else { continue }

                            var path = Path()
                            path.addArc(
                                center: center,
                                radius: r1,
                                startAngle: .radians(arc.startAngleRadians),
                                endAngle: .radians(arc.endAngleRadians),
                                clockwise: false
                            )
                            path.addArc(
                                center: center,
                                radius: r0,
                                startAngle: .radians(arc.endAngleRadians),
                                endAngle: .radians(arc.startAngleRadians),
                                clockwise: true
                            )
                            path.closeSubpath()

                            let isHovered = currentHoveredID == arc.node.id
                            let isSelected = currentSelectedID == arc.node.id
                            let isHighlighted = isHovered || isSelected
                            let isBasketed = basketNodeIDs.contains(arc.node.id)

                            let depthDim = 1.0 - Double(arc.depth - 1) * 0.14
                            let focusDim = (hasHover && !isHighlighted) ? 0.68 : 1.0
                            let alphaScale = depthDim * focusDim
                            let baseColor = MedicTheme.color(for: arc.node.category)

                            // Dimensional radial gradient fill across ring thickness
                            ctx.fill(
                                path,
                                with: .radialGradient(
                                    Gradient(stops: [
                                        .init(color: baseColor.opacity(isHighlighted ? 0.88 : 0.70 * alphaScale), location: 0.0),
                                        .init(color: baseColor.opacity(isHighlighted ? 1.0 : 0.90 * alphaScale), location: 0.65),
                                        .init(color: baseColor.opacity(isHighlighted ? 0.92 : 0.78 * alphaScale), location: 1.0)
                                    ]),
                                    center: center,
                                    startRadius: r0,
                                    endRadius: r1
                                )
                            )

                            // Anodized radial sheen highlight
                            ctx.fill(
                                path,
                                with: .radialGradient(
                                    Gradient(stops: [
                                        .init(color: Color.black.opacity(isHighlighted ? 0.06 : 0.16), location: 0.0),
                                        .init(color: Color.white.opacity(isHighlighted ? 0.22 : 0.10 * focusDim), location: 0.78),
                                        .init(color: Color.white.opacity(isHighlighted ? 0.08 : 0.03), location: 1.0)
                                    ]),
                                    center: center,
                                    startRadius: r0,
                                    endRadius: r1
                                )
                            )

                            // Crisp border / spotlight ring / basket highlight
                            if isHighlighted {
                                ctx.stroke(
                                    path,
                                    with: .color(Color.white.opacity(0.96)),
                                    lineWidth: 2.0
                                )
                            } else if isBasketed {
                                ctx.stroke(
                                    path,
                                    with: .color(MedicTheme.medicalRed.opacity(0.92)),
                                    lineWidth: 1.75
                                )
                            } else {
                                ctx.stroke(
                                    path,
                                    with: .color(MedicTheme.canvasBG.opacity(0.95)),
                                    lineWidth: 1.4
                                )
                            }
                        }
                    }
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let pt):
                            let newNode = hitTestSunburst(
                                pt: pt,
                                center: center,
                                innerR: innerHubRadius,
                                step: ringStep,
                                arcs: arcs
                            )
                            StorageHoverDeduplicator.apply(newNode, to: &hoveredNode)
                        case .ended:
                            StorageHoverDeduplicator.apply(nil, to: &hoveredNode)
                        }
                    }
                    .onTapGesture { pt in
                        let dist = hypot(pt.x - center.x, pt.y - center.y)
                        if dist <= innerHubRadius {
                            if canStepUp { onStepUp() }
                            return
                        }
                        if let hit = hitTestSunburst(
                            pt: pt,
                            center: center,
                            innerR: innerHubRadius,
                            step: ringStep,
                            arcs: arcs
                        ) {
                            if selectedNode?.id == hit.id
                                && hit.isDirectory
                                && !hit.isPackage
                                && !hit.children.isEmpty {
                                onDrillDown(hit)
                            } else {
                                selectedNode = hit
                            }
                        }
                    }
                    .simultaneousGesture(
                        TapGesture(count: 2).onEnded {
                            if let sel = selectedNode,
                               sel.isDirectory,
                               !sel.isPackage,
                               !sel.children.isEmpty {
                                onDrillDown(sel)
                            }
                        }
                    )

                    // Center Glass Hub
                    sunburstCenterHub(radius: innerHubRadius)
                }
            }

            // Sleek Ranked Top Folders Panel beside Sunburst
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Top Folders")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                    Spacer()
                    Text("\(rootNode.children.count)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(MedicTheme.textSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(MedicTheme.surfaceBG))
                }

                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(rootNode.children.prefix(12)) { child in
                            let share = rootNode.sizeBytes > 0
                                ? Double(child.sizeBytes) / Double(rootNode.sizeBytes) * 100.0
                                : 0
                            SunburstTopFolderRow(
                                node: child,
                                sharePercent: share,
                                isSelected: selectedNode?.id == child.id,
                                isHoveredFromCanvas: hoveredNode?.id == child.id,
                                isInBasket: basketNodeIDs.contains(child.id),
                                onHoverChanged: { hovering in
                                    if hovering {
                                        StorageHoverDeduplicator.apply(child, to: &hoveredNode)
                                    } else if hoveredNode?.id == child.id {
                                        StorageHoverDeduplicator.apply(nil, to: &hoveredNode)
                                    }
                                },
                                onSelect: {
                                    selectedNode = child
                                },
                                onDrillIn: {
                                    if child.isDirectory && !child.isPackage && !child.children.isEmpty {
                                        onDrillDown(child)
                                    }
                                }
                            )
                        }
                    }
                }

                Text("Click to inspect · Double-click to drill in")
                    .font(.system(size: 10.5))
                    .foregroundStyle(MedicTheme.textSecondary.opacity(0.8))
                    .lineLimit(1)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: MedicTheme.radiusLG, style: .continuous)
                    .fill(MedicTheme.panelBG.opacity(0.88))
            )
            .overlay(
                RoundedRectangle(cornerRadius: MedicTheme.radiusLG, style: .continuous)
                    .strokeBorder(MedicTheme.hairline, lineWidth: 1)
            )
            .frame(width: 308)
            .padding(.vertical, 14)
            .padding(.trailing, 14)
        }
    }

    @ViewBuilder
    private func sunburstCenterHub(radius: CGFloat) -> some View {
        let focus = hoveredNode ?? rootNode
        let isShowingRoot = focus.id == rootNode.id
        let sharePct = isShowingRoot
            ? 100.0
            : (Double(focus.sizeBytes) / Double(max(1, rootNode.sizeBytes))) * 100.0
        let accent = isShowingRoot ? MedicTheme.emerald : MedicTheme.color(for: focus.category)
        let hubDiameter = max(112, (radius - 3) * 2)

        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            accent.opacity(0.14),
                            MedicTheme.panelBG.opacity(0.96),
                            MedicTheme.sidebarBG
                        ],
                        center: .top,
                        startRadius: 4,
                        endRadius: radius
                    )
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.24),
                                    Color.white.opacity(0.06),
                                    Color.black.opacity(0.32)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1.25
                        )
                )
                .shadow(color: Color.black.opacity(0.36), radius: 12, x: 0, y: 4)

            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(accent)
                        .frame(width: 6, height: 6)
                    Text(focus.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .frame(maxWidth: hubDiameter - 26)

                Text(ByteFormatterHelper.formatBytes(focus.sizeBytes))
                    .font(.system(size: 16.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(MedicTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text(isShowingRoot ? "100% of folder" : String(format: "%.1f%% share", min(100, sharePct)))
                    .font(.system(size: 10, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(accent.opacity(0.14))
                    )

                if canStepUp {
                    Button(action: onStepUp) {
                        HStack(spacing: 3) {
                            Text("↑ Up One Level")
                                .font(.system(size: 9.5, weight: .semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(MedicTheme.textPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            Capsule()
                                .fill(MedicTheme.surfaceBG.opacity(0.95))
                                .overlay(
                                    Capsule()
                                        .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.75)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 10)
        }
        .frame(width: hubDiameter, height: hubDiameter)
    }

    private func hitTestSunburst(
        pt: CGPoint,
        center: CGPoint,
        innerR: CGFloat,
        step: CGFloat,
        arcs: [SunburstArc]
    ) -> StorageNode? {
        let dx = Double(pt.x - center.x)
        let dy = Double(pt.y - center.y)
        let r = hypot(dx, dy)
        guard r > Double(innerR) else { return nil }
        let depth = Int(floor((r - Double(innerR)) / Double(step))) + 1
        guard (1...3).contains(depth) else { return nil }

        var angle = atan2(dy, dx)
        if angle < -Double.pi / 2.0 {
            angle += 2.0 * Double.pi
        }
        return arcs.first(where: { $0.depth == depth && angle >= $0.startAngleRadians && angle <= $0.endAngleRadians })?.node
    }
}

private struct SunburstTopFolderRow: View {
    let node: StorageNode
    let sharePercent: Double
    let isSelected: Bool
    let isHoveredFromCanvas: Bool
    let isInBasket: Bool
    let onHoverChanged: (Bool) -> Void
    let onSelect: () -> Void
    let onDrillIn: () -> Void

    @StateObject private var hover = StorageHoverState()

    private var isDrillable: Bool {
        node.isDirectory && !node.isPackage && !node.children.isEmpty
    }

    var body: some View {
        let active = isSelected || hover.isHovered || isHoveredFromCanvas
        let color = MedicTheme.color(for: node.category)

        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
                    .shadow(color: color.opacity(active ? 0.55 : 0.0), radius: 3)

                Text(node.name)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(MedicTheme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if isInBasket {
                    Image(systemName: "tray.full.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(MedicTheme.medicalRed)
                }

                Spacer(minLength: 4)

                Text(ByteFormatterHelper.formatBytes(node.sizeBytes))
                    .font(.system(size: 11.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(MedicTheme.textPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Text(sharePercent >= 1 ? String(format: "%.0f%%", sharePercent) : "<1%")
                    .font(.system(size: 10.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(MedicTheme.textSecondary)
                    .frame(width: 30, alignment: .trailing)
                    .fixedSize(horizontal: true, vertical: false)

                if isDrillable {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(active ? MedicTheme.textPrimary.opacity(0.85) : MedicTheme.textSecondary.opacity(0.35))
                }
            }

            // Micro proportional share bar
            GeometryReader { barGeo in
                let fraction = max(0.02, min(1.0, sharePercent / 100.0))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.06))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [color, color.opacity(0.70)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(4, barGeo.size.width * CGFloat(fraction)))
                }
            }
            .frame(height: 3)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                .fill(
                    isSelected
                        ? MedicTheme.surfaceBG
                        : (active ? MedicTheme.surfaceBG.opacity(0.62) : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                .strokeBorder(
                    isSelected ? Color.white.opacity(0.18) : (active ? MedicTheme.hairline : Color.clear),
                    lineWidth: 1
                )
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            hover.isHovered = hovering
            onHoverChanged(hovering)
        }
        .onTapGesture(count: 2) {
            onSelect()
            onDrillIn()
        }
        .onTapGesture(count: 1) {
            onSelect()
        }
    }
}

// MARK: - View C: Category & File-Type Spectrum

struct StorageCategorySpectrumView: View {
    let result: StorageScanResult
    let basketNodeIDs: Set<String>
    let selectedNodeID: String?
    let onSelectNode: (StorageNode) -> Void

    var body: some View {
        let total = max(UInt64(1), result.categoryTallies.reduce(0) { $0 &+ $1.sizeBytes })

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Dimensional Spectrum Bar Card
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Storage Spectrum by Category")
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(MedicTheme.textPrimary)
                            Text("\(result.totalScannedFiles.formatted()) scanned items across \(result.categoryTallies.count) categories")
                                .font(.system(size: 11.5))
                                .monospacedDigit()
                                .foregroundStyle(MedicTheme.textSecondary)
                        }
                        Spacer()
                        Text(ByteFormatterHelper.formatBytes(total))
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.textPrimary)
                    }

                    GeometryReader { geo in
                        let spacingTotal = CGFloat(max(0, result.categoryTallies.count - 1)) * 3.0
                        let usableWidth = max(20, geo.size.width - spacingTotal)
                        HStack(spacing: 3) {
                            ForEach(result.categoryTallies) { cat in
                                let fraction = Double(cat.sizeBytes) / Double(total)
                                let w = max(6, usableWidth * CGFloat(fraction))
                                let color = MedicTheme.color(for: cat.category)
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [color, color.opacity(0.72)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                                    )
                                    .frame(width: w)
                            }
                        }
                    }
                    .frame(height: 20)
                }
                .medicPanel(padding: 18)

                // Ranked Category Breakdown
                VStack(spacing: 0) {
                    ForEach(Array(result.categoryTallies.enumerated()), id: \.element.id) { idx, tally in
                        let pct = (Double(tally.sizeBytes) / Double(total)) * 100.0
                        let color = MedicTheme.color(for: tally.category)

                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 12) {
                                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [color.opacity(0.26), color.opacity(0.12)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .frame(width: 32, height: 32)
                                    .overlay(
                                        Image(systemName: tally.category.symbolName)
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .foregroundStyle(color)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                                            .strokeBorder(color.opacity(0.32), lineWidth: 1)
                                    )

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tally.category.title)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(MedicTheme.textPrimary)
                                    Text("\(tally.fileCount.formatted()) items")
                                        .font(.system(size: 11.5))
                                        .monospacedDigit()
                                        .foregroundStyle(MedicTheme.textSecondary)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 3) {
                                    HStack(spacing: 8) {
                                        Text(ByteFormatterHelper.formatBytes(tally.sizeBytes))
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(MedicTheme.textPrimary)
                                        Text(String(format: "%.1f%%", pct))
                                            .font(.system(size: 11, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(color)
                                            .frame(width: 44, alignment: .trailing)
                                    }

                                    GeometryReader { barGeo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Color.white.opacity(0.06))
                                            Capsule()
                                                .fill(color)
                                                .frame(width: max(4, barGeo.size.width * CGFloat(min(1, pct / 100.0))))
                                        }
                                    }
                                    .frame(width: 120, height: 4)
                                }
                            }

                            if !tally.topItems.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 7) {
                                        ForEach(tally.topItems.prefix(5)) { item in
                                            let isSelected = selectedNodeID == item.id
                                            let isBasketed = basketNodeIDs.contains(item.id)
                                            Button {
                                                onSelectNode(item)
                                            } label: {
                                                HStack(spacing: 6) {
                                                    if isBasketed {
                                                        Circle()
                                                            .fill(MedicTheme.medicalRed)
                                                            .frame(width: 6, height: 6)
                                                    }
                                                    Text(item.name)
                                                        .font(.system(size: 11.5, weight: .medium))
                                                        .foregroundStyle(MedicTheme.textPrimary)
                                                        .lineLimit(1)
                                                    Text(ByteFormatterHelper.formatBytes(item.sizeBytes))
                                                        .font(.system(size: 10.5, weight: .semibold))
                                                        .monospacedDigit()
                                                        .foregroundStyle(MedicTheme.textSecondary)
                                                }
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .background(
                                                    RoundedRectangle(cornerRadius: MedicTheme.radiusSM + 1, style: .continuous)
                                                        .fill(isSelected ? color.opacity(0.20) : MedicTheme.surfaceBG)
                                                )
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: MedicTheme.radiusSM + 1, style: .continuous)
                                                        .strokeBorder(isSelected ? color.opacity(0.55) : MedicTheme.hairline, lineWidth: 1)
                                                )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                                .padding(.leading, 44)
                            }
                        }
                        .padding(.vertical, 13)

                        if idx < result.categoryTallies.count - 1 {
                            Rectangle()
                                .fill(MedicTheme.hairline.opacity(0.65))
                                .frame(height: 1)
                        }
                    }
                }
                .medicPanel(padding: 16)

                // Largest File Extensions
                if !result.extensionTallies.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Largest File Extensions")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(MedicTheme.textPrimary)
                            Spacer()
                            Text("Top \(result.extensionTallies.count)")
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(MedicTheme.textSecondary)
                        }

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 168), spacing: 10)], spacing: 9) {
                            ForEach(result.extensionTallies) { ext in
                                HStack(spacing: 8) {
                                    Text(ext.ext)
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .foregroundStyle(MedicTheme.cyan)
                                        .lineLimit(1)
                                    Text("\(ext.fileCount.formatted())")
                                        .font(.system(size: 10.5))
                                        .monospacedDigit()
                                        .foregroundStyle(MedicTheme.textSecondary)
                                    Spacer(minLength: 4)
                                    Text(ByteFormatterHelper.formatBytes(ext.sizeBytes))
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(MedicTheme.textPrimary)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                                        .fill(MedicTheme.surfaceBG.opacity(0.85))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                                        .strokeBorder(MedicTheme.hairline, lineWidth: 1)
                                )
                            }
                        }
                    }
                    .medicPanel(padding: 16)
                }
            }
            .padding(18)
        }
    }
}

// MARK: - View D: Large & Forgotten Files

struct StorageLargeFilesView: View {
    let store: MedicStore
    let storage: StorageStore
    let files: [LargeFileItem]

    private var filtered: [LargeFileItem] {
        let minBytes = UInt64(storage.largeFileMinMB) * 1_000_000
        return files.filter { item in
            item.sizeBytes >= minBytes && (!storage.largeFilesStaleOnly || item.isStale)
        }
    }

    var body: some View {
        let selectedItems = filtered.filter { storage.selectedLargeFilePaths.contains($0.id) }
        let selectedTotal = selectedItems.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }
        let basketNodeIDs = Set(storage.cleanupBasket.map(\.id))

        VStack(spacing: 0) {
            // Tactile Filter & Bulk Action Bar
            HStack(spacing: 12) {
                // Threshold segmented pills
                HStack(spacing: 3) {
                    ForEach([50, 250, 1000], id: \.self) { mb in
                        let active = storage.largeFileMinMB == mb
                        StorageModeTabPill(
                            title: mb == 1000 ? "> 1 GB" : "> \(mb) MB",
                            icon: nil,
                            isActive: active
                        ) {
                            storage.largeFileMinMB = mb
                        }
                    }
                }
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 1, style: .continuous)
                        .fill(Color.black.opacity(0.20))
                        .overlay(
                            RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 1, style: .continuous)
                                .fill(MedicTheme.surfaceBG.opacity(0.45))
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 1, style: .continuous)
                        .strokeBorder(MedicTheme.hairline, lineWidth: 1)
                )

                // Custom Stale Filter Toggle (ZERO stock .toggleStyle(.checkbox))
                HStack(spacing: 7) {
                    MedicCheckButton(isChecked: storage.largeFilesStaleOnly) {
                        storage.largeFilesStaleOnly.toggle()
                    }
                    Button {
                        storage.largeFilesStaleOnly.toggle()
                    } label: {
                        Text("Stale (90+ days untouched)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(storage.largeFilesStaleOnly ? MedicTheme.amber : MedicTheme.textPrimary)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                        .fill(storage.largeFilesStaleOnly ? MedicTheme.amber.opacity(0.12) : MedicTheme.surfaceBG.opacity(0.65))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                        .strokeBorder(
                            storage.largeFilesStaleOnly ? MedicTheme.amber.opacity(0.35) : MedicTheme.hairline,
                            lineWidth: 1
                        )
                )

                Text("\(filtered.count) \(filtered.count == 1 ? "file" : "files")")
                    .font(.system(size: 11.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(MedicTheme.textSecondary)

                Spacer(minLength: 8)

                MedicActionButton(
                    selectedItems.isEmpty
                        ? "Move Selected to Trash"
                        : "Trash \(selectedItems.count) Selected (\(ByteFormatterHelper.formatBytes(selectedTotal)))",
                    icon: "trash.fill",
                    tone: .medicalCrimson,
                    isCompact: true,
                    isDisabled: selectedItems.isEmpty
                ) {
                    let urls = selectedItems.map(\.url)
                    let sizes = Dictionary(uniqueKeysWithValues: selectedItems.map { ($0.url, $0.sizeBytes) })
                    store.requestTrash(
                        title: "Move Large Files to Trash?",
                        explanation: "Selected files will be moved safely to macOS Trash.",
                        urls: urls,
                        estimatedSizes: sizes
                    ) {
                        storage.selectedLargeFilePaths.removeAll()
                        store.startStorageScan(at: storage.storageTargetURL)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(MedicTheme.canvasBG)

            Rectangle()
                .fill(MedicTheme.hairline.opacity(0.75))
                .frame(height: 1)

            // Column Header
            HStack(spacing: 12) {
                Spacer().frame(width: 22)
                Text("File & Location")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Last Touched")
                    .frame(width: 96, alignment: .trailing)
                Text("Size")
                    .frame(width: 86, alignment: .trailing)
                Text("Actions")
                    .frame(width: 218, alignment: .trailing)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(MedicTheme.textSecondary)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(MedicTheme.sidebarBG.opacity(0.6))

            Rectangle()
                .fill(MedicTheme.hairline.opacity(0.55))
                .frame(height: 1)

            if filtered.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(MedicTheme.emerald)
                    Text("No files match this filter")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                    Text("Try lowering the size threshold or turning off the 90-day stale filter.")
                        .font(.system(size: 12))
                        .foregroundStyle(MedicTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(filtered) { item in
                            let isChecked = storage.selectedLargeFilePaths.contains(item.id)
                            let isInBasket = basketNodeIDs.contains(item.url.path)
                            StorageLargeFileRow(
                                item: item,
                                isChecked: isChecked,
                                isInBasket: isInBasket,
                                onToggleSelect: {
                                    if storage.selectedLargeFilePaths.contains(item.id) {
                                        storage.selectedLargeFilePaths.remove(item.id)
                                    } else {
                                        storage.selectedLargeFilePaths.insert(item.id)
                                    }
                                },
                                onToggleBasket: { node in
                                    store.toggleCleanupBasket(node)
                                },
                                onReveal: {
                                    store.revealInFinder(item.url)
                                }
                            )
                            Rectangle()
                                .fill(MedicTheme.hairline.opacity(0.45))
                                .frame(height: 1)
                        }
                    }
                }
            }
        }
    }
}

private struct StorageLargeFileRow: View {
    let item: LargeFileItem
    let isChecked: Bool
    let isInBasket: Bool
    let onToggleSelect: () -> Void
    let onToggleBasket: (StorageNode) -> Void
    let onReveal: () -> Void
    @StateObject private var hover = StorageHoverState()

    private var itemNode: StorageNode {
        StorageNode(
            id: item.url.path,
            url: item.url,
            name: item.name,
            sizeBytes: item.sizeBytes,
            isDirectory: false,
            isPackage: false,
            category: item.category,
            lastModified: item.lastOpenedOrModified,
            fileCount: 1
        )
    }

    var body: some View {
        let canTrash = SafeRemediationService.isSafeToTrash(item.url)
        let categoryColor = MedicTheme.color(for: item.category)

        HStack(spacing: 12) {
            MedicCheckButton(isChecked: isChecked) {
                onToggleSelect()
            }
            .frame(width: 22)

            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: MedicTheme.radiusSM + 1, style: .continuous)
                    .fill(categoryColor.opacity(0.16))
                    .frame(width: 30, height: 30)
                    .overlay(
                        Image(systemName: item.category.symbolName)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(categoryColor)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: MedicTheme.radiusSM + 1, style: .continuous)
                            .strokeBorder(categoryColor.opacity(0.28), lineWidth: 0.75)
                    )

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 6) {
                        Text(item.name)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(MedicTheme.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        if item.isInstaller {
                            Text("Installer")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(MedicTheme.amber)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(MedicTheme.amber.opacity(0.15)))
                                .overlay(Capsule().strokeBorder(MedicTheme.amber.opacity(0.30), lineWidth: 0.75))
                                .fixedSize(horizontal: true, vertical: false)
                        }

                        if item.isStale {
                            Text("Stale")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(MedicTheme.coral)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(MedicTheme.coral.opacity(0.15)))
                                .overlay(Capsule().strokeBorder(MedicTheme.coral.opacity(0.30), lineWidth: 0.75))
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }

                    Text(item.url.deletingLastPathComponent().path)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(MedicTheme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("\(item.daysSinceTouched)d ago")
                .font(.system(size: 11.5, weight: item.isStale ? .semibold : .medium))
                .monospacedDigit()
                .foregroundStyle(item.isStale ? MedicTheme.amber : MedicTheme.textSecondary)
                .frame(width: 96, alignment: .trailing)

            Text(ByteFormatterHelper.formatBytes(item.sizeBytes))
                .font(.system(size: 12.5, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(MedicTheme.textPrimary)
                .frame(width: 86, alignment: .trailing)

            HStack(spacing: 6) {
                if canTrash {
                    MedicActionButton(
                        isInBasket ? "✓ Basket" : "+ Basket",
                        icon: isInBasket ? "checkmark.circle.fill" : "tray.and.arrow.down",
                        tone: isInBasket ? .primary : .subtle,
                        isCompact: true
                    ) {
                        onToggleBasket(itemNode)
                    }
                }

                MedicActionButton(
                    "Reveal",
                    icon: "folder",
                    tone: .subtle,
                    isCompact: true
                ) {
                    onReveal()
                }
            }
            .frame(width: 218, alignment: .trailing)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 9)
        .background(hover.isHovered ? MedicTheme.surfaceBG.opacity(0.45) : Color.clear)
        .onHover { hover.isHovered = $0 }
    }
}

// MARK: - Contextual Storage Inspector Sidebar

struct StorageInspectorSidebar: View {
    let store: MedicStore
    let storage: StorageStore
    let node: StorageNode
    let isLiveHoverPreview: Bool
    let parentSizeBytes: UInt64

    var body: some View {
        let sharePct = min(100.0, (Double(node.sizeBytes) / Double(max(1, parentSizeBytes))) * 100.0)
        let canTrash = SafeRemediationService.isSafeToTrash(node.url) && !node.id.contains("__smaller_items__")
        let inBasket = store.isInCleanupBasket(node)
        let isDrillable = node.isDirectory && !node.isPackage && !node.children.isEmpty && node.id != storage.currentDrillNode?.id
        let categoryColor = MedicTheme.color(for: node.category)

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Status & Basket micro-badges
                HStack(spacing: 6) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(isLiveHoverPreview ? MedicTheme.cyan : MedicTheme.emerald)
                            .frame(width: 6, height: 6)
                        Text(isLiveHoverPreview ? "LIVE PREVIEW" : "INSPECTOR")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(MedicTheme.textSecondary)
                    }

                    Spacer()

                    if inBasket {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 9.5, weight: .bold))
                            Text("In Basket")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(MedicTheme.emerald)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(MedicTheme.emerald.opacity(0.15)))
                        .overlay(Capsule().strokeBorder(MedicTheme.emerald.opacity(0.32), lineWidth: 0.75))
                    }
                }

                // Node Identity Header
                HStack(spacing: 11) {
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [categoryColor.opacity(0.28), categoryColor.opacity(0.12)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 42, height: 42)
                        .overlay(
                            Image(systemName: node.isDirectory ? (node.isPackage ? "shippingbox.fill" : "folder.fill") : node.category.symbolName)
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(categoryColor)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                                .strokeBorder(categoryColor.opacity(0.36), lineWidth: 1)
                        )

                    VStack(alignment: .leading, spacing: 3) {
                        Text(node.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(MedicTheme.textPrimary)
                            .lineLimit(2)
                        Text(node.category.title)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(categoryColor)
                            .lineLimit(1)
                    }
                }

                // Hero Size & Visual Share Card
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(ByteFormatterHelper.formatBytes(node.sizeBytes))
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.textPrimary)
                        Spacer()
                        Text(String(format: "%.1f%%", sharePct))
                            .font(.system(size: 11.5, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(categoryColor)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(categoryColor.opacity(0.14)))
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.07))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [categoryColor, categoryColor.opacity(0.72)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(6, geo.size.width * CGFloat(sharePct / 100.0)))
                        }
                    }
                    .frame(height: 6)

                    Text("Share of current view")
                        .font(.system(size: 10.5))
                        .foregroundStyle(MedicTheme.textSecondary)
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                        .fill(MedicTheme.panelBG.opacity(0.9))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                        .strokeBorder(MedicTheme.hairline, lineWidth: 1)
                )

                // Key-Value Telemetry Rows
                VStack(spacing: 8) {
                    inspectorRow("Files Inside", node.fileCount.formatted())
                    inspectorRow(
                        "Kind",
                        node.isPackage ? "App Package" : (node.isDirectory ? "Folder" : "File")
                    )
                    if let mod = node.lastModified {
                        inspectorRow("Modified", mod.formatted(date: .abbreviated, time: .omitted))
                    }
                }

                // Monospace Path Card
                VStack(alignment: .leading, spacing: 5) {
                    Text("LOCATION")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(MedicTheme.textSecondary)
                    Text(node.url.path)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(MedicTheme.textPrimary.opacity(0.86))
                        .textSelection(.enabled)
                        .lineLimit(4)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(9)
                        .background(
                            RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                                .fill(Color.black.opacity(0.18))
                                .overlay(
                                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                                        .fill(MedicTheme.surfaceBG.opacity(0.45))
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                                .strokeBorder(MedicTheme.hairline, lineWidth: 1)
                        )
                }

                Rectangle()
                    .fill(MedicTheme.hairline.opacity(0.8))
                    .frame(height: 1)

                // Action Stack — 100% Custom Tactile Controls
                VStack(alignment: .leading, spacing: 8) {
                    if isDrillable {
                        MedicActionButton(
                            "Drill Into Folder",
                            icon: "arrow.down.right.circle.fill",
                            tone: .primary
                        ) {
                            store.drillIntoStorageNode(node)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if canTrash {
                        MedicActionButton(
                            inBasket ? "✓ In Cleanup Basket" : "+ Add to Cleanup Basket",
                            icon: inBasket ? "checkmark.circle.fill" : "tray.and.arrow.down.fill",
                            tone: inBasket ? .primary : .subtle
                        ) {
                            store.toggleCleanupBasket(node)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    MedicActionButton(
                        "Reveal in Finder",
                        icon: "folder",
                        tone: .subtle
                    ) {
                        store.revealInFinder(node.url)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if canTrash {
                        MedicActionButton(
                            "Move to Trash…",
                            icon: "trash",
                            tone: .destructive
                        ) {
                            store.requestTrash(
                                title: "Move \(node.name) to Trash?",
                                explanation: "This item (\(ByteFormatterHelper.formatBytes(node.sizeBytes))) will be moved to macOS Trash and can be restored from Finder.",
                                urls: [node.url],
                                estimatedSizes: [node.url: node.sizeBytes]
                            ) {
                                store.startStorageScan(at: storage.storageTargetURL)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(16)
        }
        .background(
            LinearGradient(
                colors: [MedicTheme.sidebarBG.opacity(0.88), MedicTheme.sidebarBG.opacity(0.68)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private func inspectorRow(_ key: String, _ val: String) -> some View {
        HStack {
            Text(key)
                .font(.system(size: 11.5))
                .foregroundStyle(MedicTheme.textSecondary)
            Spacer()
            Text(val)
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(MedicTheme.textPrimary)
                .lineLimit(1)
        }
    }
}

// MARK: - DaisyDisk-Style Bottom Cleanup Basket Tray

struct CleanupBasketTrayView: View {
    let store: MedicStore
    let storage: StorageStore

    var body: some View {
        VStack(spacing: 0) {
            // Subtle Crimson-Lit Top Specular Rim
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [
                            MedicTheme.medicalRed.opacity(0.55),
                            Color.white.opacity(0.14),
                            MedicTheme.medicalRed.opacity(0.35)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: 1)

            HStack(spacing: 14) {
                // Basket Identity & Total Reclaimable Badge
                HStack(spacing: 10) {
                    ZStack(alignment: .topTrailing) {
                        RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [MedicTheme.medicalRed.opacity(0.28), MedicTheme.medicalRed.opacity(0.12)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 36, height: 36)
                            .overlay(
                                Image(systemName: "tray.full.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(MedicTheme.medicalRed)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                                    .strokeBorder(MedicTheme.medicalRed.opacity(0.40), lineWidth: 1)
                            )

                        Text("\(storage.cleanupBasket.count)")
                            .font(.system(size: 9.5, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(MedicTheme.medicalRed))
                            .offset(x: 5, y: -4)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Cleanup Basket")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(MedicTheme.textPrimary)
                            .lineLimit(1)
                        Text("\(storage.cleanupBasket.count) \(storage.cleanupBasket.count == 1 ? "item" : "items") · \(ByteFormatterHelper.formatBytes(storage.cleanupBasketTotalBytes)) reclaimable")
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.textSecondary)
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }

                // Collected Items Chip Strip
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(storage.cleanupBasket) { item in
                            CleanupBasketChip(
                                item: item,
                                onInspect: {
                                    storage.selectedStorageNode = item
                                },
                                onRemove: {
                                    store.toggleCleanupBasket(item)
                                }
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxWidth: .infinity)

                // Clear & Move Basket to Trash CTAs
                HStack(spacing: 8) {
                    MedicActionButton(
                        "Clear",
                        icon: "xmark",
                        tone: .subtle,
                        isCompact: true
                    ) {
                        store.clearCleanupBasket()
                    }

                    MedicActionButton(
                        "Move Basket to Trash (\(ByteFormatterHelper.formatBytes(storage.cleanupBasketTotalBytes)))",
                        icon: "trash.fill",
                        tone: .medicalCrimson
                    ) {
                        store.promptTrashCleanupBasket()
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background(
                LinearGradient(
                    colors: [
                        MedicTheme.panelBG.opacity(0.98),
                        MedicTheme.sidebarBG.opacity(0.98)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }
}

private struct CleanupBasketChip: View {
    let item: StorageNode
    let onInspect: () -> Void
    let onRemove: () -> Void
    @StateObject private var hover = StorageHoverState()

    var body: some View {
        let color = MedicTheme.color(for: item.category)

        HStack(spacing: 6) {
            Button(action: onInspect) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(color)
                        .frame(width: 7, height: 7)
                    Text(item.name)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(MedicTheme.textPrimary)
                        .lineLimit(1)
                        .frame(maxWidth: 150, alignment: .leading)
                    Text(ByteFormatterHelper.formatBytes(item.sizeBytes))
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(MedicTheme.textSecondary)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)

            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(MedicTheme.textSecondary)
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(Color.white.opacity(hover.isHovered ? 0.12 : 0.05)))
            }
            .buttonStyle(.plain)
            .help("Remove from Cleanup Basket")
        }
        .padding(.leading, 9)
        .padding(.trailing, 5)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(hover.isHovered ? MedicTheme.surfaceBG : MedicTheme.surfaceBG.opacity(0.75))
        )
        .overlay(
            Capsule()
                .strokeBorder(hover.isHovered ? Color.white.opacity(0.18) : MedicTheme.hairline, lineWidth: 1)
        )
        .onHover { hover.isHovered = $0 }
    }
}

// MARK: - Bespoke Studio Pill Controls

private final class StorageHoverState: ObservableObject {
    @Published var isHovered: Bool = false
}

private struct StorageStudioPillButton: View {
    let title: String
    let icon: String
    let isActive: Bool
    var isCompact: Bool = false
    let action: () -> Void

    @StateObject private var hover = StorageHoverState()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: isCompact ? 10 : 11, weight: .semibold))
                Text(title)
                    .font(.system(size: isCompact ? 11 : 12, weight: isActive ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? MedicTheme.emerald : MedicTheme.textPrimary)
            .padding(.horizontal, isCompact ? 9 : 11)
            .padding(.vertical, isCompact ? 4.5 : 6)
            .background(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                    .fill(
                        isActive
                            ? LinearGradient(
                                colors: [MedicTheme.emerald.opacity(0.22), MedicTheme.emerald.opacity(0.10)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            : LinearGradient(
                                colors: [
                                    MedicTheme.surfaceBG.opacity(hover.isHovered ? 1.0 : 0.85),
                                    MedicTheme.panelBG.opacity(hover.isHovered ? 0.95 : 0.78)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                    .strokeBorder(
                        isActive
                            ? MedicTheme.emerald.opacity(0.45)
                            : (hover.isHovered ? Color.white.opacity(0.16) : MedicTheme.hairline),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovered = $0 }
    }
}

private struct StorageModeTabPill: View {
    let title: String
    let icon: String?
    let isActive: Bool
    let action: () -> Void

    @StateObject private var hover = StorageHoverState()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 10.5, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 11.5, weight: isActive ? .semibold : .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(isActive ? MedicTheme.textPrimary : (hover.isHovered ? MedicTheme.textPrimary.opacity(0.85) : MedicTheme.textSecondary))
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD - 1, style: .continuous)
                    .fill(
                        isActive
                            ? LinearGradient(
                                colors: [MedicTheme.surfaceBG, MedicTheme.panelBG],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            : LinearGradient(
                                colors: [
                                    hover.isHovered ? Color.white.opacity(0.05) : Color.clear,
                                    Color.clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD - 1, style: .continuous)
                    .strokeBorder(
                        isActive
                            ? LinearGradient(
                                colors: [Color.white.opacity(0.20), Color.white.opacity(0.05)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            : LinearGradient(colors: [Color.clear], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
            )
            .shadow(color: isActive ? Color.black.opacity(0.22) : .clear, radius: 3, x: 0, y: 1)
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovered = $0 }
    }
}

private struct StorageBreadcrumbPill: View {
    let title: String
    let isCurrent: Bool
    let action: () -> Void

    @StateObject private var hover = StorageHoverState()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if isCurrent {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(MedicTheme.emerald)
                }
                Text(title)
                    .font(.system(size: 12, weight: isCurrent ? .semibold : .medium))
                    .foregroundStyle(isCurrent ? MedicTheme.textPrimary : (hover.isHovered ? MedicTheme.textPrimary : MedicTheme.textSecondary))
                    .lineLimit(1)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(
                RoundedRectangle(cornerRadius: MedicTheme.radiusSM + 1, style: .continuous)
                    .fill(isCurrent ? MedicTheme.surfaceBG.opacity(0.85) : (hover.isHovered ? MedicTheme.surfaceBG.opacity(0.55) : Color.clear))
            )
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovered = $0 }
    }
}

private struct StorageIconButton: View {
    let systemName: String
    let isSpinning: Bool
    let helpText: String
    let action: () -> Void

    @StateObject private var hover = StorageHoverState()

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(hover.isHovered ? MedicTheme.textPrimary : MedicTheme.textSecondary)
                .rotationEffect(.degrees(isSpinning ? 360 : 0))
                .animation(
                    isSpinning ? .linear(duration: 1.0).repeatForever(autoreverses: false) : .default,
                    value: isSpinning
                )
                .frame(width: 30, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    MedicTheme.surfaceBG.opacity(hover.isHovered ? 1.0 : 0.85),
                                    MedicTheme.panelBG.opacity(0.85)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                        .strokeBorder(hover.isHovered ? Color.white.opacity(0.18) : MedicTheme.hairline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .help(helpText)
        .onHover { hover.isHovered = $0 }
    }
}
