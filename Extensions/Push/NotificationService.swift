import UserNotifications

/// Runs when an announcement arrives (the payload has mutable-content). It tells the server the phone received it, then hands the
/// notification on unchanged. It never touches the text and never waits longer than the system allows.
final class NotificationService: UNNotificationServiceExtension {
    private var handler: ((UNNotificationContent) -> Void)?
    private var content: UNMutableNotificationContent?

    // Release builds are the only ones that receive announcements, so only the production project is named here.
    private static let endpoint = "https://osafrqathjokmmojhuoc.supabase.co/rest/v1/rpc/push_report"
    private static let key = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im9zYWZycWF0aGpva21tb2podW9jIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY3NzIzNTEsImV4cCI6MjExMjM0ODM1MX0.lorbcEcReh6S--rMUJSAKHl-2CmIAba3w9YkILV9JGs"

    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        handler = contentHandler
        content = request.content.mutableCopy() as? UNMutableNotificationContent
        guard let delivery = request.content.userInfo["d"] as? String, let url = URL(string: Self.endpoint) else {
            return finish()
        }
        var call = URLRequest(url: url, timeoutInterval: 20)
        call.httpMethod = "POST"
        call.setValue(Self.key, forHTTPHeaderField: "apikey")
        call.setValue("Bearer " + Self.key, forHTTPHeaderField: "Authorization")
        call.setValue("application/json", forHTTPHeaderField: "Content-Type")
        call.httpBody = try? JSONSerialization.data(withJSONObject: ["p_delivery": delivery, "p_event": "received"])
        URLSession.shared.dataTask(with: call) { [weak self] _, _, _ in self?.finish() }.resume()
    }

    override func serviceExtensionTimeWillExpire() { finish() }

    private func finish() {
        if let handler, let content { handler(content) }
        handler = nil
    }
}
