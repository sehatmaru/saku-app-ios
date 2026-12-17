import SwiftUI

/// Profil › Langganan: the plan the account is on and where to manage it, in the paywall's style (states: free, trial, active, grace, ended). The picker for every state lives in Profil › Menu uji.
struct PlusStatusView: View {
    @ObservedObject private var plus = PlusStore.shared
    @ObservedObject private var purchases = PlusPurchases.shared
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.openURL) private var openURL
    @State private var paywall: PlusReason?
    @State private var failure: String?
    @StateObject private var restoreFlow = PlusRestoreFlow()

    private var phase: PlusPhase { plus.entitlement.phase() }
    private var onPlus: Bool { [.trial, .active, .grace].contains(phase) }
    private var until: String { plus.entitlement.until.map(AccountDeletion.dayText) ?? "" }
    private var userId: String { authViewModel.currentUser?.id ?? "" }
    private let subscriptionsURL = URL(string: "https://apps.apple.com/account/subscriptions")
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header.stEnter(0)
                if onPlus || phase == .ended {
                    planBlock.stEnter(1)
                    if let button = actionTitle {
                        PrimaryButton(title: button) { ctaTapped() }.stEnter(2)
                    }
                } else {
                    PrimaryButton(title: L("Coba Sakuu Pro")) { paywall = .general }.stEnter(1)
                }
                PlanComparisonTable().stEnter(3)
                VStack(alignment: .leading, spacing: 0) {
                    Divider().overlay(Color.appDivider).padding(.bottom, 2)
                    manageRow
                    if !onPlus {
                        Text("Data yang melebihi batas tetap aman dan tetap dipakai. Hanya penambahan baru yang tertahan.")
                            .font(.app(13)).foregroundStyle(Color.appTextTertiary).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                    }
                    legalLinks
                }
                .stEnter(4)
            }
            .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 40)
            .id(phase)
        }
        .scrollIndicators(.hidden)
        .background(Color.appBackground)
        .navigationTitle(L("Langganan"))
        .navigationBarTitleDisplayMode(.inline)
        .hidesSmartButton()
        .task { await purchases.loadProducts() }
        .plusOffer($paywall)
        .plusRestoreDialog(restoreFlow, done: {}, say: { failure = $0 })
        .alert(failure ?? "", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("Tutup", role: .cancel) {}
        }
    }

    // MARK: Header, in the paywall's voice: a bold title, the state as a line under it

    private var header: some View {
        let tag: String? = phase == .active ? L("Aktif") : phase == .grace ? L("Masa tenggang") : phase == .ended ? L("Berakhir") : nil
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text(onPlus || phase == .ended ? "Sakuu Pro" : L("Sakuu Gratis"))
                    .font(.app(28, weight: .bold)).tracking(-0.5)
                    .foregroundStyle(onPlus ? Color.appPrimary : Color.appText)
                if let tag {
                    Text(tag).font(.app(12, weight: .semibold)).lineLimit(1).fixedSize()
                        .foregroundStyle(phase == .grace ? Color.appWarning : Color.appTextSecondary)
                        .padding(.horizontal, 10).frame(height: 24).background(Color.appFill, in: Capsule())
                }
            }
            Text(subtitle).font(.app(15)).foregroundStyle(Color.appTextSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var subtitle: String {
        switch phase {
        case .trial: L("Uji coba gratis Sakuu Pro sedang berjalan.")
        case .active: L("Semua fitur Sakuu Pro terbuka.")
        case .grace: L("Pembayaran belum berhasil. Fitur Sakuu Pro masih terbuka sementara.")
        case .ended: L("Datamu tetap aman. Penambahan yang melewati batas gratis tertahan.")
        default: L("Kamu sedang memakai paket ini.")
        }
    }

    // MARK: Plan (trial, active, grace, ended): the price or the days left, the bar and one line

    private var actionTitle: String? { phase == .grace ? L("Perbarui pembayaran") : phase == .ended ? L("Perpanjang Sakuu Pro") : nil }

    private var planBlock: some View {
        let left = plus.entitlement.daysLeft() ?? 0
        let plan = plus.entitlement.plan
        let big: String, unit: String, caption: String
        switch phase {
        case .trial:
            big = "\(left)"; unit = L("hari lagi")
            caption = PlusPricing.price(plan).map { L("Ditagih %@ · %@ per %@", until, $0, plan == .monthly ? L("bulan") : L("tahun")) }
                ?? L("Ditagih %@ sesuai harga di App Store", until)
        case .active:
            big = PlusPricing.price(plan == .monthly ? .monthly : .yearly) ?? "–"
            unit = "/ " + (plan == .monthly ? L("bulan") : L("tahun"))
            caption = L("Ditagih berikutnya %@", until)
        case .grace:
            big = "\(left)"; unit = L("hari lagi")
            caption = L("Pembayaran belum berhasil. Sakuu Pro berakhir %@ bila tidak diperbarui.", until)
        default:
            big = ""; unit = ""
            caption = L("Berakhir %@. Datamu tetap aman.", until)
        }
        let (bars, filled) = plus.entitlement.bars() ?? (14, 0)
        return VStack(alignment: .leading, spacing: 10) {
            if !big.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(big).font(.app(44, weight: .light)).tracking(-1).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(Color.appText)
                    Text(unit).font(.app(16)).foregroundStyle(Color.appTextSecondary)
                }
                HStack(spacing: 3) {
                    ForEach(0..<bars, id: \.self) { i in
                        Capsule().fill(i < filled ? (phase == .grace ? Color.appWarning : Color.appPrimary) : Color.appFill).frame(height: 6)
                    }
                }
            }
            Text(caption).font(.app(13)).lineSpacing(2).foregroundStyle(Color.appTextSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var manageRow: some View {
        Button { manageTapped() } label: {
            HStack(spacing: 14) {
                Image(systemName: onPlus || phase == .ended ? "creditcard" : "arrow.clockwise").font(.system(size: 18)).foregroundStyle(Color.appTextSecondary).frame(width: 24)
                Text(onPlus || phase == .ended ? L("Kelola langganan") : L("Pulihkan pembelian")).font(.app(16)).foregroundStyle(Color.appText)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.appTextTertiary)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
    }

    /// The links the App Store asks for, as on the paywall.
    private var legalLinks: some View {
        HStack(spacing: 16) {
            Link("Syarat", destination: LegalLinks.terms)
            Link("Kebijakan Privasi", destination: LegalLinks.privacy)
        }
        .font(.app(12, weight: .medium)).foregroundStyle(Color.appTextSecondary)
        .frame(maxWidth: .infinity).padding(.top, 16)
    }


    // MARK: Actions

    private func ctaTapped() {
        if phase == .grace, let subscriptionsURL { openURL(subscriptionsURL) } else { paywall = .general }
    }

    private func manageTapped() {
        if onPlus, let subscriptionsURL { openURL(subscriptionsURL); return }
        restoreFlow.start(done: {}, say: { failure = $0 })
    }
}
