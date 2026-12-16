import Foundation

/// How often to be asked to update an investment's value. One interval for every investment wallet, set in Notifikasi.
enum InvestmentReminder: String, CaseIterable, Identifiable {
    case off, weekly, biweekly, monthly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: L("Mati")
        case .weekly: L("Mingguan")
        case .biweekly: L("Dua mingguan")
        case .monthly: L("Bulanan")
        }
    }

    /// The next 09:00 at least one interval after the last update; when that is already past (a stale value),
    /// the coming 09:00, so a late reminder speaks up soon instead of waiting a whole interval more.
    func nextFire(lastUpdated: Date?, now: Date = Date(), calendar: Calendar = .current) -> Date? {
        let days: Int
        switch self {
        case .off: return nil
        case .weekly: days = 7
        case .biweekly: days = 14
        case .monthly: days = 0
        }
        let base = lastUpdated ?? now
        let target = days > 0 ? calendar.date(byAdding: .day, value: days, to: base) : calendar.date(byAdding: .month, value: 1, to: base)
        guard let target,
              let planned = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: calendar.startOfDay(for: target)) else { return nil }
        if planned > now { return planned }
        let today = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: calendar.startOfDay(for: now))
        if let today, today > now { return today }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow)
    }
}

/// The old per-wallet choices (one setting per wallet, before Notifikasi had its own page). Only read once, by
/// `NotificationPrefs.migrateIfNeeded`, and wiped on sign-out.
enum InvestmentReminderStore {
    private static let prefix = "investmentReminder."
    private static let offeredKey = "investmentReminderOffered"

    static func chosenIntervals(defaults: UserDefaults = .standard) -> [InvestmentReminder] {
        defaults.dictionaryRepresentation().filter { $0.key.hasPrefix(prefix) }
            .compactMap { ($0.value as? String).flatMap(InvestmentReminder.init(rawValue:)) }.filter { $0 != .off }
    }

    static func clearAll(defaults: UserDefaults = .standard) {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix) { defaults.removeObject(forKey: key) }
        defaults.removeObject(forKey: offeredKey)
    }
}
