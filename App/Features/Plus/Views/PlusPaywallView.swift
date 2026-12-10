import SwiftUI
import StoreKit

/// Why the paywall is shown. The offer reads the same for every reason.
enum PlusReason: Identifiable, Equatable {
    case moneyWallets, investmentWallets, categories(CategoryType), budgets, workspaces, notifications, receiptPhoto, pdfReport, aiHelp, general

    var id: String {
        switch self {
        case .categories(let type): "categories-\(type.rawValue)"
        default: "\(self)"
        }
    }
}

/// The legal pages the App Store asks for, in the language of the app. One base address, so moving the site is one edit.
enum LegalLinks {
    static let base = "https://sakuu.app"
    private static var english: Bool { AppLanguage.code == "en" }
    static var terms: URL { URL(string: base + (english ? "/en/terms" : "/syarat"))! }
    static var privacy: URL { URL(string: base + (english ? "/en/privacy" : "/privasi"))! }
}

/// Prices come from the App Store only. nil until the products loaded: nothing here is ever a sample number.
enum PlusPricing {
    @MainActor static func price(_ plan: PlusPlan) -> String? {
        PlusPurchases.shared.products[plan]?.displayPrice
    }
}

/// What setup does with the last step's paywall.
struct SetupOffer {
    let done: () -> Void
    let skip: () -> Void
}

/// Full-screen paywall (design 1g). Buying goes through StoreKit 2 (`PlusPurchases`).
struct PlusPaywallView: View {
    let reason: PlusReason
    /// Opened from Profil as a page of its own (back button, scrolls, one button at the bottom) instead of a sheet.
    var asPage = false
    /// The last step of setup: the same offer, with its own bar; a purchase or "Batal" hands control back to setup.
    var setup: SetupOffer?
    @Environment(\.dismiss) private var dismiss
    @State private var yearly = true
    /// The purchase went through.
    @State private var purchased = false
    @State private var isBuying = false
    @State private var purchaseError: String?
    /// Counts plan changes: the chosen price pulses once on each.
    @State private var pulse = 0
    @ObservedObject private var purchases = PlusPurchases.shared
    @State private var restoring = false

    /// The App Store's prices, written the same way in both languages: Rp179,000 in English, Rp179.000 in Indonesian.
    private func money(_ price: Decimal, _ product: Product) -> String {
        let locale = Locale(identifier: AppLanguage.code == "en" ? "en_ID" : "id_ID")
        return price.formatted(.currency(code: product.priceFormatStyle.currencyCode).presentation(.narrow)
            .precision(.fractionLength(0)).locale(locale))
    }
    private var yearlyPrice: String? { purchases.products[.yearly].map { money($0.price, $0) } }
    private var monthlyPrice: String? { purchases.products[.monthly].map { money($0.price, $0) } }
    private var chosenPrice: String? { yearly ? yearlyPrice : monthlyPrice }
    /// The prices are still coming from the App Store: the price lines show a placeholder instead of an empty space.
    private var loadingPrices: Bool { chosenPrice == nil && !purchases.productsFailed }
    /// What the yearly plan saves against twelve monthly payments. Only when both plans loaded and yearly really is cheaper.
    private var yearlySaving: String? {
        guard let m = purchases.products[.monthly], let y = purchases.products[.yearly], m.price * 12 > y.price else { return nil }
        return money(m.price * 12 - y.price, y)
    }
    /// "Gratis 7 hari, lalu ..." with the price when it is known.
    private var trialLine: String {
        guard let chosenPrice else { return L("Gratis 7 hari, lalu sesuai harga di App Store. Batalkan kapan saja.") }
        return yearly ? L("Gratis 7 hari, lalu %@ per tahun. Batalkan kapan saja.", chosenPrice)
                      : L("Gratis 7 hari, lalu %@ per bulan. Batalkan kapan saja.", chosenPrice)
    }

    var body: some View {
        withPurchaseUI(setup != nil ? AnyView(setupBody) : asPage ? AnyView(pageBody) : AnyView(sheetBody))
            .task { await purchases.loadProducts() }
    }

    /// The success screen, the error alert and the dismiss guard that both forms share.
    private func withPurchaseUI<V: View>(_ content: V) -> some View {
        content
            .overlay {
                if purchased {
                    PlusSuccessView(reason: reason) { dismiss() }
                        .transition(.opacity)
                }
            }
            .interactiveDismissDisabled(purchased || isBuying)
            .alert(purchaseError ?? "", isPresented: Binding(get: { purchaseError != nil }, set: { if !$0 { purchaseError = nil } })) {
                Button("OK", role: .cancel) {}
            }
    }

