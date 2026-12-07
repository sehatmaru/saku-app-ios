import XCTest
@testable import Sakuu

final class SetupDraftTests: XCTestCase {
    private func freshDefaults() -> UserDefaults {
        let defaults = UserDefaults(suiteName: "SetupDraftTests")!
        defaults.removePersistentDomain(forName: "SetupDraftTests")
        return defaults
    }

    /// TC-01-018: answers, the step and a redeemed referral code come back after the app is killed.
    func testDraftSurvivesARestart() {
        let defaults = freshDefaults()
        let draft = SetupDraft(step: 4, name: "Uji", selectedCategories: ["food"], payday: 25, picked: ["bca"],
                               amounts: ["bca": 100_000], referralCode: "ABC123", referralAccepted: true,
                               referralChecked: "ABC123", budgets: ["food": 500_000], trackerOn: true)
        SetupDraftStore.save(draft, owner: "a", defaults: defaults)
        XCTAssertEqual(SetupDraftStore.load(owner: "a", defaults: defaults), draft)
    }

    func testDraftsAreKeptPerOwnerAndCleared() {
        let defaults = freshDefaults()
        SetupDraftStore.save(SetupDraft(step: 3), owner: "a", defaults: defaults)
        XCTAssertNil(SetupDraftStore.load(owner: "b", defaults: defaults))
        SetupDraftStore.clear(owner: "a", defaults: defaults)
        XCTAssertNil(SetupDraftStore.load(owner: "a", defaults: defaults))
    }
}
