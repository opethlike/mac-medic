import SwiftUI
import MacMedicCore

struct SystemProcessesView: View {
    let store: MedicStore
    let telemetry: TelemetryStore
    @Bindable var processesUI: ProcessesUIStore
    let startup: StartupStore
    let navigation: NavigationUIStore

    private var filteredProcesses: [ProcessRecord] {
        let query = processesUI.processSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = telemetry.processes.filter { proc in
            // In Friendly Default View (when not searching and toggle is off), hide quiet background daemons
            if !processesUI.showAllBackgroundProcesses && query.isEmpty {
                let isNotable = proc.isGUIApp || proc.residentBytes >= 150_000_000 || proc.cpuPercent >= 10.0
                if !isNotable { return false }
            }

            switch processesUI.processFilter {
            case .all:
                break
            case .appsOnly:
                if !proc.isGUIApp { return false }
            case .highImpact:
                let isHeavy = proc.impact >= .warning || proc.residentBytes >= 1_000_000_000 || proc.cpuPercent >= 25.0
                if !isHeavy { return false }
            }

            if query.isEmpty { return true }
            return proc.name.lowercased().contains(query)
                || String(proc.pid).contains(query)
                || proc.executablePath.lowercased().contains(query)
        }

        switch processesUI.processSort {
        case .memory:
            return base.sorted { $0.residentBytes > $1.residentBytes }
        case .cpu:
            return base.sorted { $0.cpuPercent > $1.cpuPercent }
        case .threads:
            return base.sorted { $0.threadCount > $1.threadCount }
        case .name:
            return base.sorted { $0.name.lowercased() < $1.name.lowercased() }
        }
    }

    private var selectedProcess: ProcessRecord? {
        if let pid = processesUI.selectedProcessPID,
           let match = telemetry.processes.first(where: { $0.pid == pid }) {
            return match
        }
        return filteredProcesses.first ?? telemetry.processes.first
    }

    private var selectedBatchProcesses: [ProcessRecord] {
        telemetry.processes.filter {
            !$0.isProtectedSystemProcess && processesUI.selectedProcessPIDsForBatchQuit.contains($0.pid)
        }
    }

    private var selectedBatchBytes: UInt64 {
        selectedBatchProcesses.reduce(UInt64(0)) { $0 &+ $1.residentBytes }
    }

    private var heavyQuittableProcesses: [ProcessRecord] {
        telemetry.processes.filter {
            !$0.isProtectedSystemProcess && ($0.residentBytes >= 500_000_000 || $0.cpuPercent >= 25.0)
        }
    }

    private var brokenStartupCount: Int {
        startup.launchAgents.filter(\.isBrokenTarget).count
    }

    private var enabledUserLoginCount: Int {
        startup.launchAgents.filter { $0.scope == .userAgent && $0.isEnabled }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            topModeSwitcherBar
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 12)

            Rectangle()
                .fill(MedicTheme.hairline)
                .frame(height: 1)

