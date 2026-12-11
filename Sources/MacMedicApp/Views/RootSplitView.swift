import SwiftUI
import MacMedicCore

struct RootSplitView: View {
    let store: MedicStore
    @Bindable var navigation: NavigationUIStore

    var body: some View {
        NavigationSplitView {
            MedicSidebarView(navigation: navigation, telemetry: store.telemetry)
                .navigationSplitViewColumnWidth(min: 224, ideal: 242, max: 272)
        } detail: {
            MedicDetailStageView(store: store, navigation: navigation)
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                HStack(spacing: 10) {
                    if navigation.isRunningFullCheckup || store.storage.isScanningStorage || store.applications.isScanningApps {
                        ProgressView()
                            .controlSize(.small)
                    }

                    ToolbarHealthPill(telemetry: store.telemetry)

                    MedicActionButton(
                        "Run Checkup",
                        icon: "arrow.clockwise",
                        tone: .subtle,
                        isCompact: true
                    ) {
                        Task { await store.runFullCheckup() }
                    }
                    .keyboardShortcut("r", modifiers: .command)
                }
            }
        }
        .sheet(item: $navigation.pendingTrash) { confirmation in
            TrashConfirmationSheet(confirmation: confirmation) {
                store.executePendingTrash()
            } onCancel: {
                navigation.pendingTrash = nil
            }
        }
        .sheet(item: $navigation.pendingProcessAction) { confirmation in
            ProcessConfirmationSheet(confirmation: confirmation) {
                store.executePendingProcessAction()
            } onCancel: {
                navigation.pendingProcessAction = nil
            }
        }
        .overlay(alignment: .bottom) {
            if let message = navigation.toastMessage {
                MedicToastBanner(message: message, isError: navigation.toastIsError) {
                    navigation.toastMessage = nil
                }
                .padding(.bottom, 18)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: navigation.toastMessage)
    }
}

/// Pure SwiftUI 2-column shell matching RootSplitView cleanly for headless snapshot verification.
struct SnapshotShellView: View {
    let store: MedicStore

    var body: some View {
        HStack(spacing: 0) {
            MedicSidebarView(navigation: store.navigation, telemetry: store.telemetry)
                .frame(width: 242)
                .background(MedicTheme.sidebarBG)

            Rectangle()
                .fill(MedicTheme.hairline)
                .frame(width: 1)

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text(store.navigation.selectedSection.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)

                    Spacer()

                    ToolbarHealthPill(telemetry: store.telemetry)

                    MedicActionButton(
                        "Run Checkup",
                        icon: "arrow.clockwise",
                        tone: .subtle,
                        isCompact: true
                    ) {}
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                .background(
                    LinearGradient(
                        colors: [MedicTheme.sidebarBG.opacity(0.92), MedicTheme.canvasBG.opacity(0.75)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                Rectangle()
                    .fill(MedicTheme.hairline)
                    .frame(height: 1)

                MedicDetailStageView(store: store, navigation: store.navigation)
            }
        }
        .background(MedicTheme.canvasBG)
    }
}

private struct ToolbarHealthPill: View {
    let telemetry: TelemetryStore

    var body: some View {
        SeverityPill(
            text: "Health \(telemetry.checkupReport.healthScore)",
            severity: telemetry.checkupReport.severity
        )
    }
}

struct MedicSidebarView: View {
    let navigation: NavigationUIStore
    let telemetry: TelemetryStore

    private let groups: [(header: String, sections: [MedicSection])] = [
        ("Overview", [.checkup]),
        ("Care & Tools", [.storage, .applications, .cleanup, .processes, .startup, .hardwareNetwork])
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Prominent sculpted Medical Cross Brand Crest
            HStack(spacing: 12) {
                MedicalCrossEmblem(size: 40)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("Mac Medic")
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundStyle(MedicTheme.textPrimary)
                        Text("2.0")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(MedicTheme.medicalRed)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule().fill(MedicTheme.medicalRed.opacity(0.15))
                            )
                            .overlay(
                                Capsule().strokeBorder(MedicTheme.medicalRed.opacity(0.32), lineWidth: 0.8)
                            )
                    }
                    Text(telemetry.chipBrand)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(MedicTheme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 15)
            .padding(.top, 16)
            .padding(.bottom, 14)

            Rectangle()
                .fill(MedicTheme.hairline)
                .frame(height: 1)
                .padding(.horizontal, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(groups, id: \.header) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(group.header.uppercased())
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.8)
                                .foregroundStyle(MedicTheme.textSecondary.opacity(0.82))
                                .padding(.horizontal, 10)
                                .padding(.bottom, 2)

                            ForEach(group.sections) { section in
                                SidebarNavRow(
                                    section: section,
                                    isSelected: navigation.selectedSection == section,
                                    badgeCount: navigation.actionBadgeCounts[section]
                                ) {
                                    navigation.selectedSection = section
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 14)
            }

            // Compact anodized live footer vitals well (isolated so telemetry ticks do not invalidate sidebar rows)
            SidebarLivePulseFooter(telemetry: telemetry)
        }
        .background(
            ZStack(alignment: .topLeading) {
                MedicTheme.sidebarBG
                RadialGradient(
                    colors: [MedicTheme.medicalRed.opacity(0.08), Color.clear],
                    center: UnitPoint(x: 0.2, y: 0.04),
                    startRadius: 4,
                    endRadius: 210
                )
            }
        )
    }
}

