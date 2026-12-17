import SwiftUI
import StoreKit

/// Profil › Langganan: the plan the account is on and where to manage it, in the paywall's style (states: free, trial, active, grace, ended). The picker for every state lives in Profil › Menu uji.
struct PlusStatusView: View {
    @ObservedObject private var plus = PlusStore.shared
    @ObservedObject private var purchases = PlusPurchases.shared
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.openURL) private var openURL
    @State private var paywall: PlusReason?
    @State private var failure: String?
    /// When the first Sakuu Pro purchase was made, read from the App Store; nil until known or without a purchase.
    @State private var startedOn: Date?
    @StateObject private var restoreFlow = PlusRestoreFlow()

    private var phase: PlusPhase { plus.entitlement.phase() }
    private var onPlus: Bool { [.trial, .active, .grace].contains(phase) }
    private var until: String { plus.entitlement.until.map(AccountDeletion.dayText) ?? "" }
    private var userId: String { authViewModel.currentUser?.id ?? "" }
    private let subscriptionsURL = URL(string: "https://apps.apple.com/account/subscriptions")
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if onPlus || phase == .ended {
                    planCard.stEnter(0)
                    if let button = actionTitle {
                        PrimaryButton(title: button) { ctaTapped() }.stEnter(1)
                    }
                } else {
                    freeHeader.stEnter(0)
                    PrimaryButton(title: L("Coba Sakuu Pro")) { paywall = .general }.stEnter(1)
                }
                // Pro: manage first, then what it has; free and ended see what Pro adds
                if onPlus { manageButton.stEnter(2) }
                PlanComparisonTable(proOnly: onPlus).stEnter(3)
                if !onPlus { restoreRow.stEnter(4) }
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
        .task {
            for await result in StoreKit.Transaction.currentEntitlements {
                if case .verified(let tx) = result, Entitlement.plan(forProduct: tx.productID) != nil {
                    startedOn = tx.originalPurchaseDate; break
                }
            }
        }
        .plusOffer($paywall)
        .plusRestoreDialog(restoreFlow, done: {}, say: { failure = $0 })
        .alert(failure ?? "", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("Tutup", role: .cancel) {}
        }
    }

    // MARK: Plan card: the app icon, the plan, and where it stands

    private var planCard: some View {
        let tag: String = phase == .active ? L("Aktif") : phase == .trial ? L("Uji coba") : phase == .grace ? L("Masa tenggang") : L("Berakhir")
        let tagColor: Color = phase == .grace ? .appWarning : phase == .ended ? .appTextSecondary : .appPrimary
        let tagIcon = phase == .active || phase == .trial ? "checkmark" : phase == .grace ? "exclamationmark" : "minus"
        let monthly = plus.entitlement.plan == .monthly
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image("SakuMark").resizable().scaledToFill().frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 6) {
                    Text("Sakuu Pro").font(.app(24, weight: .bold)).tracking(-0.4).foregroundStyle(Color.appText)
                    Text(monthly ? L("Bulanan") : L("Tahunan")).font(.app(15)).foregroundStyle(Color.appTextSecondary)
                }
                Spacer(minLength: 8)
                HStack(spacing: 5) {
                    Image(systemName: tagIcon).font(.system(size: 12, weight: .bold)).foregroundStyle(tagColor)
                    Text(tag).font(.app(14, weight: .medium)).lineLimit(1).fixedSize().foregroundStyle(Color.appText)
                }
                .padding(.horizontal, 12).frame(height: 34)
                .background(Color.appFill, in: Capsule())
            }
            if let startedOn = startedOn ?? estimatedStart {
                HStack {
                    Text(L("Mulai Sakuu Pro")).font(.app(15)).foregroundStyle(Color.appTextSecondary)
                    Spacer()
                    Text(AccountDeletion.dayText(startedOn)).font(.app(15, weight: .semibold)).foregroundStyle(Color.appText)
                }
                .padding(.top, 4)
            }
            if phase == .trial || phase == .grace {
                let left = plus.entitlement.daysLeft() ?? 0
                Text("\(left) " + L("hari lagi")).font(.app(15, weight: .semibold)).foregroundStyle(Color.appText)
            }
            if phase == .grace || phase == .ended {
                Text(subtitle).font(.app(14)).foregroundStyle(Color.appTextSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var freeHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("Sakuu Gratis")).font(.app(28, weight: .bold)).tracking(-0.5).foregroundStyle(Color.appText)
            Text(subtitle).font(.app(15)).foregroundStyle(Color.appTextSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var subtitle: String {
        switch phase {
        case .grace: L("Pembayaran belum berhasil. Fitur Sakuu Pro masih terbuka sementara.")
        case .ended: L("Datamu tetap aman. Penambahan yang melewati batas gratis tertahan.")
        default: L("Kamu sedang memakai paket ini.")
        }
    }

    private var actionTitle: String? { phase == .grace ? L("Perbarui pembayaran") : phase == .ended ? L("Perpanjang Sakuu Pro") : nil }

    private var manageButton: some View {
        EmptyStateButton(title: L("Kelola langganan"), icon: "creditcard", isFullWidth: true, isSecondary: true) { manageTapped() }
    }

    /// Without an App Store purchase to read (test accounts, a server-set plan) the start is the end date minus one period.
    private var estimatedStart: Date? {
        guard phase == .active || phase == .trial, let end = plus.entitlement.until else { return nil }
        let component: Calendar.Component = phase == .trial ? .day : plus.entitlement.plan == .monthly ? .month : .year
        return Calendar.current.date(byAdding: component, value: phase == .trial ? -7 : -1, to: end)
    }

    private var restoreRow: some View {
        Button { manageTapped() } label: {
            HStack(spacing: 14) {
                Image(systemName: "arrow.clockwise").font(.system(size: 18)).foregroundStyle(Color.appTextSecondary).frame(width: 24)
                Text(L("Pulihkan pembelian")).font(.app(16)).foregroundStyle(Color.appText)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.appTextTertiary)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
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
