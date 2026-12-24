@testable import GoNhanh
import XCTest

// MARK: - Update Manager Tests

final class UpdateManagerTests: XCTestCase {
    func testSharedInstanceExists() {
        XCTAssertNotNil(UpdateManager.shared)
    }

    func testDefaultUpdateAvailableIsFalse() {
        XCTAssertFalse(UpdateManager.shared.updateAvailable)
    }
}

// MARK: - Update Source Tests

final class UpdateSourceTests: XCTestCase {
    func testChecksReleasesOfTheFork() {
        XCTAssertEqual(
            UpdateChecker.releasesURL,
            "https://api.github.com/repos/blueberry6401/gonhanh.org/releases"
        )
    }
}

// MARK: - Pending Update Tests

final class PendingUpdateTests: XCTestCase {
    private var dmg: URL!

    override func setUpWithError() throws {
        dmg = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).dmg")
        try Data("dmg".utf8).write(to: dmg)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dmg)
    }

    func testNewerDownloadedVersionIsInstallable() {
        XCTAssertTrue(UpdateManager.canInstall(version: "1.0.165.2", dmgPath: dmg.path, over: "1.0.165.1"))
    }

    func testOlderDownloadedVersionIsRejected() {
        XCTAssertFalse(UpdateManager.canInstall(version: "1.0.125", dmgPath: dmg.path, over: "1.0.165"))
    }

    func testAlreadyInstalledVersionIsRejected() {
        XCTAssertFalse(UpdateManager.canInstall(version: "1.0.165.1", dmgPath: dmg.path, over: "1.0.165.1"))
    }

    func testMissingDownloadIsRejected() {
        XCTAssertFalse(UpdateManager.canInstall(version: "1.0.165.2", dmgPath: "/nonexistent/update.dmg", over: "1.0.165.1"))
    }

    func testUnknownVersionIsRejected() {
        XCTAssertFalse(UpdateManager.canInstall(version: "?", dmgPath: dmg.path, over: "1.0.165.1"))
    }
}
