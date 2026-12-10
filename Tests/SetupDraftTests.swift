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
                               referralChecked: "ABC123", version: SetupDraft.currentVersion)
        SetupDraftStore.save(draft, owner: "a", defaults: defaults)
        XCTAssertEqual(SetupDraftStore.load(owner: "a", defaults: defaults), draft)
    }

    /// A draft saved while the Budget and Cara mencatat steps still existed has no version: Budget, Cara mencatat
    /// and Gajian (old 5 to 7) all land on Gajian (5), and Saku Plus (old 8) on 6.
    func testOldDraftStepsMapAfterTwoStepsWereRemoved() {
        XCTAssertEqual(SetupDraft(step: 4).currentStep, 4)
        XCTAssertEqual(SetupDraft(step: 5).currentStep, 5)
        XCTAssertEqual(SetupDraft(step: 6).currentStep, 5)
        XCTAssertEqual(SetupDraft(step: 7).currentStep, 5)
        XCTAssertEqual(SetupDraft(step: 8).currentStep, 6)
        XCTAssertEqual(SetupDraft(step: 6, version: SetupDraft.currentVersion).currentStep, 6)
    }

    func testDraftsAreKeptPerOwnerAndCleared() {
        let defaults = freshDefaults()
        SetupDraftStore.save(SetupDraft(step: 3), owner: "a", defaults: defaults)
        XCTAssertNil(SetupDraftStore.load(owner: "b", defaults: defaults))
        SetupDraftStore.clear(owner: "a", defaults: defaults)
        XCTAssertNil(SetupDraftStore.load(owner: "a", defaults: defaults))
    }
}
