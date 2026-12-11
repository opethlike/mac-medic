import Foundation
import AppKit

public struct TrashOperationResult: Equatable {
    public var trashedCount: Int
    public var reclaimedBytes: UInt64
    public var skippedPaths: [String]
    public var errors: [String]

    public init(trashedCount: Int = 0, reclaimedBytes: UInt64 = 0, skippedPaths: [String] = [], errors: [String] = []) {
        self.trashedCount = trashedCount
        self.reclaimedBytes = reclaimedBytes
        self.skippedPaths = skippedPaths
        self.errors = errors
    }
}

public final class SafeRemediationService {
    public init() {}

    private static func canonicalPath(for url: URL) -> String {
        var normalized = url.path.precomposedStringWithCanonicalMapping.lowercased()
        while normalized.count > 1 && normalized.hasSuffix("/") {
            normalized.removeLast()
        }
        return normalized
    }

    public static func isSafeToTrash(
        _ url: URL,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        appBundleURL: URL = Bundle.main.bundleURL
    ) -> Bool {
        let rawStd = url.standardizedFileURL
        let resolvedStd = rawStd.resolvingSymlinksInPath()
        let rawPath = canonicalPath(for: rawStd)
        let resolvedPath = canonicalPath(for: resolvedStd)
        let candidatePaths = rawPath == resolvedPath ? [rawPath] : [rawPath, resolvedPath]

        let rawHome = homeDirectory.standardizedFileURL
        let resolvedHome = rawHome.resolvingSymlinksInPath()
        let rawHomePath = canonicalPath(for: rawHome)
        let resolvedHomePath = canonicalPath(for: resolvedHome)
        let homePaths = rawHomePath == resolvedHomePath ? [rawHomePath] : [rawHomePath, resolvedHomePath]

        // Never uninstall the running application bundle or Mac Medic itself
        let rawBundle = appBundleURL.standardizedFileURL
        let resolvedBundle = rawBundle.resolvingSymlinksInPath()
        let rawBundlePath = canonicalPath(for: rawBundle)
        let resolvedBundlePath = canonicalPath(for: resolvedBundle)
        let bundlePaths = rawBundlePath == resolvedBundlePath ? [rawBundlePath] : [rawBundlePath, resolvedBundlePath]

        for bundlePath in bundlePaths where !bundlePath.isEmpty && bundlePath != "/" {
            let bundlePrefix = "\(bundlePath)/"
            for candidatePath in candidatePaths {
                if candidatePath == bundlePath || candidatePath.hasPrefix(bundlePrefix) {
                    return false
                }
            }
        }

        for candidatePath in candidatePaths {
            if candidatePath.split(separator: "/").contains("mac medic.app") {
                return false
            }
        }

        var forbiddenExact: Set<String> = [
            "/",
            "/system",
            "/library",
            "/applications",
            "/applications/utilities",
            "/users",
            "/usr",
            "/bin",
            "/sbin",
            "/etc",
            "/private",
            "/private/etc",
            "/private/var",
            "/var"
        ]

        var forbiddenPrefixes: [String] = [
            "/system/",
            "/applications/utilities/",
            "/usr/",
            "/bin/",
            "/sbin/",
            "/private/etc/",
            "/etc/"
        ]

        for homePath in homePaths {
            let homePrefix = homePath == "/" ? "" : homePath
            forbiddenExact.formUnion([
                homePath,
                "\(homePrefix)/applications",
                "\(homePrefix)/desktop",
                "\(homePrefix)/documents",
                "\(homePrefix)/downloads",
                "\(homePrefix)/pictures",
                "\(homePrefix)/music",
                "\(homePrefix)/movies",
                "\(homePrefix)/public",
                "\(homePrefix)/library",
                "\(homePrefix)/library/caches",
                "\(homePrefix)/library/application support",
                "\(homePrefix)/library/containers",
                "\(homePrefix)/library/group containers",
                "\(homePrefix)/library/httpstorages",
                "\(homePrefix)/library/webkit",
                "\(homePrefix)/library/preferences",
                "\(homePrefix)/library/saved application state",
                "\(homePrefix)/library/logs",
                "\(homePrefix)/library/launchagents",
                "\(homePrefix)/library/keychains",
                "\(homePrefix)/library/mail",
                "\(homePrefix)/library/messages",
                "\(homePrefix)/library/safari",
                "\(homePrefix)/.ssh",
                "\(homePrefix)/.gnupg"
            ])

            forbiddenPrefixes.append(contentsOf: [
                "\(homePrefix)/library/keychains/",
                "\(homePrefix)/library/mail/",
                "\(homePrefix)/library/messages/",
                "\(homePrefix)/library/safari/",
                "\(homePrefix)/.ssh/",
                "\(homePrefix)/.gnupg/"
            ])
        }

        for candidatePath in candidatePaths {
            if forbiddenExact.contains(candidatePath) {
                return false
            }
            for prefix in forbiddenPrefixes where candidatePath.hasPrefix(prefix) {
                return false
            }
        }

        // Never trash critical Apple / CloudKit / Keychains trees or descendants inside ~/Library
        for homePath in homePaths {
            let homePrefix = homePath == "/" ? "" : homePath
            let libraryPrefix = "\(homePrefix)/library/"
            for candidatePath in candidatePaths where candidatePath.hasPrefix(libraryPrefix) {
                let relativePath = candidatePath.dropFirst(libraryPrefix.count)
                for component in relativePath.split(separator: "/") {
                    if component.hasPrefix("com.apple.")
                        || component.hasPrefix("group.com.apple.")
                        || component == "cloudkit"
                        || component == "keychains" {
                        return false
                    }
                }
            }
        }

        return true
    }

    public func moveItemsToTrash(_ urls: [URL], estimatedSizes: [URL: UInt64] = [:]) -> TrashOperationResult {
        var result = TrashOperationResult()
        let fm = FileManager.default

        for url in urls {
            guard Self.isSafeToTrash(url) else {
                result.skippedPaths.append(url.path)
                continue
            }
            guard fm.fileExists(atPath: url.path) else {
                continue
            }

            let size = estimatedSizes[url] ?? Self.allocatedSize(of: url)
            do {
                try fm.trashItem(at: url, resultingItemURL: nil)
                result.trashedCount += 1
                result.reclaimedBytes &+= size
            } catch {
                result.errors.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        return result
    }

    public func revealInFinder(_ urls: [URL]) {
        let valid = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !valid.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(valid)
    }

    public static func allocatedSize(of url: URL) -> UInt64 {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        if let vals = try? url.resourceValues(forKeys: keys) {
            if vals.isSymbolicLink == true { return 0 }
            if vals.isRegularFile == true {
                return UInt64(vals.totalFileAllocatedSize ?? vals.fileAllocatedSize ?? 0)
            }
        }

        var total: UInt64 = 0
        if let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: []) {
            for case let fileURL as URL in enumerator {
                if let vals = try? fileURL.resourceValues(forKeys: keys) {
                    if vals.isSymbolicLink == true { continue }
                    if vals.isRegularFile == true {
                        total &+= UInt64(vals.totalFileAllocatedSize ?? vals.fileAllocatedSize ?? 0)
                    }
                }
            }
        }
        return total
    }
}
