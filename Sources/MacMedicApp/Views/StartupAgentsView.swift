import SwiftUI
import MacMedicCore

struct StartupAgentsView: View {
    @ObservedObject var store: MedicStore

    private var filteredAgents: [LaunchAgentItem] {
        let base: [LaunchAgentItem]
        if let scope = store.startupScopeFilter {
            base = store.launchAgents.filter { $0.scope == scope }
        } else {
            base = store.launchAgents
        }
        return base.sorted { lhs, rhs in
            if lhs.isBrokenTarget != rhs.isBrokenTarget {
                return lhs.isBrokenTarget && !rhs.isBrokenTarget
            }
            if lhs.scope != rhs.scope {
                return scopeSortOrder(lhs.scope) < scopeSortOrder(rhs.scope)
            }
            if lhs.isEnabled != rhs.isEnabled {
                return lhs.isEnabled && !rhs.isEnabled
            }
            return lhs.vendorName.localizedCaseInsensitiveCompare(rhs.vendorName) == .orderedAscending
        }
    }

    private func scopeSortOrder(_ scope: LaunchAgentScope) -> Int {
        switch scope {
        case .userAgent: return 0
        case .systemAgent: return 1
        case .systemDaemon: return 2
        }
    }

    var body: some View {
        let userCount = store.launchAgents.filter { $0.scope == .userAgent && $0.isEnabled && !$0.isBrokenTarget }.count
        let brokenCount = store.launchAgents.filter(\.isBrokenTarget).count
        let runningCount = store.launchAgents.filter(\.isRunningNow).count

        VStack(spacing: 0) {
            // Header & Filter Bar
            HStack(spacing: 14) {
                HStack(spacing: 2) {
                    scopePill("All (\(store.launchAgents.count))", scope: nil)
                    scopePill("At Login", scope: .userAgent)
                    scopePill("System Helpers", scope: .systemAgent)
                    scopePill("Daemons", scope: .systemDaemon)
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

                HStack(spacing: 16) {
                    metricTag("Active at Login", String(userCount), MedicTheme.emerald)
                    metricTag("Running Now", String(runningCount), MedicTheme.cyan)
                    if brokenCount > 0 {
                        metricTag("Leftovers", String(brokenCount), MedicTheme.coral)
                    }
                }

                MedicActionButton("Refresh", icon: "arrow.clockwise", tone: .subtle, isCompact: true) {
                    Task { await store.scanStartupAgents() }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)

            Rectangle()
                .fill(MedicTheme.hairline)
                .frame(height: 1)

            if filteredAgents.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(MedicTheme.emerald)
                    Text("No third-party startup items in this scope")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                    Text("Your Mac stays clean and boots fast without extra login helpers here.")
                        .font(.system(size: 12))
                        .foregroundStyle(MedicTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(24)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredAgents) { item in
                            agentCard(item)
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 16)
                }
            }
        }
    }

    // MARK: - Controls

