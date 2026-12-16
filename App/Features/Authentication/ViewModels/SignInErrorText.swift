import Foundation

/// What the sign-in screen shows when Google, Apple or Supabase fails.
/// The SDKs' own text is technical and in English ("Connection error making token request to ..."), so it is
/// never shown: a connection problem and any other failure each get one plain sentence, and a person closing
/// Google's sheet gets no message at all.
enum SignInErrorText {
    private static let googleDomain = "com.google.GIDSignIn"
    private static let googleCanceled = -5
    private static let appAuthDomain = "org.openid.appauth.general"
    private static let appAuthNetworkError = -5

    private static let offlineCodes = [
        NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorTimedOut,
        NSURLErrorCannotConnectToHost, NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed,
        NSURLErrorDataNotAllowed, NSURLErrorSecureConnectionFailed,
    ]

    /// nil = say nothing (the person cancelled).
    static func message(for error: Error) -> String? {
        let ns = error as NSError
        if ns.domain == googleDomain, ns.code == googleCanceled { return nil }
        if isConnectionProblem(ns) { return L("Belum bisa masuk. Periksa internetmu lalu coba lagi.") }
        return L("Belum bisa masuk. Coba lagi sebentar lagi.")
    }

    /// For analytics: `cancelled`, `network` or `other`, never the SDK text.
    static func analyticsKind(for error: Error) -> AnalyticsValue {
        if error is CancellationError { return "cancelled" }
        let ns = error as NSError
        if ns.domain == googleDomain, ns.code == googleCanceled { return "cancelled" }
        return isConnectionProblem(ns) ? "network" : "other"
    }

    /// Looks through the underlying errors too: AppAuth wraps the URLSession error.
    private static func isConnectionProblem(_ error: NSError, depth: Int = 0) -> Bool {
        if error.domain == NSURLErrorDomain, offlineCodes.contains(error.code) { return true }
        if error.domain == appAuthDomain, error.code == appAuthNetworkError { return true }
        guard depth < 4, let inner = error.userInfo[NSUnderlyingErrorKey] as? NSError else { return false }
        return isConnectionProblem(inner, depth: depth + 1)
    }
}
