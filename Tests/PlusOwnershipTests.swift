import XCTest
@testable import Sakuu

/// PRD "Pindah langganan Pro" P6: appAccountToken stays the first buyer's, so a device offers a subscription to the server
/// only when this account bought it or the server's last profile read says this account holds it.
final class PlusOwnershipTests: XCTestCase {
    private let a = UUID()
    private let b = UUID()

    func testBuyerMayOfferItsOwnPurchase() {
        XCTAssertTrue(PlusOwnership.mayOffer(token: a, userId: a, originalID: "100", held: nil))
    }

    func testHolderMayOfferAfterAMoveEvenWithTheOldToken() {
        // B holds it: B's device offers it although the token is A's
        XCTAssertTrue(PlusOwnership.mayOffer(token: a, userId: b, originalID: "100", held: "100"))
    }

    func testAccountThatHoldsNothingAndDidNotBuyMayNotOffer() {
        XCTAssertFalse(PlusOwnership.mayOffer(token: a, userId: b, originalID: "100", held: nil))
        XCTAssertFalse(PlusOwnership.mayOffer(token: a, userId: b, originalID: "100", held: "200"))
    }

    func testTransactionWithoutTokenNeedsTheServerRecord() {
        XCTAssertFalse(PlusOwnership.mayOffer(token: nil, userId: a, originalID: "100", held: nil))
        XCTAssertTrue(PlusOwnership.mayOffer(token: nil, userId: a, originalID: "100", held: "100"))
    }
}
