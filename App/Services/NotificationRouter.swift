import SwiftUI
import UserNotifications

/// Handles taps on the overdue-bill notification: "Belum" snoozes it until tomorrow morning,
/// "Sudah, catat" (or the notification itself) asks Beranda to open Catat tagihan for that card.
@MainActor
final class NotificationRouter: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()

    /// The card whose bill the user wants to record; Beranda clears it once the sheet is open.
    @Published var pendingCardId: String?
    /// Set when the user taps the "new drafts" notification; Beranda opens Konfirmasi transaksi and clears it.
    @Published var opensDrafts = false
    /// Set when the user taps "setujui baca gambar" from the share extension; Beranda opens the agreement sheet and clears it.
    /// The investment wallet whose "Perbarui nilai" the user was reminded of; Dompet opens it and clears this.
    @Published var pendingInvestmentId: String?

    /// The reminder is about a card or wallet of another Workspace: open that one first, so the sheet finds it.
    static func openSpace(_ id: String?) {
        guard let id = SpaceStore.normalized(id), id != SpaceStore.activeSpaceId,
              let space = WorkspaceStore.shared.spaces.first(where: { $0.id.uuidString.lowercased() == id }) else { return }
        WorkspaceStore.shared.open(space)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    /// Uses the completion-handler form and calls it on the main thread on purpose: when the `async` form
    /// finished on a background thread, UIKit's snapshot step after the tap asserted "main thread" and the
    /// app aborted (every notification tap crashed, visible in the device crash logs).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let content = response.notification.request.content
        let route = content.userInfo["route"] as? String
        let category = content.categoryIdentifier
        let cardId = content.userInfo["cardId"] as? String
        let investmentId = content.userInfo["accountId"] as? String
        let statementTime = content.userInfo["statementDate"] as? Double ?? 0
        let spaceId = content.userInfo["spaceId"] as? String
        let action = response.actionIdentifier
        let requestId = response.notification.request.identifier
        let title = content.title
        let body = content.body
        nonisolated(unsafe) let finish = completionHandler

        Task { @MainActor in
            defer { finish() }
            if route == DraftNotifier.route {
                Analytics.track(.notificationOpened, ["kind": "draft_new"])
                NotificationRouter.shared.opensDrafts = true
                return
            }
            if route == NotificationManager.investmentRoute, let investmentId {
                Analytics.track(.notificationOpened, ["kind": "investment"])
                NotificationRouter.openSpace(spaceId)
                NotificationRouter.shared.pendingInvestmentId = investmentId
                return
            }
            if category == NotificationManager.lateCategory {
                Analytics.track(.notificationOpened, ["kind": "card_late"])
            } else if requestId.hasPrefix("subscription-") {
                Analytics.track(.notificationOpened, ["kind": "subscription"])
            } else if requestId.hasPrefix("draft") {
                Analytics.track(.notificationOpened, ["kind": "draft_reminder"])
            } else {
                Analytics.track(.notificationOpened, ["kind": "card_due"])
            }
            guard category == NotificationManager.lateCategory, let cardId else { return }
            if action == NotificationManager.notYetAction {
                await NotificationManager.shared.snoozeLateReminder(
                    cardId: cardId, statementDate: Date(timeIntervalSince1970: statementTime), title: title, body: body, spaceId: spaceId)
            } else {
                NotificationRouter.openSpace(spaceId)
                NotificationRouter.shared.pendingCardId = cardId
            }
        }
    }
}

/// Installs the notification delegate before the first notification can arrive.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
        NotificationManager.shared.registerCategories()
        _ = UIViewController.sakuWatchesPops
        return true
    }
}
