import SwiftUI
import MacMedicCore

struct CheckupDashboardView: View {
    let store: MedicStore
    let telemetry: TelemetryStore
    let navigation: NavigationUIStore
    let applications: ApplicationsStore
    let cleanup: CleanupStore
    let startup: StartupStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Asymmetric Focal Hero Card featuring LARGE 108x108 Medical Cross Emblem
                heroCheckupCard

                // 4 Interactive Tactile Health Cards
                interactiveHealthCards

                // Actionable Recommended Next Steps
                recommendedNextStepsPanel
            }
            .padding(24)
        }
    }

    // MARK: - Asymmetric Hero Card

    private var heroCheckupCard: some View {
        let report = telemetry.checkupReport
        let reclaimableBytes = cleanup.totalSelectedCleanupBytes
        let brokenUserAgents = startup.launchAgents.filter { $0.isBrokenTarget && $0.scope == .userAgent }.count
        let canQuickFix = reclaimableBytes > 0 || brokenUserAgents > 0

        return HStack(alignment: .center, spacing: 26) {
            // Iconic LARGE 108x108 sculpted Medical Cross Emblem with outer live health arc
            MedicalCrossEmblem(
                size: 108,
                healthScore: report.healthScore,
                severity: report.severity
            )

            // Human-friendly doctor diagnosis & system metadata
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Text("SMART CHECKUP")
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(MedicTheme.medicalRed)

                    SeverityPill(text: report.severity.label, severity: report.severity)
                }

                Text(report.headline)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(MedicTheme.textPrimary)
                    .lineLimit(2)

                Text(report.narrativeRx)
                    .font(.system(size: 13.5))
                    .foregroundStyle(MedicTheme.textSecondary)
                    .lineSpacing(3.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 640, alignment: .leading)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        hardwareBadge(icon: "cpu", label: "\(telemetry.vitals.chipBrand) · \(telemetry.vitals.pCoreCount)P+\(telemetry.vitals.eCoreCount)E")
                        hardwareBadge(icon: "memorychip", label: ByteFormatterHelper.formatMemory(telemetry.vitals.memory.totalBytes))
                        hardwareBadge(icon: "thermometer.medium", label: telemetry.vitals.thermalState.shortLabel)
                        hardwareBadge(icon: "clock", label: "Up \(ByteFormatterHelper.formatUptime(telemetry.vitals.uptimeSeconds))")
                    }
                }
                .padding(.top, 4)
            }

            Spacer(minLength: 14)

            // Prominent 1-click Smart Care Fix action cluster
            VStack(alignment: .trailing, spacing: 8) {
                if canQuickFix {
                    MedicActionButton(
                        "Smart Care Fix",
                        icon: "sparkles",
                        tone: .medicalCrimson
                    ) {
                        store.promptSmartCareQuickFix()
                    }

                    VStack(alignment: .trailing, spacing: 2) {
                        if reclaimableBytes > 0 {
                            Text("Reclaim ~\(ByteFormatterHelper.formatBytes(reclaimableBytes)) safely")
                                .font(.system(size: 11.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(MedicTheme.emerald)
                        }
                        if brokenUserAgents > 0 {
                            Text("+ \(brokenUserAgents) broken login item\(brokenUserAgents == 1 ? "" : "s")")
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .foregroundStyle(MedicTheme.textSecondary)
                        } else {
                            Text("Moves safely to macOS Trash")
                                .font(.system(size: 11))
                                .foregroundStyle(MedicTheme.textSecondary)
                        }
                    }
                } else {
                    MedicActionButton(
                        "Explore Storage X-Ray",
                        icon: "square.grid.2x2.fill",
                        tone: .primary
                    ) {
                        navigation.selectedSection = .storage
                    }
                    Text("No urgent clutter detected")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(MedicTheme.textSecondary)
                }
            }
            .fixedSize()
        }
        .medicHeroCard(padding: 24)
    }

    private func hardwareBadge(icon: String, label: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(MedicTheme.textSecondary)
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(MedicTheme.textPrimary.opacity(0.92))
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(MedicTheme.surfaceBG.opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(MedicTheme.hairline, lineWidth: 1)
        )
    }

    // MARK: - 4 Interactive Health Cards

    private var interactiveHealthCards: some View {
        // 4 columns on wide screens (>= 1020pt content width), symmetric 2x2 grid on compact MacBook Air windows
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 255), spacing: 14, alignment: .top)],
            spacing: 14
        ) {
            storageHealthCard
            appsHealthCard
            speedMemoryHealthCard
            batteryHeatHealthCard
        }
    }

    private var storageHealthCard: some View {
        let s = telemetry.vitals.storage
        let pct = s.strictUsedFraction * 100.0
        let barColor = pct >= 92 ? MedicTheme.coral : (pct >= 85 ? MedicTheme.amber : MedicTheme.emerald)
        let quickCleanTotal = cleanup.cleanupGroups.filter(\.isActionableTrash).reduce(UInt64(0)) { $0 &+ $1.totalBytes }

        return InteractiveHealthCard(
            title: "Storage & Clutter",
            icon: "internaldrive.fill",
            iconAccent: barColor,
            metricText: String(format: "%.0f%%", pct),
            metricColor: barColor,
            actionHint: "Open Storage X-Ray"
        ) {
            navigation.selectedSection = .storage
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                GeometryReader { geo in
                    let total = max(1, Double(s.totalBytes))
                    let usedW = geo.size.width * CGFloat(Double(s.usedBytes) / total)
                    let purgeW = geo.size.width * CGFloat(Double(s.purgeableBytes) / total)
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(MedicTheme.surfaceBG)
                        HStack(spacing: 1) {
                            Rectangle()
                                .fill(
                                    LinearGradient(
                                        colors: [barColor, barColor.opacity(0.75)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(0, usedW))
                            if purgeW > 1 {
                                Rectangle()
                                    .fill(MedicTheme.cyan.opacity(0.65))
                                    .frame(width: purgeW)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                }
                .frame(height: 10)
                .padding(.vertical, 8)

                Divider().opacity(0.32)

                VStack(spacing: 5) {
                    keyValueLine("Strictly Free", ByteFormatterHelper.formatBytes(s.strictFreeBytes), valueColor: barColor)
                    keyValueLine("Purgeable Cache", ByteFormatterHelper.formatBytes(s.purgeableBytes))
                    keyValueLine("Quick Clean Ready", ByteFormatterHelper.formatBytes(quickCleanTotal), valueColor: quickCleanTotal > 0 ? MedicTheme.emerald : MedicTheme.textSecondary)
                }
            }
        }
    }

    private var appsHealthCard: some View {
        let appCount = applications.installedApps.count
        let totalAppBytes = applications.installedApps.reduce(UInt64(0)) { $0 &+ $1.totalBytes }
        let orphanCount = applications.orphanedLeftovers.count
        let orphanBytes = applications.orphanedLeftovers.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }
        let rosettaCount = applications.installedApps.filter { $0.architecture == .intelRosetta }.count
        let accent = orphanCount > 0 ? MedicTheme.amber : MedicTheme.cyan

        return InteractiveHealthCard(
            title: "Apps & Leftovers",
            icon: "square.stack.3d.up.fill",
            iconAccent: accent,
            metricText: "\(appCount)",
            metricColor: MedicTheme.textPrimary,
            actionHint: "Open App Uninstaller"
        ) {
            navigation.selectedSection = .applications
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    if orphanCount > 0 {
                        Image(systemName: "tray.full.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(MedicTheme.amber)
                        Text("\(orphanCount) leftover folder\(orphanCount == 1 ? "" : "s") found")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(MedicTheme.textPrimary)
                            .lineLimit(1)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(MedicTheme.emerald)
                        Text("Clean app registry")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(MedicTheme.textPrimary)
                    }
                }
                .frame(height: 26, alignment: .leading)

                Divider().opacity(0.32)

                VStack(spacing: 5) {
                    keyValueLine("Total App Footprint", ByteFormatterHelper.formatBytes(totalAppBytes))
                    keyValueLine(
                        "Deleted Leftovers",
                        orphanBytes > 0 ? ByteFormatterHelper.formatBytes(orphanBytes) : "None",
                        valueColor: orphanBytes > 0 ? MedicTheme.amber : MedicTheme.emerald
                    )
                    keyValueLine("Intel / Rosetta Apps", "\(rosettaCount)", valueColor: rosettaCount > 0 ? MedicTheme.cyan : MedicTheme.textSecondary)
                }
            }
        }
    }

    private var speedMemoryHealthCard: some View {
        let mem = telemetry.vitals.memory
        let swapGB = Double(mem.swapUsedBytes) / 1_073_741_824.0
        let accent = mem.pressureLevel == .normal ? MedicTheme.emerald : MedicTheme.color(for: mem.pressureLevel.severity)

        return InteractiveHealthCard(
            title: "Speed & Memory",
            icon: "waveform.path.ecg",
            iconAccent: MedicTheme.cyan,
            metricText: String(format: "%.0f%%", telemetry.vitals.cpuTotalPercent),
            metricColor: telemetry.vitals.cpuTotalPercent >= 75 ? MedicTheme.amber : MedicTheme.textPrimary,
            actionHint: "Inspect Processes"
        ) {
            navigation.selectedSection = .processes
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                SparklineChart(values: telemetry.cpuHistory, maxValue: 100, strokeColor: MedicTheme.cyan, height: 26)

                Divider().opacity(0.32)

                VStack(spacing: 5) {
                    keyValueLine("Memory Pressure", mem.pressureLevel.label, valueColor: accent)
                    keyValueLine("Active + Wired", ByteFormatterHelper.formatMemory(mem.activeUsedBytes))
                    keyValueLine(
                        "SSD Swap Used",
                        ByteFormatterHelper.formatMemory(mem.swapUsedBytes),
                        valueColor: swapGB >= 1.5 ? MedicTheme.amber : MedicTheme.textPrimary
                    )
                }
            }
        }
    }

    private var batteryHeatHealthCard: some View {
        let b = telemetry.battery
        let thermal = telemetry.vitals.thermalState
        let hasLiveBattery = b.isPresent && !b.isTelemetryRestricted
        let accent = MedicTheme.color(for: thermal.severity)

        return InteractiveHealthCard(
            title: "Battery & Heat",
            icon: b.isCharging ? "bolt.fill" : "battery.100percent",
            iconAccent: hasLiveBattery ? (b.chargePercent <= 20 ? MedicTheme.amber : MedicTheme.emerald) : accent,
            metricText: hasLiveBattery ? "\(b.chargePercent)%" : thermal.shortLabel,
            metricColor: hasLiveBattery ? (b.chargePercent <= 20 ? MedicTheme.amber : MedicTheme.textPrimary) : accent,
            actionHint: "Power & Network"
        ) {
            navigation.selectedSection = .hardwareNetwork
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(accent)
                        .frame(width: 7, height: 7)
                    Text(thermal.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                        .lineLimit(1)
                }
                .frame(height: 26, alignment: .leading)

                Divider().opacity(0.32)

                VStack(spacing: 5) {
                    if hasLiveBattery {
                        keyValueLine("Battery Health", String(format: "%.1f%% (%d cyc)", b.healthPercent, b.cycleCount))
                        let wattsText = b.wattage == 0 ? "0.0 W" : String(format: "%+.1f W", b.wattage)
                        keyValueLine(b.isCharging ? "Charge Rate" : "Power Draw", wattsText)
                        if let temp = b.temperatureCelsius {
                            keyValueLine("Battery Temp", String(format: "%.1f °C", temp))
                        } else {
                            keyValueLine("Condition", b.condition)
                        }
                    } else {
                        keyValueLine("Thermal State", thermal.shortLabel, valueColor: accent)
                        keyValueLine("Cooling Design", "Fanless Silicon")
                        keyValueLine("Uptime", ByteFormatterHelper.formatUptime(telemetry.vitals.uptimeSeconds))
                    }
                }
            }
        }
    }

    // MARK: - Recommended Next Steps

    private var recommendedNextStepsPanel: some View {
        let items = telemetry.checkupReport.prescriptions
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recommended Next Steps")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(MedicTheme.textPrimary)
                    Text("Prioritized actions based on live storage, app footprint, memory pressure, and startup health.")
                        .font(.system(size: 12))
                        .foregroundStyle(MedicTheme.textSecondary)
                }

                Spacer()

                Text("\(items.count) finding\(items.count == 1 ? "" : "s")")
                    .font(.system(size: 11.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(MedicTheme.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(MedicTheme.surfaceBG))
                    .overlay(Capsule().strokeBorder(MedicTheme.hairline, lineWidth: 1))
            }

            if items.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(MedicTheme.emerald)
                    Text("Your Mac is running cleanly. Storage headroom, memory pressure, and thermals all look healthy.")
                        .font(.system(size: 13.5))
                        .foregroundStyle(MedicTheme.textSecondary)
                }
                .padding(.vertical, 12)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                        HStack(alignment: .center, spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(MedicTheme.color(for: item.severity).opacity(0.18))
                                    .frame(width: 24, height: 24)
                                Circle()
                                    .fill(MedicTheme.color(for: item.severity))
                                    .frame(width: 8, height: 8)
                            }

                            VStack(alignment: .leading, spacing: 3.5) {
                                HStack(spacing: 8) {
                                    Text(item.title)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(MedicTheme.textPrimary)

                                    if let save = item.potentialSavingsBytes, save > 0 {
                                        Text("Save ~\(ByteFormatterHelper.formatBytes(save))")
                                            .font(.system(size: 11, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(MedicTheme.emerald)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 2.5)
                                            .background(Capsule().fill(MedicTheme.emerald.opacity(0.14)))
                                            .overlay(Capsule().strokeBorder(MedicTheme.emerald.opacity(0.32), lineWidth: 0.8))
                                    }
                                }
                                Text(item.diagnosis)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(MedicTheme.textSecondary)
                                    .lineSpacing(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Spacer(minLength: 14)

                            MedicActionButton(
                                item.actionLabel,
                                icon: "arrow.right",
                                tone: idx == 0 ? .primary : .subtle,
                                isCompact: true
                            ) {
                                navigation.selectedSection = item.targetSection
                            }
                            .fixedSize()
                        }
                        .padding(.vertical, 13)

                        if idx < items.count - 1 {
                            Rectangle()
                                .fill(MedicTheme.hairline)
                                .frame(height: 1)
                        }
                    }
                }
            }
        }
        .medicPanel(padding: 20)
    }

    private func keyValueLine(_ key: String, _ value: String, valueColor: Color = MedicTheme.textPrimary) -> some View {
        HStack {
            Text(key)
                .font(.system(size: 11.5))
                .foregroundStyle(MedicTheme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 6)
            Text(value)
                .font(.system(size: 11.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(valueColor)
                .lineLimit(1)
        }
    }
}

private struct InteractiveHealthCard<Content: View>: View {
    let title: String
    let icon: String
    let iconAccent: Color
    let metricText: String
    let metricColor: Color
    let actionHint: String
    let action: () -> Void
    @ViewBuilder let content: () -> Content

    @StateObject private var hover = MedicHoverState()

    private var isHovered: Bool { hover.isHovered }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(iconAccent.opacity(0.15))
                            .frame(width: 28, height: 28)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(iconAccent.opacity(0.30), lineWidth: 0.8)
                            )
                        Image(systemName: icon)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(iconAccent)
                    }

                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text(metricText)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(metricColor)
                }

                content()

                HStack(spacing: 4) {
                    Text(actionHint)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isHovered ? MedicTheme.textPrimary : MedicTheme.textSecondary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(isHovered ? iconAccent : MedicTheme.textSecondary.opacity(0.75))
                        .offset(x: isHovered ? 2 : 0)
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .medicPanel(padding: 15)
            .overlay(
                RoundedRectangle(cornerRadius: MedicTheme.radiusLG, style: .continuous)
                    .strokeBorder(isHovered ? iconAccent.opacity(0.45) : Color.clear, lineWidth: 1.2)
            )
            .scaleEffect(isHovered ? 1.008 : 1.0)
            .animation(.easeOut(duration: 0.16), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovered = $0 }
    }
}
