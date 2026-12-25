import XCTest
@testable import LimpiaMyMacCore

final class CleanupServiceTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LimpiaMyMacTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: temporaryDirectory,
            withIntermediateDirectories: true
        )
    }

    override func tearDownWithError() throws {
        if let temporaryDirectory {
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }
    }

    func testLargeFilesScanFiltersBySize() throws {
        let smallFile = temporaryDirectory.appendingPathComponent("small.txt")
        let largeFile = temporaryDirectory.appendingPathComponent("large.bin")
        try Data(repeating: 0, count: 4).write(to: smallFile)
        try Data(repeating: 0, count: 20).write(to: largeFile)

        let items = try CleanupService.scan(
            category: .largeFiles,
            in: temporaryDirectory,
            largeFileThreshold: 10
        )

        XCTAssertEqual(items.map(\.name), ["large.bin"])
        XCTAssertEqual(items.first?.size, 20)
    }

    func testApplicationsScanFindsOnlyAppBundles() throws {
        let appURL = temporaryDirectory.appendingPathComponent("Editor.app", isDirectory: true)
        try FileManager.default.createDirectory(at: appURL, withIntermediateDirectories: true)
        try Data().write(to: appURL.appendingPathComponent("Info.plist"))
        try Data().write(to: temporaryDirectory.appendingPathComponent("Notes.txt"))

        let items = try CleanupService.scan(
            category: .applications,
            in: temporaryDirectory
        )

        XCTAssertEqual(items.map(\.name), ["Editor.app"])
    }

    func testCachesScanReturnsVisibleTopLevelItems() throws {
        let cacheFolder = temporaryDirectory.appendingPathComponent("com.example", isDirectory: true)
        try FileManager.default.createDirectory(at: cacheFolder, withIntermediateDirectories: true)
        try Data().write(to: cacheFolder.appendingPathComponent("cache.db"))
        try Data().write(to: temporaryDirectory.appendingPathComponent("notes.tmp"))
        try Data().write(to: temporaryDirectory.appendingPathComponent(".hidden"))

        let items = try CleanupService.scan(
            category: .caches,
            in: temporaryDirectory
        )

        XCTAssertEqual(Set(items.map(\.name)), Set(["com.example", "notes.tmp"]))
    }

    func testScanRejectsMissingDirectory() {
        let missingDirectory = temporaryDirectory.appendingPathComponent("missing", isDirectory: true)

        XCTAssertThrowsError(try CleanupService.scan(
            category: .caches,
            in: missingDirectory
        )) { error in
            XCTAssertEqual(error as? CleanupError, .directoryNotFound(missingDirectory))
        }
    }

    func testMoveToTrashRejectsHomeDirectory() {
        let item = CleanupItem(
            name: "Home",
            url: FileManager.default.homeDirectoryForCurrentUser,
            category: .caches,
            size: 0
        )

        XCTAssertThrowsError(try CleanupService.moveToTrash(item)) { error in
            XCTAssertEqual(
                error as? CleanupError,
                .unsafeURL(FileManager.default.homeDirectoryForCurrentUser)
            )
        }
    }
}