    /// The sheet: title and subtitle, the plan and price, the same Free vs Pro table as the page, and a bar with two actions.
    private var sheetBody: some View {
        VStack(alignment: .leading, spacing: 20) {
            offerHeader(titleSize: 22).stEnter(0)

            VStack(alignment: .leading, spacing: 0) {
                planSwitch
                priceBlock.padding(.top, 20)
                Text(trialLine)
                    .redacted(reason: loadingPrices ? .placeholder : [])
                    .font(.app(13)).foregroundStyle(Color.appTextSecondary).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            }
            .stEnter(1)

            PlanComparisonTable().stEnter(2)

            legalBlock
        }
        .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .filterSheet {
            SmartSheetFooter(primary: L("Coba gratis 7 hari"), isBusy: isBuying, secondary: Lx("Batal", en: "Not Now"),
                             onPrimary: { startTrial() }, onSecondary: { dismiss() })
        }
        .presentationDetents([.medium, .large])
    }

    /// Setup step 6: the sheet's content in a scroll view, the two actions pinned under it like the other steps.
    private var setupBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                offerHeader(titleSize: 28)
                VStack(alignment: .leading, spacing: 0) {
                    planSwitch
                    priceBlock.padding(.top, 20)
                    Text(trialLine)
                        .redacted(reason: loadingPrices ? .placeholder : [])
                        .font(.app(13)).foregroundStyle(Color.appTextSecondary).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                }
                PlanComparisonTable()
                legalBlock
            }
            .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SmartSheetFooter(primary: L("Coba gratis 7 hari"), isBusy: isBuying, secondary: Lx("Batal", en: "Not Now"),
                             onPrimary: { startTrial() }, onSecondary: { setup?.skip() })
                .padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 10)
                .background(Color.appBackground)
        }
    }

    private var renewalPhrase: String {
        switch (yearly, chosenPrice) {
        case (true, let p?): L("setiap tahun sebesar %@", p)
        case (false, let p?): L("setiap bulan sebesar %@", p)
        case (true, nil): L("setiap tahun")
        case (false, nil): L("setiap bulan")
        }
    }

    /// Auto-renewal terms and the links the App Store asks for.
    private var legalBlock: some View {
        VStack(spacing: 0) {
            Text(L("Langganan diperpanjang otomatis %@ kecuali dimatikan minimal 24 jam sebelum periode berakhir. Pembayaran ditagih ke Apple ID. Kelola atau batalkan di Pengaturan App Store.",
                   renewalPhrase))
                .font(.app(11)).foregroundStyle(Color.appTextTertiary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.top, 12)
            HStack(spacing: 16) {
                Link("Syarat", destination: LegalLinks.terms)
                Link("Kebijakan Privasi", destination: LegalLinks.privacy)
                Button { restore() } label: { Text(restoring ? L("Memeriksa...") : L("Pulihkan pembelian")) }.disabled(restoring || isBuying)
            }
            .font(.app(12, weight: .medium)).foregroundStyle(Color.appTextSecondary).frame(maxWidth: .infinity).padding(.top, 8)
        }
    }

    // MARK: Page (Profil › Coba Sakuu Pro): the same offer as the sheet, full screen

    private func offerHeader(titleSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(pageTitle).font(.app(titleSize, weight: .bold)).tracking(-0.5).fixedSize(horizontal: false, vertical: true)
            Text(L("Sakuu Pro membuka semua batas dan mencatat otomatis dari bank dan struk."))
                .font(.app(15)).foregroundStyle(Color.appTextSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var pageTitle: AttributedString {
        let name = "Sakuu Pro"
        var text = AttributedString(L("Coba Sakuu Pro"))
        if let range = text.range(of: name) { text[range].foregroundColor = Color.appPrimary }
        return text
    }

    private var pageBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                offerHeader(titleSize: 28).stEnter(0)

                VStack(alignment: .leading, spacing: 0) {
                    planSwitch
                    priceBlock.padding(.top, 20)
                }
                .stEnter(1)

                PlanComparisonTable().stEnter(2)

                legalBlock

            }
            .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(Color.appBackground)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                PrimaryButton(title: L("Coba gratis 7 hari"), isLoading: isBuying) { startTrial() }
                Text(trialLine)
                    .redacted(reason: loadingPrices ? .placeholder : [])
                    .font(.app(13)).foregroundStyle(Color.appTextSecondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 8)
            .background(Color.appBackground)
        }
        .navigationBarTitleDisplayMode(.inline)
    }


    /// US3: the purchase goes through the App Store. Cancelling or failing leaves the user where they were; a
    /// pending purchase (Ask to Buy) says so. Internal builds with no products fall back to the test switch.
    private func startTrial() {
        isBuying = true
        Task {
            defer { isBuying = false }
            await purchases.loadProducts()
            if purchases.products.isEmpty, PlusStore.isInternalBuild { await startTestTrial(); return }
            switch await purchases.purchase(yearly ? .yearly : .monthly) {
            case .success: if let setup { setup.done() } else { withAnimation(.easeOut(duration: 0.3)) { purchased = true } }
            case .cancelled: break
            case .pending: purchaseError = L("Pembelian menunggu persetujuan. Sakuu Pro terbuka begitu disetujui.")
            case .failed: purchaseError = purchases.productsFailed
                ? L("Sakuu Pro belum bisa dibeli. Kami kabari saat sudah dibuka.")
                : L("Pembelian belum berhasil. Kamu belum ditagih apa pun. Coba lagi sebentar lagi.") + " (\(purchases.failureCode))"
            }
        }
    }

    private func restore() {
        restoring = true
        Task {
            defer { restoring = false }
            if await purchases.restore() { if let setup { setup.done() } else { withAnimation(.easeOut(duration: 0.3)) { purchased = true } } }
            else { purchaseError = L("Tidak ada langganan Sakuu Pro di Apple ID ini.") }
        }
    }

    private func startTestTrial() async {
        do {
            try await SupabaseSDK.setTestPlusState("trial7")
            let session = try await SupabaseSDK.client.auth.session
            _ = try await SupabaseSDK.fetchProfile(authUserId: session.user.id)
            if let setup { setup.done() } else { withAnimation(.easeOut(duration: 0.3)) { purchased = true } }
        } catch {
            purchaseError = "\(error)".contains("test_plus_off")
                ? L("Sakuu Pro belum bisa dibeli. Kami kabari saat sudah dibuka.")
                : L("Pembelian belum berhasil. Kamu belum ditagih apa pun. Coba lagi sebentar lagi.")
        }
    }

    /// Tahunan and Bulanan in one switch. Tahunan always carries "Paling hemat", chosen or not, because it is the better price.
    private var planSwitch: some View {
        HStack(spacing: 0) {
            segment(L("Tahunan"), selected: yearly, best: true) { yearly = true; pulse += 1 }
            segment(L("Bulanan"), selected: !yearly, best: false) { yearly = false; pulse += 1 }
        }
        .padding(3)
        .background(Color.stChip, in: RoundedRectangle(cornerRadius: 14))
    }

    private func segment(_ title: String, selected: Bool, best: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).font(.app(15, weight: selected ? .semibold : .regular)).lineLimit(1)
                if best {
                    Text("Paling hemat").font(.app(11, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                        .padding(.horizontal, 7).padding(.vertical, 2).background(Color.appPrimary, in: Capsule())
                        .overlay { Shine().clipShape(Capsule()) }
                }
            }
            .foregroundStyle(selected ? Color.appText : Color.appTextSecondary)
            .frame(maxWidth: .infinity).frame(height: 44)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 11).fill(Color.appBackground)
                        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(best ? Color.appPrimary : Color.appBorder.opacity(0.6), lineWidth: best ? 1.5 : 1))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.32, bounce: 0.2), value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// One price at a time: the chosen plan's, with what it works out to.
    private var priceBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                // the chosen price pulses once each time the plan changes
                Text(chosenPrice ?? (loadingPrices ? "Rp179.000" : "–")).font(.app(44, weight: .light)).tracking(-1).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Color.appText)
                    .redacted(reason: loadingPrices ? .placeholder : [])
                    .keyframeAnimator(initialValue: 1.0, trigger: pulse) { content, scale in
                        content.scaleEffect(scale, anchor: .leading)
                    } keyframes: { _ in
                        CubicKeyframe(1.04, duration: 0.21)
                        CubicKeyframe(1.0, duration: 0.21)
                    }
                Text("/ " + (yearly ? L("tahun") : L("bulan"))).font(.app(16)).foregroundStyle(Color.appTextSecondary)
            }
            if yearly, let saving = yearlySaving {
                Text(L("Hemat %@ dibanding 12 kali bayar bulanan.", saving)).font(.app(13)).foregroundStyle(Color.appTextSecondary)
            } else if yearly, loadingPrices {
                Text(L("Hemat %@ dibanding 12 kali bayar bulanan.", "Rp49.000")).font(.app(13)).foregroundStyle(Color.appTextSecondary)
                    .redacted(reason: .placeholder)
            } else if !yearly {
                Text(L("Ditagih tiap bulan")).font(.app(13)).foregroundStyle(Color.appTextSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeOut(duration: 0.2), value: yearly)
    }
}

