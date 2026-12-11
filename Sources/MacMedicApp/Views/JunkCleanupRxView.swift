import SwiftUI
import MacMedicCore

struct JunkCleanupRxView: View {
    let store: MedicStore
    let cleanup: CleanupStore

    var body: some View {
        let selectedItems = cleanup.totalSelectedCleanupItems
        let selectedBytes = cleanup.totalSelectedCleanupBytes
        let totalFound = cleanup.cleanupGroups.filter(\.isActionableTrash).reduce(UInt64(0)) { $0 &+ $1.totalBytes }

        VStack(spacing: 0) {
            // Top Action Summary Header
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 10) {
                        Text("Ready to Reclaim \(ByteFormatterHelper.formatBytes(totalFound))")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.textPrimary)

                        if selectedBytes > 0 {
                            Text("\(selectedItems.count) selected")
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(MedicTheme.emerald)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(MedicTheme.emerald.opacity(0.15)))
                                .overlay(Capsule().strokeBorder(MedicTheme.emerald.opacity(0.35), lineWidth: 1))
                        }
                    }

                    Text("Moves safe clutter to macOS Trash — reversible anytime in Finder. Documents, photos, passwords, and logins stay untouched.")
                        .font(.system(size: 12))
                        .foregroundStyle(MedicTheme.textSecondary)
                }

                Spacer()

                MedicActionButton("Rescan", icon: "arrow.clockwise", tone: .subtle) {
                    Task { await store.scanJunkCleanup() }
                }

                MedicActionButton(
                    selectedItems.isEmpty
                        ? "Select Items to Clean"
                        : "Clean Selected (\(ByteFormatterHelper.formatBytes(selectedBytes)))",
                    icon: "sparkles",
                    tone: .primary,
                    isDisabled: selectedItems.isEmpty
                ) {
                    let urls = selectedItems.map(\.url)
                    let sizes = Dictionary(uniqueKeysWithValues: selectedItems.map { ($0.url, $0.sizeBytes) })
                    store.requestTrash(
                        title: "Move Selected Clutter to Trash?",
                        explanation: "Selected caches, logs, and old installers (\(selectedItems.count) items) will be moved to macOS Trash to free approximately \(ByteFormatterHelper.formatBytes(selectedBytes)).",
                        urls: urls,
                        estimatedSizes: sizes
                    ) {
                        Task { await store.scanJunkCleanup() }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 15)
            .background(MedicTheme.sidebarBG.opacity(0.45))

            Rectangle()
                .fill(MedicTheme.hairline)
                .frame(height: 1)

            ScrollView {
                VStack(spacing: 16) {
                    quickSystemTuneUpCard

                    ForEach(cleanup.cleanupGroups) { group in
                        cleanupGroupPanel(group)
                    }
                }
                .padding(22)
            }
        }
    }

    // MARK: - Quick System Tune-Up Card

    private var quickSystemTuneUpCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                        .fill(MedicTheme.medicalRed.opacity(0.16))
                        .frame(width: 34, height: 34)
                    Image(systemName: "wrench.and.screwdriver.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(MedicTheme.medicalRed)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Quick System Tune-Up")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(MedicTheme.textPrimary)
                    Text("1-click macOS maintenance utilities to refresh Finder previews, clear stale network lookups, or empty Trash.")
                        .font(.system(size: 12))
                        .foregroundStyle(MedicTheme.textSecondary)
                }

                Spacer()
            }

            HStack(spacing: 12) {
                tuneUpTile(
                    icon: "photo.on.rectangle.angled",
                    accent: MedicTheme.cyan,
                    title: "QuickLook Thumbnails",
                    subtitle: "Fixes blank or slow Finder file previews",
                    buttonTitle: "Reset QuickLook Thumbnails"
                ) {
                    store.resetQuickLookCacheAction()
                }

                tuneUpTile(
                    icon: "network",
                    accent: MedicTheme.emerald,
                    title: "Network DNS Lookup",
                    subtitle: "Clears stale website routing entries",
                    buttonTitle: "Flush DNS Cache"
                ) {
                    store.flushDNSCacheAction()
                }

                tuneUpTile(
                    icon: "trash.fill",
                    accent: MedicTheme.amber,
                    title: "macOS Trash Bin",
                    subtitle: "Review deleted items and reclaim disk space",
                    buttonTitle: "Open Trash in Finder"
                ) {
                    store.openTrashInFinder()
                }
            }
        }
        .medicPanel(padding: 18)
    }

    private func tuneUpTile(
        icon: String,
        accent: Color,
        title: String,
        subtitle: String,
        buttonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accent)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MedicTheme.textPrimary)
                    .lineLimit(1)
            }

            Text(subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(MedicTheme.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            MedicActionButton(buttonTitle, tone: .subtle, isCompact: true, action: action)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                .fill(MedicTheme.surfaceBG.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: MedicTheme.radiusMD + 2, style: .continuous)
                .strokeBorder(MedicTheme.hairline, lineWidth: 1)
        )
    }

    // MARK: - Cleanup Category Cards

    private func cleanupGroupPanel(_ group: CleanupGroup) -> some View {
        let allSelected = !group.items.isEmpty && group.items.allSatisfy(\.isSelected)
        let accent = groupAccentColor(group.kind)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: MedicTheme.radiusMD, style: .continuous)
                        .fill(accent.opacity(0.15))
                        .frame(width: 34, height: 34)
                    Image(systemName: groupSymbol(group.kind))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(group.title)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(MedicTheme.textPrimary)
                        Text("\(group.items.count) item\(group.items.count == 1 ? "" : "s")")
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(MedicTheme.textSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(MedicTheme.surfaceBG))
                    }
                    Text(group.safetyNote)
                        .font(.system(size: 12))
                        .foregroundStyle(MedicTheme.textSecondary)
                }

                Spacer()

                Text(ByteFormatterHelper.formatBytes(group.totalBytes))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(group.totalBytes > 0 ? MedicTheme.textPrimary : MedicTheme.textSecondary)

                if group.isActionableTrash && !group.items.isEmpty {
                    MedicActionButton(
                        allSelected ? "Deselect All" : "Select All",
                        tone: .subtle,
                        isCompact: true
                    ) {
                        store.setCleanupGroupSelection(groupKind: group.kind, selected: !allSelected)
                    }
                } else if group.kind == .trashBin {
                    MedicActionButton("Open Trash", icon: "folder", tone: .subtle, isCompact: true) {
                        store.openTrashInFinder()
                    }
                }
            }

            if group.items.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(MedicTheme.emerald)
                    Text("Clean — nothing notable found in this category.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(MedicTheme.textSecondary)
                }
                .padding(.vertical, 4)
            } else {
                Rectangle()
                    .fill(MedicTheme.hairline)
                    .frame(height: 1)

                VStack(spacing: 0) {
                    ForEach(Array(group.items.enumerated()), id: \.element.id) { idx, item in
                        HStack(spacing: 12) {
                            if group.isActionableTrash {
                                MedicCheckButton(isChecked: item.isSelected) {
                                    store.toggleCleanupItem(groupKind: group.kind, itemID: item.id)
                                }
                            } else {
                                Image(systemName: "trash")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(MedicTheme.textSecondary)
                                    .frame(width: 18)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(MedicTheme.textPrimary)
                                Text(item.subtitle)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(MedicTheme.textSecondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            Text(ByteFormatterHelper.formatBytes(item.sizeBytes))
                                .font(.system(size: 13, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(MedicTheme.textPrimary)
                                .frame(width: 86, alignment: .trailing)

                            MedicActionButton("Reveal", icon: "folder", tone: .subtle, isCompact: true) {
                                store.revealInFinder(item.url)
                            }
                        }
                        .padding(.vertical, 9)

                        if idx < group.items.count - 1 {
                            Rectangle()
                                .fill(MedicTheme.hairline.opacity(0.65))
                                .frame(height: 1)
                        }
                    }
                }
            }
        }
        .medicPanel(padding: 18)
    }

    private func groupSymbol(_ kind: CleanupGroupKind) -> String {
        switch kind {
        case .oldInstallers: return "shippingbox.fill"
        case .developerCaches: return "hammer.fill"
        case .appCaches: return "internaldrive.fill"
        case .logsAndCrashReports: return "doc.text.magnifyingglass"
        case .trashBin: return "trash.fill"
        }
    }

    private func groupAccentColor(_ kind: CleanupGroupKind) -> Color {
        switch kind {
        case .oldInstallers: return MedicTheme.medicalRed
        case .developerCaches: return MedicTheme.amber
        case .appCaches: return MedicTheme.cyan
        case .logsAndCrashReports: return MedicTheme.slateAccent
        case .trashBin: return MedicTheme.emerald
        }
    }
}
