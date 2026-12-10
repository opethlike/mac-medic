import Foundation

public final class StorageScannerService {
    private final class MutableNode {
        let url: URL
        let name: String
        let isDirectory: Bool
        let isPackage: Bool
        let category: FileCategory
        var sizeBytes: UInt64 = 0
        var fileCount: Int = 0
        var lastModified: Date?
        var lastAccessed: Date?
        var childrenByName: [String: MutableNode] = [:]

        init(
            url: URL,
            name: String,
            isDirectory: Bool,
            isPackage: Bool,
            category: FileCategory,
            lastModified: Date? = nil,
            lastAccessed: Date? = nil
        ) {
            self.url = url
            self.name = name
            self.isDirectory = isDirectory
            self.isPackage = isPackage
            self.category = category
            self.lastModified = lastModified
            self.lastAccessed = lastAccessed
        }

        func freeze(maxChildrenPerNode: Int = 120) -> StorageNode {
            let frozenChildren = childrenByName.values
                .map { $0.freeze(maxChildrenPerNode: maxChildrenPerNode) }
                .filter { $0.sizeBytes > 0 }
                .sorted { $0.sizeBytes > $1.sizeBytes }

            let trimmedChildren: [StorageNode]
            if frozenChildren.count > maxChildrenPerNode {
                trimmedChildren = Array(frozenChildren.prefix(maxChildrenPerNode))
            } else {
                trimmedChildren = frozenChildren
            }

            let effectiveCategory: FileCategory
            if isDirectory && !isPackage, let dominant = trimmedChildren.first {
                effectiveCategory = category == .other ? dominant.category : category
            } else {
                effectiveCategory = category
            }

            return StorageNode(
                url: url,
                name: name,
                sizeBytes: sizeBytes,
                isDirectory: isDirectory,
                isPackage: isPackage,
                category: effectiveCategory,
                lastModified: lastModified,
                lastAccessed: lastAccessed,
                fileCount: max(1, fileCount),
                children: trimmedChildren
            )
        }
    }

    public init() {}

