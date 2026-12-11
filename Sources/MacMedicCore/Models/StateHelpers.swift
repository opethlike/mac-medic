import Foundation

/// Pure calculator and equality-guarded cache helper for sidebar section badge counts.
public enum ActionBadgeCalculator {
    public static let actionableJunkThresholdBytes: UInt64 = 500_000_000

    public static func compute(
        checkupReport: CheckupReport,
        cleanupGroups: [CleanupGroup],
        orphanedLeftovers: [OrphanedLeftover],
        launchAgents: [LaunchAgentItem],
        processes: [ProcessRecord]
    ) -> [MedicSection: Int] {
        var counts: [MedicSection: Int] = [:]

        let criticalOrWarnRx = checkupReport.prescriptions.filter { $0.severity >= .warning }.count
        if criticalOrWarnRx > 0 {
            counts[.checkup] = criticalOrWarnRx
        }

        let actionableGroups = cleanupGroups.filter(\.isActionableTrash)
        let actionableJunk = actionableGroups.flatMap(\.items).count
        let actionableBytes = actionableGroups.reduce(UInt64(0)) { $0 &+ $1.totalBytes }
        if actionableJunk > 0 && actionableBytes >= actionableJunkThresholdBytes {
            counts[.cleanup] = actionableJunk
        }

        if !orphanedLeftovers.isEmpty {
            counts[.applications] = orphanedLeftovers.count
        }

        let brokenAgents = launchAgents.filter(\.isBrokenTarget).count
        if brokenAgents > 0 {
            counts[.startup] = brokenAgents
        }

        let runaway = processes.filter { $0.impact == .critical }.count
        if runaway > 0 {
            counts[.processes] = runaway
        }

        return counts
    }

    /// Updates `current` only when `updated` differs, returning `true` if a write occurred.
    @discardableResult
    public static func updateIfChanged(
        _ current: inout [MedicSection: Int],
        with updated: [MedicSection: Int]
    ) -> Bool {
        guard updated != current else { return false }
        current = updated
        return true
    }
}

/// Deduplicates continuous pointer hover updates by `StorageNode.id`.
public enum StorageHoverDeduplicator {
    public static func shouldUpdate(current: StorageNode?, candidate: StorageNode?) -> Bool {
        candidate?.id != current?.id
    }

    /// Updates `current` only when `candidate?.id != current?.id`, returning `true` if a write occurred.
    @discardableResult
    public static func apply(
        _ candidate: StorageNode?,
        to current: inout StorageNode?
    ) -> Bool {
        guard shouldUpdate(current: current, candidate: candidate) else { return false }
        current = candidate
        return true
    }
}