            if processesUI.speedSubTab == 1 {
                StartupAgentsView(store: store, startup: startup)
            } else {
                runningAppsAndMemoryStage
            }
        }
    }

    // MARK: - Top Mode Switcher

    private var topModeSwitcherBar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 4) {
                modeTabButton(
                    index: 0,
                    title: "Running Apps & Memory",
                    icon: "waveform.path.ecg",
                    badgeText: nil,
                    badgeColor: MedicTheme.cyan
                )
                modeTabButton(
                    index: 1,
                    title: "Login & Startup Items",
                    icon: "bolt.badge.clock",
                    badgeText: brokenStartupCount > 0 ? "\(brokenStartupCount)" : (enabledUserLoginCount > 0 ? "\(enabledUserLoginCount)" : nil),
                    badgeColor: brokenStartupCount > 0 ? MedicTheme.coral : MedicTheme.textSecondary
                )
            }
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                    .fill(MedicTheme.surfaceBG)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                    .strokeBorder(MedicTheme.hairline, lineWidth: 1)
            )

            Spacer()

            if processesUI.speedSubTab == 0 {
                HStack(spacing: 12) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(telemetry.vitals.cpuTotalPercent >= 70 ? MedicTheme.amber : MedicTheme.emerald)
                            .frame(width: 7, height: 7)
                        Text("CPU \(String(format: "%.0f%%", telemetry.vitals.cpuTotalPercent))")
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.textPrimary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        Capsule().fill(MedicTheme.surfaceBG)
                    )
                    .overlay(
                        Capsule().strokeBorder(MedicTheme.hairline, lineWidth: 1)
                    )
                }
            }
        }
    }

    private func modeTabButton(
        index: Int,
        title: String,
        icon: String,
        badgeText: String?,
        badgeColor: Color
    ) -> some View {
        let active = processesUI.speedSubTab == index
        return Button {
            withAnimation(.easeOut(duration: 0.16)) {
                processesUI.speedSubTab = index
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(active ? MedicTheme.emerald : MedicTheme.textSecondary)

                Text(title)
                    .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? MedicTheme.textPrimary : MedicTheme.textSecondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if let badgeText {
                    Text(badgeText)
                        .font(.system(size: 10, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(badgeColor == MedicTheme.coral ? MedicTheme.coral : MedicTheme.textPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule().fill(
                                badgeColor == MedicTheme.coral
                                    ? MedicTheme.coral.opacity(0.18)
                                    : MedicTheme.hairline
                            )
                        )
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                    .fill(active ? MedicTheme.panelBG : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                    .strokeBorder(active ? MedicTheme.hairline : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Running Apps & Memory Stage

    private var runningAppsAndMemoryStage: some View {
        VStack(spacing: 0) {
            memoryReliefStudioCard
                .padding(.horizontal, 22)
                .padding(.top, 16)
                .padding(.bottom, 12)

            filterToolbar
                .padding(.horizontal, 22)
                .padding(.bottom, 10)

            Rectangle()
                .fill(MedicTheme.hairline)
                .frame(height: 1)

            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    columnHeader
                    if filteredProcesses.isEmpty {
                        emptyProcessesView
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(filteredProcesses.prefix(160)) { proc in
                                    processRow(proc)
                                    Rectangle()
                                        .fill(MedicTheme.hairline.opacity(0.55))
                                        .frame(height: 1)
                                        .padding(.leading, 56)
                                }
                            }
                        }
                    }
                }

                Rectangle()
                    .fill(MedicTheme.hairline)
                    .frame(width: 1)

                if let selected = selectedProcess {
                    processInspector(selected)
                        .frame(width: 306)
                }
            }
        }
    }

    // MARK: - Unified Memory & Swap Relief Studio Card

    private var memoryReliefStudioCard: some View {
        let mem = telemetry.vitals.memory
        let total = max(1.0, Double(mem.totalBytes))
        let wiredFrac = Double(mem.wiredBytes) / total
        let appFrac = Double(mem.appBytes) / total
        let compFrac = Double(mem.compressedBytes) / total
        let cacheFrac = Double(mem.cachedFilesBytes) / total
        let swapGB = Double(mem.swapUsedBytes) / 1_073_741_824.0

        return VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 9) {
                        Text("Unified Memory & Swap Relief")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(MedicTheme.textPrimary)

                        SeverityPill(
                            text: "Pressure: \(mem.pressureLevel.label)",
                            severity: mem.pressureLevel.severity
                        )
                    }

                    Text("macOS fills spare memory with Healthy File Cache and frees it instantly when apps need room.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(MedicTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 10)

                if !selectedBatchProcesses.isEmpty {
                    HStack(spacing: 8) {
                        MedicActionButton("Clear", tone: .subtle, isCompact: true) {
                            processesUI.selectedProcessPIDsForBatchQuit.removeAll()
                        }

                        MedicActionButton(
                            "Quit Selected Apps (Free ~\(ByteFormatterHelper.formatMemory(selectedBatchBytes)))",
                            icon: "bolt.fill",
                            tone: .medicalCrimson,
                            isCompact: true
                        ) {
                            store.promptBatchQuitProcesses(selectedBatchProcesses)
                        }
                    }
                } else {
                    HStack(spacing: 12) {
                        VStack(alignment: .trailing, spacing: 1) {
                            HStack(spacing: 4) {
                                Text(ByteFormatterHelper.formatMemory(mem.activeUsedBytes))
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(MedicTheme.textPrimary)
                                Text("/ \(ByteFormatterHelper.formatMemory(mem.totalBytes))")
                                    .font(.system(size: 12, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(MedicTheme.textSecondary)
                            }
                            Text("Swap: \(ByteFormatterHelper.formatMemory(mem.swapUsedBytes))")
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(swapGB >= 1.5 ? MedicTheme.amber : MedicTheme.textSecondary)
                        }

                        if !heavyQuittableProcesses.isEmpty {
                            MedicActionButton(
                                "Select Heavy Apps",
                                icon: "checkmark.circle",
                                tone: .subtle,
                                isCompact: true
                            ) {
                                processesUI.selectedProcessPIDsForBatchQuit = Set(heavyQuittableProcesses.map(\.pid))
                            }
                        }
                    }
                }
            }

            // Tactile Glass Segmented Bar
            GeometryReader { geo in
                let gapTotal: CGFloat = 6
                let usableW = max(0, geo.size.width - gapTotal)
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(MedicTheme.surfaceBG)

                    HStack(spacing: 2) {
                        glassSegment(width: usableW * CGFloat(wiredFrac), color: MedicTheme.coral)
                        glassSegment(width: usableW * CGFloat(appFrac), color: MedicTheme.cyan)
                        glassSegment(width: usableW * CGFloat(compFrac), color: MedicTheme.amber)
                        glassSegment(width: usableW * CGFloat(cacheFrac), color: MedicTheme.emerald)
                        Spacer(minLength: 0)
                    }
                    .padding(2)
                }
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(MedicTheme.hairline, lineWidth: 1)
                )
            }
            .frame(height: 16)

            // Legend Row
            HStack(spacing: 18) {
                legendDot("Wired", ByteFormatterHelper.formatMemory(mem.wiredBytes), MedicTheme.coral)
                legendDot("Active Apps", ByteFormatterHelper.formatMemory(mem.appBytes), MedicTheme.cyan)
                legendDot("Compressed", ByteFormatterHelper.formatMemory(mem.compressedBytes), MedicTheme.amber)
                legendDot("Healthy File Cache", ByteFormatterHelper.formatMemory(mem.cachedFilesBytes), MedicTheme.emerald)

                Spacer()

                if mem.swapTotalBytes > 0 {
                    Text("Swap Pool \(ByteFormatterHelper.formatMemory(mem.swapTotalBytes))")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(MedicTheme.textSecondary)
                }
            }
        }
        .medicPanel(padding: 16)
    }

    private func glassSegment(width: CGFloat, color: Color) -> some View {
        let clamped = max(0, width)
        return Group {
            if clamped > 1.5 {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [color, color.opacity(0.74)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.28), Color.clear],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                    )
                    .frame(width: clamped)
            }
        }
    }

    private func legendDot(_ label: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(MedicTheme.textSecondary)
            Text(value)
                .font(.system(size: 11.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(MedicTheme.textPrimary)
        }
    }

    // MARK: - Filter Toolbar

    private var filterToolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(MedicTheme.textSecondary)
                TextField("Search apps or processes…", text: $processesUI.processSearch)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundStyle(MedicTheme.textPrimary)
                if !processesUI.processSearch.isEmpty {
                    Button {
                        processesUI.processSearch = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(MedicTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(width: 230)
            .background(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                    .fill(MedicTheme.surfaceBG)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                    .strokeBorder(MedicTheme.hairline, lineWidth: 1)
            )

            HStack(spacing: 2) {
                ForEach(ProcessFilterMode.allCases) { mode in
                    let active = processesUI.processFilter == mode
                    Button {
                        processesUI.processFilter = mode
                    } label: {
                        Text(mode.rawValue)
                            .font(.system(size: 12, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? MedicTheme.textPrimary : MedicTheme.textSecondary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: MedicTheme.radiusSM + 1, style: .continuous)
                                    .fill(active ? MedicTheme.panelBG : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                    .fill(MedicTheme.surfaceBG)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                    .strokeBorder(MedicTheme.hairline, lineWidth: 1)
            )

            Spacer()

            // Friendly vs Power User Background Processes Toggle Pill
            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    processesUI.showAllBackgroundProcesses.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(processesUI.showAllBackgroundProcesses ? MedicTheme.cyan : MedicTheme.textSecondary.opacity(0.45))
                        .frame(width: 6, height: 6)
                    Text("Show All Background Processes")
                        .font(.system(size: 11.5, weight: processesUI.showAllBackgroundProcesses ? .semibold : .medium))
                        .foregroundStyle(processesUI.showAllBackgroundProcesses ? MedicTheme.textPrimary : MedicTheme.textSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Text("\(filteredProcesses.count)/\(telemetry.processes.count)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(processesUI.showAllBackgroundProcesses ? MedicTheme.cyan : MedicTheme.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule().fill(
                                processesUI.showAllBackgroundProcesses
                                    ? MedicTheme.cyan.opacity(0.16)
                                    : MedicTheme.panelBG
                            )
                        )
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(
                    Capsule()
                        .fill(processesUI.showAllBackgroundProcesses ? MedicTheme.cyan.opacity(0.12) : MedicTheme.surfaceBG)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            processesUI.showAllBackgroundProcesses ? MedicTheme.cyan.opacity(0.45) : MedicTheme.hairline,
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Process Table

    private var columnHeader: some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: 20, height: 1)

            sortHeaderButton("App / Process", field: .name)
                .frame(maxWidth: .infinity, alignment: .leading)

            if processesUI.showAllBackgroundProcesses {
                Text("PID")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(MedicTheme.textSecondary)
                    .frame(width: 54, alignment: .trailing)
            }

            sortHeaderButton("CPU %", field: .cpu)
                .frame(width: 68, alignment: .trailing)

            sortHeaderButton("Memory", field: .memory)
                .frame(width: 88, alignment: .trailing)

            if processesUI.showAllBackgroundProcesses {
                sortHeaderButton("Threads", field: .threads)
                    .frame(width: 58, alignment: .trailing)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .background(MedicTheme.sidebarBG.opacity(0.55))
    }

    private func sortHeaderButton(_ title: String, field: ProcessSortField) -> some View {
        let isSorted = processesUI.processSort == field
        return Button {
            processesUI.processSort = field
        } label: {
            HStack(spacing: 4) {
                Text(title)
                if isSorted {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .bold))
                }
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(isSorted ? MedicTheme.emerald : MedicTheme.textSecondary)
        }
        .buttonStyle(.plain)
    }

    private func processRow(_ proc: ProcessRecord) -> some View {
        let isSelected = selectedProcess?.pid == proc.pid
        let isChecked = processesUI.selectedProcessPIDsForBatchQuit.contains(proc.pid)
        let isHeavyMemory = proc.residentBytes >= 1_000_000_000
        let isHighCPU = proc.cpuPercent >= 25.0

        return HStack(spacing: 10) {
            if proc.isProtectedSystemProcess {
                Image(systemName: "lock.shield")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(MedicTheme.textSecondary.opacity(0.5))
                    .frame(width: 20, height: 20)
                    .help("Protected macOS core process")
            } else {
                MedicCheckButton(isChecked: isChecked) {
                    toggleBatchSelection(proc)
                }
                .frame(width: 20)
            }

            Button {
                processesUI.selectedProcessPID = proc.pid
            } label: {
                HStack(spacing: 11) {
                    AppIconView(
                        path: proc.executablePath,
                        fallbackSymbol: proc.isGUIApp ? "app.fill" : "gearshape.2",
                        size: 28
                    )

                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(spacing: 7) {
                            Text(proc.name)
                                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(MedicTheme.textPrimary)
                                .lineLimit(1)

                            if isHeavyMemory {
                                impactTag("Heavy Memory", color: proc.residentBytes >= 2_000_000_000 ? MedicTheme.coral : MedicTheme.amber)
                            }
                            if isHighCPU {
                                impactTag("High CPU", color: proc.cpuPercent >= 65 ? MedicTheme.coral : MedicTheme.amber)
                            }
                            if proc.isProtectedSystemProcess {
                                impactTag("System", color: MedicTheme.textSecondary)
                            }
                        }

                        Text(processFriendlySubtitle(proc))
                            .font(.system(size: 11))
                            .foregroundStyle(MedicTheme.textSecondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if processesUI.showAllBackgroundProcesses {
                        Text(String(proc.pid))
                            .font(.system(size: 11.5, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.textSecondary)
                            .frame(width: 54, alignment: .trailing)
                    }

                    Text(String(format: "%.1f%%", proc.cpuPercent))
                        .font(.system(size: 12, weight: proc.cpuPercent >= 25 ? .semibold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(
                            proc.cpuPercent >= 65
                                ? MedicTheme.coral
                                : (proc.cpuPercent >= 25 ? MedicTheme.amber : MedicTheme.textSecondary)
                        )
                        .frame(width: 68, alignment: .trailing)

                    Text(ByteFormatterHelper.formatMemory(proc.residentBytes))
                        .font(.system(size: 12.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(isHeavyMemory ? MedicTheme.textPrimary : MedicTheme.textPrimary.opacity(0.9))
                        .frame(width: 88, alignment: .trailing)

                    if processesUI.showAllBackgroundProcesses {
                        Text(String(proc.threadCount))
                            .font(.system(size: 11.5))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.textSecondary)
                            .frame(width: 58, alignment: .trailing)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 9)
        .background(
            ZStack(alignment: .leading) {
                (isSelected ? MedicTheme.cyan.opacity(0.11) : (isChecked ? MedicTheme.medicalRed.opacity(0.06) : Color.clear))
                if isSelected {
                    Rectangle()
                        .fill(MedicTheme.cyan)
                        .frame(width: 3)
                }
            }
        )
    }

    private var emptyProcessesView: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.seal")
                .font(.system(size: 28))
                .foregroundStyle(MedicTheme.emerald)
            Text("No matching apps or processes")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(MedicTheme.textPrimary)
            Text(processesUI.showAllBackgroundProcesses
                 ? "Try clearing your search filter."
                 : "Toggle \"Show All Background Processes\" to inspect quiet macOS services.")
                .font(.system(size: 12))
                .foregroundStyle(MedicTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    private func processFriendlySubtitle(_ proc: ProcessRecord) -> String {
        if proc.isProtectedSystemProcess {
            return "macOS Core Service"
        }
        if proc.isGUIApp {
            return "Active Application"
        }
        return "Background Process"
    }

    private func impactTag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(color.opacity(0.14))
            )
            .overlay(
                Capsule().strokeBorder(color.opacity(0.28), lineWidth: 0.75)
            )
    }

    private func toggleBatchSelection(_ proc: ProcessRecord) {
        guard !proc.isProtectedSystemProcess else { return }
        if processesUI.selectedProcessPIDsForBatchQuit.contains(proc.pid) {
            processesUI.selectedProcessPIDsForBatchQuit.remove(proc.pid)
        } else {
            processesUI.selectedProcessPIDsForBatchQuit.insert(proc.pid)
        }
    }

    // MARK: - Right-Hand Inspector

    private func processInspector(_ proc: ProcessRecord) -> some View {
        let isHeavyMem = proc.residentBytes >= 1_000_000_000
        let isHighCPU = proc.cpuPercent >= 25.0
        let isChecked = processesUI.selectedProcessPIDsForBatchQuit.contains(proc.pid)

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    AppIconView(
                        path: proc.executablePath,
                        fallbackSymbol: proc.isGUIApp ? "app.fill" : "gearshape.2",
                        size: 42
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text(proc.name)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(MedicTheme.textPrimary)
                            .lineLimit(2)
                        Text(processFriendlySubtitle(proc))
                            .font(.system(size: 11.5))
                            .foregroundStyle(MedicTheme.textSecondary)
                    }
                }

                // Live Memory & CPU Mini Readouts
                HStack(spacing: 10) {
                    inspectorMetricBox(
                        title: "Memory",
                        value: ByteFormatterHelper.formatMemory(proc.residentBytes),
                        accent: isHeavyMem ? MedicTheme.amber : MedicTheme.cyan
                    )
                    inspectorMetricBox(
                        title: "CPU Load",
                        value: String(format: "%.1f%%", proc.cpuPercent),
                        accent: isHighCPU ? MedicTheme.coral : MedicTheme.emerald
                    )
                }

                Rectangle()
                    .fill(MedicTheme.hairline)
                    .frame(height: 1)

                VStack(spacing: 9) {
                    infoRow("Process ID", String(proc.pid))
                    infoRow("Parent PID", String(proc.ppid))
                    infoRow("Threads", String(proc.threadCount))
                    infoRow("Protection", proc.isProtectedSystemProcess ? "macOS Core" : "Controllable")
                }

                if !proc.executablePath.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Location")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(MedicTheme.textSecondary)
                        Text(proc.executablePath)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(MedicTheme.textPrimary.opacity(0.84))
                            .textSelection(.enabled)
                            .lineLimit(4)
                            .padding(9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                                    .fill(MedicTheme.surfaceBG)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                                    .strokeBorder(MedicTheme.hairline, lineWidth: 1)
                            )
                    }
                }

                Rectangle()
                    .fill(MedicTheme.hairline)
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 9) {
                    if proc.isProtectedSystemProcess {
                        if !proc.executablePath.isEmpty {
                            MedicActionButton("Reveal in Finder", icon: "folder", tone: .subtle, isCompact: true) {
                                store.revealInFinder(URL(fileURLWithPath: proc.executablePath))
                            }
                        }

                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(MedicTheme.textSecondary)
                            Text("Protected macOS core process — termination disabled for system stability.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(MedicTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                                .fill(MedicTheme.surfaceBG)
                        )
                    } else {
                        HStack(spacing: 8) {
                            MedicActionButton("Quit Gracefully", icon: "power", tone: .primary, isCompact: true) {
                                navigation.pendingProcessAction = PendingProcessConfirmation(process: proc, force: false)
                            }
                            MedicActionButton("Force Quit…", icon: "xmark.octagon", tone: .destructive, isCompact: true) {
                                navigation.pendingProcessAction = PendingProcessConfirmation(process: proc, force: true)
                            }
                        }

                        HStack(spacing: 8) {
                            if !proc.executablePath.isEmpty {
                                MedicActionButton("Reveal in Finder", icon: "folder", tone: .subtle, isCompact: true) {
                                    store.revealInFinder(URL(fileURLWithPath: proc.executablePath))
                                }
                            }
                            MedicActionButton(
                                isChecked ? "In Batch" : "Batch Quit",
                                icon: isChecked ? "checkmark.circle.fill" : "plus.circle",
                                tone: .subtle,
                                isCompact: true
                            ) {
                                toggleBatchSelection(proc)
                            }
                        }
                    }
                }
            }
            .padding(18)
        }
        .background(MedicTheme.sidebarBG.opacity(0.55))
    }

    private func inspectorMetricBox(title: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(MedicTheme.textSecondary)
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(accent)
                .lineLimit(1)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                .fill(MedicTheme.surfaceBG)
        )
        .overlay(
            RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                .strokeBorder(MedicTheme.hairline, lineWidth: 1)
        )
    }

    private func infoRow(_ key: String, _ value: String) -> some View {
        HStack {
            Text(key)
                .font(.system(size: 11.5))
                .foregroundStyle(MedicTheme.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(MedicTheme.textPrimary)
        }
    }
}
