import SafariServices
import SwiftUI

extension View {
    /// Opens the legal pages (privacy policy, terms) in an in-app Safari sheet instead of leaving the app.
    /// Works for `Link`, attributed-text links and `openURL`, and over sheets already on screen.
    func opensLegalLinksInApp() -> some View {
        environment(\.openURL, OpenURLAction { url in
            guard url.absoluteString.hasPrefix(LegalLinks.base) else { return .systemAction }
            Task { @MainActor in LegalSheet.present(url) }
            return .handled
        })
    }
}

@MainActor
private enum LegalSheet {
    static func present(_ url: URL) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard var top = scene?.keyWindow?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        let safari = SFSafariViewController(url: url)
        safari.preferredControlTintColor = UIColor(Color.appPrimary)
        top.present(safari, animated: true)
    }
}
