import Foundation

public final class AppFootprintService {
    private static let protectedOrCLIDomains: Set<String> = [
        "org.homebrew",
        "com.microsoft.vscode",
        "com.google.gemini",
        "com.anthropic",
        "org.python",
        "com.github",
        "io.tailscale",
        "com.docker",
        "com.macmedic.app"
    ]

    private struct AppMetadata {
        let name: String
        let cfBundleName: String?
        let bundleID: String
        let version: String
        let executable: String?
    }

    private struct IndexedApp {
        let url: URL
        let resolvedPath: String
        let meta: AppMetadata
        let bundleIDLower: String
        let appNameLower: String
        let normalizedNames: Set<String>
    }

    private enum MatchMode {
        case standard
        case strictBundleID
        case groupContainer
    }

    private enum MatchKind: Int, Comparable {
        case appName = 1
        case bundleIDPrefix = 2
        case bundleIDExact = 3

        static func < (lhs: MatchKind, rhs: MatchKind) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    private struct MatchScore: Comparable {
        let kind: MatchKind
        let matchedLength: Int

        static func < (lhs: MatchScore, rhs: MatchScore) -> Bool {
            if lhs.kind != rhs.kind {
                return lhs.kind < rhs.kind
            }
            return lhs.matchedLength < rhs.matchedLength
        }
    }

    public init() {}

    /// Validates that a bundle identifier has a strict reverse-DNS structure:
    /// at least 3 non-empty dot-separated segments (at least 2 dots), containing only
    /// ASCII alphanumeric characters, hyphens, and underscores.
    public static func isValidReverseDNSBundleID(_ bundleID: String) -> Bool {
        let lower = bundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return false }
        let segments = lower.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count >= 3 else { return false }
        for segment in segments {
            guard !segment.isEmpty else { return false }
            for scalar in segment.unicodeScalars {
                let v = scalar.value
                let isLowerAlpha = (0x61...0x7A).contains(v)
                let isDigit = (0x30...0x39).contains(v)
                let isAllowedPunct = (v == 0x2D || v == 0x5F) // '-' or '_'
                if !(isLowerAlpha || isDigit || isAllowedPunct) {
                    return false
                }
            }
        }
        return true
    }

    /// Validates that a bundle identifier is eligible to match third-party `~/Library` entries:
    /// strict 3+ segment reverse-DNS structure and not an Apple or protected/CLI domain.
    public static func isValidMatchableBundleID(_ bundleID: String) -> Bool {
        let lower = bundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard isValidReverseDNSBundleID(lower) else { return false }
        if lower == "com.apple"
            || lower.hasPrefix("com.apple.")
            || lower == "group.com.apple"
            || lower.hasPrefix("group.com.apple.") {
            return false
        }
        if protectedOrCLIDomains.contains(where: { lower == $0 || lower.hasPrefix("\($0).") }) {
            return false
        }
        return true
    }

    private static func isProtectedEntryName(_ entryNameLower: String) -> Bool {
        if entryNameLower == "com.apple"
            || entryNameLower.hasPrefix("com.apple.")
            || entryNameLower == "group.com.apple"
            || entryNameLower.hasPrefix("group.com.apple.") {
            return true
        }
        for domain in protectedOrCLIDomains {
            if entryNameLower == domain
                || entryNameLower.hasPrefix("\(domain).")
                || entryNameLower == "group.\(domain)"
                || entryNameLower.hasPrefix("group.\(domain).")
                || entryNameLower.hasSuffix(".\(domain)")
                || entryNameLower.contains(".\(domain).") {
                return true
            }
        }
        return false
    }

