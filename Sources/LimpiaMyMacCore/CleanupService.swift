import CryptoKit
import Foundation

public enum CleanupService {
    public static let defaultLargeFileThreshold: Int64 = 100_000_000

    private static let resourceKeys: [URLResourceKey] = [
        .isRegularFileKey,
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .fileSizeKey
    ]

    public static func scan(
        category: CleanupCategory,
        in directory: URL,
        fileManager: FileManager = .default,
        largeFileThreshold: Int64 = defaultLargeFileThreshold
    ) throws -> [CleanupItem] {
        try validateDirectory(directory, fileManager: fileManager)

        switch category {
        case .largeFiles:
            return try largeFiles(
                in: directory,
                fileManager: fileManager,
                threshold: largeFileThreshold
            )
        case .applications:
            return try topLevelItems(
                in: directory,
                category: category,
                fileManager: fileManager,
                applicationsOnly: true
            )
        case .caches, .logs:
            return try topLevelItems(
                in: directory,
                category: category,
                fileManager: fileManager,
                applicationsOnly: false
            )
        case .duplicates:
            return try findDuplicates(in: directory, fileManager: fileManager)
                .flatMap { $0.files }
        case .startup:
            return try startupItems(in: directory, fileManager: fileManager)
        }
    }

    public static func analyzeSystem(
        volumeURL: URL,
        directories: [CleanupCategory: URL],
        fileManager: FileManager = .default,
        largeFileThreshold: Int64 = defaultLargeFileThreshold
    ) throws -> SystemAnalysis {
        let attributes = try fileManager.attributesOfFileSystem(forPath: volumeURL.path)
        let totalSize = (attributes[.systemSize] as? NSNumber)?.int64Value ?? 0
        let freeSize = (attributes[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
        var items: [CleanupItem] = []

        for category in CleanupCategory.cleaningCategories {
            guard let directory = directories[category] else {
                continue
            }
            if let scanned = try? scan(
                category: category,
                in: directory,
                fileManager: fileManager,
                largeFileThreshold: largeFileThreshold
            ) {
                items.append(contentsOf: scanned)
            }
        }

        return SystemAnalysis(
            totalVolumeSize: totalSize,
            freeVolumeSize: freeSize,
            items: items
        )
    }

    public static func analyzeSystem(
        fileManager: FileManager = .default,
        largeFileThreshold: Int64 = defaultLargeFileThreshold
    ) throws -> SystemAnalysis {
        let home = fileManager.homeDirectoryForCurrentUser
        let library = home.appendingPathComponent("Library", isDirectory: true)
        let directories: [CleanupCategory: URL] = [
            .caches: library.appendingPathComponent("Caches", isDirectory: true),
            .logs: library.appendingPathComponent("Logs", isDirectory: true),
            .largeFiles: home.appendingPathComponent("Downloads", isDirectory: true),
            .applications: home.appendingPathComponent("Applications", isDirectory: true)
        ]
        return try analyzeSystem(
            volumeURL: home,
            directories: directories,
            fileManager: fileManager,
            largeFileThreshold: largeFileThreshold
        )
    }

    public static func findDuplicates(
        in directory: URL,
        fileManager: FileManager = .default
    ) throws -> [DuplicateGroup] {
        try validateDirectory(directory, fileManager: fileManager)
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: resourceKeys,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var filesBySize: [Int64: [CleanupItem]] = [:]
        for case let fileURL as URL in enumerator {
            let values = try? fileURL.resourceValues(forKeys: Set(resourceKeys))
            if values?.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            guard values?.isRegularFile == true,
                  let fileSize = values?.fileSize else {
                continue
            }
            let item = CleanupItem(
                name: fileURL.lastPathComponent,
                url: fileURL,
                category: .duplicates,
                size: Int64(fileSize)
            )
            filesBySize[Int64(fileSize), default: []].append(item)
        }

        var groups: [DuplicateGroup] = []
        for (size, files) in filesBySize {
            guard files.count > 1 else {
                continue
            }
            var filesByHash: [String: [CleanupItem]] = [:]
            for file in files {
                do {
                    let hash = try sha256(of: file.url)
                    filesByHash[hash, default: []].append(file)
                } catch {
                    continue
                }
            }
            for (hash, matchingFiles) in filesByHash {
                guard matchingFiles.count > 1 else {
                    continue
                }
                groups.append(
                    DuplicateGroup(
                        id: hash,
                        size: size,
                        files: matchingFiles.sorted { $0.url.path < $1.url.path }
                    )
                )
            }
        }

        return groups.sorted { lhs, rhs in
            if lhs.size == rhs.size {
                return lhs.id < rhs.id
            }
            return lhs.size > rhs.size
        }
    }

    public static func moveToTrash(
        _ item: CleanupItem,
        fileManager: FileManager = .default
    ) throws {
        try moveURLToTrash(item.url, fileManager: fileManager)
    }

    public static func uninstall(
        _ item: CleanupItem,
        fileManager: FileManager = .default
    ) throws -> UninstallResult {
        guard item.category == .applications,
              item.url.pathExtension.lowercased() == "app" else {
            throw CleanupError.notAnApplication(item.url)
        }

        let supportURLs = supportingFiles(
            for: item,
            homeDirectory: fileManager.homeDirectoryForCurrentUser,
            fileManager: fileManager
        )
        var movedURLs: [URL] = []
        var errors: [String] = []

        for url in supportURLs + [item.url] {
            do {
                try moveURLToTrash(url, fileManager: fileManager)
                movedURLs.append(url)
            } catch {
                errors.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        return UninstallResult(movedURLs: movedURLs, errors: errors)
    }

    static func supportingFiles(
        for item: CleanupItem,
        homeDirectory: URL,
        fileManager: FileManager = .default
    ) -> [URL] {
        let library = homeDirectory.appendingPathComponent("Library", isDirectory: true)
        let appName = item.url.deletingPathExtension().lastPathComponent
        let bundleIdentifier = Bundle(url: item.url)?.bundleIdentifier
        let identifiers = Set([appName] + [bundleIdentifier].compactMap { $0 }).sorted()
        var candidates: [URL] = []

        for identifier in identifiers {
            for folder in ["Application Support", "Caches", "Logs", "WebKit"] {
                candidates.append(
                    library
                        .appendingPathComponent(folder, isDirectory: true)
                        .appendingPathComponent(identifier, isDirectory: true)
                )
            }
            candidates.append(
                library
                    .appendingPathComponent("Preferences", isDirectory: true)
                    .appendingPathComponent("\(identifier).plist")
            )
            candidates.append(
                library
                    .appendingPathComponent("Saved Application State", isDirectory: true)
                    .appendingPathComponent("\(identifier).savedState", isDirectory: true)
            )
        }

        return candidates.filter { fileManager.fileExists(atPath: $0.path) }
    }

    private static func validateDirectory(
        _ directory: URL,
        fileManager: FileManager
    ) throws {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: directory.path, isDirectory: &isDirectory) else {
            throw CleanupError.directoryNotFound(directory)
        }
        guard isDirectory.boolValue else {
            throw CleanupError.notADirectory(directory)
        }
    }

    private static func topLevelItems(
        in directory: URL,
        category: CleanupCategory,
        fileManager: FileManager,
        applicationsOnly: Bool
    ) throws -> [CleanupItem] {
        let urls = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: resourceKeys,
            options: [.skipsHiddenFiles]
        )
        var items: [CleanupItem] = []

        for url in urls {
            do {
                let values = try url.resourceValues(forKeys: Set(resourceKeys))
                if values.isSymbolicLink == true {
                    continue
                }
                if applicationsOnly {
                    guard values.isDirectory == true,
                          url.pathExtension.lowercased() == "app" else {
                        continue
                    }
                }
                let size = try sizeOfItem(at: url, fileManager: fileManager)
                items.append(
                    CleanupItem(
                        name: url.lastPathComponent,
                        url: url,
                        category: category,
                        size: size
                    )
                )
            } catch {
                continue
            }
        }

        return sorted(items)
    }

    private static func largeFiles(
        in directory: URL,
        fileManager: FileManager,
        threshold: Int64
    ) throws -> [CleanupItem] {
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: resourceKeys,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        var items: [CleanupItem] = []

        for case let fileURL as URL in enumerator {
            let values = try? fileURL.resourceValues(forKeys: Set(resourceKeys))
            if values?.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            guard values?.isRegularFile == true,
                  let fileSize = values?.fileSize,
                  Int64(fileSize) >= threshold else {
                continue
            }
            items.append(
                CleanupItem(
                    name: fileURL.lastPathComponent,
                    url: fileURL,
                    category: .largeFiles,
                    size: Int64(fileSize)
                )
            )
        }

        return sorted(items)
    }

    private static func startupItems(
        in directory: URL,
        fileManager: FileManager
    ) throws -> [CleanupItem] {
        let urls = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: resourceKeys,
            options: [.skipsHiddenFiles]
        )
        var items: [CleanupItem] = []

        for url in urls {
            let values = try? url.resourceValues(forKeys: Set(resourceKeys))
            guard values?.isRegularFile == true,
                  url.pathExtension.lowercased() == "plist",
                  let fileSize = values?.fileSize else {
                continue
            }
            items.append(
                CleanupItem(
                    name: url.lastPathComponent,
                    url: url,
                    category: .startup,
                    size: Int64(fileSize)
                )
            )
        }

        return items.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private static func sizeOfItem(at url: URL, fileManager: FileManager) throws -> Int64 {
        let values = try url.resourceValues(forKeys: Set(resourceKeys))
        if values.isSymbolicLink == true {
            return 0
        }
        if values.isRegularFile == true {
            return Int64(values.fileSize ?? 0)
        }
        guard values.isDirectory == true,
              let enumerator = fileManager.enumerator(
                at: url,
                includingPropertiesForKeys: resourceKeys,
                options: [.skipsHiddenFiles]
              ) else {
            return 0
        }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            let fileValues = try? fileURL.resourceValues(forKeys: Set(resourceKeys))
            if fileValues?.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if fileValues?.isRegularFile == true {
                total += Int64(fileValues?.fileSize ?? 0)
            }
        }
        return total
    }

    private static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()

        while true {
            let data = handle.readData(ofLength: 1_048_576)
            if data.isEmpty {
                break
            }
            hash.update(data: data)
        }

        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func moveURLToTrash(
        _ url: URL,
        fileManager: FileManager
    ) throws {
        let path = url.path
        let homePath = fileManager.homeDirectoryForCurrentUser.path
        let protectedPrefixes = ["/System", "/Library", "/usr", "/bin", "/sbin", "/etc", "/var", "/private", "/opt"]
        let isProtected = protectedPrefixes.contains { path == $0 || path.hasPrefix($0 + "/") }
        guard path != "/", path != homePath, !isProtected else {
            throw CleanupError.unsafeURL(url)
        }
        guard fileManager.fileExists(atPath: path) else {
            throw CleanupError.itemNotFound(url)
        }

        var resultingURL: NSURL?
        _ = try fileManager.trashItem(at: url, resultingItemURL: &resultingURL)
    }

    private static func sorted(_ items: [CleanupItem]) -> [CleanupItem] {
        items.sorted { lhs, rhs in
            if lhs.size == rhs.size {
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
            return lhs.size > rhs.size
        }
    }
}