    public func scan(
        rootURL: URL,
        includeHiddenAndLibrary: Bool = true,
        largeFileThresholdBytes: UInt64 = 50_000_000,
        maxTreeDepth: Int = 6,
        onProgress: ((StorageScanProgress) -> Void)? = nil
    ) async -> StorageScanResult {
        let start = Date()
        let stdRoot = rootURL.standardizedFileURL
        let rootName = stdRoot.lastPathComponent.isEmpty ? stdRoot.path : stdRoot.lastPathComponent
        let rootMutable = MutableNode(
            url: stdRoot,
            name: rootName,
            isDirectory: true,
            isPackage: false,
            category: FileCategory.classify(url: stdRoot)
        )

        let fm = FileManager.default
        let resourceKeys: [URLResourceKey] = [
            .isRegularFileKey,
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .isPackageKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .contentModificationDateKey,
            .contentAccessDateKey
        ]

        let options: FileManager.DirectoryEnumerationOptions = includeHiddenAndLibrary ? [] : [.skipsHiddenFiles]
        let skippedPrefixes = ["/System/Volumes", "/Volumes", "/dev", "/private/var/vm"]
        let now = Date()

        var scannedFiles = 0
        var bytesTallied: UInt64 = 0
        var lastProgressEmit = Date.distantPast
        var largeFiles: [LargeFileItem] = []
        var categoryBytes: [FileCategory: UInt64] = [:]
        var categoryCounts: [FileCategory: Int] = [:]
        var categoryTopCandidates: [FileCategory: [StorageNode]] = [:]
        var extensionBytes: [String: UInt64] = [:]
        var extensionCounts: [String: Int] = [:]

        let rootComponents = stdRoot.pathComponents

        if let enumerator = fm.enumerator(
            at: stdRoot,
            includingPropertiesForKeys: resourceKeys,
            options: options,
            errorHandler: { _, _ in true }
        ) {
            while let item = enumerator.nextObject() as? URL {
                if Task.isCancelled { break }

                let itemPath = item.path
                if skippedPrefixes.contains(where: { itemPath.hasPrefix($0) }) {
                    enumerator.skipDescendants()
                    continue
                }

                guard let vals = try? item.resourceValues(forKeys: Set(resourceKeys)) else { continue }
                if vals.isSymbolicLink == true {
                    enumerator.skipDescendants()
                    continue
                }

                let relComponents = Array(item.standardizedFileURL.pathComponents.dropFirst(rootComponents.count))
                guard !relComponents.isEmpty else { continue }

                let isDir = vals.isDirectory == true
                let isPkg = vals.isPackage == true || item.pathExtension.lowercased() == "app" || item.pathExtension.lowercased() == "photoslibrary"

                // Skip .Trash contents in general storage tree (Trash has its own audit)
                if relComponents.first == ".Trash" {
                    enumerator.skipDescendants()
                    continue
                }

                if isPkg && isDir {
                    // Sum package contents as a single leaf package node
                    let pkgSize = sumPackageSize(url: item, keys: Set(resourceKeys))
                    enumerator.skipDescendants()
                    if pkgSize > 0 {
                        let cat = FileCategory.classify(url: item, isPackage: true)
                        insertFileSize(
                            root: rootMutable,
                            rootURL: stdRoot,
                            relComponents: relComponents,
                            size: pkgSize,
                            category: cat,
                            isPackageLeaf: true,
                            modified: vals.contentModificationDate,
                            accessed: vals.contentAccessDate,
                            maxDepth: maxTreeDepth
                        )
                        scannedFiles += 1
                        bytesTallied &+= pkgSize
                        categoryBytes[cat, default: 0] &+= pkgSize
                        categoryCounts[cat, default: 0] += 1
                        appendTopCandidate(
                            &categoryTopCandidates,
                            category: cat,
                            node: StorageNode(
                                url: item,
                                name: item.lastPathComponent,
                                sizeBytes: pkgSize,
                                isDirectory: true,
                                isPackage: true,
                                category: cat,
                                lastModified: vals.contentModificationDate,
                                lastAccessed: vals.contentAccessDate
                            )
                        )
                    }
                    continue
                }

                if isDir {
                    if now.timeIntervalSince(lastProgressEmit) >= 0.2 {
                        lastProgressEmit = Date()
                        onProgress?(StorageScanProgress(
                            scannedFiles: scannedFiles,
                            bytesTallied: bytesTallied,
                            currentDirectory: item.lastPathComponent
                        ))
                    }
                    continue
                }

                guard vals.isRegularFile == true else { continue }
                let allocated = UInt64(vals.totalFileAllocatedSize ?? vals.fileAllocatedSize ?? 0)
                scannedFiles += 1
                guard allocated > 0 else { continue }
                bytesTallied &+= allocated

                let cat = FileCategory.classify(url: item, isPackage: false)
                let modified = vals.contentModificationDate
                let accessed = vals.contentAccessDate

                insertFileSize(
                    root: rootMutable,
                    rootURL: stdRoot,
                    relComponents: relComponents,
                    size: allocated,
                    category: cat,
                    isPackageLeaf: false,
                    modified: modified,
                    accessed: accessed,
                    maxDepth: maxTreeDepth
                )

                categoryBytes[cat, default: 0] &+= allocated
                categoryCounts[cat, default: 0] += 1

                let ext = item.pathExtension.lowercased()
                let extKey = ext.isEmpty ? "(no ext)" : ".\(ext)"
                extensionBytes[extKey, default: 0] &+= allocated
                extensionCounts[extKey, default: 0] += 1

                if allocated >= largeFileThresholdBytes {
                    let refDate = [accessed, modified].compactMap { $0 }.max() ?? now
                    let days = max(0, Int(now.timeIntervalSince(refDate) / 86400.0))
                    let isInstaller = ["dmg", "pkg", "mpkg", "iso", "xip"].contains(ext)
                    largeFiles.append(LargeFileItem(
                        url: item,
                        name: item.lastPathComponent,
                        sizeBytes: allocated,
                        category: cat,
                        lastOpenedOrModified: refDate,
                        daysSinceTouched: days,
                        isStale: days >= 90,
                        isInstaller: isInstaller
                    ))
                    appendTopCandidate(
                        &categoryTopCandidates,
                        category: cat,
                        node: StorageNode(
                            url: item,
                            name: item.lastPathComponent,
                            sizeBytes: allocated,
                            isDirectory: false,
                            isPackage: false,
                            category: cat,
                            lastModified: modified,
                            lastAccessed: accessed
                        )
                    )
                }

                if scannedFiles % 400 == 0 && Date().timeIntervalSince(lastProgressEmit) >= 0.2 {
                    lastProgressEmit = Date()
                    onProgress?(StorageScanProgress(
                        scannedFiles: scannedFiles,
                        bytesTallied: bytesTallied,
                        currentDirectory: item.deletingLastPathComponent().lastPathComponent
                    ))
                }
            }
        }

        let frozenRoot = rootMutable.freeze()
        let sortedLarge = Array(largeFiles.sorted { $0.sizeBytes > $1.sizeBytes }.prefix(300))

        let categoryTallies = FileCategory.allCases.compactMap { cat -> CategoryTally? in
            let bytes = categoryBytes[cat] ?? 0
            guard bytes > 0 else { return nil }
            let tops = (categoryTopCandidates[cat] ?? [])
                .sorted { $0.sizeBytes > $1.sizeBytes }
                .prefix(6)
            return CategoryTally(
                category: cat,
                sizeBytes: bytes,
                fileCount: categoryCounts[cat] ?? 0,
                topItems: Array(tops)
            )
        }.sorted { $0.sizeBytes > $1.sizeBytes }

        let extTallies = extensionBytes.map { key, bytes in
            ExtensionTally(ext: key, sizeBytes: bytes, fileCount: extensionCounts[key] ?? 0)
        }
        .sorted { $0.sizeBytes > $1.sizeBytes }
        .prefix(16)

        return StorageScanResult(
            root: frozenRoot,
            largeFiles: sortedLarge,
            categoryTallies: categoryTallies,
            extensionTallies: Array(extTallies),
            totalScannedFiles: scannedFiles,
            durationSeconds: Date().timeIntervalSince(start)
        )
    }

