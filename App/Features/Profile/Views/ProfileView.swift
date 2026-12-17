import SwiftUI
import PhotosUI

/// Profil tab: account, appearance and notification settings, and sign-out.
struct ProfileView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @StateObject private var viewModel: ProfileViewModel
    @ObservedObject private var plus = PlusStore.shared

    /// Today's cash and assets, for the previews in the "Total saldo di Beranda" sheet.
    var cash: Double = 0
    var assets: Double = 0

    init(viewModel: ProfileViewModel = ProfileViewModel(), cash: Double = 0, assets: Double = 0) {
        self.cash = cash
        self.assets = assets
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    @State private var showLogoutAlert = false
    @State private var analyticsOn = Analytics.isEnabled
    /// The ✦ button would sit on top of the pop-up's Batal button, so it steps aside while the pop-up is open.
    @State private var smartButtonHold = SmartButtonHold()
    @State private var showsPayday = false
@ObservedObject private var workspaceStore = WorkspaceStore.shared
    @State private var isCancellingPayday = false
    @State private var cancelPaydayFailed = false
    @State private var isPaydayFlashing = false
    /// Mirrors PaydaySetting.day (0 = not set) so the row updates when the payday changes.
    @AppStorage("paydayDay") private var paydayDay = 0
    /// Mirrors PaydaySetting.schedule so the pending-change banner follows it.
    @AppStorage("paydaySchedule") private var paydaySchedule = Data()

    @State private var showsHomeBalance = false
    @State private var showsTheme = false
    @State private var showsLanguage = false
    @State private var showsUsageData = false
    @State private var showsExport = false
    @State private var homeBalanceFailed = false
    @AppStorage(HomeBalanceSetting.key) private var homeBalanceMode = HomeBalanceMode.cash.rawValue

    @AppStorage("appLanguage") private var appLanguage = "id"
    @AppStorage("appTheme") private var appTheme: ThemeOption = .system
    @AppStorage("memberSince") private var memberSince: Double = Date().timeIntervalSince1970

    enum ThemeOption: String, CaseIterable {
        case light = "Terang"
        case dark = "Gelap"
        case system = "Sistem"
    }

    /// The free plan row opens the offer as a page.
    @State private var showsPlusPage = false

    private var appVersion: String {
        "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0") (\(AppUpdateStore.currentBuild))"
    }

    private var memberSinceDate: String {
        let date = Date(timeIntervalSince1970: memberSince)
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        formatter.locale = AppLanguage.locale
        return formatter.string(from: date)
    }

    private var languageLabel: String {
        appLanguage == "id" ? "Indonesia" : "English"
    }

    /// Bumped by "Tautkan akun" on the notice: a new stack puts Profil back at its top, where the Apple and Google buttons are.
    @State private var stackReset = 0
    @State private var showsAutoRecord = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // Design "Profil Revamp": the hero, then the plan row (or the guest card), then settings.
                    profileHeader.stEnter(0)
                    if authViewModel.currentUser?.isGuest == true { guestCard.stEnter(1) }
                    VStack(alignment: .leading, spacing: 0) {
                        if authViewModel.currentUser?.isGuest != true { subscriptionRow.stEnter(2) }
                        dataSection.stEnter(3)
                        featureSection.stEnter(4)
                        appearanceSection.stEnter(5)
                        aboutSection.stEnter(6)
                        accountSection.stEnter(7)
                        Text(authViewModel.currentUser?.isGuest == true
                             ? "Sakuu \(appVersion)"
                             : L("Bergabung sejak %@", memberSinceDate) + " · Sakuu \(appVersion)")
                            .font(.app(13))
                            .foregroundStyle(Color.appTextTertiary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 18)
                            .padding(.bottom, 96) // room for the floating ✦
                            .stEnter(8)
                    }
                    .padding(.horizontal, 24)
                }
            }
            .background(Color.appBackground)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showsPayday) {
                PaydaySheet(context: .settings) { day in
                    guard day != nil else { return }
                    ToastCenter.shared.show(workspaceStore.showsSwitcher ? WorkspaceStore.paydaySaved(shared: !workspaceStore.activeIsPersonal) : L("Tanggal gajian disimpan"))
                    withAnimation(.easeOut(duration: 0.2)) { isPaydayFlashing = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                        withAnimation(.easeOut(duration: 0.6)) { isPaydayFlashing = false }
                    }
                }
            }
            .sheet(isPresented: $showsHomeBalance) {
                BalanceSheet(selection: homeBalanceMode, cash: cash, assets: assets) { mode in
                    saveHomeBalance(mode)
                }
            }
            .sheet(isPresented: $showsTheme) {
                ThemeSheet(selection: appTheme.rawValue) { raw in
                    if let option = ThemeOption(rawValue: raw) {
                        appTheme = option
                        Analytics.track(.settingChanged, ["setting": "theme", "value": option == .light ? "light" : option == .dark ? "dark" : "system"])
                    }
                }
            }
            .sheet(isPresented: $showsUsageData) {
                UsageDataSheet(isOn: analyticsOn) { on in
                    analyticsOn = on
                    if on { Analytics.turnOn() } else { Analytics.turnOff() }
                }
            }
            .sheet(isPresented: $showsLanguage) {
                LanguageSheet(selection: appLanguage) { code in
                    guard code != appLanguage else { return }
                    // Cached dashboard state holds pre-rendered text (health tips, month labels).
                    AppDataCache.shared.clearAll()
                    appLanguage = code
                    Analytics.track(.settingChanged, ["setting": "language", "value": code == "en" ? "en" : "id"])
                }
            }
            .sheet(isPresented: $showsExport) {
                ExportSheet()
            }
            .alert("Gagal menyimpan", isPresented: $homeBalanceFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Gagal menyimpan. Coba lagi.")
            }
                .navigationDestination(isPresented: $showsPlusPage) {
                PlusPaywallView(reason: .general, asPage: true).detailPage()
            }
            .onAppear {
                viewModel.loadProfile(from: authViewModel.currentUser)
            }
            .onChange(of: authViewModel.profileLinkRequests) { _, _ in stackReset += 1 }
            .navigationDestination(isPresented: $showsAutoRecord) { AutoRecordView().detailPage() }
            .onReceive(NotificationCenter.default.publisher(for: .openAutoRecord)) { _ in
                stackReset += 1
                Task { try? await Task.sleep(for: .milliseconds(400)); showsAutoRecord = true }
            }
            .onChange(of: showLogoutAlert) { _, isOpen in
                if isOpen { smartButtonHold.hold() } else { smartButtonHold.release() }
            }
            // the same pop-up as "Matikan Smart Tracker?" (BUG-36)
            .confirmDialog(isPresented: $showLogoutAlert, icon: "rectangle.portrait.and.arrow.right", destructive: true,
                           title: authViewModel.currentUser?.isGuest == true ? L("Keluar dari akun tamu?") : L("Keluar dari Sakuu?"),
                           message: authViewModel.currentUser?.isGuest == true
                               ? L("Data tamumu tidak bisa dibuka lagi setelah keluar. Tautkan akunmu dulu untuk menyimpannya.")
                               : L("Kamu akan keluar. Datamu tetap tersimpan."),
                           confirmTitle: L("Keluar")) { showLogoutAlert = false; authViewModel.logout() }
        }
        .id(stackReset)
        .trackScreen("profile")
    }

    // MARK: - Header and status cards (design "Profil Revamp" 1a)

    /// The hero (design "Profil Revamp"): a big name, the email and "Ubah profil" on the left, the photo on the right.
    /// Guests have no profile to edit.
    private var profileHeader: some View {
        let isGuest = authViewModel.currentUser?.isGuest == true
        return HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(authViewModel.currentUser?.fullName ?? "User")
                    .font(.app(34, weight: .bold))
                    .tracking(0.2)
                    .foregroundStyle(Color.appText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(isGuest ? L("Belum tertaut ke akun") : authViewModel.currentUser?.email ?? "")
                    .font(.app(15))
                    .foregroundStyle(Color.appTextSecondary)
                    .lineLimit(1)
                    .padding(.top, 4)
                if !isGuest {
                    NavigationLink { ProfileEditView(viewModel: viewModel, authViewModel: authViewModel).detailPage() } label: {
                        Text(L("Ubah profil")).font(.app(17, weight: .semibold)).foregroundStyle(Color.appPrimary)
                            .frame(minHeight: 44, alignment: .leading)
                    }
                    .padding(.top, 6)
                }
            }
            Spacer(minLength: 8)
            InitialsAvatar(initials: authViewModel.currentUser?.initials ?? "U", size: 84, fontSize: 30,
                           image: authViewModel.avatarImage, isLoading: authViewModel.isLoadingAvatar)
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    /// One row for the plan: "Sakuu Pro" (green) or "Sakuu Gratis" (grey). Pro opens the plan page, free opens the offer.
    private var subscriptionRow: some View {
        let isPro = plus.isPlus
        let label = HStack(spacing: 14) {
            Image("SakuMark").resizable().scaledToFill().frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .frame(width: 24)
            Text(L("Langganan")).font(.app(16)).foregroundStyle(Color.appText)
            Spacer(minLength: 8)
            Text(isPro ? L("Sakuu Pro") : L("Sakuu Gratis"))
                .font(.app(14, weight: .semibold))
                .foregroundStyle(isPro ? Color.appBackground : Color.appText)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(isPro ? Color.appPrimary : Color.appFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            chevron
        }
        .frame(minHeight: 48)
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        return Group {
            if isPro {
                NavigationLink(destination: PlusStatusView().detailPage()) { label }
            } else {
                Button { showsPlusPage = true } label: { label }
            }
        }
        .buttonStyle(RowPressStyle())
    }

    /// Guests cannot buy Plus yet: the honest ask is saving their data by signing in (design "Tautkan akun" 1a).
    private var guestCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.shield").font(.system(size: 22)).foregroundStyle(Color.appPrimary)
                Text(L("Tautkan akunmu")).font(.app(20, weight: .semibold))
            }
            Text(L("Masuk agar catatanmu bisa diakses lagi saat ganti iPhone atau instal ulang Sakuu."))
                .font(.app(15)).foregroundStyle(Color.appTextSecondary).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            Text(L("Data tamu dihapus jika kamu tidak membuka Sakuu selama 90 hari."))
                .font(.app(13)).foregroundStyle(Color.appTextSecondary).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            GuestUpgradeButtons().padding(.top, 18)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.appFill, in: RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal, 24)
        .padding(.bottom, 6)
    }

    private var longUntil: String { untilText("d MMM yyyy") }
    private var shortUntil: String { untilText("d MMM") }

    /// The end date of the paid or trial period; the internal test switch has none.
    private func untilText(_ format: String) -> String {
        guard let date = plus.entitlement.until else { return "-" }
        let formatter = DateFormatter()
        formatter.dateFormat = format
        formatter.locale = AppLanguage.locale
        return formatter.string(from: date)
    }

    // MARK: - Sections

    /// Design "Profil Revamp": one Data section (no caption "Keuangan"); values sit on the right
    /// and subtitles that only repeated the value are gone.
    private var dataSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionCaption(workspaceStore.showsSwitcher ? L("Workspace") : L("Data"))

            if workspaceStore.showsSwitcher {
                NavigationLink(destination: WorkspaceListView().detailPage()) {
                    row(icon: "building.2", title: L("Workspace"), workspace: workspaceStore.active) {
                        chevron
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPressStyle())
            }

            NavigationLink(destination: CategoriesView()) {
                row(icon: "square.grid.2x2", title: L("Kategori")) {
                    chevron
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())

            Button { if canEditPayday { showsPayday = true } } label: {
                row(icon: "calendar", title: workspaceStore.showsSwitcher ? workspaceStore.paydayTitle : L("Tanggal gajian")) {
                    Text(paydayDay == 0 ? L("Belum diatur") : "\(paydayDay)")
                        .font(.app(15))
                        .foregroundStyle(Color.appTextSecondary)
                        .contentTransition(.numericText())
                    if canEditPayday { chevron }
                }
                .background(isPaydayFlashing ? Color(light: 0xE8F5EE, dark: 0x1E3A2C) : .clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())
            .animation(.settle(0.4), value: paydayDay)

            if let pending = pendingPayday {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(L("Gajian pindah ke tanggal %lld mulai %@.", pending.day, PaydayCycle.dayMonth.string(from: pending.from)))
                            .font(.app(13))
                            .foregroundStyle(Color.appTextSecondary)
                        if isCancellingPayday {
                            HStack(spacing: 4) {
                                ProgressView().controlSize(.mini)
                                Text(L("Membatalkan")).font(.app(13, weight: .semibold))
                            }
                            .foregroundStyle(Color.appTextTertiary)
                        } else {
                            Button(L("Batalkan")) { cancelPendingPayday() }
                                .font(.app(13, weight: .semibold))
                                .foregroundStyle(Color.appPrimary)
                        }
                        Spacer(minLength: 0)
                    }
                    if cancelPaydayFailed {
                        Text(L("Tidak bisa membatalkan. Coba lagi."))
                            .font(.app(13)).foregroundStyle(Color.appError)
                    }
                }
                .padding(.top, 10)
                .transition(.opacity)
            }
        }
        .animation(.settle(0.3), value: pendingPayday != nil)
    }

    /// K33: only the Owner changes the payday; members see it.
    private var canEditPayday: Bool { !workspaceStore.showsSwitcher || workspaceStore.canEditActive }

    private var pendingPayday: PaydayEntry? {
        _ = paydaySchedule
        return PaydayCycle.current.pending
    }

    private func cancelPendingPayday() {
        isCancellingPayday = true
        cancelPaydayFailed = false
        Task {
            do { try await SupabaseSDK.cancelPendingPayday() } catch { cancelPaydayFailed = true }
            isCancellingPayday = false
            NotificationCenter.default.post(name: .dataDidChange, object: nil)
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.appTextTertiary)
    }

    private var featureSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionCaption(L("Fitur"))

            NavigationLink(destination: SmartTrackerSettingsView().detailPage()) {
                row(icon: "sparkles", title: L("Smart tracker")) {
                    chevron
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())


            Button { showsHomeBalance = true } label: {
                row(icon: "house", title: L("Total saldo")) {
                    Text(homeBalanceMode == HomeBalanceMode.all.rawValue ? L("Kas + aset") : L("Kas saja"))
                        .font(.app(15))
                        .foregroundStyle(Color.appTextSecondary)
                    chevron
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())

            Button { showsExport = true } label: {
                row(icon: "square.and.arrow.up", title: L("Ekspor data")) {
                    chevron
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())

        }
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionCaption(L("Tentang Sakuu"))

            NavigationLink(destination: ReleaseHistoryView().detailPage()) {
                row(icon: "party.popper", title: L("Yang baru")) { chevron }
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())

            ForEach([("lock.shield", L("Kebijakan Privasi"), LegalLinks.privacy), ("doc.text", L("Syarat dan Ketentuan"), LegalLinks.terms)], id: \.1) { icon, title, url in
                Link(destination: url) {
                    row(icon: icon, title: title) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.appTextTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPressStyle())
            }

            Button { showsUsageData = true } label: {
                row(icon: "chart.bar", title: L("Bantu perbaiki Sakuu")) {
                    Text(analyticsOn ? L("Nyala") : L("Mati"))
                        .font(.app(15))
                        .foregroundStyle(Color.appTextSecondary)
                    chevron
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())
        }
    }

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionCaption(L("Akun"))

            // guests take no part in referrals: no menu, no code (K6)
            if authViewModel.currentUser?.isGuest == false {
                NavigationLink(destination: ReferralView().detailPage()) {
                    row(icon: "person.2", title: L("Ajak teman"),
                        subtitle: plus.isPlus ? L("Bagikan kodemu ke teman") : L("Dapat +10 bantuan AI per teman")) { chevron }
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowPressStyle())
                
            }

            #if DEBUG
            do {
                NavigationLink(destination: TestMenuView().detailPage()) {
                    row(icon: "hammer", title: "Menu uji") { chevron }
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowPressStyle())
            }
            #endif

            logoutButton
        }
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionCaption(L("Pengaturan"))

            Button { showsTheme = true } label: {
                row(icon: "moon", title: L("Tema")) {
                    Text(LocalizedStringKey(appTheme.rawValue))
                        .font(.app(15))
                        .foregroundStyle(Color.appTextSecondary)
                    chevron
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())

            Button { showsLanguage = true } label: {
                row(icon: "globe", title: L("Bahasa")) {
                    Text(languageLabel)
                        .font(.app(15))
                        .foregroundStyle(Color.appTextSecondary)
                    chevron
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())

            NavigationLink(destination: NotificationSettingsView().detailPage()) {
                row(icon: "bell", title: L("Notifikasi")) { chevron }
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())
        }
    }

    /// Optimistic: the mirror flips at once so Beranda follows; the profile row is rolled back if the save fails.
    private func saveHomeBalance(_ mode: HomeBalanceMode) {
        guard mode.rawValue != homeBalanceMode else { return }
        let previous = homeBalanceMode
        homeBalanceMode = mode.rawValue
        // guests have no profile row; the device mirror is all there is
        guard let id = authViewModel.currentUser.flatMap({ UUID(uuidString: $0.id) }) else { return }
        Task {
            do {
                try await SupabaseSDK.updateHomeBalanceMode(profileId: id, mode: mode)
            } catch {
                homeBalanceMode = previous
                homeBalanceFailed = true
            }
        }
    }

    private func sectionCaption(_ title: String) -> some View {
        Text(title)
            .font(.app(13))
            .tracking(0.2)
            .foregroundStyle(Color.appTextSecondary)
            .padding(.top, 24)
            .padding(.bottom, 4)
    }

    private func row<Trailing: View>(icon: String, title: String, subtitle: String? = nil, isDestructive: Bool = false, workspace: Workspace? = nil, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 14) {
            if let workspace {
                WorkspaceBadge(workspace, size: 24).frame(width: 24)
            } else {
                Image(systemName: icon)
                    .font(.system(size: 19))
                    .foregroundStyle(isDestructive ? Color.appError : Color.appTextSecondary)
                    .frame(width: 24)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.app(16))
                    .foregroundStyle(isDestructive ? Color.appError : Color.appText)
                if let subtitle {
                    Text(subtitle)
                        .font(.app(13))
                        .foregroundStyle(Color.appTextSecondary)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .frame(minHeight: 48)
        .padding(.vertical, 2)
    }

    // MARK: - Logout

    /// The design system's destructive pill.
    private var logoutButton: some View {
        Button {
            showLogoutAlert = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "rectangle.portrait.and.arrow.right").font(.system(size: 17))
                Text("Keluar").font(.app(16, weight: .medium))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(Color(hex: "D93636"), in: Capsule())
        }
        .buttonStyle(PressScaleStyle())
        .padding(.top, 28)
    }
}

