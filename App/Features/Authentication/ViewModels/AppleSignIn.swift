import AuthenticationServices
import CryptoKit
import UIKit

/// What Apple returns for Supabase: the signed token, the nonce it was bound to, and the name (Apple sends it on the first sign-in only).
struct AppleCredential: Sendable {
    let idToken: String
    let nonce: String
    let fullName: String?
}

/// The native "Sign in with Apple" sheet. One request at a time; the callbacks arrive on the main queue.
final class AppleSignIn: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding, @unchecked Sendable {
    private var continuation: CheckedContinuation<AppleCredential, Error>?
    private var rawNonce = ""
    private var controller: ASAuthorizationController?

    /// Shows the Apple sheet. Throws `CancellationError` when the person closes it.
    @MainActor
    func request() async throws -> AppleCredential {
        rawNonce = Self.randomNonce()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(rawNonce)
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        self.controller = controller
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            controller.performRequests()
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let apple = authorization.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = apple.identityToken, let token = String(data: tokenData, encoding: .utf8) else {
            finish(.failure(URLError(.badServerResponse)))
            return
        }
        let name = apple.fullName.map { PersonNameComponentsFormatter().string(from: $0) }
        finish(.success(AppleCredential(idToken: token, nonce: rawNonce, fullName: (name?.isEmpty ?? true) ? nil : name)))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        if (error as? ASAuthorizationError)?.code == .canceled {
            finish(.failure(CancellationError()))
        } else {
            finish(.failure(error))
        }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }

    private func finish(_ result: Result<AppleCredential, Error>) {
        continuation?.resume(with: result)
        continuation = nil
        controller = nil
    }

    private static func randomNonce(length: Int = 32) -> String {
        let characters = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        return String((0..<length).map { _ in characters[Int.random(in: 0..<characters.count)] })
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
