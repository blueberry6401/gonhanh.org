@testable import GoNhanh
import XCTest

// MARK: - Debug Log Tests

final class DebugLogTests: XCTestCase {
    private var dir: URL!
    private var originalFile: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        originalFile = Log.file
        Log.file = dir.appendingPathComponent("GoNhanh/debug.log")
    }

    override func tearDown() {
        Log.setEnabled(false)
        Log.file = originalFile
        try? FileManager.default.removeItem(at: dir)
    }

    func testFileCreatedByAnotherProgramDoesNotEnableLogging() throws {
        try FileManager.default.createDirectory(
            at: Log.file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try Data().write(to: Log.file)

        Log.info("secret")

        XCTAssertFalse(Log.isEnabled)
        XCTAssertEqual(try content(), "")
    }

    func testRecordsTypedCharactersOnceEnabled() throws {
        Log.setEnabled(true)
        Log.info("keyDown: code=0 char='ệ'")
        XCTAssertTrue(Log.isEnabled)
        XCTAssertTrue(try content().contains("keyDown: code=0 char='ệ'"))
    }

    func testOnlyTheUserCanReadTheLog() throws {
        // Even if a readable file was waiting there
        try FileManager.default.createDirectory(
            at: Log.file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        FileManager.default.createFile(atPath: Log.file.path, contents: nil, attributes: [.posixPermissions: 0o666])

        Log.setEnabled(true)
        XCTAssertEqual(try permissions(), 0o600)

        Log.info("before")
        Log.clear()
        Log.info("after")
        XCTAssertEqual(try permissions(), 0o600)
        XCTAssertFalse(try content().contains("before"))
        XCTAssertTrue(try content().contains("after"))
    }

    func testTurningOffStopsLoggingAndDeletesTheFile() {
        Log.setEnabled(true)
        Log.setEnabled(false)
        Log.info("secret")
        XCTAssertFalse(Log.isEnabled)
        XCTAssertFalse(FileManager.default.fileExists(atPath: Log.file.path))
    }

    private func content() throws -> String {
        try String(contentsOf: Log.file, encoding: .utf8)
    }

    private func permissions() throws -> Int? {
        try FileManager.default.attributesOfItem(atPath: Log.file.path)[.posixPermissions] as? Int
    }
}
