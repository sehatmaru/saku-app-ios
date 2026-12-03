import XCTest
@testable import Sakuu

/// Backlog 20: a draft made in one workspace and opened in another loses the wallet and category picks that do not exist there.
@MainActor
final class DraftWorkspaceSwitchTests: XCTestCase {
    private let here = Account(id: "here", name: "BNC", type: .bank, icon: nil, isArchived: false, isDefault: true,
                               openingBalance: 0, currentBalance: 0, creditLimit: nil, dueDate: nil)

    func testPicksFromAnotherWorkspaceAreCleared() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("draft-switch-\(UUID().uuidString).json")
        let store = DraftStore(fileURL: url)
        store.seedReferenceData(accounts: [here])
        var draft = Draft(); draft.amount = 25_000; draft.title = "Kopi"
        draft.accountId = "elsewhere"; draft.categoryId = "cat-elsewhere"
        var kept = Draft(); kept.amount = 10_000; kept.title = "Parkir"; kept.accountId = "here"
        _ = store.add([draft, kept])

        store.dropChoicesNotHere()

        let cleared = store.drafts.first { $0.title == "Kopi" }
        let untouched = store.drafts.first { $0.title == "Parkir" }
        XCTAssertNil(cleared?.accountId)
        XCTAssertNil(cleared?.categoryId)
        XCTAssertEqual(untouched?.accountId, "here")
    }
}
