import SwiftUI
import AppKit
import MacMedicCore

struct MenuBarPulseView: View {
    let telemetry: TelemetryStore
    let navigation: NavigationUIStore
    var onOpenMainWindow: () -> Void

    var body: some View {
        let report = telemetry.checkupReport
        let s = telemetry.vitals.storage
        let mem = telemetry.vitals.memory
        let topCulprit = telemetry.processes.first(where: { !$0.isProtectedSystemProcess })

        VStack(alignment: .leading, spacing: 13) {
            // Header with prominent 46x46 sculpted Medical Cross Emblem
            HStack(spacing: 12) {
                MedicalCrossEmblem(
                    size: 46,
                    healthScore: report.healthScore,
                    severity: report.severity
                )

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 6) {
                        Text("Mac Medic")
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(MedicTheme.textPrimary)
                        SeverityPill(text: "Health \(report.healthScore)", severity: report.severity)
                    }
                    Text(report.headline)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(MedicTheme.color(for: report.severity))
                        .lineLimit(1)
                    Text("\(telemetry.vitals.chipBrand) · \(telemetry.vitals.thermalState.shortLabel)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(MedicTheme.textSecondary)
                }

                Spacer(minLength: 0)
            }

            Rectangle()
                .fill(MedicTheme.hairline)
                .frame(height: 1)

            // Live Vital Bars
            VStack(spacing: 10) {
                pulseBar(
                    label: "CPU Load",
                    valueText: String(format: "%.1f%%", telemetry.vitals.cpuTotalPercent),
                    fraction: telemetry.vitals.cpuTotalPercent / 100.0,
                    color: telemetry.vitals.cpuTotalPercent >= 75 ? MedicTheme.amber : MedicTheme.cyan
                )
                pulseBar(
                    label: "Memory & Swap",
                    valueText: "\(mem.pressureLevel.label) · \(ByteFormatterHelper.formatMemory(mem.swapUsedBytes)) swap",
                    fraction: mem.activeUsedFraction,
                    color: mem.swapUsedBytes >= 1_500_000_000 ? MedicTheme.amber : MedicTheme.emerald
                )
                pulseBar(
                    label: "APFS SSD Free",
                    valueText: "\(ByteFormatterHelper.formatBytes(s.strictFreeBytes)) free",
                    fraction: s.strictUsedFraction,
                    color: s.strictUsedFraction >= 0.90 ? MedicTheme.coral : (s.strictUsedFraction >= 0.85 ? MedicTheme.amber : MedicTheme.emerald)
                )

                if telemetry.battery.isPresent && !telemetry.battery.isTelemetryRestricted {
                    pulseBar(
                        label: "Battery",
                        valueText: "\(telemetry.battery.chargePercent)% · \(String(format: "%.1f W", abs(telemetry.battery.wattage)))",
                        fraction: Double(telemetry.battery.chargePercent) / 100.0,
                        color: telemetry.battery.chargePercent <= 20 ? MedicTheme.amber : MedicTheme.emerald
                    )
                }
            }

            if let top = topCulprit {
                Rectangle()
                    .fill(MedicTheme.hairline)
                    .frame(height: 1)

                HStack(spacing: 9) {
                    AppIconView(path: top.executablePath, fallbackSymbol: "app.fill", size: 28)

                    VStack(alignment: .leading, spacing: 1.5) {
                        Text("Top Memory App")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(MedicTheme.textSecondary)
                        HStack(spacing: 4) {
                            Text(top.name)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(MedicTheme.textPrimary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Text("·")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(MedicTheme.textSecondary)
                            Text(ByteFormatterHelper.formatMemory(top.residentBytes))
                                .font(.system(size: 11.5, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(MedicTheme.amber)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }

                    Spacer(minLength: 6)

                    MedicActionButton(
                        "Quit",
                        icon: "power",
                        tone: .destructive,
                        isCompact: true
                    ) {
                        navigation.pendingProcessAction = PendingProcessConfirmation(process: top, force: false)
                        onOpenMainWindow()
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                        .fill(MedicTheme.surfaceBG.opacity(0.65))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                        .strokeBorder(MedicTheme.hairline, lineWidth: 1)
                )
            }

            HStack(spacing: 8) {
                MedicActionButton(
                    "Open Mac Medic",
                    icon: "macwindow",
                    tone: .medicalCrimson
                ) {
                    onOpenMainWindow()
                }
                .frame(maxWidth: .infinity)

                MedicActionButton(
                    "Quit",
                    tone: .subtle
                ) {
                    NSApp.terminate(nil)
                }
            }
        }
        .padding(16)
        .frame(width: 332)
        .background(
            ZStack {
                LinearGradient(
                    colors: [MedicTheme.panelTopBG, MedicTheme.panelBottomBG],
                    startPoint: .top,
                    endPoint: .bottom
                )
                RadialGradient(
                    colors: [MedicTheme.medicalRed.opacity(0.12), Color.clear],
                    center: UnitPoint(x: 0.14, y: 0.08),
                    startRadius: 4,
                    endRadius: 170
                )
            }
        )
    }

    private func pulseBar(label: String, valueText: String, fraction: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4.5) {
            HStack {
                Text(label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(MedicTheme.textSecondary)
                Spacer()
                Text(valueText)
                    .font(.system(size: 11.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(MedicTheme.textPrimary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .fill(MedicTheme.surfaceBG)
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [color, color.opacity(0.75)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(4, geo.size.width * CGFloat(min(1, max(0, fraction)))))
                }
            }
            .frame(height: 6)
        }
    }
}