    private func scopePill(_ title: String, scope: LaunchAgentScope?) -> some View {
        let active = store.startupScopeFilter == scope
        return Button {
            withAnimation(.easeOut(duration: 0.14)) {
                store.startupScopeFilter = scope
            }
        } label: {
            Text(title)
                .font(.system(size: 12, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? MedicTheme.textPrimary : MedicTheme.textSecondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(
                    RoundedRectangle(cornerRadius: MedicTheme.radiusSM + 1, style: .continuous)
                        .fill(active ? MedicTheme.panelBG : Color.clear)
                )
        }
        .buttonStyle(MedicFocusableButtonStyle(cornerRadius: MedicTheme.radiusSM + 1))
        .medicSelectable(isSelected: active)
    }

    private func metricTag(_ label: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(MedicTheme.textSecondary)
            Text(value)
                .font(.system(size: 12, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(MedicTheme.textPrimary)
        }
    }

    // MARK: - Consumer-First Startup Card

    private func agentCard(_ item: LaunchAgentItem) -> some View {
        let statusColor: Color = item.isBrokenTarget
            ? MedicTheme.coral
            : (item.isRunningNow ? MedicTheme.emerald : (item.isEnabled ? MedicTheme.cyan : MedicTheme.textSecondary))

        return HStack(spacing: 14) {
            // App or Status Badge Icon
            agentIconBadge(item, statusColor: statusColor)

            // Main Consumer-Friendly Description
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(item.vendorName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(item.isEnabled || item.isBrokenTarget ? MedicTheme.textPrimary : MedicTheme.textSecondary)
                        .lineLimit(1)

                    if item.isBrokenTarget {
                        statusPill("Broken Leftover", color: MedicTheme.coral)
                    } else if item.isRunningNow {
                        statusPill("Running Now", color: MedicTheme.emerald)
                    } else if !item.isEnabled {
                        statusPill("Paused", color: MedicTheme.textSecondary)
                    } else if item.scope != .userAgent {
                        statusPill(friendlyScopeName(item.scope), color: MedicTheme.cyan)
                    }
                }

                // Plain-English Behavior Line
                Text(plainEnglishBehavior(for: item))
                    .font(.system(size: 12.5, weight: item.isBrokenTarget ? .medium : .regular))
                    .foregroundStyle(item.isBrokenTarget ? MedicTheme.coral : MedicTheme.textPrimary.opacity(0.84))
                    .lineLimit(2)

                // Raw plist label tucked neatly beneath
                HStack(spacing: 6) {
                    Text(item.label)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(MedicTheme.textSecondary.opacity(0.85))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text("·")
                        .font(.system(size: 10.5))
                        .foregroundStyle(MedicTheme.textSecondary.opacity(0.5))

                    Text(friendlyScopeName(item.scope))
                        .font(.system(size: 10.5))
                        .foregroundStyle(MedicTheme.textSecondary.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Right Controls
            HStack(spacing: 10) {
                MedicActionButton("Reveal", icon: "folder", tone: .subtle, isCompact: true) {
                    store.revealInFinder(item.plistURL)
                }

                if item.scope == .userAgent {
                    if item.isBrokenTarget {
                        MedicActionButton("Remove Broken Item", icon: "trash", tone: .destructive, isCompact: true) {
                            store.requestTrash(
                                title: "Remove Broken Startup Item?",
                                explanation: "The app behind this login item is no longer installed. Moving \(item.plistURL.lastPathComponent) to Trash stops macOS from retrying it in the background.",
                                urls: [item.plistURL],
                                estimatedSizes: [item.plistURL: 4096]
                            ) {
                                Task { await store.scanStartupAgents() }
                            }
                        }
                    } else {
                        StartupTactileToggle(isOn: item.isEnabled) {
                            store.toggleLaunchAgent(item)
                        }
                    }
                } else {
                    HStack(spacing: 5) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text("System")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(MedicTheme.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule().fill(MedicTheme.surfaceBG)
                    )
                    .overlay(
                        Capsule().strokeBorder(MedicTheme.hairline, lineWidth: 1)
                    )
                }
            }
        }
        .medicPanel(padding: 15)
        .overlay(alignment: .leading) {
            if item.isBrokenTarget {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(MedicTheme.coral)
                    .frame(width: 3.5)
                    .padding(.vertical, 12)
                    .padding(.leading, 1)
            }
        }
    }

    private func agentIconBadge(_ item: LaunchAgentItem, statusColor: Color) -> some View {
        let appPath = item.programPath ?? ""
        let isRealAppBundle = appPath.contains(".app")
        return Group {
            if isRealAppBundle && !item.isBrokenTarget {
                AppIconView(path: appPath, fallbackSymbol: "bolt.fill", size: 36)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 1, style: .continuous)
                        .fill(statusColor.opacity(0.14))
                        .frame(width: 36, height: 36)
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 1, style: .continuous)
                        .strokeBorder(statusColor.opacity(0.3), lineWidth: 1)
                        .frame(width: 36, height: 36)
                    Image(systemName: item.isBrokenTarget ? "exclamationmark.triangle.fill" : (item.isEnabled ? "bolt.fill" : "pause.fill"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(statusColor)
                }
            }
        }
    }

    private func plainEnglishBehavior(for item: LaunchAgentItem) -> String {
        if item.isBrokenTarget {
            return "Leftover from uninstalled app — safe to remove"
        }
        if !item.isEnabled {
            return "Paused — won't launch automatically when you sign in"
        }
        if item.runAtLoad && item.keepAlive {
            return "Launches automatically at login · Stays running in background"
        }
        if item.runAtLoad {
            return "Launches automatically at login"
        }
        if item.keepAlive {
            return "Stays running in background"
        }
        return "Starts in background when needed by \(item.vendorName)"
    }

    private func friendlyScopeName(_ scope: LaunchAgentScope) -> String {
        switch scope {
        case .userAgent: return "User Login"
        case .systemAgent: return "System Helper"
        case .systemDaemon: return "System Daemon"
        }
    }

    private func statusPill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(color.opacity(0.14))
            )
            .overlay(
                Capsule().strokeBorder(color.opacity(0.28), lineWidth: 0.75)
            )
    }
}

/// Custom tactile pill toggle switch for User Login Agents (zero stock AppKit switch chrome).
private struct StartupTactileToggle: View {
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Text(isOn ? "On" : "Off")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isOn ? MedicTheme.emerald : MedicTheme.textSecondary)
                    .frame(width: 20, alignment: .trailing)

                ZStack(alignment: isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(
                            isOn
                                ? LinearGradient(
                                    colors: [MedicTheme.emerald, MedicTheme.emerald.opacity(0.82)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                                : LinearGradient(
                                    colors: [MedicTheme.surfaceBG, MedicTheme.surfaceBG.opacity(0.85)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                        )
                        .frame(width: 42, height: 24)
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isOn ? MedicTheme.emerald.opacity(0.65) : MedicTheme.hairline,
                                    lineWidth: 1
                                )
                        )

                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color.white, Color.white.opacity(0.9)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 18, height: 18)
                        .shadow(color: Color.black.opacity(0.28), radius: 2.5, y: 1)
                        .padding(3)
                }
            }
            .padding(.horizontal, 3)
            .padding(.vertical, 2)
            .contentShape(Capsule())
        }
        .buttonStyle(MedicFocusableButtonStyle(isCapsule: true))
        .animation(.spring(response: 0.22, dampingFraction: 0.8), value: isOn)
        .medicSelectable(isSelected: isOn)
        .accessibilityLabel(isOn ? "Enabled at login" : "Disabled at login")
        .accessibilityValue(isOn ? "On" : "Off")
    }
}
