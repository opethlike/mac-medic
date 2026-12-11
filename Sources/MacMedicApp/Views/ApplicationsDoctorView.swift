import SwiftUI
import MacMedicCore

struct ApplicationsDoctorView: View {
    @ObservedObject var store: MedicStore
    @FocusState private var focusedAppID: String?

    private var filteredApps: [InstalledAppFootprint] {
        let q = store.appSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.installedApps.filter { app in
            if store.appOnlyRosetta && app.architecture != .intelRosetta {
                return false
            }
            switch store.appSizeOrUsageFilter {
            case 1: // Large > 500 MB
                if app.totalBytes < 500_000_000 { return false }
            case 2: // Unused 90d+
                if (app.daysSinceOpened ?? 0) < 90 { return false }
            case 3: // Intel / Rosetta
                if app.architecture != .intelRosetta { return false }
            default:
                break
            }
            if q.isEmpty { return true }
            return app.name.lowercased().contains(q) || app.bundleIdentifier.lowercased().contains(q)
        }
    }

    private var inspectedApp: InstalledAppFootprint? {
        if let id = store.selectedAppID, let found = filteredApps.first(where: { $0.id == id }) {
            return found
        }
        if let id = store.selectedAppID, let found = store.installedApps.first(where: { $0.id == id }) {
            return found
        }
        return filteredApps.first ?? store.installedApps.first
    }

    private var batchSelectedApps: [InstalledAppFootprint] {
        store.installedApps.filter { store.selectedBatchAppIDs.contains($0.id) && !$0.isAppleSystemApp }
    }

    private var batchSelectedTotalBytes: UInt64 {
        batchSelectedApps.reduce(UInt64(0)) { $0 &+ $1.totalBytes }
    }

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Rectangle()
                .fill(MedicTheme.hairline)
                .frame(height: 1)

