import SwiftUI
import AppKit
import MacMedicCore

struct HardwareNetworkView: View {
    @ObservedObject var store: MedicStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Section 1: MacBook Air Battery Cell & Fanless Thermal Meter
                HStack(alignment: .top, spacing: 16) {
                    batteryStudioPanel
                    fanlessThermalStudioPanel
                }

                // Section 2: Network Throughput & Quick Maintenance
                networkAndMaintenancePanel

                // Section 3: Active Local Dev Servers (Listening Ports)
                localDevServersPanel
            }
            .padding(22)
        }
    }

    // MARK: - Section 1A: Tactile MacBook Air Battery Studio Card

    private var batteryStudioPanel: some View {
        let b = store.battery
        let cycleProgress = min(1.0, max(0.0, Double(b.cycleCount) / 1000.0))
        let healthSeverity: SeverityLevel = b.healthPercent >= 85 ? .healthy : (b.healthPercent >= 80 ? .warning : .critical)
        let chargeFillColor: Color = b.chargePercent >= 40 ? MedicTheme.emerald : (b.chargePercent >= 20 ? MedicTheme.amber : MedicTheme.coral)
        let chargeFrac = min(1.0, max(0.0, Double(b.chargePercent) / 100.0))

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("MacBook Air Battery")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                    if b.isPresent && !b.isTelemetryRestricted {
                        Text(batteryStatusLine(b))
                            .font(.system(size: 11.5))
                            .foregroundStyle(b.isCharging ? MedicTheme.emerald : MedicTheme.textSecondary)
                    }
                }
                Spacer()
                if b.isPresent && !b.isTelemetryRestricted {
                    SeverityPill(text: b.condition, severity: healthSeverity)
                } else {
                    SeverityPill(text: "IOKit Restricted", severity: .advisory)
                }
            }

            if b.isPresent && !b.isTelemetryRestricted {
                // Tactile Battery Cell Visual
                HStack(spacing: 4) {
                    GeometryReader { geo in
                        let innerW = max(0, geo.size.width - 8)
                        let fillW = max(14, innerW * CGFloat(chargeFrac))

                        ZStack(alignment: .leading) {
                            // Precision Dark Glass Battery Shell
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [MedicTheme.surfaceBG, MedicTheme.canvasBG.opacity(0.9)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .strokeBorder(
                                            LinearGradient(
                                                colors: [MedicTheme.specularTop, MedicTheme.specularBottom],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            ),
                                            lineWidth: 1.25
                                        )
                                )

                            // Layered Glowing Charge Fill Bar
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [chargeFillColor, chargeFillColor.opacity(0.72)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(
                                            LinearGradient(
                                                colors: [Color.white.opacity(0.32), Color.clear],
                                                startPoint: .top,
                                                endPoint: .center
                                            )
                                        )
                                )
                                .shadow(color: chargeFillColor.opacity(0.38), radius: 10, x: 0, y: 0)
                                .frame(width: fillW)
                                .padding(4)

                            // Subtle Precision Cell Division Ticks
                            HStack(spacing: 0) {
                                ForEach(0..<4, id: \.self) { idx in
                                    Spacer()
                                    if idx < 3 {
                                        Rectangle()
                                            .fill(Color.black.opacity(0.18))
                                            .frame(width: 1)
                                            .padding(.vertical, 6)
                                    }
                                }
                            }

                            // Center Tabular Charge Overlay
                            HStack(spacing: 5) {
                                if b.isCharging {
                                    Image(systemName: "bolt.fill")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(Color.white)
                                }
                                Text("\(b.chargePercent)%")
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.white)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(Color(srgb: MedicPalette.batteryScrimBG))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(chargeFillColor.opacity(0.55), lineWidth: 1.2)
                            )
                            .shadow(color: Color.black.opacity(0.45), radius: 5, y: 2)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .frame(height: 46)

                    // Positive Battery Terminal Cap
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [MedicTheme.slateAccent.opacity(0.65), MedicTheme.slateAccent.opacity(0.32)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 6, height: 20)
                }

                // Large Tabular Readouts Row
                HStack(spacing: 0) {
                    batteryReadoutColumn(
                        label: "Charge",
                        value: "\(b.chargePercent)%",
                        detail: b.isPluggedIn ? "AC Connected" : "Battery Power",
                        accent: MedicTheme.textPrimary
                    )

                    verticalHairline

                    batteryReadoutColumn(
                        label: "Max Health",
                        value: String(format: "%.1f%%", b.healthPercent),
                        detail: (b.currentMaxCapacitymAh > 0 && b.designCapacitymAh > 0)
                            ? "\(String(b.currentMaxCapacitymAh)) / \(String(b.designCapacitymAh)) mAh"
                            : "Full Capacity",
                        accent: MedicTheme.color(for: healthSeverity)
                    )

                    verticalHairline

                    batteryReadoutColumn(
                        label: b.isCharging ? "Charge Power" : "Live Draw",
                        value: String(format: "%.1f W", abs(b.wattage)),
                        detail: String(format: "%.2f V · %d mA", Double(b.voltageMillivolts) / 1000.0, b.amperageMilliamps),
                        accent: (abs(b.wattage) > 22 && !b.isCharging) ? MedicTheme.amber : MedicTheme.cyan
                    )

                    verticalHairline

                    let tempValue = b.temperatureCelsius.map { String(format: "%.1f °C", $0) } ?? "—"
                    let tempColor: Color = {
                        guard let t = b.temperatureCelsius else { return MedicTheme.textSecondary }
                        if t >= 42 { return MedicTheme.coral }
                        if t >= 36 { return MedicTheme.amber }
                        return MedicTheme.emerald
                    }()
                    batteryReadoutColumn(
                        label: "Temp",
                        value: tempValue,
                        detail: b.temperatureCelsius.map { $0 >= 38 ? "Warm Pack" : "Normal Range" } ?? "Sensor Idle",
                        accent: tempColor
                    )
                }

                Rectangle()
                    .fill(MedicTheme.hairline)
                    .frame(height: 1)

                // Cycle Lifespan Bar
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("Cycle Lifespan")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(MedicTheme.textSecondary)
                        Spacer()
                        Text("\(String(b.cycleCount)) / 1,000 cycles")
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.textPrimary)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(MedicTheme.surfaceBG)
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: cycleProgress > 0.8
                                            ? [MedicTheme.amber, MedicTheme.coral]
                                            : [MedicTheme.emerald, MedicTheme.cyan],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(8, geo.size.width * CGFloat(cycleProgress)))
                        }
                    }
                    .frame(height: 7)
                }
            } else {
                Text("Live AppleSmartBattery sensors appear automatically when running Mac Medic.app directly on your MacBook Air.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(MedicTheme.textSecondary)
                    .padding(.vertical, 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .medicPanel(padding: 18)
    }

    private func batteryStatusLine(_ b: BatteryVitals) -> String {
        if b.isCharging {
            return "Charging via AC Power"
        }
        if b.isPluggedIn {
            return "Plugged In · Optimized Hold"
        }
        if let mins = b.timeRemainingMinutes, mins > 0 {
            let h = mins / 60
            let m = mins % 60
            return "On Battery · Est. \(h)h \(m)m remaining"
        }
        return "Running on Battery Power"
    }

    private func batteryReadoutColumn(label: String, value: String, detail: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(MedicTheme.textSecondary)
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(detail)
                .font(.system(size: 10.5))
                .monospacedDigit()
                .foregroundStyle(MedicTheme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var verticalHairline: some View {
        Rectangle()
            .fill(MedicTheme.hairline)
            .frame(width: 1, height: 48)
            .padding(.horizontal, 12)
    }

    // MARK: - Section 1B: Visual Fanless Thermal Meter

    private var fanlessThermalStudioPanel: some View {
        let thermal = store.vitals.thermalState
        let topCPU = store.processes.max(by: { $0.cpuPercent < $1.cpuPercent })
        let stageIndex: Int = {
            switch thermal {
            case .nominal: return 0
            case .fair: return 1
            case .serious, .critical: return 2
            }
        }()

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fanless Silicon Thermals")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                    Text("\(store.vitals.chipBrand) · Passive aluminum cooling")
                        .font(.system(size: 11.5))
                        .foregroundStyle(MedicTheme.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                SeverityPill(text: thermal.shortLabel, severity: thermal.severity)
            }

            // 3-Stage Visual Thermal Gauge (Cool -> Warm -> Throttling)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    thermalGaugeSegment(
                        title: "Cool",
                        color: MedicTheme.emerald,
                        isFilled: stageIndex >= 0,
                        isCurrent: stageIndex == 0
                    )
                    thermalGaugeSegment(
                        title: "Warm",
                        color: MedicTheme.amber,
                        isFilled: stageIndex >= 1,
                        isCurrent: stageIndex == 1
                    )
                    thermalGaugeSegment(
                        title: "Throttling",
                        color: MedicTheme.coral,
                        isFilled: stageIndex >= 2,
                        isCurrent: stageIndex == 2
                    )
                }

                HStack(spacing: 7) {
                    Image(systemName: stageIndex == 0 ? "snowflake" : (stageIndex == 1 ? "flame" : "flame.fill"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(MedicTheme.color(for: thermal.severity))
                    Text(thermal.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                }
                .padding(.top, 2)
            }

            Rectangle()
                .fill(MedicTheme.hairline)
                .frame(height: 1)

            // Silicon Core Load Bars
            VStack(spacing: 9) {
                coreLoadBarRow(
                    title: "Performance Cores (\(store.vitals.pCoreCount))",
                    percent: store.vitals.pCoreUsagePercent,
                    accent: store.vitals.pCoreUsagePercent >= 75 ? MedicTheme.amber : MedicTheme.cyan
                )
                coreLoadBarRow(
                    title: "Efficiency Cores (\(store.vitals.eCoreCount))",
                    percent: store.vitals.eCoreUsagePercent,
                    accent: MedicTheme.emerald
                )
                if let topCPU {
                    HStack {
                        Text("Top CPU App")
                            .font(.system(size: 11.5))
                            .foregroundStyle(MedicTheme.textSecondary)
                        Spacer()
                        Text("\(topCPU.name) · \(String(format: "%.1f%%", topCPU.cpuPercent))")
                            .font(.system(size: 11.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.textPrimary)
                            .lineLimit(1)
                    }
                    .padding(.top, 2)
                }
            }

            Text("MacBook Air cools silently without a fan. Sustained heavy P-core loads gradually warm the aluminum enclosure.")
                .font(.system(size: 11))
                .foregroundStyle(MedicTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minWidth: 290, idealWidth: 344, maxWidth: 356, alignment: .leading)
        .medicPanel(padding: 18)
    }

    private func thermalGaugeSegment(title: String, color: Color, isFilled: Bool, isCurrent: Bool) -> some View {
        VStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(
                    isFilled
                        ? LinearGradient(
                            colors: [color, color.opacity(0.74)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        : LinearGradient(
                            colors: [MedicTheme.surfaceBG, MedicTheme.surfaceBG],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                )
                .frame(height: 12)
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(isCurrent ? color.opacity(0.9) : MedicTheme.hairline, lineWidth: isCurrent ? 1.25 : 0.75)
                )
                .shadow(color: isCurrent ? color.opacity(0.45) : Color.clear, radius: 6, y: 0)

            HStack(spacing: 4) {
                if isCurrent {
                    Circle()
                        .fill(color)
                        .frame(width: 5, height: 5)
                }
                Text(title)
                    .font(.system(size: 10.5, weight: isCurrent ? .bold : .medium))
                    .foregroundStyle(isCurrent ? MedicTheme.textPrimary : MedicTheme.textSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func coreLoadBarRow(title: String, percent: Double, accent: Color) -> some View {
        let clamped = min(100.0, max(0.0, percent))
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(MedicTheme.textSecondary)
                Spacer()
                Text(String(format: "%.1f%%", clamped))
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(MedicTheme.textPrimary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(MedicTheme.surfaceBG)
                    Capsule()
                        .fill(accent)
                        .frame(width: max(4, geo.size.width * CGFloat(clamped / 100.0)))
                }
            }
            .frame(height: 5)
        }
    }

    // MARK: - Section 2: Network & Quick Maintenance Panel

    private var networkAndMaintenancePanel: some View {
        let net = store.network
        let maxRate = max(500_000.0, (store.netDownHistory + store.netUpHistory).max() ?? 500_000.0)

        return VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 10) {
                Text("Network & Quick Maintenance")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(MedicTheme.textPrimary)

                SeverityPill(
                    text: net.isOnline ? "Online" : "Offline",
                    severity: net.isOnline ? .healthy : .warning
                )

                Spacer()

                HStack(spacing: 6) {
                    Image(systemName: "wifi")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(MedicTheme.cyan)
                    Text("Local IP \(net.primaryIP)")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(MedicTheme.textSecondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(Capsule().fill(MedicTheme.surfaceBG))
                .overlay(Capsule().strokeBorder(MedicTheme.hairline, lineWidth: 1))
            }

            HStack(spacing: 22) {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("Download")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(MedicTheme.textSecondary)
                        Spacer()
                        Text("↓ \(ByteFormatterHelper.formatRate(net.downloadBytesPerSec))")
                            .font(.system(size: 14.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.emerald)
                    }
                    SparklineChart(values: store.netDownHistory, maxValue: maxRate, strokeColor: MedicTheme.emerald, height: 38)
                }
                .frame(maxWidth: .infinity)

                Rectangle()
                    .fill(MedicTheme.hairline)
                    .frame(width: 1, height: 58)

                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("Upload")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(MedicTheme.textSecondary)
                        Spacer()
                        Text("↑ \(ByteFormatterHelper.formatRate(net.uploadBytesPerSec))")
                            .font(.system(size: 14.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.cyan)
                    }
                    SparklineChart(values: store.netUpHistory, maxValue: maxRate, strokeColor: MedicTheme.cyan, height: 38)
                }
                .frame(maxWidth: .infinity)

                Rectangle()
                    .fill(MedicTheme.hairline)
                    .frame(width: 1, height: 58)

                VStack(alignment: .leading, spacing: 8) {
                    latencyPulseRow("Local IP", value: net.primaryIP, ms: nil)
                    latencyPulseRow(
                        "DNS Lookup",
                        value: net.dnsLatencyMs.map { String(format: "%.0f ms", $0) } ?? "—",
                        ms: net.dnsLatencyMs
                    )
                    latencyPulseRow(
                        "HTTPS Pulse",
                        value: net.httpsLatencyMs.map { String(format: "%.0f ms", $0) } ?? "—",
                        ms: net.httpsLatencyMs
                    )
                }
                .frame(width: 205)
            }

            Rectangle()
                .fill(MedicTheme.hairline)
                .frame(height: 1)

            // 1-Click Tactile Maintenance Utilities
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("1-Click Network & Preview Maintenance")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                    Text("Safe macOS repairs when websites stall or Finder file thumbnails stop updating.")
                        .font(.system(size: 11))
                        .foregroundStyle(MedicTheme.textSecondary)
                }

                Spacer(minLength: 8)

                HStack(spacing: 8) {
                    MedicActionButton(
                        store.isPingingNetwork ? "Testing…" : "Test Latency",
                        icon: "antenna.radiowaves.left.and.right",
                        tone: .primary,
                        isCompact: true,
                        isDisabled: store.isPingingNetwork
                    ) {
                        Task { await store.runNetworkPing() }
                    }

                    MedicActionButton(
                        "Flush DNS Cache",
                        icon: "network",
                        tone: .subtle,
                        isCompact: true
                    ) {
                        store.flushDNSCacheAction()
                    }

                    MedicActionButton(
                        "Reset QuickLook Cache",
                        icon: "eye",
                        tone: .subtle,
                        isCompact: true
                    ) {
                        store.resetQuickLookCacheAction()
                    }
                }
            }
        }
        .medicPanel(padding: 18)
    }

    private func latencyPulseRow(_ label: String, value: String, ms: Double?) -> some View {
        let dotColor: Color = {
            guard let ms else { return MedicTheme.cyan }
            if ms < 50 { return MedicTheme.emerald }
            if ms < 140 { return MedicTheme.amber }
            return MedicTheme.coral
        }()
        return HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(MedicTheme.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(MedicTheme.textPrimary)
        }
    }

    // MARK: - Section 3: Active Local Dev Servers (Listening Ports)

    private var localDevServersPanel: some View {
        let ports = store.network.listeningPorts

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Active Local Dev Servers")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                    Text("Local web servers, databases, and AI tools listening on your Mac right now.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(MedicTheme.textSecondary)
                }
                Spacer()
                Text("\(ports.count) active server\(ports.count == 1 ? "" : "s")")
                    .font(.system(size: 11.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(MedicTheme.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(MedicTheme.surfaceBG))
                    .overlay(Capsule().strokeBorder(MedicTheme.hairline, lineWidth: 1))
            }

            if ports.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 16))
                        .foregroundStyle(MedicTheme.emerald)
                    Text("No active user-owned local servers are listening right now.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(MedicTheme.textSecondary)
                }
                .padding(.vertical, 8)
            } else {
                Rectangle()
                    .fill(MedicTheme.hairline)
                    .frame(height: 1)

                VStack(spacing: 0) {
                    ForEach(Array(ports.enumerated()), id: \.element.id) { idx, item in
                        devServerRow(item)
                        if idx < ports.count - 1 {
                            Rectangle()
                                .fill(MedicTheme.hairline.opacity(0.6))
                                .frame(height: 1)
                        }
                    }
                }
            }
        }
        .medicPanel(padding: 18)
    }

    private func devServerRow(_ item: ListeningPortItem) -> some View {
        let service = friendlyPortMetadata(port: item.port, processName: item.processName)
        let portString = String(item.port)
        let pidString = String(item.pid)

        return HStack(spacing: 14) {
            // Precision Port Pill (Never comma-formatted!)
            HStack(spacing: 5) {
                Image(systemName: service.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(service.accent)
                Text(":\(portString)")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(MedicTheme.textPrimary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(width: 96, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                    .fill(service.accent.opacity(0.13))
            )
            .overlay(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                    .strokeBorder(service.accent.opacity(0.28), lineWidth: 1)
            )

            // Friendly Service Label + Process Metadata
            VStack(alignment: .leading, spacing: 2.5) {
                Text(service.label)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MedicTheme.textPrimary)
                    .lineLimit(1)

                Text("\(item.processName) · PID \(pidString)")
                    .font(.system(size: 11, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(MedicTheme.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Exposure Pill
            HStack(spacing: 5) {
                Circle()
                    .fill(item.isExposedExternally ? MedicTheme.amber : MedicTheme.emerald)
                    .frame(width: 6, height: 6)
                Text(item.isExposedExternally ? "LAN Exposed (\(item.bindAddress))" : "Localhost Only")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(item.isExposedExternally ? MedicTheme.amber : MedicTheme.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(item.isExposedExternally ? MedicTheme.amber.opacity(0.13) : MedicTheme.surfaceBG)
            )
            .overlay(
                Capsule().strokeBorder(item.isExposedExternally ? MedicTheme.amber.opacity(0.32) : MedicTheme.hairline, lineWidth: 1)
            )

            // Tactile Action Buttons
            HStack(spacing: 8) {
                MedicActionButton("Copy URL", icon: "doc.on.doc", tone: .subtle, isCompact: true) {
                    let urlStr = "http://localhost:\(portString)"
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(urlStr, forType: .string)
                    store.showToast("Copied \(urlStr)", isError: false)
                }

                if let proc = store.processes.first(where: { $0.pid == item.pid }), !proc.isProtectedSystemProcess {
                    MedicActionButton("Stop Server", icon: "stop.circle", tone: .destructive, isCompact: true) {
                        store.pendingProcessAction = PendingProcessConfirmation(process: proc, force: false)
                    }
                }
            }
        }
        .padding(.vertical, 11)
    }

    private func friendlyPortMetadata(port: Int, processName: String) -> (label: String, icon: String, accent: Color) {
        let lowerProc = processName.lowercased()
        switch port {
        case 3000, 3001:
            return ("Web / Node Dev", "globe", MedicTheme.emerald)
        case 5173, 5174:
            return ("Vite Dev Server", "bolt.fill", MedicTheme.cyan)
        case 4200:
            return ("Angular Dev Server", "chevron.left.forwardslash.chevron.right", MedicTheme.coral)
        case 4000:
            return ("GraphQL / Phoenix Dev", "point.3.connected.trianglepath.dotted", MedicTheme.amber)
        case 5000, 5001:
            return ("Local API Server", "network", MedicTheme.emerald)
        case 5432:
            return ("PostgreSQL", "cylinder.split.1x2", MedicTheme.cyan)
        case 3306:
            return ("MySQL", "cylinder.split.1x2", MedicTheme.cyan)
        case 6379:
            return ("Redis", "memorychip", MedicTheme.coral)
        case 27017:
            return ("MongoDB", "leaf.fill", MedicTheme.emerald)
        case 8000, 8080, 8888:
            return ("Local HTTP Server", "server.rack", MedicTheme.cyan)
        case 11434:
            return ("Ollama AI", "sparkles", MedicTheme.amber)
        case 9222, 9229:
            return ("Inspector / Debug Port", "wrench.and.screwdriver", MedicTheme.amber)
        case 80, 443:
            return ("Local Web Server", "globe", MedicTheme.emerald)
        default:
            if lowerProc.contains("postgres") {
                return ("PostgreSQL", "cylinder.split.1x2", MedicTheme.cyan)
            }
            if lowerProc.contains("redis") {
                return ("Redis", "memorychip", MedicTheme.coral)
            }
            if lowerProc.contains("ollama") {
                return ("Ollama AI", "sparkles", MedicTheme.amber)
            }
            if lowerProc.contains("node") || lowerProc.contains("vite") || lowerProc.contains("bun") {
                return ("Web / Node Dev", "globe", MedicTheme.emerald)
            }
            if lowerProc.contains("python") || lowerProc.contains("uvicorn") {
                return ("Python Local Server", "server.rack", MedicTheme.cyan)
            }
            return ("Local Dev Server", "network", MedicTheme.slateAccent)
        }
    }
}