    public func scanAppsAndOrphans(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        appRoots: [URL]? = nil,
        systemAppRoots: [URL]? = nil
    ) async -> (apps: [InstalledAppFootprint], orphans: [OrphanedLeftover]) {
        let fm = FileManager.default
        let home = homeDirectory

        let effectiveAppRoots = appRoots ?? [
            URL(fileURLWithPath: "/Applications"),
            home.appendingPathComponent("Applications")
        ]
        let effectiveSystemAppRoots = systemAppRoots ?? [
            URL(fileURLWithPath: "/System/Applications"),
            URL(fileURLWithPath: "/System/Library/CoreServices")
        ]

        var allInstalledBundleIDs: Set<String> = []
        var allInstalledNamesLower: Set<String> = []
        var bundleIDCounts: [String: Int] = [:]
        var appNameCounts: [String: Int] = [:]
        var indexedUserApps: [IndexedApp] = []
        var allIndexedApps: [IndexedApp] = []
        var seenResolvedAppPaths: Set<String> = []

        func buildIndexedApp(from appURL: URL) -> IndexedApp? {
            let resolvedPath = appURL.standardizedFileURL.resolvingSymlinksInPath().path
            guard seenResolvedAppPaths.insert(resolvedPath).inserted else { return nil }
            guard let meta = readAppMetadata(appURL: appURL) else { return nil }
            let bidLower = meta.bundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let nameLower = meta.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            var normalizedNames: Set<String> = []
            if !nameLower.isEmpty { normalizedNames.insert(nameLower) }
            if let cfName = meta.cfBundleName?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
               !cfName.isEmpty {
                normalizedNames.insert(cfName)
            }
            let fileBaseName = appURL.deletingPathExtension().lastPathComponent
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !fileBaseName.isEmpty { normalizedNames.insert(fileBaseName) }

            return IndexedApp(
                url: appURL,
                resolvedPath: resolvedPath,
                meta: meta,
                bundleIDLower: bidLower,
                appNameLower: nameLower,
                normalizedNames: normalizedNames
            )
        }

        // Pre-index all user/Applications apps before matching any ~/Library entries
        for dir in effectiveAppRoots {
            if let contents = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                for item in contents where item.pathExtension.lowercased() == "app" {
                    if let indexed = buildIndexedApp(from: item) {
                        indexedUserApps.append(indexed)
                        allIndexedApps.append(indexed)
                    }
                }
            }
        }

