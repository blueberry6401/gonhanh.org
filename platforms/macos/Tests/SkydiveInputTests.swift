@testable import GoNhanh
import ApplicationServices
import XCTest

// MARK: - Skydive Tracking Tests

/// Skydive restarts on its own (ChatGPT relaunches it) while GoNhanh keeps running
final class SkydiveInputTests: XCTestCase {
    // MARK: Registering for notifications while Skydive is still launching

    func testRetriesWhenSkydiveCannotAnswerYet() {
        XCTAssertTrue(SkydiveInput.shouldRetryRegistration([.success, .cannotComplete]))
        XCTAssertTrue(SkydiveInput.shouldRetryRegistration([.failure]))
    }

    func testStopsRetryingOnceRegistered() {
        XCTAssertFalse(SkydiveInput.shouldRetryRegistration([.success, .success]))
        XCTAssertFalse(SkydiveInput.shouldRetryRegistration([.success, .notificationAlreadyRegistered]))
    }

    func testDoesNotRetryNotificationsSkydiveNeverSends() {
        XCTAssertFalse(SkydiveInput.shouldRetryRegistration([.success, .notificationUnsupported]))
    }

    // MARK: Looking for the text area while the bar holds the keyboard

    func testScansAfterANotification() {
        XCTAssertTrue(SkydiveInput.shouldScan(dirty: true, hasElement: true, sinceLastScan: 0))
    }

    func testKeepsUsingAKnownTextArea() {
        XCTAssertFalse(SkydiveInput.shouldScan(dirty: false, hasElement: true, sinceLastScan: 60))
    }

    /// One failed scan must not disable the chat bar until the next notification, which may never come
    func testScansAgainWhenTheTextAreaWasNotFound() {
        XCTAssertTrue(SkydiveInput.shouldScan(dirty: false, hasElement: false, sinceLastScan: 1))
    }

    func testDoesNotScanOnEveryKey() {
        XCTAssertFalse(SkydiveInput.shouldScan(dirty: false, hasElement: false, sinceLastScan: 0.05))
    }
}