    private func insertFileSize(
        root: MutableNode,
        rootURL: URL,
        relComponents: [String],
        size: UInt64,
        category: FileCategory,
        isPackageLeaf: Bool,
        modified: Date?,
        accessed: Date?,
        maxDepth: Int
    ) {
        root.sizeBytes &+= size
        root.fileCount += 1

        var current = root
        var currentURL = rootURL
        let limit = min(relComponents.count, maxDepth)

        for idx in 0..<limit {
            let part = relComponents[idx]
            currentURL = currentURL.appendingPathComponent(part)
            let isLastComponent = (idx == relComponents.count - 1)
            let nodeIsDir = isLastComponent ? isPackageLeaf : true
            let nodeIsPkg = isLastComponent ? isPackageLeaf : false

            let child: MutableNode
            if let existing = current.childrenByName[part] {
                child = existing
            } else {
                let nodeCat = isLastComponent ? category : FileCategory.classify(url: currentURL)
                let created = MutableNode(
                    url: currentURL,
                    name: part,
                    isDirectory: nodeIsDir,
                    isPackage: nodeIsPkg,
                    category: nodeCat,
                    lastModified: modified,
                    lastAccessed: accessed
                )
                current.childrenByName[part] = created
                child = created
            }

            child.sizeBytes &+= size
            child.fileCount += 1
            if let modified, (child.lastModified == nil || modified > child.lastModified!) {
                child.lastModified = modified
            }
            if let accessed, (child.lastAccessed == nil || accessed > child.lastAccessed!) {
                child.lastAccessed = accessed
            }
            current = child
        }
    }

    private func sumPackageSize(url: URL, keys: Set<URLResourceKey>) -> UInt64 {
        var total: UInt64 = 0
        if let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [],
            errorHandler: { _, _ in true }
        ) {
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

    private func appendTopCandidate(_ map: inout [FileCategory: [StorageNode]], category: FileCategory, node: StorageNode) {
        var list = map[category] ?? []
        list.append(node)
        if list.count > 24 {
            list.sort { $0.sizeBytes > $1.sizeBytes }
            list = Array(list.prefix(10))
        }
        map[category] = list
    }
}