        // Pre-index all system apps
        for dir in effectiveSystemAppRoots {
            if let contents = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                for item in contents where item.pathExtension.lowercased() == "app" {
                    if let indexed = buildIndexedApp(from: item) {
                        allIndexedApps.append(indexed)
                    }
                }
            }
        }

        // Populate global identifier/name indices and collision frequency tables
        for indexed in allIndexedApps {
            if !indexed.bundleIDLower.isEmpty {
                bundleIDCounts[indexed.bundleIDLower, default: 0] += 1
                if Self.isValidReverseDNSBundleID(indexed.bundleIDLower) {
                    allInstalledBundleIDs.insert(indexed.bundleIDLower)
                }
            }
            for nm in indexed.normalizedNames {
                appNameCounts[nm, default: 0] += 1
                allInstalledNamesLower.insert(nm)
            }
        }

        // Index ~/Library directories once for fast matching
        let libRoot = home.appendingPathComponent("Library")
        let supportDir = libRoot.appendingPathComponent("Application Support")
        let containersDir = libRoot.appendingPathComponent("Containers")
        let groupContainersDir = libRoot.appendingPathComponent("Group Containers")
        let cachesDir = libRoot.appendingPathComponent("Caches")
        let logsDir = libRoot.appendingPathComponent("Logs")
        let httpStoragesDir = libRoot.appendingPathComponent("HTTPStorages")
        let webKitDir = libRoot.appendingPathComponent("WebKit")
        let preferencesDir = libRoot.appendingPathComponent("Preferences")
        let savedStateDir = libRoot.appendingPathComponent("Saved Application State")
        let launchAgentsDir = libRoot.appendingPathComponent("LaunchAgents")

        let supportEntries = listChildURLs(supportDir)
        let containerEntries = listChildURLs(containersDir)
        let groupContainerEntries = listChildURLs(groupContainersDir)
        let cacheEntries = listChildURLs(cachesDir)
        let logEntries = listChildURLs(logsDir)
        let httpStorageEntries = listChildURLs(httpStoragesDir)
        let webKitEntries = listChildURLs(webKitDir)
        let preferenceEntries = listChildURLs(preferencesDir)
        let savedStateEntries = listChildURLs(savedStateDir)
        let launchAgentEntries = listChildURLs(launchAgentsDir)

        var apps: [InstalledAppFootprint] = []

        for indexed in indexedUserApps {
            if Task.isCancelled { break }
            let appURL = indexed.url
            let meta = indexed.meta
            let bidLower = indexed.bundleIDLower
            let nameLower = indexed.appNameLower

            let bundleBytes = SafeRemediationService.allocatedSize(of: appURL)
            let arch = detectArchitecture(appURL: appURL, executableName: meta.executable)
            let isAppleSystemApp = appURL.path.hasPrefix("/System/")
                || indexed.resolvedPath.hasPrefix("/System/")
                || bidLower == "com.macmedic.app"
                || appURL.lastPathComponent.lowercased() == "mac medic.app"

            let canMatchBundleID = Self.isValidMatchableBundleID(bidLower)
                && (bundleIDCounts[bidLower, default: 0] <= 1)
            let canMatchAppName = !nameLower.isEmpty
                && (appNameCounts[nameLower, default: 0] <= 1)

            var supportBytes: UInt64 = 0
            var cacheBytes: UInt64 = 0
            var relatedPaths: [URL] = []
            var cachePaths: [URL] = []
            var associatedFiles: [AssociatedAppFile] = [
                AssociatedAppFile(url: appURL, kind: .appBundle, sizeBytes: bundleBytes)
            ]
            var seenPaths: Set<String> = [appURL.path]

            // 1. App Data & Containers (Application Support, Containers, Group Containers)
            for url in supportEntries + containerEntries {
                let entryName = url.lastPathComponent.lowercased()
                if matchesOwnedEntry(
                    entryName: entryName,
                    mode: .standard,
                    current: indexed,
                    canMatchBundleID: canMatchBundleID,
                    canMatchAppName: canMatchAppName,
                    allInstalledApps: allIndexedApps
                ), seenPaths.insert(url.path).inserted {
                    let sz = SafeRemediationService.allocatedSize(of: url)
                    supportBytes &+= sz
                    relatedPaths.append(url)
                    associatedFiles.append(AssociatedAppFile(url: url, kind: .supportData, sizeBytes: sz))
                }
            }
            for url in groupContainerEntries {
                let entryName = url.lastPathComponent.lowercased()
                if matchesOwnedEntry(
                    entryName: entryName,
                    mode: .groupContainer,
                    current: indexed,
                    canMatchBundleID: canMatchBundleID,
                    canMatchAppName: canMatchAppName,
                    allInstalledApps: allIndexedApps
                ), seenPaths.insert(url.path).inserted {
                    let sz = SafeRemediationService.allocatedSize(of: url)
                    supportBytes &+= sz
                    relatedPaths.append(url)
                    associatedFiles.append(AssociatedAppFile(url: url, kind: .supportData, sizeBytes: sz))
                }
            }

            // 2. Caches & Logs (Caches, Logs, HTTPStorages, WebKit)
            for url in cacheEntries + logEntries + httpStorageEntries + webKitEntries {
                let entryName = url.lastPathComponent.lowercased()
                if matchesOwnedEntry(
                    entryName: entryName,
                    mode: .standard,
                    current: indexed,
                    canMatchBundleID: canMatchBundleID,
                    canMatchAppName: canMatchAppName,
                    allInstalledApps: allIndexedApps
                ), seenPaths.insert(url.path).inserted {
                    let sz = SafeRemediationService.allocatedSize(of: url)
                    cacheBytes &+= sz
                    cachePaths.append(url)
                    associatedFiles.append(AssociatedAppFile(url: url, kind: .cachesAndLogs, sizeBytes: sz))
                }
            }

            // 3. Preferences & Saved State
            for url in preferenceEntries where url.pathExtension.lowercased() == "plist" {
                let entryName = url.deletingPathExtension().lastPathComponent.lowercased()
                if matchesOwnedEntry(
                    entryName: entryName,
                    mode: .strictBundleID,
                    current: indexed,
                    canMatchBundleID: canMatchBundleID,
                    canMatchAppName: false,
                    allInstalledApps: allIndexedApps
                ), seenPaths.insert(url.path).inserted {
                    let sz = SafeRemediationService.allocatedSize(of: url)
                    supportBytes &+= sz
                    relatedPaths.append(url)
                    associatedFiles.append(AssociatedAppFile(url: url, kind: .preferencesAndState, sizeBytes: sz))
                }
            }
            for url in savedStateEntries {
                let entryName = url.lastPathComponent.lowercased()
                if matchesOwnedEntry(
                    entryName: entryName,
                    mode: .standard,
                    current: indexed,
                    canMatchBundleID: canMatchBundleID,
                    canMatchAppName: canMatchAppName,
                    allInstalledApps: allIndexedApps
                ), seenPaths.insert(url.path).inserted {
                    let sz = SafeRemediationService.allocatedSize(of: url)
                    supportBytes &+= sz
                    relatedPaths.append(url)
                    associatedFiles.append(AssociatedAppFile(url: url, kind: .preferencesAndState, sizeBytes: sz))
                }
            }

            // 4. Login & Background Helpers (LaunchAgents)
            for url in launchAgentEntries where url.pathExtension.lowercased() == "plist" {
                let entryName = url.deletingPathExtension().lastPathComponent.lowercased()
                if matchesOwnedEntry(
                    entryName: entryName,
                    mode: .strictBundleID,
                    current: indexed,
                    canMatchBundleID: canMatchBundleID,
                    canMatchAppName: false,
                    allInstalledApps: allIndexedApps
                ), seenPaths.insert(url.path).inserted {
                    let sz = SafeRemediationService.allocatedSize(of: url)
                    supportBytes &+= sz
                    relatedPaths.append(url)
                    associatedFiles.append(AssociatedAppFile(url: url, kind: .launchHelpers, sizeBytes: sz))
                }
            }

            let resVals = try? appURL.resourceValues(forKeys: [.contentAccessDateKey, .contentModificationDateKey])
            let modDate = resVals?.contentModificationDate
            let lastOpenedDate = resVals?.contentAccessDate ?? modDate

            apps.append(InstalledAppFootprint(
                name: meta.name,
                bundleURL: appURL,
                bundleIdentifier: meta.bundleID,
                version: meta.version,
                architecture: arch,
                appBundleBytes: bundleBytes,
                supportAndContainerBytes: supportBytes,
                cacheBytes: cacheBytes,
                relatedPaths: relatedPaths,
                cachePaths: cachePaths,
                lastModified: modDate,
                associatedFiles: associatedFiles,
                lastOpenedDate: lastOpenedDate,
                isAppleSystemApp: isAppleSystemApp
            ))
        }

        // Detect Orphaned Leftovers from uninstalled apps
        let scanBuckets: [(kind: String, urls: [URL])] = [
            ("Application Support", supportEntries),
            ("Caches", cacheEntries),
            ("Containers", containerEntries),
            ("Saved State", savedStateEntries)
        ]

        var orphans: [OrphanedLeftover] = []
        for bucket in scanBuckets {
            for url in bucket.urls {
                if Task.isCancelled { break }
                let rawName = url.lastPathComponent
                let cleaned = rawName.replacingOccurrences(of: ".savedState", with: "")
                let lower = cleaned.lowercased()

                // Only flag reverse-DNS bundle-style leftovers (e.g. com.vendor.oldapp) to avoid false positives
                let dotCount = lower.filter { $0 == "." }.count
                guard dotCount >= 2 else { continue }
                if lower.hasPrefix("com.apple.") || lower.hasPrefix("group.com.apple.") { continue }
                if Self.protectedOrCLIDomains.contains(where: { lower.hasPrefix($0) }) { continue }

                let isMatched = allInstalledBundleIDs.contains { bid in
                    lower == bid || lower.hasPrefix(bid + ".") || bid.hasPrefix(lower + ".")
                }
                if isMatched { continue }

                // Also skip if last segment matches an installed app name
                if let lastSeg = lower.split(separator: ".").last.map(String.init),
                   allInstalledNamesLower.contains(lastSeg) {
                    continue
                }

                let size = SafeRemediationService.allocatedSize(of: url)
                guard size >= 1_000_000 else { continue }
                let modDate = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                orphans.append(OrphanedLeftover(
                    domainName: cleaned,
                    locationKind: bucket.kind,
                    url: url,
                    sizeBytes: size,
                    lastModified: modDate
                ))
            }
        }

        return (
            apps.sorted { $0.totalBytes > $1.totalBytes },
            orphans.sorted { $0.sizeBytes > $1.sizeBytes }
        )
    }

    private func listChildURLs(_ directory: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []
    }

    private func matchesOwnedEntry(
        entryName: String,
        mode: MatchMode,
        current: IndexedApp,
        canMatchBundleID: Bool,
        canMatchAppName: Bool,
        allInstalledApps: [IndexedApp]
    ) -> Bool {
        guard let myScore = matchScore(
            entryName: entryName,
            mode: mode,
            bundleIDLower: current.bundleIDLower,
            appNameLower: current.appNameLower,
            allowBundleID: canMatchBundleID,
            allowAppName: canMatchAppName,
            requireMatchableBundleID: true
        ) else {
            return false
        }

        // Exclude any entry claimed equally or more specifically by another installed app
        for other in allInstalledApps where other.resolvedPath != current.resolvedPath {
            if let otherScore = bestOwnershipScore(
                entryName: entryName,
                mode: mode,
                app: other
            ), otherScore >= myScore {
                return false
            }
        }
        return true
    }

    private func bestOwnershipScore(
        entryName: String,
        mode: MatchMode,
        app: IndexedApp
    ) -> MatchScore? {
        var best = matchScore(
            entryName: entryName,
            mode: mode,
            bundleIDLower: app.bundleIDLower,
            appNameLower: app.appNameLower,
            allowBundleID: true,
            allowAppName: true,
            requireMatchableBundleID: false
        )
        for altName in app.normalizedNames where altName != app.appNameLower {
            if let altScore = matchScore(
                entryName: entryName,
                mode: mode,
                bundleIDLower: "",
                appNameLower: altName,
                allowBundleID: false,
                allowAppName: true,
                requireMatchableBundleID: false
            ) {
                if best == nil || altScore > best! {
                    best = altScore
                }
            }
        }
        return best
    }

    private func matchScore(
        entryName: String,
        mode: MatchMode,
        bundleIDLower: String,
        appNameLower: String,
        allowBundleID: Bool,
        allowAppName: Bool,
        requireMatchableBundleID: Bool
    ) -> MatchScore? {
        if requireMatchableBundleID && Self.isProtectedEntryName(entryName) {
            return nil
        }

        if allowBundleID {
            let validBID = requireMatchableBundleID
                ? Self.isValidMatchableBundleID(bundleIDLower)
                : Self.isValidReverseDNSBundleID(bundleIDLower)
            if validBID {
                switch mode {
                case .standard:
                    if entryName == bundleIDLower || entryName == "\(bundleIDLower).savedstate" {
                        return MatchScore(kind: .bundleIDExact, matchedLength: bundleIDLower.count)
                    }
                    if entryName.hasPrefix("\(bundleIDLower).") {
                        return MatchScore(kind: .bundleIDPrefix, matchedLength: bundleIDLower.count)
                    }
                case .strictBundleID:
                    if entryName == bundleIDLower {
                        return MatchScore(kind: .bundleIDExact, matchedLength: bundleIDLower.count)
                    }
                    if entryName.hasPrefix("\(bundleIDLower).") {
                        return MatchScore(kind: .bundleIDPrefix, matchedLength: bundleIDLower.count)
                    }
                case .groupContainer:
                    if entryName == bundleIDLower
                        || entryName == "group.\(bundleIDLower)"
                        || entryName.hasSuffix(".\(bundleIDLower)") {
                        return MatchScore(kind: .bundleIDExact, matchedLength: bundleIDLower.count)
                    }
                    if entryName.contains(".\(bundleIDLower).") {
                        return MatchScore(kind: .bundleIDPrefix, matchedLength: bundleIDLower.count)
                    }
                }
            }
        }

        if allowAppName {
            switch mode {
            case .standard:
                if appNameLower.count >= 4
                    && !Self.isValidReverseDNSBundleID(entryName)
                    && entryName == appNameLower {
                    return MatchScore(kind: .appName, matchedLength: appNameLower.count)
                }
            case .strictBundleID:
                break
            case .groupContainer:
                if appNameLower.count >= 5
                    && !Self.isValidReverseDNSBundleID(entryName)
                    && (entryName == appNameLower || entryName.hasSuffix(".\(appNameLower)")) {
                    return MatchScore(kind: .appName, matchedLength: appNameLower.count)
                }
            }
        }

        return nil
    }

    private func matchesApp(entryName: String, bundleIDLower: String, appNameLower: String) -> Bool {
        matchScore(
            entryName: entryName,
            mode: .standard,
            bundleIDLower: bundleIDLower,
            appNameLower: appNameLower,
            allowBundleID: true,
            allowAppName: true,
            requireMatchableBundleID: true
        ) != nil
    }

    private func matchesBundleIDStrict(entryName: String, bundleIDLower: String) -> Bool {
        matchScore(
            entryName: entryName,
            mode: .strictBundleID,
            bundleIDLower: bundleIDLower,
            appNameLower: "",
            allowBundleID: true,
            allowAppName: false,
            requireMatchableBundleID: true
        ) != nil
    }

    private func matchesGroupContainer(entryName: String, bundleIDLower: String, appNameLower: String) -> Bool {
        matchScore(
            entryName: entryName,
            mode: .groupContainer,
            bundleIDLower: bundleIDLower,
            appNameLower: appNameLower,
            allowBundleID: true,
            allowAppName: true,
            requireMatchableBundleID: true
        ) != nil
    }

    private func readAppMetadata(appURL: URL) -> AppMetadata? {
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            let fallbackName = appURL.deletingPathExtension().lastPathComponent
            return AppMetadata(name: fallbackName, cfBundleName: nil, bundleID: "", version: "—", executable: nil)
        }
        let cfDisplayName = (dict["CFBundleDisplayName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cfBundleName = (dict["CFBundleName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let name: String
        if let cfDisplayName, !cfDisplayName.isEmpty {
            name = cfDisplayName
        } else if let cfBundleName, !cfBundleName.isEmpty {
            name = cfBundleName
        } else {
            name = appURL.deletingPathExtension().lastPathComponent
        }
        let bundleID = ((dict["CFBundleIdentifier"] as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let version = (dict["CFBundleShortVersionString"] as? String)
            ?? (dict["CFBundleVersion"] as? String)
            ?? "—"
        let executable = dict["CFBundleExecutable"] as? String
        return AppMetadata(
            name: name,
            cfBundleName: cfBundleName,
            bundleID: bundleID,
            version: version,
            executable: executable
        )
    }

    public func detectArchitecture(appURL: URL, executableName: String?) -> AppArchitecture {
        guard let executableName, !executableName.isEmpty else { return .unknown }
        let binURL = appURL.appendingPathComponent("Contents/MacOS/\(executableName)")
        guard let fh = try? FileHandle(forReadingFrom: binURL) else { return .unknown }
        defer { try? fh.close() }
        guard let data = try? fh.read(upToCount: 128), data.count >= 12 else { return .unknown }

        let magic = readUInt32BE(data, offset: 0)
        // Fat / Universal binary magic (0xCAFEBABE or 0xCAFEBABF)
        if magic == 0xCAFEBABE || magic == 0xCAFEBABF {
            let nfat = Int(readUInt32BE(data, offset: 4))
            var hasArm64 = false
            var hasX86 = false
            let stride = (magic == 0xCAFEBABF) ? 32 : 20
            for i in 0..<min(nfat, 4) {
                let off = 8 + i * stride
                guard off + 4 <= data.count else { break }
                let cpuType = readUInt32BE(data, offset: off)
                if cpuType == 0x0100000C { hasArm64 = true }
                if cpuType == 0x01000007 { hasX86 = true }
            }
            if hasArm64 && hasX86 { return .universal }
            if hasArm64 { return .appleSilicon }
            if hasX86 { return .intelRosetta }
            return .universal
        }

        // Little-endian 64-bit Mach-O (0xCFFAEDFE as BE bytes == 0xFEEDFACF LE)
        if magic == 0xCFFAEDFE {
            let cpuType = readUInt32LE(data, offset: 4)
            if cpuType == 0x0100000C { return .appleSilicon }
            if cpuType == 0x01000007 { return .intelRosetta }
        }
        return .unknown
    }

    private func readUInt32BE(_ data: Data, offset: Int) -> UInt32 {
        (UInt32(data[offset]) << 24)
        | (UInt32(data[offset + 1]) << 16)
        | (UInt32(data[offset + 2]) << 8)
        | UInt32(data[offset + 3])
    }

    private func readUInt32LE(_ data: Data, offset: Int) -> UInt32 {
        UInt32(data[offset])
        | (UInt32(data[offset + 1]) << 8)
        | (UInt32(data[offset + 2]) << 16)
        | (UInt32(data[offset + 3]) << 24)
    }
}
