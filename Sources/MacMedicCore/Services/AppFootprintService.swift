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

    public init() {}

    public func scanAppsAndOrphans() async -> (apps: [InstalledAppFootprint], orphans: [OrphanedLeftover]) {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        let appRoots = [
            URL(fileURLWithPath: "/Applications"),
            home.appendingPathComponent("Applications")
        ]
        let systemAppRoots = [
            URL(fileURLWithPath: "/System/Applications"),
            URL(fileURLWithPath: "/System/Library/CoreServices")
        ]

        var allInstalledBundleIDs: Set<String> = []
        var allInstalledNamesLower: Set<String> = []
        var discoveredAppURLs: [URL] = []

        for dir in appRoots {
            if let contents = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                for item in contents where item.pathExtension.lowercased() == "app" {
                    discoveredAppURLs.append(item)
                }
            }
        }

        for dir in systemAppRoots {
            if let contents = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                for item in contents where item.pathExtension.lowercased() == "app" {
                    if let meta = readAppMetadata(appURL: item) {
                        let bid = meta.bundleID.lowercased()
                        let nm = meta.name.lowercased()
                        if !bid.isEmpty { allInstalledBundleIDs.insert(bid) }
                        if !nm.isEmpty { allInstalledNamesLower.insert(nm) }
                    }
                }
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

        for appURL in discoveredAppURLs {
            if Task.isCancelled { break }
            guard let meta = readAppMetadata(appURL: appURL) else { continue }
            let bidLower = meta.bundleID.lowercased()
            let nameLower = meta.name.lowercased()
            if !bidLower.isEmpty { allInstalledBundleIDs.insert(bidLower) }
            if !nameLower.isEmpty { allInstalledNamesLower.insert(nameLower) }

            let bundleBytes = SafeRemediationService.allocatedSize(of: appURL)
            let arch = detectArchitecture(appURL: appURL, executableName: meta.executable)
            let resolvedPath = appURL.standardizedFileURL.resolvingSymlinksInPath().path
            let isAppleSystemApp = appURL.path.hasPrefix("/System/")
                || resolvedPath.hasPrefix("/System/")
                || bidLower == "com.macmedic.app"
                || appURL.lastPathComponent.lowercased() == "mac medic.app"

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
                if matchesApp(entryName: entryName, bundleIDLower: bidLower, appNameLower: nameLower),
                   seenPaths.insert(url.path).inserted {
                    let sz = SafeRemediationService.allocatedSize(of: url)
                    supportBytes &+= sz
                    relatedPaths.append(url)
                    associatedFiles.append(AssociatedAppFile(url: url, kind: .supportData, sizeBytes: sz))
                }
            }
            for url in groupContainerEntries {
                let entryName = url.lastPathComponent.lowercased()
                if matchesGroupContainer(entryName: entryName, bundleIDLower: bidLower, appNameLower: nameLower),
                   seenPaths.insert(url.path).inserted {
                    let sz = SafeRemediationService.allocatedSize(of: url)
                    supportBytes &+= sz
                    relatedPaths.append(url)
                    associatedFiles.append(AssociatedAppFile(url: url, kind: .supportData, sizeBytes: sz))
                }
            }

            // 2. Caches & Logs (Caches, Logs, HTTPStorages, WebKit)
            for url in cacheEntries + logEntries + httpStorageEntries + webKitEntries {
                let entryName = url.lastPathComponent.lowercased()
                if matchesApp(entryName: entryName, bundleIDLower: bidLower, appNameLower: nameLower),
                   seenPaths.insert(url.path).inserted {
                    let sz = SafeRemediationService.allocatedSize(of: url)
                    cacheBytes &+= sz
                    cachePaths.append(url)
                    associatedFiles.append(AssociatedAppFile(url: url, kind: .cachesAndLogs, sizeBytes: sz))
                }
            }

            // 3. Preferences & Saved State
            for url in preferenceEntries where url.pathExtension.lowercased() == "plist" {
                let entryName = url.deletingPathExtension().lastPathComponent.lowercased()
                if matchesBundleIDStrict(entryName: entryName, bundleIDLower: bidLower),
                   seenPaths.insert(url.path).inserted {
                    let sz = SafeRemediationService.allocatedSize(of: url)
                    supportBytes &+= sz
                    relatedPaths.append(url)
                    associatedFiles.append(AssociatedAppFile(url: url, kind: .preferencesAndState, sizeBytes: sz))
                }
            }
            for url in savedStateEntries {
                let entryName = url.lastPathComponent.lowercased()
                if matchesApp(entryName: entryName, bundleIDLower: bidLower, appNameLower: nameLower),
                   seenPaths.insert(url.path).inserted {
                    let sz = SafeRemediationService.allocatedSize(of: url)
                    supportBytes &+= sz
                    relatedPaths.append(url)
                    associatedFiles.append(AssociatedAppFile(url: url, kind: .preferencesAndState, sizeBytes: sz))
                }
            }

            // 4. Login & Background Helpers (LaunchAgents)
            for url in launchAgentEntries where url.pathExtension.lowercased() == "plist" {
                let entryName = url.deletingPathExtension().lastPathComponent.lowercased()
                if matchesBundleIDStrict(entryName: entryName, bundleIDLower: bidLower),
                   seenPaths.insert(url.path).inserted {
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

    private func matchesApp(entryName: String, bundleIDLower: String, appNameLower: String) -> Bool {
        if !bundleIDLower.isEmpty {
            if entryName == bundleIDLower || entryName == "\(bundleIDLower).savedstate" || entryName.hasPrefix("\(bundleIDLower).") {
                return true
            }
        }
        if appNameLower.count >= 4 && entryName == appNameLower {
            return true
        }
        return false
    }

    private func matchesBundleIDStrict(entryName: String, bundleIDLower: String) -> Bool {
        guard !bundleIDLower.isEmpty else { return false }
        if entryName.hasPrefix("com.apple.") && !bundleIDLower.hasPrefix("com.apple.") {
            return false
        }
        return entryName == bundleIDLower || entryName.hasPrefix("\(bundleIDLower).")
    }

    private func matchesGroupContainer(entryName: String, bundleIDLower: String, appNameLower: String) -> Bool {
        if entryName.hasPrefix("group.com.apple.") && !bundleIDLower.hasPrefix("com.apple.") {
            return false
        }
        if !bundleIDLower.isEmpty {
            if entryName == bundleIDLower
                || entryName == "group.\(bundleIDLower)"
                || entryName.hasSuffix(".\(bundleIDLower)")
                || entryName.contains(".\(bundleIDLower).") {
                return true
            }
        }
        if appNameLower.count >= 5 && (entryName == appNameLower || entryName.hasSuffix(".\(appNameLower)")) {
            return true
        }
        return false
    }

    private func readAppMetadata(appURL: URL) -> (name: String, bundleID: String, version: String, executable: String?)? {
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            let fallbackName = appURL.deletingPathExtension().lastPathComponent
            return (fallbackName, "", "—", nil)
        }
        let name = (dict["CFBundleDisplayName"] as? String)
            ?? (dict["CFBundleName"] as? String)
            ?? appURL.deletingPathExtension().lastPathComponent
        let bundleID = (dict["CFBundleIdentifier"] as? String) ?? ""
        let version = (dict["CFBundleShortVersionString"] as? String)
            ?? (dict["CFBundleVersion"] as? String)
            ?? "—"
        let executable = dict["CFBundleExecutable"] as? String
        return (name, bundleID, version, executable)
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