private struct SidebarLivePulseFooter: View {
    let telemetry: TelemetryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Circle()
                    .fill(MedicTheme.color(for: telemetry.checkupReport.severity))
                    .frame(width: 6, height: 6)
                Text("LIVE SYSTEM PULSE")
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(MedicTheme.textSecondary)
                Spacer()
            }

            footerRow(
                label: "SSD Free",
                value: ByteFormatterHelper.formatBytes(telemetry.vitals.storage.strictFreeBytes),
                valueColor: telemetry.vitals.storage.strictUsedFraction >= 0.88 ? MedicTheme.amber : MedicTheme.textPrimary
            )
            footerRow(
                label: "Swap Used",
                value: ByteFormatterHelper.formatMemory(telemetry.vitals.memory.swapUsedBytes),
                valueColor: telemetry.vitals.memory.swapUsedBytes >= 1_500_000_000 ? MedicTheme.amber : MedicTheme.textPrimary
            )
            footerRow(
                label: "Uptime",
                value: ByteFormatterHelper.formatUptime(telemetry.vitals.uptimeSeconds),
                valueColor: MedicTheme.textSecondary
            )
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [MedicTheme.panelTopBG.opacity(0.85), MedicTheme.panelBottomBG.opacity(0.95)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                .strokeBorder(MedicTheme.hairline, lineWidth: 1)
        )
        .padding(.horizontal, 12)
        .padding(.bottom, 14)
        .padding(.top, 6)
    }

    private func footerRow(label: String, value: String, valueColor: Color) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(MedicTheme.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(valueColor)
        }
    }
}

private struct SidebarNavRow: View {
    let section: MedicSection
    let isSelected: Bool
    let badgeCount: Int?
    let action: () -> Void

    @StateObject private var hover = MedicHoverState()

    private var isHovered: Bool { hover.isHovered }

    var body: some View {
        let accent = section == .checkup ? MedicTheme.medicalRed : MedicTheme.emerald
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isSelected ? accent.opacity(0.18) : MedicTheme.surfaceBG.opacity(isHovered ? 0.85 : 0.45))
                        .frame(width: 26, height: 26)
                    Image(systemName: section.symbolName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(isSelected ? accent : MedicTheme.textSecondary)
                }

