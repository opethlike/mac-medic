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

    public static func isSafeToTrash(_ url: URL, homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let rawStd = url.standardizedFileURL
        let std = rawStd.resolvingSymlinksInPath()
        let rawPath = rawStd.path
        let path = std.path
        let homePath = homeDirectory.standardizedFileURL.resolvingSymlinksInPath().path

        // Never uninstall Mac Medic itself
        let rawLower = rawPath.lowercased()
        let pathLower = path.lowercased()
        if rawStd.lastPathComponent.lowercased() == "mac medic.app"
            || std.lastPathComponent.lowercased() == "mac medic.app"
            || rawLower.hasSuffix("/mac medic.app")
            || pathLower.hasSuffix("/mac medic.app")
            || rawLower.contains("/mac medic.app/")
            || pathLower.contains("/mac medic.app/") {
            return false
        }

        let forbiddenExact: Set<String> = [
            "/",
            "/System",
            "/Library",
            "/Applications",
            "/Applications/Utilities",
            "/Users",
            "/usr",
            "/bin",
            "/sbin",
            "/etc",
            "/private",
            "/private/etc",
            "/private/var",
            "/var",
            homePath,
            "\(homePath)/Applications",
            "\(homePath)/Desktop",
            "\(homePath)/Documents",
            "\(homePath)/Downloads",
            "\(homePath)/Pictures",
            "\(homePath)/Music",
            "\(homePath)/Movies",
            "\(homePath)/Public",
            "\(homePath)/Library",
            "\(homePath)/Library/Caches",
            "\(homePath)/Library/Application Support",
            "\(homePath)/Library/Containers",
            "\(homePath)/Library/Group Containers",
            "\(homePath)/Library/HTTPStorages",
            "\(homePath)/Library/WebKit",
            "\(homePath)/Library/Preferences",
            "\(homePath)/Library/Saved Application State",
            "\(homePath)/Library/Logs",
            "\(homePath)/Library/LaunchAgents",
            "\(homePath)/Library/Keychains",
            "\(homePath)/Library/Mail",
            "\(homePath)/Library/Messages",
            "\(homePath)/Library/Safari",
            "\(homePath)/.ssh",
            "\(homePath)/.gnupg"
        ]

        if forbiddenExact.contains(path) || forbiddenExact.contains(rawPath) {
            return false
        }

        let forbiddenPrefixes = [
            "/System/",
            "/Applications/Utilities/",
            "/usr/",
            "/bin/",
            "/sbin/",
            "/private/etc/",
            "/etc/",
            "\(homePath)/Library/Keychains/",
            "\(homePath)/Library/Mail/",
            "\(homePath)/Library/Messages/",
            "\(homePath)/Library/Safari/",
            "\(homePath)/.ssh/",
            "\(homePath)/.gnupg/"
        ]
        for prefix in forbiddenPrefixes {
            if path.hasPrefix(prefix) || rawPath.hasPrefix(prefix) {
                return false
            }
        }

        // Never trash critical com.apple.* files inside ~/Library
        if path.hasPrefix("\(homePath)/Library/") {
            let lastName = std.lastPathComponent.lowercased()
            if lastName.hasPrefix("com.apple.")
                || lastName.hasPrefix("group.com.apple.")
                || lastName == "cloudkit"
                || lastName == "keychains" {
                return false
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
