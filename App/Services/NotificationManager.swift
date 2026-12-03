import Foundation
import UserNotifications

final class NotificationManager: @unchecked Sendable {
    static let shared = NotificationManager()
    private init() {}

    /// Which Workspace an account or subscription belongs to, set by `ReminderSync` when the person has shared ones.
    /// The text then names it and a tap can open it (T4). Personal items have no tag, so their text stays as it was.
    struct SpaceTag: Sendable { let id: String; let name: String }
    private let tagLock = NSLock()
    nonisolated(unsafe) private var tags: [String: SpaceTag] = [:]
    func setTags(_ new: [String: SpaceTag]) { tagLock.lock(); tags = new; tagLock.unlock() }
    private func tag(_ key: String) -> SpaceTag? { tagLock.lock(); defer { tagLock.unlock() }; return tags[key] }

    func requestPermissionIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    /// Drops every reminder still waiting (account reset).
    func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    private func identifier(for sub: CardSubscription) -> String {
        "subscription-\(sub.id)"
    }

    /// Three days before a renewal, so there's still time to cancel it.
    func schedule(for sub: CardSubscription) async {
        guard sub.isActive, let billingDate = sub.nextBillingDateAsDate else { return }
        let body = L("%@ diperpanjang 3 hari lagi sebesar %@. Batalkan sebelum itu kalau sudah tidak dipakai.", sub.name, sub.amount.formattedAsCurrency())
        await add(id: identifier(for: sub), title: L("Langganan: %@", sub.name), body: body, daysBefore: 3, date: billingDate, space: tag(sub.id))
    }

    /// Card bills still owed: a reminder three days and one day before the due date.
    func resyncCardDue(cards: [Account], statements: [CreditStatement]) async {
        let center = UNUserNotificationCenter.current()
        let stale = await center.pendingNotificationRequests().map(\.identifier)
            .filter { $0.hasPrefix("card-due-") || $0.hasPrefix(Self.latePrefix) }
        center.removePendingNotificationRequests(withIdentifiers: stale)
        let store = BillReminderStore()
        for (card, statement) in zip(cards, statements) where statement.remaining >= 1 {
            await scheduleLateReminder(card: card, statement: statement, store: store)
            let amount = statement.remaining.formattedAsCurrency()
            await add(id: "card-due-\(card.id)-3", title: L("Tagihan %@", card.name),
                      body: L("Tagihan %@ jatuh tempo 3 hari lagi.", amount), daysBefore: 3, date: statement.dueDate, space: tag(card.id))
            await add(id: "card-due-\(card.id)-1", title: L("Tagihan %@", card.name),
                      body: L("Tagihan %@ jatuh tempo besok. Bayar penuh supaya tidak kena bunga.", amount), daysBefore: 1, date: statement.dueDate, space: tag(card.id))
        }
        // The statement after this one: set now, so a card still gets reminded when the app isn't opened between
        // its cut-off and its due date. The amount isn't known yet, so the text sends the user to the app.
        for (card, statement) in zip(cards, statements) where card.balance >= 1 {
            let day = TransactionDates.dayMonth.string(from: statement.nextDueDate)
            await add(id: "card-due-next-\(card.id)-3", title: L("Tagihan %@", card.name),
                      body: L("Tagihan berikutnya jatuh tempo %@. Buka Sakuu untuk melihat jumlahnya.", day), daysBefore: 3, date: statement.nextDueDate, space: tag(card.id))
            await add(id: "card-due-next-\(card.id)-1", title: L("Tagihan %@", card.name),
                      body: L("Tagihan berikutnya jatuh tempo besok. Bayar penuh supaya tidak kena bunga."), daysBefore: 1, date: statement.nextDueDate, space: tag(card.id))
        }
    }

    static let latePrefix = "card-late-"
    static let lateCategory = "CARD_LATE"
    static let recordAction = "CARD_LATE_RECORD"
    static let notYetAction = "CARD_LATE_NOT_YET"

    /// "Sudah kamu bayar?" the morning after the due date; once overdue, only the wake-up the
    /// user asked for with "Belum".
    private func scheduleLateReminder(card: Account, statement: CreditStatement, store: BillReminderStore) async {
        let fireDay: Date
        let daysBefore: Int
        if statement.status == .overdue {
            guard let until = store.snoozedUntil(card: card.id, statementDate: statement.statementDate) else { return }
            fireDay = until
            daysBefore = 0
        } else {
            fireDay = statement.dueDate
            daysBefore = -1
        }
        let text = Self.lateText(card: card, statement: statement)
        await add(id: Self.latePrefix + card.id, title: text.title, body: text.body,
                  daysBefore: daysBefore, date: fireDay, category: Self.lateCategory,
                  userInfo: Self.lateInfo(cardId: card.id, statementDate: statement.statementDate), space: tag(card.id))
    }

    static func lateText(card: Account, statement: CreditStatement) -> (title: String, body: String) {
        (L("Tagihan %@ jatuh tempo %@", card.name, TransactionDates.dayMonth.string(from: statement.dueDate)),
         L("%@ belum tercatat lunas. Sudah kamu bayar?", statement.remaining.formattedAsCurrency()))
    }

    private static func lateInfo(cardId: String, statementDate: Date) -> [String: Any] {
        ["cardId": cardId, "statementDate": statementDate.timeIntervalSince1970]
    }

