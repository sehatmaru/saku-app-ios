import XCTest
@testable import Sakuu

final class SignInErrorTextTests: XCTestCase {
    func testClosingGoogleSheetSaysNothing() {
        let error = NSError(domain: "com.google.GIDSignIn", code: -5)
        XCTAssertNil(SignInErrorText.message(for: error))
    }

    func testAppAuthNetworkErrorGetsPlainSentence() {
        let error = NSError(domain: "org.openid.appauth.general", code: -5,
                            userInfo: [NSLocalizedDescriptionKey: "Connection error making token request to 'https://oauth2.googleapis.com/token'"])
        XCTAssertEqual(SignInErrorText.message(for: error), L("Belum bisa masuk. Periksa internetmu lalu coba lagi."))
    }

    func testWrappedURLErrorGetsPlainSentence() {
        let inner = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
        let error = NSError(domain: "com.google.GIDSignIn", code: -4, userInfo: [NSUnderlyingErrorKey: inner])
        XCTAssertEqual(SignInErrorText.message(for: error), L("Belum bisa masuk. Periksa internetmu lalu coba lagi."))
    }

    func testOtherErrorsNeverShowTechnicalText() {
        let error = NSError(domain: "x", code: 1, userInfo: [NSLocalizedDescriptionKey: "Technical failure 0x1"])
        XCTAssertEqual(SignInErrorText.message(for: error), L("Belum bisa masuk. Coba lagi sebentar lagi."))
    }
}