/// The light that sweeps across "Paling hemat" every 2.6 s, starting 0.9 s in (the design's "shine").
private struct Shine: View {
    private let start = Date()

    var body: some View {
        TimelineView(.animation) { context in
            let elapsed = context.date.timeIntervalSince(start) - 0.9
            let phase = elapsed < 0 ? 1.0 : elapsed.truncatingRemainder(dividingBy: 2.6) / 2.6
            // 0-55% of the cycle moves the light from the right to the left edge; the rest it rests off the pill
            let position = 160 - 280 * min(phase / 0.55, 1)
            GeometryReader { proxy in
                LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: .white.opacity(0.6), location: 0.5),
                                       .init(color: .clear, location: 0.65)], startPoint: .leading, endPoint: .trailing)
                    .frame(width: proxy.size.width * 2.5)
                    .offset(x: (proxy.size.width - proxy.size.width * 2.5) * position / 100)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Motion helpers

/// CSS-like motion: every animation in the design is a function of the seconds since its scene began.
private enum Mo {
    static func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }
    /// Ease-out close to cubic-bezier(.2,.9,.25,1).
    static func ease(_ x: Double) -> Double { 1 - pow(1 - clamp(x), 3.2) }
    /// An animation of `dur` ms that starts after `delay` ms, held before and after ("both").
    static func p(_ t: Double, _ delay: Double, _ dur: Double) -> Double { ease((t * 1000 - delay) / dur) }
    /// Keyframes over the scene's 4.8 s: stops are (percent, value), linear in between.
    static func kf(_ t: Double, _ stops: [(Double, Double)]) -> Double {
        let f = t / 4.8 * 100
        guard let first = stops.first, let last = stops.last else { return 0 }
        if f <= first.0 { return first.1 }
        if f >= last.0 { return last.1 }
        for i in 1..<stops.count where f <= stops[i].0 {
            let a = stops[i - 1], b = stops[i]
            return a.1 + (b.1 - a.1) * (f - a.0) / (b.0 - a.0)
        }
        return last.1
    }