    /// "Belum": stay quiet until tomorrow 09:00 and ask again then.
    func snoozeLateReminder(cardId: String, statementDate: Date, title: String, body: String, spaceId: String? = nil) async {
        let wake = BillReminderStore.tomorrowMorning()
        BillReminderStore().snooze(card: cardId, statementDate: statementDate, until: wake)
        // "Ingatkan besok" only works with notifications on, so ask right when the user wants one.
        await requestPermissionIfNeeded()
        // the title already names the Workspace; only the id has to travel again
        var info = Self.lateInfo(cardId: cardId, statementDate: statementDate)
        if let spaceId { info["spaceId"] = spaceId }
        await add(id: Self.latePrefix + cardId, title: title, body: body, daysBefore: 0, date: wake,
                  category: Self.lateCategory, userInfo: info)
    }

    /// Registers the "Sudah, catat" / "Belum" buttons on the overdue-bill notification.
    func registerCategories() {
        let record = UNNotificationAction(identifier: Self.recordAction, title: L("Sudah, catat"), options: [.foreground])
        let notYet = UNNotificationAction(identifier: Self.notYetAction, title: L("Belum"), options: [])
        let category = UNNotificationCategory(identifier: Self.lateCategory, actions: [record, notYet],
                                              intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    // MARK: Investment value reminders (Fitur 7 US3)

    static let investmentPrefix = "investment-update-"
    static let investmentRoute = "investment-update"

    /// Whether the system will show notifications: .notDetermined is asked for when the user turns a reminder on.
    func notificationsDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// One reminder for one wallet, replacing the one waiting. No amounts in the text.
    func scheduleInvestmentReminder(account: Account, transactions: [Transaction]) async {
        let center = UNUserNotificationCenter.current()
        let id = Self.investmentPrefix + account.id
        center.removePendingNotificationRequests(withIdentifiers: [id])
        let interval = InvestmentReminderStore().interval(for: account.id)
        guard account.isInvestment, account.isActive else { return }
        let last = InvestmentSummary(account: account, transactions: transactions).lastUpdated
        guard let fire = interval.nextFire(lastUpdated: last) else { return }
        let age = last.map { max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: $0),
                                                                    to: Calendar.current.startOfDay(for: fire)).day ?? 0) }
        let body = age.map { L("%@ terakhir diperbarui %lld hari lalu", account.name, $0) } ?? L("Waktunya memperbarui nilai %@", account.name)
        await add(id: id, title: account.name, body: body, daysBefore: 0, date: fire,
                  userInfo: ["route": Self.investmentRoute, "accountId": account.id], space: tag(account.id))
    }

    /// Every investment wallet's reminder follows its last update; wallets that were archived or deleted lose theirs.
    func resyncInvestmentReminders(accounts: [Account], transactions: [Transaction]) async {
        let center = UNUserNotificationCenter.current()
        let live = Set(accounts.filter { $0.isInvestment && $0.isActive }.map { Self.investmentPrefix + $0.id })
        let stale = await center.pendingNotificationRequests().map(\.identifier)
            .filter { $0.hasPrefix(Self.investmentPrefix) && !live.contains($0) }
        center.removePendingNotificationRequests(withIdentifiers: stale)
        for account in accounts where account.isInvestment && account.isActive {
            await scheduleInvestmentReminder(account: account, transactions: transactions.filter {
                $0.accountId == account.id || $0.counterpartyAccountId == account.id })
        }
    }

    /// Signing out or deleting the account.
    func removeInvestmentReminders() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.investmentPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        InvestmentReminderStore().clearAll()
    }

    // MARK: Saku Plus trial (Epic 11 US5)

    static let plusTrialID = "plus-trial-ending"

    /// Two days before a trial ends (day 5 of 7) at 09:00; gone as soon as it is not a trial any more.
    func syncPlusTrialReminder(_ entitlement: Entitlement) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.plusTrialID])
        guard entitlement.status == .trial, let until = entitlement.until else { return }
        let price = await MainActor.run { PlusPricing.price(entitlement.plan) }
        let per = entitlement.plan == .monthly ? L("bulan") : L("tahun")
        let body = price.map { L("Setelah itu ditagih %@ per %@. Batalkan kapan saja di Pengaturan iPhone › Apple ID.", $0, per) }
            ?? L("Setelah itu ditagih sesuai harga di App Store. Batalkan kapan saja di Pengaturan iPhone › Apple ID.")
        await add(id: Self.plusTrialID, title: L("Trial Sakuu Plus berakhir 2 hari lagi"),
                  body: body,
                  daysBefore: 2, date: until)
    }

    /// A one-off reminder at 09:00, `daysBefore` days before `date`; skipped once that's past.
    private func add(id: String, title: String, body: String, daysBefore: Int, date: Date,
                     category: String? = nil, userInfo: [String: Any] = [:], space: SpaceTag? = nil) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let calendar = Calendar.current
        guard let day = calendar.date(byAdding: .day, value: -daysBefore, to: calendar.startOfDay(for: date)),
              let fireDate = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day),
              fireDate > Date() else { return }

        let content = UNMutableNotificationContent()
        content.title = space.map { "\(title) · \($0.name)" } ?? title
        content.body = body
        content.sound = .default
        if let category { content.categoryIdentifier = category }
        content.userInfo = space.map { userInfo.merging(["spaceId": $0.id]) { a, _ in a } } ?? userInfo
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    func cancel(for sub: CardSubscription) async {
        await UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier(for: sub)])
    }

    func resyncAll(subscriptions: [CardSubscription]) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let activeIds = Set(subscriptions.map { identifier(for: $0) })
        let toRemove = pending
            .map { $0.identifier }
            .filter { $0.hasPrefix("subscription-") && !activeIds.contains($0) }
        if !toRemove.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: toRemove)
        }
        for sub in subscriptions {
            await schedule(for: sub)
        }
    }
}