            if store.isScanningApps && store.installedApps.isEmpty {
                VStack(spacing: 12) {
                    ProgressView().controlSize(.large)
                    Text("Inspecting installed apps, ~/Library data, and leftovers…")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(MedicTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.appsTabIndex == 0 {
                uninstallerWorkbenchView
            } else {
                orphanedLeftoversView
            }
        }
        .onAppear {
            if store.selectedAppID == nil, let first = store.installedApps.first {
                store.selectAppForInspection(first)
            }
        }
    }

    // MARK: - Top Header Bar

    private var topHeaderBar: some View {
        let totalAppsFootprint = store.installedApps.reduce(UInt64(0)) { $0 &+ $1.totalBytes }
        let totalOrphans = store.orphanedLeftovers.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }

        return VStack(spacing: 10) {
            HStack(spacing: 12) {
                // Segmented Switch: Installed Apps | Deleted App Leftovers
                HStack(spacing: 3) {
                    tabButton("Installed Apps (\(store.installedApps.count))", index: 0)
                    tabButton(
                        "Deleted App Leftovers (\(store.orphanedLeftovers.count))",
                        index: 1,
                        highlightWarn: !store.orphanedLeftovers.isEmpty
                    )
                }
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                        .fill(MedicTheme.surfaceBG.opacity(0.85))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                        .strokeBorder(MedicTheme.hairline, lineWidth: 1)
                )

                if store.appsTabIndex == 0 {
                    MedicSearchField("Search apps…", text: $store.appSearch, fillOpacity: 0.85)
                        .frame(minWidth: 130, idealWidth: 190, maxWidth: 210)
                }

                Spacer()

                if store.appsTabIndex == 0 && !batchSelectedApps.isEmpty {
                    MedicActionButton(
                        "Uninstall \(batchSelectedApps.count) App\(batchSelectedApps.count == 1 ? "" : "s") (\(ByteFormatterHelper.formatBytes(batchSelectedTotalBytes)))",
                        icon: "trash.fill",
                        tone: .medicalCrimson,
                        isCompact: true
                    ) {
                        store.promptBatchUninstallSelectedApps()
                    }
                } else {
                    Text(store.appsTabIndex == 0
                         ? "Total Footprint: \(ByteFormatterHelper.formatBytes(totalAppsFootprint))"
                         : "Leftover Clutter: \(ByteFormatterHelper.formatBytes(totalOrphans))")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(MedicTheme.textSecondary)
                }

                MedicActionButton("Rescan", icon: "arrow.clockwise", tone: .subtle, isCompact: true) {
                    Task { await store.scanApplicationsAndOrphans() }
                }
            }

            if store.appsTabIndex == 0 {
                filterStrip
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(MedicTheme.sidebarBG.opacity(0.45))
    }

    private var filterStrip: some View {
        let largeCount = store.installedApps.filter { $0.totalBytes >= 500_000_000 }.count
        let unusedCount = store.installedApps.filter { ($0.daysSinceOpened ?? 0) >= 90 }.count
        let rosettaCount = store.installedApps.filter { $0.architecture == .intelRosetta }.count

        return HStack(spacing: 8) {
            filterChip("All", count: store.installedApps.count, tag: 0)
            filterChip("Large > 500 MB", count: largeCount, tag: 1)
            filterChip("Unused 90d+", count: unusedCount, tag: 2, accentColor: MedicTheme.amber)
            filterChip("Intel / Rosetta", count: rosettaCount, tag: 3, accentColor: MedicTheme.coral)

            Spacer()

            HStack(spacing: 12) {
                legendItem("App", MedicTheme.cyan)
                legendItem("Data", Color(red: 0.435, green: 0.495, blue: 0.745))
                legendItem("Cache", MedicTheme.amber)
            }
        }
    }

    private func filterChip(_ title: String, count: Int, tag: Int, accentColor: Color = MedicTheme.cyan) -> some View {
        let active = store.appSizeOrUsageFilter == tag
        return Button {
            store.appSizeOrUsageFilter = tag
            store.appOnlyRosetta = (tag == 3)
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                Text("\(count)")
                    .font(.system(size: 10.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(active ? accentColor : MedicTheme.textSecondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(
                        Capsule().fill(active ? accentColor.opacity(0.18) : MedicTheme.panelBottomBG.opacity(0.75))
                    )
            }
            .foregroundStyle(active ? MedicTheme.textPrimary : MedicTheme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(active ? accentColor.opacity(0.16) : MedicTheme.surfaceBG.opacity(0.55))
            )
            .overlay(
                Capsule()
                    .strokeBorder(active ? accentColor.opacity(0.45) : MedicTheme.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(MedicFocusableButtonStyle(isCapsule: true))
        .medicSelectable(isSelected: active)
    }

    private func tabButton(_ title: String, index: Int, highlightWarn: Bool = false) -> some View {
        let active = store.appsTabIndex == index
        return Button {
            store.appsTabIndex = index
        } label: {
            HStack(spacing: 6) {
                if highlightWarn {
                    Circle().fill(MedicTheme.amber).frame(width: 6, height: 6)
                }
                Text(title)
                    .font(.system(size: 12, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? MedicTheme.textPrimary : MedicTheme.textSecondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: MedicTheme.radiusSM + 1, style: .continuous)
                    .fill(active ? MedicTheme.panelTopBG : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MedicTheme.radiusSM + 1, style: .continuous)
                    .strokeBorder(active ? MedicTheme.specularTop : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(MedicFocusableButtonStyle(cornerRadius: MedicTheme.radiusSM + 1))
        .medicSelectable(isSelected: active)
    }

    // MARK: - Master-Detail Uninstaller Workbench

    private var uninstallerWorkbenchView: some View {
        let maxAppSize = max(UInt64(1), filteredApps.map(\.totalBytes).max() ?? 1)

        return GeometryReader { geo in
            let inspectorW = min(446, max(356, geo.size.width * 0.42))
            HStack(spacing: 0) {
                // Left: Installed Apps List
                Group {
                    if filteredApps.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "app.dashed")
                                .font(.system(size: 28, weight: .light))
                                .foregroundStyle(MedicTheme.textSecondary)
                            Text("No apps match this filter.")
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(MedicTheme.textSecondary)
                            if store.appSizeOrUsageFilter != 0 || !store.appSearch.isEmpty {
                                MedicActionButton("Show All Apps", tone: .subtle, isCompact: true) {
                                    store.appSizeOrUsageFilter = 0
                                    store.appOnlyRosetta = false
                                    store.appSearch = ""
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollViewReader { proxy in
                            ScrollView {
                                LazyVStack(spacing: 8) {
                                    ForEach(filteredApps) { app in
                                        appMasterRow(app, maxBytes: maxAppSize)
                                            .id(app.id)
                                    }
                                }
                                .padding(16)
                            }
                            .onChange(of: focusedAppID) { _, newID in
                                if let newID {
                                    withAnimation(.easeOut(duration: 0.12)) {
                                        proxy.scrollTo(newID)
                                    }
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Rectangle()
                    .fill(MedicTheme.hairline)
                    .frame(width: 1)

                // Right: Uninstaller Inspector
                Group {
                    if let app = inspectedApp {
                        uninstallerInspector(for: app)
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "square.stack.3d.up")
                                .font(.system(size: 28, weight: .light))
                                .foregroundStyle(MedicTheme.textSecondary)
                            Text("Select an app to inspect its files and uninstall options.")
                                .font(.system(size: 13))
                                .foregroundStyle(MedicTheme.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(32)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(width: inspectorW)
                .clipped()
                .background(MedicTheme.sidebarBG.opacity(0.42))
            }
        }
    }

    private func appMasterRow(_ app: InstalledAppFootprint, maxBytes: UInt64) -> some View {
        let isInspected = inspectedApp?.id == app.id
        let isBatchChecked = store.selectedBatchAppIDs.contains(app.id)
        let scale = Double(app.totalBytes) / Double(maxBytes)
        let bundleShare = app.totalBytes > 0 ? Double(app.appBundleBytes) / Double(app.totalBytes) : 0
        let supportShare = app.totalBytes > 0 ? Double(app.supportAndContainerBytes) / Double(app.totalBytes) : 0
        let cacheShare = app.totalBytes > 0 ? Double(app.cacheBytes) / Double(app.totalBytes) : 0
        let dataColor = Color(red: 0.435, green: 0.495, blue: 0.745)

        return HStack(spacing: 12) {
            if app.isAppleSystemApp {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(MedicTheme.textSecondary.opacity(0.6))
                    .frame(width: 18, height: 18)
            } else {
                MedicCheckButton(isChecked: isBatchChecked) {
                    if isBatchChecked {
                        store.selectedBatchAppIDs.remove(app.id)
                    } else {
                        store.selectedBatchAppIDs.insert(app.id)
                    }
                }
            }

            Button {
                store.selectAppForInspection(app)
            } label: {
                HStack(spacing: 12) {
                    AppIconView(path: app.bundleURL.path, fallbackSymbol: "app.fill", size: 36)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 7) {
                            Text(app.name)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(MedicTheme.textPrimary)
                                .lineLimit(1)
                                .frame(minWidth: 96, alignment: .leading)
                                .layoutPriority(2)

                            Text("v\(app.version)")
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .foregroundStyle(MedicTheme.textSecondary)
                                .lineLimit(1)

                            if let days = app.daysSinceOpened, days >= 90 {
                                badgePill("Unused \(days)d", color: MedicTheme.amber)
                            }

                            if app.architecture == .intelRosetta {
                                badgePill("Intel · Slow", color: MedicTheme.coral)
                            }
                        }

                        // Stacked Footprint Bar
                        GeometryReader { geo in
                            let barWidth = max(14, geo.size.width * CGFloat(scale))
                            HStack(spacing: 1.5) {
                                if bundleShare > 0.005 {
                                    Rectangle().fill(MedicTheme.cyan).frame(width: max(3, barWidth * CGFloat(bundleShare)))
                                }
                                if supportShare > 0.005 {
                                    Rectangle().fill(dataColor).frame(width: max(3, barWidth * CGFloat(supportShare)))
                                }
                                if cacheShare > 0.005 {
                                    Rectangle().fill(MedicTheme.amber).frame(width: max(3, barWidth * CGFloat(cacheShare)))
                                }
                                Spacer(minLength: 0)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                        }
                        .frame(height: 6)

                        HStack(spacing: 10) {
                            Text("App \(ByteFormatterHelper.formatBytes(app.appBundleBytes))")
                            Text("Data \(ByteFormatterHelper.formatBytes(app.supportAndContainerBytes))")
                            Text("Cache \(ByteFormatterHelper.formatBytes(app.cacheBytes))")
                                .foregroundStyle(app.cacheBytes >= 500_000_000 ? MedicTheme.amber : MedicTheme.textSecondary)
                            if !app.associatedFiles.isEmpty {
                                Text("· \(app.associatedFiles.count) items")
                            }
                        }
                        .font(.system(size: 10.5))
                        .monospacedDigit()
                        .foregroundStyle(MedicTheme.textSecondary)
                        .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .trailing, spacing: 3) {
                        Text(ByteFormatterHelper.formatBytes(app.totalBytes))
                            .font(.system(size: 13.5, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.textPrimary)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(isInspected ? MedicTheme.medicalRed : MedicTheme.textSecondary.opacity(0.45))
                    }
                    .frame(width: 78, alignment: .trailing)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(
                MedicFocusableButtonStyle(
                    cornerRadius: MedicTheme.radiusMD,
                    isExternallyFocused: focusedAppID == app.id
                )
            )
            .focused($focusedAppID, equals: app.id)
            .medicSelectable(isSelected: isInspected)
            .onKeyPress(.upArrow) {
                moveAppSelection(by: -1, from: app.id)
            }
            .onKeyPress(.downArrow) {
                moveAppSelection(by: 1, from: app.id)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                .fill(
                    isInspected
                        ? LinearGradient(
                            colors: [MedicTheme.surfaceBG, MedicTheme.panelTopBG],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        : LinearGradient(
                            colors: [MedicTheme.panelTopBG.opacity(0.75), MedicTheme.panelBottomBG.opacity(0.75)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                .strokeBorder(
                    isInspected ? MedicTheme.medicalRed.opacity(0.52) : MedicTheme.hairline,
                    lineWidth: isInspected ? 1.2 : 1
                )
        )
    }

    private func moveAppSelection(by delta: Int, from currentID: String) -> KeyPress.Result {
        let apps = filteredApps
        guard let currentIndex = apps.firstIndex(where: { $0.id == currentID }) else {
            return .ignored
        }
        let nextIndex = currentIndex + delta
        guard apps.indices.contains(nextIndex) else {
            return .handled
        }
        let nextApp = apps[nextIndex]
        store.selectAppForInspection(nextApp)
        focusedAppID = nextApp.id
        return .handled
    }

    // MARK: - Right-Hand Uninstaller Inspector

    private func uninstallerInspector(for app: InstalledAppFootprint) -> some View {
        let files = effectiveAssociatedFiles(for: app)
        let selectedFiles = files.filter { store.selectedUninstallFilePaths.contains($0.url.path) }
        let selectedBytes = selectedFiles.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }
        let hasNonBundleFiles = files.contains { $0.kind != .appBundle }
        let hasCacheFiles = files.contains { $0.kind == .cachesAndLogs }

        return VStack(spacing: 0) {
            // Inspector Hero Header
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    AppIconView(path: app.bundleURL.path, fallbackSymbol: "app.fill", size: 48)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.name)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(MedicTheme.textPrimary)
                            .lineLimit(1)

                        HStack(spacing: 7) {
                            Text("v\(app.version)")
                                .font(.system(size: 11.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(MedicTheme.textSecondary)
                            Text("·")
                                .foregroundStyle(MedicTheme.textSecondary.opacity(0.5))
                            Text(app.architecture.rawValue)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(app.architecture == .intelRosetta ? MedicTheme.coral : MedicTheme.textSecondary)
                        }

                        if let days = app.daysSinceOpened {
                            Text(days == 0 ? "Opened today" : (days >= 90 ? "Unused for \(days) days" : "Last opened \(days)d ago"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(days >= 90 ? MedicTheme.amber : MedicTheme.textSecondary)
                        }
                    }

                    Spacer(minLength: 4)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(ByteFormatterHelper.formatBytes(app.totalBytes))
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.textPrimary)
                        Text("\(files.count) item\(files.count == 1 ? "" : "s")")
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.textSecondary)
                    }
                }

                // Quick Select / Deselect bar
                HStack {
                    Text("Associated Files to Remove")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(MedicTheme.textSecondary)
                    Spacer()
                    let allChecked = !files.isEmpty && selectedFiles.count == files.count
                    Button {
                        if allChecked {
                            store.selectedUninstallFilePaths.removeAll()
                        } else {
                            store.selectedUninstallFilePaths = Set(files.map(\.url.path))
                        }
                    } label: {
                        Text(allChecked ? "Uncheck All" : "Check All")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(MedicTheme.cyan)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(MedicFocusableButtonStyle(cornerRadius: MedicTheme.radiusSM))
                }
            }
            .padding(18)

            Rectangle()
                .fill(MedicTheme.hairline)
                .frame(height: 1)

            // Grouped Associated Files Checklist
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(AppFileKind.allCases) { kind in
                        let groupFiles = files.filter { $0.kind == kind }
                        if !groupFiles.isEmpty {
                            associatedFileGroupCard(kind: kind, files: groupFiles, isProtected: app.isAppleSystemApp)
                        }
                    }
                }
                .padding(16)
            }

            Rectangle()
                .fill(MedicTheme.hairline)
                .frame(height: 1)

            // Bottom Action Dock
            VStack(spacing: 10) {
                if app.isAppleSystemApp {
                    HStack(spacing: 8) {
                        Image(systemName: "shield.lefthalf.filled")
                            .foregroundStyle(MedicTheme.amber)
                        Text("Protected system or Mac Medic app — cannot be uninstalled.")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(MedicTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack {
                    MedicActionButton(
                        selectedFiles.isEmpty
                            ? "Select Files to Uninstall"
                            : "Uninstall App (\(ByteFormatterHelper.formatBytes(selectedBytes)))",
                        icon: "trash.fill",
                        tone: .medicalCrimson,
                        isDisabled: app.isAppleSystemApp || selectedFiles.isEmpty
                    ) {
                        store.promptCompleteUninstall(for: app)
                    }
                    Spacer(minLength: 0)
                    MedicActionButton("Reveal", icon: "folder", tone: .subtle, isCompact: true) {
                        store.revealInFinder(app.bundleURL)
                    }
                }

                HStack(spacing: 8) {
                    MedicActionButton(
                        "Reset App",
                        icon: "arrow.counterclockwise",
                        tone: .subtle,
                        isCompact: true,
                        isDisabled: !hasNonBundleFiles
                    ) {
                        store.promptResetApp(app)
                    }

                    MedicActionButton(
                        "Clear Cache Only",
                        icon: "sparkles",
                        tone: .subtle,
                        isCompact: true,
                        isDisabled: !hasCacheFiles
                    ) {
                        store.promptClearAppCache(app)
                    }

                    Spacer(minLength: 0)
                }

                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(MedicTheme.emerald)
                    Text("Quits running app & moves items to macOS Trash — reversible anytime.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(MedicTheme.textSecondary)
                        .lineLimit(1)
                    Spacer()
                }
            }
            .padding(16)
            .background(MedicTheme.panelBottomBG.opacity(0.9))
        }
    }

    private func associatedFileGroupCard(kind: AppFileKind, files: [AssociatedAppFile], isProtected: Bool) -> some View {
        let isCollapsed = store.collapsedAppFileKinds.contains(kind)
        let groupBytes = files.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }
        let kindColor = colorForFileKind(kind)

        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    if isCollapsed {
                        store.collapsedAppFileKinds.remove(kind)
                    } else {
                        store.collapsedAppFileKinds.insert(kind)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(MedicTheme.textSecondary)
                        .frame(width: 12)

                    Image(systemName: kind.symbolName)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(kindColor)
                        .frame(width: 16)

                    Text(kind.rawValue)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                        .lineLimit(1)

                    Text("\(files.count)")
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(MedicTheme.textSecondary)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(MedicTheme.surfaceBG))

                    Spacer()

                    Text(ByteFormatterHelper.formatBytes(groupBytes))
                        .font(.system(size: 11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(MedicTheme.textPrimary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(MedicFocusableButtonStyle(cornerRadius: MedicTheme.radiusMD + 2))
            .medicDisclosure(isExpanded: !isCollapsed)

            if !isCollapsed {
                Rectangle()
                    .fill(MedicTheme.hairline)
                    .frame(height: 1)

                VStack(spacing: 0) {
                    ForEach(Array(files.enumerated()), id: \.element.id) { idx, file in
                        let checked = store.selectedUninstallFilePaths.contains(file.url.path)
                        HStack(spacing: 9) {
                            if isProtected {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(MedicTheme.textSecondary.opacity(0.6))
                                    .frame(width: 18, height: 18)
                            } else {
                                MedicCheckButton(isChecked: checked) {
                                    store.toggleUninstallFileSelection(file.url.path)
                                }
                            }

                            VStack(alignment: .leading, spacing: 1.5) {
                                Text(file.url.lastPathComponent)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(MedicTheme.textPrimary)
                                    .lineLimit(1)
                                Text(abbreviateHomePath(file.url.path))
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(MedicTheme.textSecondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Text(ByteFormatterHelper.formatBytes(file.sizeBytes))
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(MedicTheme.textSecondary)
                                .frame(minWidth: 58, alignment: .trailing)

                            Button {
                                store.revealInFinder(file.url)
                            } label: {
                                Image(systemName: "arrow.up.forward.square")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(MedicTheme.textSecondary)
                                    .padding(3)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(MedicFocusableButtonStyle(cornerRadius: MedicTheme.radiusSM))
                            .accessibilityLabel("Reveal \(file.url.lastPathComponent) in Finder")
                            .help("Reveal in Finder")
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7.5)

                        if idx < files.count - 1 {
                            Rectangle()
                                .fill(MedicTheme.hairline.opacity(0.6))
                                .frame(height: 1)
                                .padding(.leading, 39)
                        }
                    }
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                .fill(MedicTheme.panelTopBG.opacity(0.85))
        )
        .overlay(
            RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                .strokeBorder(MedicTheme.hairline, lineWidth: 1)
        )
    }

    // MARK: - Deleted App Leftovers Tab

    private var orphanedLeftoversView: some View {
        let selected = store.orphanedLeftovers.filter { store.selectedOrphanPaths.contains($0.id) }
        let selectedTotal = selected.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }

        return VStack(spacing: 0) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Deleted App Leftovers")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                    Text("Support folders, containers, and caches still sitting in ~/Library after their apps were removed.")
                        .font(.system(size: 12))
                        .foregroundStyle(MedicTheme.textSecondary)
                }

                Spacer()

                MedicActionButton(
                    selected.isEmpty
                        ? "Remove Selected Leftovers"
                        : "Remove \(selected.count) Leftover\(selected.count == 1 ? "" : "s") (\(ByteFormatterHelper.formatBytes(selectedTotal)))",
                    icon: "trash.fill",
                    tone: .medicalCrimson,
                    isDisabled: selected.isEmpty
                ) {
                    let urls = selected.map(\.url)
                    let sizes = Dictionary(uniqueKeysWithValues: selected.map { ($0.url, $0.sizeBytes) })
                    store.requestTrash(
                        title: "Move Deleted App Leftovers to Trash?",
                        explanation: "Moves \(selected.count) leftover folder\(selected.count == 1 ? "" : "s") from previously removed apps into macOS Trash.",
                        urls: urls,
                        estimatedSizes: sizes
                    ) {
                        Task { await store.scanApplicationsAndOrphans() }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)

            Rectangle()
                .fill(MedicTheme.hairline)
                .frame(height: 1)

            if store.orphanedLeftovers.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(MedicTheme.emerald)
                    Text("No deleted app leftovers found in ~/Library.")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                    Text("Your Library folders are clean and tidy.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(MedicTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(store.orphanedLeftovers.enumerated()), id: \.element.id) { idx, orphan in
                            let checked = store.selectedOrphanPaths.contains(orphan.id)
                            HStack(spacing: 14) {
                                MedicCheckButton(isChecked: checked) {
                                    if checked {
                                        store.selectedOrphanPaths.remove(orphan.id)
                                    } else {
                                        store.selectedOrphanPaths.insert(orphan.id)
                                    }
                                }

                                ZStack {
                                    RoundedRectangle(cornerRadius: MedicTheme.radiusSM + 2, style: .continuous)
                                        .fill(MedicTheme.amber.opacity(0.14))
                                        .frame(width: 32, height: 32)
                                    Image(systemName: "folder.badge.questionmark")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(MedicTheme.amber)
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 8) {
                                        Text(orphan.domainName)
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .foregroundStyle(MedicTheme.textPrimary)
                                        badgePill(orphan.locationKind, color: MedicTheme.slateAccent)
                                    }
                                    Text(abbreviateHomePath(orphan.url.path))
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(MedicTheme.textSecondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Text(ByteFormatterHelper.formatBytes(orphan.sizeBytes))
                                    .font(.system(size: 13.5, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(MedicTheme.textPrimary)
                                    .frame(width: 88, alignment: .trailing)

                                MedicActionButton("Reveal", icon: "folder", tone: .subtle, isCompact: true) {
                                    store.revealInFinder(orphan.url)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)

                            if idx < store.orphanedLeftovers.count - 1 {
                                Rectangle()
                                    .fill(MedicTheme.hairline)
                                    .frame(height: 1)
                            }
                        }
                    }
                    .medicPanel(padding: 6)
                    .padding(22)
                }
            }
        }
    }

    // MARK: - Helpers

    private func effectiveAssociatedFiles(for app: InstalledAppFootprint) -> [AssociatedAppFile] {
        if !app.associatedFiles.isEmpty {
            return app.associatedFiles
        }
        var items: [AssociatedAppFile] = [
            AssociatedAppFile(url: app.bundleURL, kind: .appBundle, sizeBytes: app.appBundleBytes)
        ]
        for url in app.relatedPaths {
            items.append(AssociatedAppFile(url: url, kind: .supportData, sizeBytes: 0))
        }
        for url in app.cachePaths {
            items.append(AssociatedAppFile(url: url, kind: .cachesAndLogs, sizeBytes: 0))
        }
        return items
    }

    private func colorForFileKind(_ kind: AppFileKind) -> Color {
        switch kind {
        case .appBundle: return MedicTheme.cyan
        case .supportData: return Color(red: 0.435, green: 0.495, blue: 0.745)
        case .cachesAndLogs: return MedicTheme.amber
        case .preferencesAndState: return MedicTheme.emerald
        case .launchHelpers: return MedicTheme.medicalRed
        }
    }

    private func badgePill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.15)))
            .overlay(Capsule().strokeBorder(color.opacity(0.32), lineWidth: 0.8))
    }

    private func legendItem(_ label: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(MedicTheme.textSecondary)
        }
    }

    private func abbreviateHomePath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}