    struct Fx { var o = 1.0, x = 0.0, y = 0.0, s = 1.0, r = 0.0 }

    static func s1(_ t: Double) -> Fx { Fx(o: kf(t, [(0, 0), (6, 1), (30, 1), (38, 0)]), y: kf(t, [(0, -20), (6, 0), (30, 0), (38, -6)]), s: kf(t, [(0, 1), (30, 1), (38, 0.9)])) }
    static func s2(_ t: Double) -> Fx { Fx(o: kf(t, [(0, 0), (30, 0), (36, 1), (44, 1), (50, 0)]), y: kf(t, [(0, 8), (30, 8), (36, 0)]), s: kf(t, [(0, 1), (44, 1), (50, 0.9)])) }
    static func s3(_ t: Double) -> Fx { Fx(o: kf(t, [(0, 0), (46, 0), (54, 1), (94, 1), (100, 0)]), y: kf(t, [(0, 14), (46, 14), (54, 0)])) }
    static func out(_ t: Double) -> Double { kf(t, [(0, 1), (40, 1), (48, 0)]) }
    static func inn(_ t: Double) -> Fx { Fx(o: kf(t, [(0, 0), (44, 0), (54, 1)]), y: kf(t, [(0, 6), (44, 6), (54, 0)])) }
    static func btnOut(_ t: Double) -> Double { kf(t, [(0, 1), (70, 1), (74, 0)]) }
    static func btnIn(_ t: Double) -> Fx { Fx(o: kf(t, [(0, 0), (72, 0), (78, 1)]), s: kf(t, [(0, 0.7), (72, 0.7), (78, 1)])) }
    /// Fade up from 14 pt.
    static func hin(_ t: Double, _ delay: Double, _ dur: Double) -> Fx { let u = p(t, delay, dur); return Fx(o: u, y: 14 * (1 - u)) }
    static func slideL(_ t: Double, _ delay: Double, _ dur: Double) -> Fx { let u = p(t, delay, dur); return Fx(o: u, x: -30 * (1 - u)) }
    /// Fade up from 14 pt (the design's "rise").
    static func rise(_ t: Double, _ delay: Double, _ dur: Double) -> Fx { hin(t, delay, dur) }
    /// Fade in from 10 pt down at 92% size ("tileIn").
    static func tile(_ t: Double, _ delay: Double, _ dur: Double) -> Fx { let u = p(t, delay, dur); return Fx(o: u, y: 10 * (1 - u), s: 0.92 + 0.08 * u) }
    /// Scale 0 to 1.15 and settle at 1.
    static func pop(_ t: Double, _ delay: Double, _ dur: Double) -> Fx {
        let u = clamp((t * 1000 - delay) / dur)
        return Fx(o: min(1, u / 0.6), s: u < 0.6 ? 1.15 * u / 0.6 : 1.15 - 0.15 * (u - 0.6) / 0.4)
    }
}

