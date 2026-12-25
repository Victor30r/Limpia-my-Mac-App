import XCTest
@testable import LimpiaMyMacCore

final class AdvancedCleanupTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LimpiaMyMacAdvancedTests-\(UUID().uuidString)", isDirectory: true)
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

    func testFindDuplicatesGroupsIdenticalContent() throws {
        let nestedDirectory = temporaryDirectory.appendingPathComponent("nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nestedDirectory, withIntermediateDirectories: true)
        let firstFile = temporaryDirectory.appendingPathComponent("first.txt")
        let secondFile = nestedDirectory.appendingPathComponent("second.txt")
        let differentFile = temporaryDirectory.appendingPathComponent("different.txt")
        try Data("same".utf8).write(to: firstFile)
        try Data("same".utf8).write(to: secondFile)
        try Data("different".utf8).write(to: differentFile)

        let groups = try CleanupService.findDuplicates(in: temporaryDirectory)

        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups.first?.files.count, 2)
        XCTAssertEqual(groups.first?.size, 4)
        XCTAssertEqual(
            Set(groups.first?.files.map(\.name) ?? []),
            Set(["first.txt", "second.txt"])
        )
    }

    func testFindDuplicatesIgnoresDifferentContentWithSameSize() throws {
        let firstFile = temporaryDirectory.appendingPathComponent("first.txt")
        let secondFile = temporaryDirectory.appendingPathComponent("second.txt")
        try Data("aaaa".utf8).write(to: firstFile)
        try Data("bbbb".utf8).write(to: secondFile)

        let groups = try CleanupService.findDuplicates(in: temporaryDirectory)

        XCTAssertTrue(groups.isEmpty)
    }

    func testStartupScanFindsOnlyPropertyLists() throws {
        let plistFile = temporaryDirectory.appendingPathComponent("Agent.plist")
        try Data().write(to: plistFile)
        try Data().write(to: temporaryDirectory.appendingPathComponent("Notes.txt"))

        let items = try CleanupService.scan(
            category: .startup,
            in: temporaryDirectory
        )

        XCTAssertEqual(items.map(\.name), ["Agent.plist"])
        XCTAssertEqual(items.first?.category, .startup)
    }

    func testAnalyzeSystemSummarizesSelectedDirectories() throws {
        let cachesDirectory = temporaryDirectory.appendingPathComponent("Caches", isDirectory: true)
        let downloadsDirectory = temporaryDirectory.appendingPathComponent("Downloads", isDirectory: true)
        let applicationsDirectory = temporaryDirectory.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: cachesDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: applicationsDirectory, withIntermediateDirectories: true)
        try Data(repeating: 0, count: 10).write(to: cachesDirectory.appendingPathComponent("cache.db"))
        try Data(repeating: 0, count: 20).write(to: downloadsDirectory.appendingPathComponent("large.bin"))

        let analysis = try CleanupService.analyzeSystem(
            volumeURL: temporaryDirectory,
            directories: [
                .caches: cachesDirectory,
                .largeFiles: downloadsDirectory,
                .applications: applicationsDirectory
            ],
            largeFileThreshold: 10
        )

        XCTAssertEqual(analysis.itemCount, 2)
        XCTAssertEqual(analysis.cleanableSize, 30)
    }

    func testSupportingFilesUsesApplicationName() throws {
        let homeDirectory = temporaryDirectory.appendingPathComponent("Home", isDirectory: true)
        let appURL = homeDirectory
            .appendingPathComponent("Applications", isDirectory: true)
            .appendingPathComponent("Editor.app", isDirectory: true)
        let supportURL = homeDirectory
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("Editor", isDirectory: true)
        try FileManager.default.createDirectory(at: appURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: supportURL, withIntermediateDirectories: true)
        let item = CleanupItem(
            name: "Editor.app",
            url: appURL,
            category: .applications,
            size: 0
        )

        let urls = CleanupService.supportingFiles(
            for: item,
            homeDirectory: homeDirectory
        )

        XCTAssertTrue(urls.contains(supportURL))
    }

    func testMoveToTrashRejectsSystemDirectory() {
        let item = CleanupItem(
            name: "System",
            url: URL(fileURLWithPath: "/System", isDirectory: true),
            category: .caches,
            size: 0
        )

        XCTAssertThrowsError(try CleanupService.moveToTrash(item)) { error in
            XCTAssertEqual(error as? CleanupError, .unsafeURL(item.url))
        }
    }

    func testUninstallRejectsNonApplication() {
        let item = CleanupItem(
            name: "cache.db",
            url: temporaryDirectory.appendingPathComponent("cache.db"),
            category: .caches,
            size: 0
        )

        XCTAssertThrowsError(try CleanupService.uninstall(item)) { error in
            XCTAssertEqual(error as? CleanupError, .notAnApplication(item.url))
        }
    }
}
