import XCTest
@testable import Sakuu

final class WalletNameTests: XCTestCase {
    /// TC-03-005: the same name in another case, with accents or edge spaces counts as taken.
    func testNamesDifferingOnlyInCaseOrSpacesClash() {
        XCTAssertTrue("BCA".isSameWalletName(as: "bca"))
        XCTAssertTrue(" Dompét tunai ".isSameWalletName(as: "dompet TUNAI"))
        XCTAssertFalse("BCA".isSameWalletName(as: "BCA Visa"))
    }
}