/// "Selamat datang di Saku Plus" (design 2a): a circle pops, its check is drawn, two rings and 22 particles spread,
/// the features tick on one by one and the next step slides in.
private struct PlusSuccessView: View {
    let reason: PlusReason
    let onDone: () -> Void
    @State private var start = Date()

    private let particles: [(x: Double, y: Double, size: CGFloat, round: Bool, color: Int, delay: Double)] = (0..<22).map { i in
        let angle = Double(i) / 22 * .pi * 2 + Double(i % 2) * 0.2
        let dist = 70 + Double(i * 37 % 50)
        return (cos(angle) * dist, sin(angle) * dist, i % 3 == 0 ? 8 : 5, i % 4 != 2, i % 4, 480 + Double(i % 5) * 30)
    }

    private var tiles: [(String, String)] { [
        ("infinity", L("Tanpa batas")), ("bell.badge", L("Notifikasi bank")), ("camera", L("Foto struk")),
        ("doc.richtext", L("Laporan PDF")), ("sparkles", L("AI tanpa batas")),
    ] }

    private var cta: String {
        switch reason {
        case .moneyWallets, .investmentWallets: L("Lanjut tambah dompet")
        case .categories: L("Lanjut tambah kategori")
        case .budgets: L("Lanjut tambah budget")
        default: L("Selesai")
        }
    }

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSince(start)
            ScrollView {
                VStack(spacing: 0) {
                    celebration(t).frame(width: 104, height: 104).padding(.top, 70)
                    Text("Sakuu Pro").font(.app(13, weight: .semibold)).foregroundStyle(Color.appPrimary)
                        .padding(.horizontal, 12).padding(.vertical, 4).background(Color.appPrimary.opacity(0.12), in: Capsule())
                        .fx(Mo.rise(t, 900, 480)).padding(.top, 22)
                    Text("Selamat datang di Sakuu Pro").font(.app(30, weight: .bold)).tracking(-0.4).multilineTextAlignment(.center)
                        .foregroundStyle(Color.appText).fx(Mo.rise(t, 1000, 480)).padding(.top, 14)
                    Text("Pilihan yang cerdas untuk keuanganmu. Semua sudah terbuka di setiap perangkat akunmu.")
                        .font(.app(15)).foregroundStyle(Color.appTextSecondary).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true).fx(Mo.rise(t, 1100, 480)).padding(.top, 8)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(Array(tiles.enumerated()), id: \.offset) { i, tile in
                            VStack(alignment: .leading, spacing: 8) {
                                Image(systemName: tile.0).font(.system(size: 19)).foregroundStyle(Color.appPrimary)
                                Text(tile.1).font(.app(12, weight: .medium)).foregroundStyle(Color.appText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading).padding(.horizontal, 10).padding(.vertical, 12)
                            .background(Color.stChip, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(alignment: .topTrailing) {
                                Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                                    .frame(width: 16, height: 16).background(Color.appPrimary, in: Circle()).padding(8)
                                    .fx(Mo.pop(t, 1450 + Double(i) * 90, 340))
                            }
                            .fx(Mo.tile(t, 1250 + Double(i) * 90, 420))
                        }
                    }
                    .padding(.top, 20)
                    HStack(spacing: 12) {
                        Image(systemName: "bolt").font(.system(size: 18)).foregroundStyle(Color.appPrimary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Langkah pertama yang disarankan").font(.app(14, weight: .semibold)).foregroundStyle(Color.appText)
                            Text("Aktifkan catat dari notifikasi bank").font(.app(13)).foregroundStyle(Color.appTextSecondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.appTextTertiary)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 14)
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.appBorder.opacity(0.6), lineWidth: 1))
                    .fx(Mo.rise(t, 1900, 460)).padding(.top, 14)
                    PrimaryButton(title: cta, action: onDone).fx(Mo.rise(t, 2100, 480)).padding(.top, 24)
                }
                .padding(.horizontal, 24).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .background(Color.paywallSurface)
        .onAppear { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }

