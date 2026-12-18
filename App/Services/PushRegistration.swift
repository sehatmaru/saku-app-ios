import Foundation
import Supabase
import UIKit
import UserNotifications

/// Tells the server which phone belongs to the signed-in account so announcements (Push Manager) can reach it.
/// The server only holds the token, language, build, time zone, permission and the "Pengumuman" choice (PRD Push Manager).
/// Debug builds talk to the old server project, which has no push tables, so they stay out of it.
@MainActor
enum PushRegistration {
    private static let tokenKey = "pushDeviceToken"
    private static let sentKey = "pushSentState"
    private static let sentAtKey = "pushSentAt"
    private static let defaults = UserDefaults.standard

    /// Sandbox or production: the one this build's APNs token belongs to. A build signed with a development profile
    /// (a Release build installed from Xcode) gets sandbox tokens; TestFlight and the App Store get production ones.
    static var environment: String {
        guard let path = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision"),
              let data = FileManager.default.contents(atPath: path) else { return "production" }
        let text = String(decoding: data, as: UTF8.self)
        return text.contains("<key>aps-environment</key>") && text.range(of: #"aps-environment</key>\s*<string>development"#, options: .regularExpression) != nil
            ? "sandbox" : "production"
    }

    /// Asks iOS for a token when notifications are allowed, and keeps the server's copy current. Cheap to call often.
    static func refresh() async {
        #if !DEBUG
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        if status == .authorized || status == .provisional || status == .ephemeral {
            UIApplication.shared.registerForRemoteNotifications()
        }
        await send(permission: status)
        #endif
    }

    static func tokenReceived(_ data: Data) {
        defaults.set(data.map { String(format: "%02x", $0) }.joined(), forKey: tokenKey)
        Task { await refresh() }
    }

    private struct Params: Encodable {
        let p_token: String, p_env: String, p_language: String, p_build: Int
        let p_timezone: String, p_permission: String, p_announcements: Bool
    }

    private static func send(permission: UNAuthorizationStatus) async {
        guard let token = defaults.string(forKey: tokenKey) else { return }
        let granted = permission == .authorized || permission == .provisional || permission == .ephemeral
        let params = Params(
            p_token: token, p_env: environment, p_language: AppLanguage.code == "en" ? "en" : "id",
            p_build: Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0,
            p_timezone: TimeZone.current.identifier,
            p_permission: granted ? "granted" : (permission == .denied ? "denied" : "unknown"),
            p_announcements: NotificationPrefs.isOn(.announcements))
        let state = [params.p_token, params.p_env, params.p_language, String(params.p_build), params.p_timezone,
                     params.p_permission, String(params.p_announcements)].joined(separator: "|")
        let last = defaults.double(forKey: sentAtKey)
        // same facts as last time: once an hour is enough to keep "last seen" fresh
        if defaults.string(forKey: sentKey) == state, Date().timeIntervalSince1970 - last < 3600 { return }
        guard (try? await SupabaseSDK.client.auth.session) != nil else { return }
        do {
            try await SupabaseSDK.client.rpc("register_push_device", params: params).execute()
            defaults.set(state, forKey: sentKey)
            defaults.set(Date().timeIntervalSince1970, forKey: sentAtKey)
        } catch {
            // the next app open tries again
        }
    }

    /// Before signing out: this phone stops receiving this account's announcements.
    static func unregister() async {
        #if !DEBUG
        guard let token = defaults.string(forKey: tokenKey) else { return }
        defaults.removeObject(forKey: sentKey)
        try? await SupabaseSDK.client.rpc("unregister_push_device", params: ["p_token": token]).execute()
        #endif
    }

    /// The phone tells the server what happened to one delivery: "opened" or "dismissed" ("received" comes from the extension).
    static func report(delivery: String, event: String) async {
        guard UUID(uuidString: delivery) != nil else { return }
        try? await SupabaseSDK.client.rpc("push_report", params: ["p_delivery": delivery, "p_event": event]).execute()
    }
}
