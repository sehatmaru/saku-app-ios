import XCTest
@testable import Sakuu

final class AnalyticsTests: XCTestCase {
    func testValuesEncodeAsPlainJSON() throws {
        let record = AnalyticsRecord(name: "x", ts: 1, sid: "s", props: ["a": "text", "b": true, "c": 3])
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any]
        let props = json?["props"] as? [String: Any]
        XCTAssertEqual(props?["a"] as? String, "text")
        XCTAssertEqual(props?["b"] as? Bool, true)
        XCTAssertEqual(props?["c"] as? Int, 3)
    }

    func testEveryEventNameIsSnakeCase() {
        for event in AnalyticsEvent.allCases {
            XCTAssertNotNil(event.rawValue.range(of: "^[a-z_]+$", options: .regularExpression), event.rawValue)
        }
    }

    func testMillisecondsAreRoundedAndCapped() {
        XCTAssertEqual(Analytics.ms(since: Date().addingTimeInterval(-1000)) % 10, 0)
        XCTAssertEqual(Analytics.ms(since: .distantPast), 120_000)
    }

    func testSignInKinds() {
        XCTAssertEqual(SignInErrorText.analyticsKind(for: NSError(domain: "com.google.GIDSignIn", code: -5)), "cancelled")
        XCTAssertEqual(SignInErrorText.analyticsKind(for: URLError(.notConnectedToInternet)), "network")
        XCTAssertEqual(SignInErrorText.analyticsKind(for: NSError(domain: "x", code: 1)), "other")
    }
}