// MARK: - Profile Edit

struct ProfileEditView: View {
    @ObservedObject var viewModel: ProfileViewModel
    @ObservedObject var authViewModel: AuthViewModel
    @ObservedObject private var plus = PlusStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var pickerItem: PhotosPickerItem?
    @State private var deletesAccount = false
    @State private var isSavingPhoto = false
    /// Entrance motion of the avatar card (design "Ubah Profil": rise and pop).
    @State private var entered = false
    @FocusState private var nameFocused: Bool
    @AppStorage("memberSince") private var memberSince: Double = Date().timeIntervalSince1970

    private var isGuest: Bool { authViewModel.currentUser?.isGuest == true }
    private var trimmed: String { viewModel.displayName.trimmingCharacters(in: .whitespaces) }
    /// "Simpan" lights up only when the name actually changed and is not empty (design).
    private var changed: Bool { !trimmed.isEmpty && trimmed != (authViewModel.currentUser?.displayName ?? "") }
    private var shownName: String { trimmed.isEmpty ? L("Nama") : trimmed }
    private var photo: UIImage? { authViewModel.avatarImage }
    private var initials: String {
        let parts = trimmed.split(separator: " ").prefix(2)
        return parts.isEmpty ? "U" : parts.map { String($0.prefix(1)).uppercased() }.joined()
    }
    private var memberSinceLabel: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        formatter.locale = AppLanguage.locale
        return formatter.string(from: Date(timeIntervalSince1970: memberSince))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // top bar: just back; the name's check mark saves, the photo saves itself
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").font(.system(size: 22, weight: .bold))
                            .foregroundStyle(Color.appPrimary)
                            .frame(width: 40, height: 40).contentShape(Rectangle())
                    }
                    .accessibilityLabel(L("Kembali"))
                    Spacer()
                }
                .padding(.horizontal, 20).padding(.top, 8)

                Color.clear.frame(height: 10)

                VStack(spacing: 22) {
                    avatarCard
                    infoSection
                    if !isGuest { deleteCard }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 48)
            }
        }
        .background(Color.appBackground)
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .onAppear {
            viewModel.loadProfile(from: authViewModel.currentUser)
            entered = true
        }
        .navigationDestination(isPresented: $deletesAccount) {
            DeleteAccountView(authViewModel: authViewModel).detailPage()
        }
    }

    // MARK: Pieces

    /// Avatar, live name with the Plus badge, joined date and the photo actions.
    private var avatarCard: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().strokeBorder(Color.appPrimary.opacity(0.25), lineWidth: 2).frame(width: 104, height: 104)
                // tapping the avatar changes the photo; it saves as soon as one is picked
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    InitialsAvatar(initials: initials, size: 92, fontSize: 32, image: photo, isLoading: authViewModel.isLoadingAvatar)
                        .overlay { if isSavingPhoto { Circle().fill(.black.opacity(0.35)); ProgressView().tint(.white) } }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Ganti foto"))
                .contextMenu {
                    if photo != nil { Button(L("Hapus foto"), role: .destructive) { savePhoto(nil) } }
                }
                .scaleEffect(entered ? 1 : 0.6).opacity(entered ? 1 : 0)
                .animation(.spring(duration: 0.6, bounce: 0.3).delay(0.1), value: entered)
                Image(systemName: "camera").font(.system(size: 16)).foregroundStyle(Color.appPrimary)
                    .frame(width: 32, height: 32).background(.white, in: Circle())
                    .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                    .offset(x: 35, y: 32).allowsHitTesting(false)
                    .scaleEffect(entered ? 1 : 0.6).opacity(entered ? 1 : 0)
                    .animation(.spring(duration: 0.5, bounce: 0.35).delay(0.45), value: entered)
            }
            VStack(spacing: 4) {
                HStack(spacing: 8) {
                    Text(shownName).font(.app(22, weight: .semibold)).tracking(-0.3)
                    if plus.isPlus { plusBadge }
                }
                Text(L("Bergabung sejak %@", memberSinceLabel))
                    .font(.app(11)).foregroundStyle(Color.appTextSecondary)
            }
        }
        .padding(.horizontal, 18).padding(.top, 24).padding(.bottom, 18)
        .frame(maxWidth: .infinity)
        .background(Color.appPrimary.opacity(0.12))
        .overlay(alignment: .topTrailing) {
            // the crown watermark peeking from the corner (design "Ubah Profil")
            Image(systemName: "crown.fill").font(.system(size: 140))
                .foregroundStyle(Color.appPrimary.opacity(0.08))
                .offset(x: 18, y: -16)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .opacity(entered ? 1 : 0).offset(y: entered ? 0 : 16)
        .animation(.timingCurve(0.2, 0.9, 0.25, 1, duration: 0.6), value: entered)
        .onChange(of: pickerItem) { _, item in
            Task {
                guard let data = try? await item?.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
                savePhoto(image)
                pickerItem = nil
            }
        }
    }

    private var plusBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: "crown.fill").font(.system(size: 12))
            Text(verbatim: "Pro").font(.app(12, weight: .semibold))
        }
        .foregroundStyle(Color.appInvestment)
        .frame(height: 22).padding(.horizontal, 9)
        .background(Color.appInvestmentTint, in: Capsule())
    }

    /// Nama (with a live counter and a focus ring) and the locked email (design).
    private var infoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Info akun")).font(.app(13, weight: .semibold))
                .foregroundStyle(Color.appTextSecondary).tracking(0.2)

            HStack(spacing: 10) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Nama")).font(.app(12)).foregroundStyle(Color.appTextSecondary)
                    TextField("", text: $viewModel.displayName, prompt: Text(L("Nama")).foregroundStyle(Color.appTextTertiary))
                        .font(.app(17, weight: .medium)).foregroundStyle(Color.appText)
                        .textContentType(.name).submitLabel(.done)
                        .focused($nameFocused)
                }
                Spacer(minLength: 8)
                Text("\(viewModel.displayName.count)/30")
                    .font(.app(13)).foregroundStyle(Color.appTextTertiary).monospacedDigit()
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(Color.appFill, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16)
                .strokeBorder(nameFocused ? Color.appPrimary : .clear, lineWidth: 1.5))
            // the check mark appears beside the field only when the name changed
            if changed {
                Button { save() } label: {
                    Group {
                        if viewModel.isLoading { ProgressView().tint(.white) } else { Image(systemName: "checkmark").font(.system(size: 17, weight: .bold)) }
                    }
                    .foregroundStyle(.white).frame(width: 48, height: 48).background(Color.appPrimary, in: Circle())
                }
                .buttonStyle(PressScaleStyle()).disabled(viewModel.isLoading)
                .accessibilityLabel(L("Simpan"))
                .transition(.scale.combined(with: .opacity))
            }
            }
            .animation(.spring(duration: 0.3, bounce: 0.2), value: changed)
            .onChange(of: viewModel.displayName) { _, value in
                if value.count > 30 { viewModel.displayName = String(value.prefix(30)) }
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Email").font(.app(12)).foregroundStyle(Color.appTextSecondary)
                    Text(authViewModel.currentUser?.isGuest == true ? L("Mode tamu") : authViewModel.currentUser?.email ?? "")
                        .font(.app(17, weight: .medium)).foregroundStyle(Color.appTextSecondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "lock").font(.system(size: 16)).foregroundStyle(Color.appTextTertiary)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(Color.appFill, in: RoundedRectangle(cornerRadius: 16))

        }
    }

    /// The quiet danger card that leads straight to the delete flow.
    private var deleteCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "trash").font(.system(size: 17)).foregroundStyle(Color.appError)
                    .frame(width: 40, height: 40).background(Color.appError.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Hapus akun")).font(.app(16, weight: .semibold))
                    Text(L("Semua transaksi, dompet, dan budget akan terhapus permanen dan tidak bisa dikembalikan."))
                        .font(.app(14)).foregroundStyle(Color.appTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // straight into the delete flow: it explains the 30 days, asks why and confirms by typing
            Button { deletesAccount = true } label: {
                Text(L("Hapus akun")).font(.app(16, weight: .medium)).foregroundStyle(Color.appError)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(Color.appError.opacity(0.12), in: Capsule())
            }
            .buttonStyle(PressScaleStyle())
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.appBackground, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.appError.opacity(0.25), lineWidth: 1))
    }

    /// Saves the photo (nil removes it) on its own, leaving a half-typed name alone.
    private func savePhoto(_ image: UIImage?) {
        guard !isSavingPhoto, let name = authViewModel.currentUser?.displayName else { return }
        isSavingPhoto = true
        Task {
            defer { isSavingPhoto = false }
            if let updated = await viewModel.saveProfile(user: authViewModel.currentUser, photo: image, removePhoto: image == nil, name: name) {
                authViewModel.currentUser = updated
                authViewModel.avatarImage = image
                ToastCenter.shared.show(image == nil ? L("Foto dihapus") : L("Foto profil diperbarui"))
            } else {
                ToastCenter.shared.show(viewModel.errorMessage ?? L("Foto belum tersimpan. Coba lagi."), icon: .error)
            }
        }
    }

    private func save() {
        guard changed, !viewModel.isLoading else { return }
        Task {
            if let updated = await viewModel.saveProfile(user: authViewModel.currentUser, photo: nil) {
                authViewModel.currentUser = updated
                ToastCenter.shared.show(L("Profil berhasil disimpan"))
            } else if let error = viewModel.errorMessage {
                ToastCenter.shared.show(error, icon: .error)
            }
        }
    }
}