    private func celebration(_ t: Double) -> some View {
        let cols: [Color] = [Color.appPrimary, Color.appSecondary, Color.appInvestment, Color.appText]
        return ZStack {
            ForEach(0..<2, id: \.self) { i in
                let u = Mo.clamp((t * 1000 - (500 + Double(i) * 300)) / 1400)
                Circle().stroke(Color.appPrimary, lineWidth: 2).scaleEffect(0.85 + 1.25 * Mo.ease(u))
                    .opacity(u <= 0 ? 0 : 0.55 * (1 - Mo.ease(u)))
            }
            ForEach(0..<particles.count, id: \.self) { i in
                let pt = particles[i]
                let u = Mo.clamp((t * 1000 - pt.delay) / 1100), e = Mo.ease(u)
                RoundedRectangle(cornerRadius: pt.round ? pt.size : 2).fill(cols[pt.color])
                    .frame(width: pt.size, height: pt.size)
                    .scaleEffect(0.2 + 0.8 * e).offset(x: pt.x * e, y: pt.y * e)
                    .opacity(u <= 0 ? 0 : (u < 0.15 ? u / 0.15 : 1 - Mo.clamp((u - 0.15) / 0.85)))
            }
            Circle().fill(Color.appPrimary)
                .scaleEffect(Mo.pop(t, 150, 520).s * (1 + 0.04 * sin(max(0, t - 1.6) / 2.8 * .pi * 2) * (t > 1.6 ? 1 : 0)))
                .opacity(Mo.pop(t, 150, 520).o)
            Path { path in
                path.move(to: CGPoint(x: 12, y: 24)); path.addLine(to: CGPoint(x: 20, y: 32)); path.addLine(to: CGPoint(x: 35, y: 15))
            }
            .trim(from: 0, to: Mo.p(t, 560, 420))
            .stroke(.white, style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
            .frame(width: 46, height: 46)
        }
    }
}

private extension View {
    func fx(_ f: Mo.Fx) -> some View {
        opacity(f.o).scaleEffect(f.s).rotationEffect(.degrees(f.r)).offset(x: f.x, y: f.y)
    }
}

private extension Color {
    /// The paywall's own surface (the design's "surface-dialog"): white, or #1C1C1E in dark.
    static let paywallSurface = Color(light: 0xFFFFFF, dark: 0x1C1C1E)
}

private extension Color {
    /// A simple cross-fade between two colors (the switch track turning grey).
    func blended(with other: Color, amount: Double) -> Color {
        let a = UIColor(self).resolvedColor(with: .current), b = UIColor(other).resolvedColor(with: .current)
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0, br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa); b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        let u = CGFloat(amount)
        return Color(red: ar + (br - ar) * u, green: ag + (bg - ag) * u, blue: ab + (bb - ab) * u)
    }
}

extension View {
    /// Presents the Plus paywall for `reason` (nil = closed): full screen from Profil, a sheet over the
    /// screen the user came from when a limit or a Plus feature opened it (design 1g and 1h).
    /// A guest cannot buy: the link-account sheet opens instead.
    func plusOffer(_ reason: Binding<PlusReason?>) -> some View { modifier(PlusOfferModifier(reason: reason)) }
}

private struct PlusOfferModifier: ViewModifier {
    @Binding var reason: PlusReason?
    @EnvironmentObject private var authViewModel: AuthViewModel

    func body(content: Content) -> some View {
        let guest = authViewModel.currentUser?.isGuest == true
        let full = Binding<PlusReason?>(get: { !guest && reason == .general ? .general : nil }, set: { reason = $0 })
        let sheet = Binding<PlusReason?>(get: { guest || reason == .general ? nil : reason }, set: { reason = $0 })
        return content
            .fullScreenCover(item: full) { PlusPaywallView(reason: $0) }
            .sheet(item: sheet) { PlusPaywallView(reason: $0) }
            .onChange(of: reason) { _, new in
                guard new != nil, guest else { return }
                reason = nil
                authViewModel.startGuestLink(reason: .plus)
            }
    }
}