                Text(section.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? MedicTheme.textPrimary : MedicTheme.textPrimary.opacity(0.84))
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let badgeCount, badgeCount > 0 {
                    Text("\(badgeCount)")
                        .font(.system(size: 10, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(MedicTheme.amber)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(MedicTheme.amber.opacity(0.16))
                        )
                        .overlay(
                            Capsule().strokeBorder(MedicTheme.amber.opacity(0.30), lineWidth: 0.8)
                        )
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                    .fill(
                        isSelected
                            ? LinearGradient(
                                colors: [MedicTheme.surfaceBG.opacity(0.92), MedicTheme.panelTopBG.opacity(0.85)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            : LinearGradient(
                                colors: [MedicTheme.surfaceBG.opacity(isHovered ? 0.55 : 0.0), MedicTheme.surfaceBG.opacity(isHovered ? 0.35 : 0.0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                    .strokeBorder(
                        isSelected ? MedicTheme.specularTop : Color.clear,
                        lineWidth: 1
                    )
            )
            .overlay(alignment: .leading) {
                if isSelected {
                    Capsule()
                        .fill(accent)
                        .frame(width: 3, height: 18)
                        .offset(x: 1)
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovered = $0 }
    }
}

struct MedicDetailStageView: View {
    let store: MedicStore
    let navigation: NavigationUIStore

    var body: some View {
        ZStack {
            MedicTheme.canvasBackdrop

            Group {
                switch navigation.selectedSection {
                case .checkup:
                    CheckupDashboardView(
                        store: store,
                        telemetry: store.telemetry,
                        navigation: store.navigation,
                        applications: store.applications,
                        cleanup: store.cleanup,
                        startup: store.startup
                    )
                case .storage:
                    StorageXRayView(store: store, storage: store.storage)
                case .processes:
                    SystemProcessesView(
                        store: store,
                        telemetry: store.telemetry,
                        processesUI: store.processesUI,
                        startup: store.startup,
                        navigation: store.navigation
                    )
                case .applications:
                    ApplicationsDoctorView(store: store, applications: store.applications)
                case .cleanup:
                    JunkCleanupRxView(store: store, cleanup: store.cleanup)
                case .startup:
                    StartupAgentsView(store: store, startup: store.startup)
                case .hardwareNetwork:
                    HardwareNetworkView(
                        store: store,
                        telemetry: store.telemetry,
                        navigation: store.navigation
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct TrashConfirmationSheet: View {
    let confirmation: PendingTrashConfirmation
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(MedicTheme.medicalRed.opacity(0.16))
                        .frame(width: 38, height: 38)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(MedicTheme.medicalRed.opacity(0.35), lineWidth: 1)
                        )
                    Image(systemName: "trash.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(MedicTheme.medicalRed)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(confirmation.title)
                        .font(.system(size: 16.5, weight: .bold))
                        .foregroundStyle(MedicTheme.textPrimary)
                    Text("\(confirmation.urls.count) item\(confirmation.urls.count == 1 ? "" : "s") selected for macOS Trash")
                        .font(.system(size: 11.5))
                        .foregroundStyle(MedicTheme.textSecondary)
                }
                Spacer()
                Text(ByteFormatterHelper.formatBytes(confirmation.totalBytes))
                    .font(.system(size: 15, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(MedicTheme.emerald)
            }

            Text(confirmation.explanation)
                .font(.system(size: 13))
                .foregroundStyle(MedicTheme.textSecondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(confirmation.urls, id: \.path) { url in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(url.lastPathComponent)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(MedicTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text(ByteFormatterHelper.formatBytes(confirmation.estimatedSizes[url] ?? 0))
                                    .font(.system(size: 12, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(MedicTheme.textSecondary)
                            }
                            Text(url.path)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(MedicTheme.textSecondary.opacity(0.78))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Divider().opacity(0.22)
                    }
                }
                .padding(12)
            }
            .frame(maxHeight: 224)
            .background(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                    .fill(MedicTheme.canvasBG.opacity(0.7))
            )
            .overlay(
                RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                    .strokeBorder(MedicTheme.hairline, lineWidth: 1)
            )

            HStack(spacing: 6) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(MedicTheme.emerald)
                Text("Reversible safety: items move to macOS Trash and stay recoverable until you empty Trash in Finder.")
                    .font(.system(size: 11))
                    .foregroundStyle(MedicTheme.textSecondary)
            }

            HStack(spacing: 10) {
                Spacer()
                MedicActionButton("Keep Files", tone: .subtle, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                MedicActionButton(
                    "Move \(confirmation.urls.count) Item\(confirmation.urls.count == 1 ? "" : "s") to Trash",
                    icon: "trash.fill",
                    tone: .medicalCrimson,
                    action: onConfirm
                )
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 500)
        .background(
            LinearGradient(
                colors: [MedicTheme.panelTopBG, MedicTheme.panelBottomBG],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}

struct ProcessConfirmationSheet: View {
    let confirmation: PendingProcessConfirmation
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        let pidText = String(confirmation.process.pid)
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill((confirmation.force ? MedicTheme.coral : MedicTheme.amber).opacity(0.16))
                        .frame(width: 38, height: 38)
                    Image(systemName: confirmation.force ? "xmark.octagon.fill" : "power")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(confirmation.force ? MedicTheme.coral : MedicTheme.amber)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(confirmation.force ? "Force Quit \(confirmation.process.name)?" : "Quit \(confirmation.process.name)?")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(MedicTheme.textPrimary)
                    Text("Process ID \(pidText) · \(ByteFormatterHelper.formatMemory(confirmation.process.residentBytes)) memory")
                        .font(.system(size: 11.5))
                        .monospacedDigit()
                        .foregroundStyle(MedicTheme.textSecondary)
                }
            }

            Text(confirmation.force
                 ? "Force quitting terminates PID \(pidText) immediately. Any unsaved documents in this app will be lost."
                 : "Mac Medic will ask \(confirmation.process.name) (PID \(pidText)) to close cleanly so it can save open work.")
                .font(.system(size: 13))
                .foregroundStyle(MedicTheme.textSecondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Spacer()
                MedicActionButton("Keep Running", tone: .subtle, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                MedicActionButton(
                    confirmation.force ? "Force Quit" : "Quit Process",
                    icon: confirmation.force ? "xmark.octagon.fill" : "power",
                    tone: confirmation.force ? .medicalCrimson : .primary,
                    action: onConfirm
                )
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 430)
        .background(
            LinearGradient(
                colors: [MedicTheme.panelTopBG, MedicTheme.panelBottomBG],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}

struct MedicToastBanner: View {
    let message: String
    let isError: Bool
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? MedicTheme.coral : MedicTheme.emerald)
            Text(message)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(MedicTheme.textPrimary)
                .lineLimit(2)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(MedicTheme.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [MedicTheme.panelTopBG, MedicTheme.panelBottomBG],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: .black.opacity(0.40), radius: 16, y: 7)
        )
        .overlay(
            Capsule()
                .strokeBorder((isError ? MedicTheme.coral : MedicTheme.emerald).opacity(0.45), lineWidth: 1)
        )
    }
}
