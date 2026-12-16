import XCTest
@testable import Sakuu

final class AppUpdateTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testNewerBuildAsksSoftly() {
        XCTAssertEqual(AppUpdatePolicy.decide(current: 7, latest: 8, required: 0, snoozedUntil: nil, now: now), .soft)
    }

    func testSameOrOlderLatestAsksNothing() {
        XCTAssertEqual(AppUpdatePolicy.decide(current: 8, latest: 8, required: 0, snoozedUntil: nil, now: now), .none)
        XCTAssertEqual(AppUpdatePolicy.decide(current: 9, latest: 8, required: 0, snoozedUntil: nil, now: now), .none)
    }

    func testSnoozeHoldsTheSheetBackUntilItEnds() {
        let until = now.addingTimeInterval(60)
        XCTAssertEqual(AppUpdatePolicy.decide(current: 7, latest: 8, required: 0, snoozedUntil: until, now: now), .none)
        XCTAssertEqual(AppUpdatePolicy.decide(current: 7, latest: 8, required: 0, snoozedUntil: until, now: until), .soft)
    }

    func testRequiredBuildBlocksAndIgnoresSnooze() {
        let until = now.addingTimeInterval(3600)
        XCTAssertEqual(AppUpdatePolicy.decide(current: 7, latest: 9, required: 8, snoozedUntil: until, now: now), .blocking)
        XCTAssertEqual(AppUpdatePolicy.decide(current: 8, latest: 9, required: 8, snoozedUntil: nil, now: now), .soft)
    }

    func testChecksAreAtLeastTwelveHoursApartUnlessBlocked() {
        XCTAssertTrue(AppUpdatePolicy.isCheckDue(lastCheck: nil, now: now, blocked: false))
        XCTAssertFalse(AppUpdatePolicy.isCheckDue(lastCheck: now.addingTimeInterval(-11 * 3600), now: now, blocked: false))
        XCTAssertTrue(AppUpdatePolicy.isCheckDue(lastCheck: now.addingTimeInterval(-12 * 3600), now: now, blocked: false))
        XCTAssertTrue(AppUpdatePolicy.isCheckDue(lastCheck: now, now: now, blocked: true))
    }

    func testWhatsNewShowsForAnUpdateAndOnlyOnce() {
        XCTAssertTrue(AppUpdatePolicy.shouldShowWhatsNew(lastSeen: 0, current: 8))
        XCTAssertTrue(AppUpdatePolicy.shouldShowWhatsNew(lastSeen: 7, current: 8))
        XCTAssertFalse(AppUpdatePolicy.shouldShowWhatsNew(lastSeen: 8, current: 8))
    }

    func testReleaseDecodesTheServerShape() throws {
        let json = """
        {"build": 7, "version": "1.0.0", "released_at": "2026-12-16T07:30:00.123456+00:00",
         "notes_id": ["a"], "notes_en": ["b"], "required_build": 0}
        """
        let release = try JSONDecoder().decode(AppRelease.self, from: Data(json.utf8))
        XCTAssertEqual(release.build, 7)
        XCTAssertEqual(release.requiredBuild, 0)
        XCTAssertNotNil(release.date)
        XCTAssertEqual(release.notesEn, ["b"])
        XCTAssertEqual(release.notes(.fixed), [])
        XCTAssertTrue(release.hasNotes)
        let nullRelease = try JSONDecoder().decode(AppRelease?.self, from: Data("null".utf8))
        XCTAssertNil(nullRelease)
    }

    func testGroupsDecodeAndFallBackToIndonesian() throws {
        let json = """
        {"build": 8, "version": "1.0.0", "released_at": "2026-12-17T01:00:00+00:00",
         "notes_id": ["baru"], "notes_en": [], "improved_id": ["lebih baik"], "improved_en": ["better"],
         "fixed_id": [], "fixed_en": [], "required_build": 0}
        """
        let release = try JSONDecoder().decode(AppRelease.self, from: Data(json.utf8))
        XCTAssertEqual(release.notes(.improved).count, 1)
        XCTAssertEqual(release.notes(.new), ["baru"])
        XCTAssertEqual(release.notes(.fixed), [])
    }
}
