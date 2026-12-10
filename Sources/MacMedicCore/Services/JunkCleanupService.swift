import Foundation

public final class JunkCleanupService {
    public init() {}

    public func scanSafeCleanupGroups() async -> [CleanupGroup] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        var groups: [CleanupGroup] = []

        // 1. Old Disk Images & Installers in ~/Downloads
        let downloadsURL = home.appendingPathComponent("Downloads")
        var installerItems: [CleanupItem] = []
        let installerExts: Set<String> = ["dmg", "pkg", "mpkg", "iso", "xip"]
        if let contents = try? fm.contentsOfDirectory(
            at: downloadsURL,
            includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) {
            for url in contents where installerExts.contains(url.pathExtension.lowercased()) {
                let sz = SafeRemediationService.allocatedSize(of: url)
                if sz >= 1_000_000 {
                    installerItems.append(CleanupItem(
                        url: url,
                        name: url.lastPathComponent,
                        subtitle: "~/Downloads",
                        sizeBytes: sz,
                        isSelected: true
                    ))
                }
            }
        }
        installerItems.sort { $0.sizeBytes > $1.sizeBytes }
        groups.append(CleanupGroup(
            kind: .oldInstallers,
            title: "Old App Installers & Disk Images",
            safetyNote: "Downloaded .dmg and .pkg installers you likely already finished installing",
            items: installerItems
        ))

        // 2. Developer & Package Manager Caches
        let devPaths: [(name: String, relPath: String)] = [
            ("Xcode DerivedData", "Library/Developer/Xcode/DerivedData"),
            ("Xcode Device Support", "Library/Developer/Xcode/iOS DeviceSupport"),
            ("Homebrew Download Cache", "Library/Caches/Homebrew"),
            ("npm Cache", ".npm/_cacache"),
            ("Yarn Cache", "Library/Caches/Yarn"),
            ("pnpm Cache", "Library/Caches/pnpm"),
            ("pip Package Cache", "Library/Caches/pip"),
            ("CocoaPods Cache", "Library/Caches/CocoaPods"),
            ("Cargo Registry Cache", ".cargo/registry/cache"),
            ("Gradle Build Cache", ".gradle/caches")
        ]
        var devItems: [CleanupItem] = []
        for entry in devPaths {
            let url = home.appendingPathComponent(entry.relPath)
            guard fm.fileExists(atPath: url.path) else { continue }
            let sz = SafeRemediationService.allocatedSize(of: url)
            if sz >= 2_000_000 {
                devItems.append(CleanupItem(
                    url: url,
                    name: entry.name,
                    subtitle: "~/\(entry.relPath)",
                    sizeBytes: sz,
                    isSelected: true
                ))
            }
        }
        devItems.sort { $0.sizeBytes > $1.sizeBytes }
        groups.append(CleanupGroup(
            kind: .developerCaches,
            title: "Developer & Build Caches",
            safetyNote: "Safe to clear · Rebuilds automatically on your next build or package install",
            items: devItems
        ))

        // 3. Third-Party Application & Browser Caches
        let cachesURL = home.appendingPathComponent("Library/Caches")
        let protectedCaches: Set<String> = ["cloudkit", "familycircle", "geoservices", "passkit", "homebrew", "pip", "yarn", "pnpm", "cocoapods"]
        var appCacheItems: [CleanupItem] = []
        if let contents = try? fm.contentsOfDirectory(at: cachesURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for url in contents {
                let nameLower = url.lastPathComponent.lowercased()
                if nameLower.hasPrefix("com.apple.") || protectedCaches.contains(nameLower) { continue }
                let sz = SafeRemediationService.allocatedSize(of: url)
                if sz >= 5_000_000 {
                    appCacheItems.append(CleanupItem(
                        url: url,
                        name: url.lastPathComponent,
                        subtitle: "~/Library/Caches",
                        sizeBytes: sz,
                        isSelected: false
                    ))
                }
            }
        }
        appCacheItems.sort { $0.sizeBytes > $1.sizeBytes }
        groups.append(CleanupGroup(
            kind: .appCaches,
            title: "App & Browser Caches",
            safetyNote: "Safe to clear · Temporary files only — passwords, cookies, and bookmarks stay intact",
            items: Array(appCacheItems.prefix(40))
        ))

        // 4. Logs & Diagnostic Crash Reports
        let logRoots = [
            home.appendingPathComponent("Library/Logs"),
            home.appendingPathComponent("Library/Application Support/CrashReporter")
        ]
        var logItems: [CleanupItem] = []
        for root in logRoots {
            if let contents = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                for url in contents {
                    let sz = SafeRemediationService.allocatedSize(of: url)
                    if sz >= 1_000_000 {
                        logItems.append(CleanupItem(
                            url: url,
                            name: url.lastPathComponent,
                            subtitle: root.lastPathComponent == "Logs" ? "~/Library/Logs" : "CrashReporter",
                            sizeBytes: sz,
                            isSelected: true
                        ))
                    }
                }
            }
        }
        logItems.sort { $0.sizeBytes > $1.sizeBytes }
        groups.append(CleanupGroup(
            kind: .logsAndCrashReports,
            title: "Logs & Crash Reports",
            safetyNote: "Safe to clear · Old diagnostic reports no longer needed by macOS",
            items: Array(logItems.prefix(30))
        ))

        // 5. Trash Bin Audit (informational)
        let trashURL = home.appendingPathComponent(".Trash")
        let trashBytes = fm.fileExists(atPath: trashURL.path) ? SafeRemediationService.allocatedSize(of: trashURL) : 0
        let trashItems: [CleanupItem] = trashBytes > 0 ? [
            CleanupItem(
                url: trashURL,
                name: "macOS Trash Bin",
                subtitle: "Open Trash in Finder to review and empty permanently",
                sizeBytes: trashBytes,
                isSelected: false
            )
        ] : []
        groups.append(CleanupGroup(
            kind: .trashBin,
            title: "Items Waiting in Trash",
            safetyNote: "Already trashed · Empty Trash in Finder to reclaim immediately",
            isActionableTrash: false,
            items: trashItems
        ))

        return groups
    }
}
