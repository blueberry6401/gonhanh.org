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

    /// GitHub lets clients cache the list for 60s, which hides a release published moments ago
    func testAlwaysAsksGitHubForTheCurrentReleases() {
        XCTAssertEqual(UpdateChecker.releasesRequest().cachePolicy, .reloadIgnoringLocalCacheData)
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

// MARK: - Install Script Tests

final class InstallScriptTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
    }

    func testKeepsInstalledAppWhenUpdateIsNotSignedByTheFork() throws {
        // A well-formed app that anyone could build: ad-hoc signed
        let source = dir.appendingPathComponent("source")
        let fakeApp = source.appendingPathComponent("GoNhanh.app")
        try makeApp(at: fakeApp, marker: "untrusted")
        try run("/usr/bin/codesign", "--force", "--sign", "-", fakeApp.path)
        let dmg = dir.appendingPathComponent("update.dmg")
        try run("/usr/bin/hdiutil", "create", "-quiet", "-srcfolder", source.path, "-volname", "GoNhanhTest", dmg.path)

        let installed = dir.appendingPathComponent("Installed.app")
        try makeApp(at: installed, marker: "current")

        try? run("/bin/bash", UpdateManager.installArguments(
            dmgPath: dmg.path, appPath: installed.path, waitForPID: 999_999
        ))

        let marker = installed.appendingPathComponent("Contents/Resources/marker")
        XCTAssertEqual(try String(contentsOf: marker, encoding: .utf8), "current")
    }

    /// The DMG path is read back from UserDefaults, which other programs can edit
    func testDoesNotRunCommandsHiddenInTheDownloadPath() throws {
        let injected = dir.appendingPathComponent("injected")
        for payload in ["$(touch '\(injected.path)')", "`touch '\(injected.path)'`", "\"; touch '\(injected.path)'; \""] {
            try? run("/bin/bash", UpdateManager.installArguments(
                dmgPath: "\(dir.path)/\(payload).dmg", appPath: "\(dir.path)/Missing.app", waitForPID: 999_999
            ))
            XCTAssertFalse(FileManager.default.fileExists(atPath: injected.path), payload)
        }
    }

    private func makeApp(at url: URL, marker: String) throws {
        let contents = url.appendingPathComponent("Contents")
        for sub in ["MacOS", "Resources"] {
            try FileManager.default.createDirectory(
                at: contents.appendingPathComponent(sub), withIntermediateDirectories: true
            )
        }
        try FileManager.default.copyItem(atPath: "/usr/bin/true", toPath: contents.path + "/MacOS/GoNhanh")
        let info: NSDictionary = [
            "CFBundleIdentifier": "org.gonhanh.GoNhanh.fake",
            "CFBundleExecutable": "GoNhanh",
            "CFBundlePackageType": "APPL",
            "LSUIElement": true,
        ]
        info.write(to: contents.appendingPathComponent("Info.plist"), atomically: true)
        try marker.write(to: contents.appendingPathComponent("Resources/marker"), atomically: true, encoding: .utf8)
    }

    private func run(_ tool: String, _ arguments: String...) throws {
        try run(tool, arguments)
    }

    private func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
    }
}
