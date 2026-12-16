import XCTest
@testable import Sakuu

final class NotificationPrefsTests: XCTestCase {
    private var saved: [String: Any?] = [:]
    private var keys: [String] { NotificationKind.allCases.map { "notifPref." + $0.rawValue } + ["notifPrefsMigrated", "notifInvestmentInterval", SmartTrackerWays.reminderKey] }

    override func setUp() {
        for k in keys { saved[k] = UserDefaults.standard.object(forKey: k); UserDefaults.standard.removeObject(forKey: k) }
    }

    override func tearDown() {
        for k in keys { UserDefaults.standard.set(saved[k] ?? nil, forKey: k) }
    }

    func testEveryTypeIsOnUntilChosenOtherwise() {
        for kind in NotificationKind.allCases { XCTAssertTrue(NotificationPrefs.isOn(kind)) }
    }

    func testSetAllDecidesEverySwitchAtOnce() {
        NotificationPrefs.setAll(false)
        for kind in NotificationKind.allCases { XCTAssertFalse(NotificationPrefs.isOn(kind)) }
        NotificationPrefs.setAll(true)
        for kind in NotificationKind.allCases { XCTAssertTrue(NotificationPrefs.isOn(kind)) }
    }

    func testDraftReminderSharesTheSmartTrackerKey() {
        NotificationPrefs.set(.draftReminder, false)
        XCTAssertFalse(SmartTrackerWays.reminder)
    }

    func testInvestmentIntervalDefaultsToMonthlyAndNeverOff() {
        XCTAssertEqual(NotificationPrefs.investmentInterval, .monthly)
        NotificationPrefs.investmentInterval = .off
        XCTAssertEqual(NotificationPrefs.investmentInterval, .monthly)
        NotificationPrefs.investmentInterval = .weekly
        XCTAssertEqual(NotificationPrefs.investmentInterval, .weekly)
    }

    func testPendingIdsBelongToOneType() {
        XCTAssertEqual(NotificationKind.owning(id: "card-due-abc-3"), .cardDue)
        XCTAssertEqual(NotificationKind.owning(id: "card-late-abc"), .cardLate)
        XCTAssertEqual(NotificationKind.owning(id: "subscription-1"), .subscription)
        XCTAssertEqual(NotificationKind.owning(id: "investment-update-1"), .investment)
        XCTAssertEqual(NotificationKind.owning(id: "draft-reminder-5"), .draftReminder)
        XCTAssertNil(NotificationKind.owning(id: "plus-trial-ending"))
    }
}
