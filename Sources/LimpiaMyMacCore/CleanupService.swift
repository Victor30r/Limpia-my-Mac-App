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
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: directory.path, isDirectory: &isDirectory) else {
            throw CleanupError.directoryNotFound(directory)
        }
        guard isDirectory.boolValue else {
            throw CleanupError.notADirectory(directory)
        }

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
        }
    }

    public static func moveToTrash(
        _ item: CleanupItem,
        fileManager: FileManager = .default
    ) throws {
        let path = item.url.path
        let homePath = fileManager.homeDirectoryForCurrentUser.path
        guard path != "/", path != homePath else {
            throw CleanupError.unsafeURL(item.url)
        }
        guard fileManager.fileExists(atPath: path) else {
            throw CleanupError.itemNotFound(item.url)
        }

        var resultingURL: NSURL?
        _ = try fileManager.trashItem(at: item.url, resultingItemURL: &resultingURL)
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

    private static func sorted(_ items: [CleanupItem]) -> [CleanupItem] {
        items.sorted { lhs, rhs in
            if lhs.size == rhs.size {
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
            return lhs.size > rhs.size
        }
    }
}
