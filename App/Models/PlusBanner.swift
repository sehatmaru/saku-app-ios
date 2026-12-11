import Foundation

/// The one banner Beranda may show about Saku Plus (design "Plus B Status" 5a). Priority: grace period, then the
/// last two days of a trial. AI-help and referral banners come with their servers.
struct PlusBanner: Equatable {
    enum Kind: Equatable { case grace, trialEnding(days: Int) }

    let kind: Kind
    /// Closing a banner hides it for the same situation only; a new day or state shows it again.
    let key: String
    let title: String
    let body: String
    let action: String

    @MainActor static func pick(for entitlement: Entitlement, now: Date = Date(), dismissed: Set<String>) -> PlusBanner? {
        let until = entitlement.until.map(AccountDeletion.dayText) ?? ""
        let banner: PlusBanner?
        switch entitlement.phase(at: now) {
        case .grace: banner = make(.grace, until: until)
        case .trial:
            // calendar days, not 24-hour blocks: a trial ending tonight is "today", not "tomorrow"
            switch calendarDaysLeft(until: entitlement.until, now: now) {
            case 0: banner = make(.trialEnding(days: 0), until: until, plan: entitlement.plan,
                                  clock: clockText(entitlement.until), remaining: remainingText(entitlement.until, now: now))
            case 1: banner = make(.trialEnding(days: 1), until: until, plan: entitlement.plan)
            case 2: banner = make(.trialEnding(days: 2), until: until, plan: entitlement.plan)
            default: banner = nil
            }
        default: banner = nil
        }
        guard let banner, !dismissed.contains(banner.key) else { return nil }
        return banner
    }

    private static func calendarDaysLeft(until: Date?, now: Date) -> Int {
        guard let until else { return 99 }
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: until)).day ?? 99
    }

    private static func clockText(_ date: Date?) -> String {
        guard let date else { return "" }
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    /// "5 jam" or, in the last hour, "40 menit".
    private static func remainingText(_ date: Date?, now: Date) -> String {
        guard let date else { return "" }
        let minutes = max(1, Int(date.timeIntervalSince(now) / 60))
        return minutes >= 60 ? L("%lld jam", minutes / 60) : L("%lld menit", minutes)
    }

    /// The banner for a situation; also used to preview it in test builds.
    @MainActor static func make(_ kind: Kind, until: String, plan: PlusPlan = .yearly, clock: String = "", remaining: String = "") -> PlusBanner? {
        let price = PlusPricing.price(plan)
        let yearly = plan == .yearly
        return switch kind {
        case .grace:
            PlusBanner(kind: .grace, key: "grace-\(until)", title: L("Pembayaran belum berhasil"),
                       body: L("Sakuu Pro tetap terbuka sampai %@. Perbarui metode pembayaran di App Store.", until),
                       action: L("Perbarui pembayaran"))
        case .trialEnding(days: 2):
            PlusBanner(kind: kind, key: "trial-2-\(until)", title: L("Trial berakhir 2 hari lagi"),
                       body: price.map { yearly
                               ? L("Setelah %@, %@ per tahun ditagih lewat App Store. Batalkan kapan saja sebelumnya.", until, $0)
                               : L("Setelah %@, %@ per bulan ditagih lewat App Store. Batalkan kapan saja sebelumnya.", until, $0) }
                           ?? L("Setelah %@, Sakuu Pro ditagih lewat App Store. Batalkan kapan saja sebelumnya.", until),
                       action: L("Lihat detail"))
        case .trialEnding(days: 1):
            PlusBanner(kind: kind, key: "trial-1-\(until)", title: L("Trial berakhir besok"),
                       body: price.map { yearly
                               ? L("Besok, %@, %@ ditagih untuk 1 tahun Sakuu Pro.", until, $0)
                               : L("Besok, %@, %@ ditagih untuk 1 bulan Sakuu Pro.", until, $0) }
                           ?? L("Besok, %@, Sakuu Pro ditagih lewat App Store.", until),
                       action: L("Kelola di App Store"))
        case .trialEnding(days: 0):
            PlusBanner(kind: kind, key: "trial-0-\(until)", title: L("Trial berakhir hari ini"),
                       body: L("Berakhir pukul %@ (%@ lagi). Setelah itu Sakuu Pro ditagih lewat App Store. Batalkan kapan saja sebelumnya.", clock, remaining),
                       action: L("Kelola di App Store"))
        case .trialEnding: nil
        }
    }
}
