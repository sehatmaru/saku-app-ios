import SwiftUI

/// The ways of recording that have a switch in Profil › Smart Tracker.
enum SmartWay: CaseIterable {
    case ai, reminder, siri

    var title: String {
        switch self {
        case .ai: return "AI"
        case .reminder: return L("Pengingat draf")
        case .siri: return "Siri"
        }
    }

    var icon: String {
        switch self {
        case .ai: return "sparkles"
        case .reminder: return "bell"
        case .siri: return "phone"
        }
    }
}

/// What is sent, removed, kept and how to delete it (design 1g): the Smart Tracker frame with four promises, opened
/// from the agreement sheet.
struct SmartTrackerPrivacySheet: View {
    @Environment(\.dismiss) private var dismiss

    /// The full wording is on Profil › Smart Tracker › Cara data diproses.
    private var promises: [SmartPromise] {
        [SmartPromise(icon: "arrow.up.right", title: L("Dikirim hanya teks"),
                      detail: L("Hanya saat AI menyala, ke Anthropic di Amerika Serikat. Tidak dipakai melatih model.")),
         SmartPromise(icon: "lock", title: L("Dibersihkan di HP-mu"),
                      detail: L("Nomor panjang dan kode OTP dibuang. Gambar mentah tidak pernah dikirim.")),
         SmartPromise(icon: "tray", title: L("Yang disimpan"),
                      detail: L("Transaksi yang kamu simpan dan jatah AI. Anthropic menyimpan teks paling lama 30 hari untuk keamanan.")),
         SmartPromise(icon: "trash", title: L("Hapus kapan saja"),
                      detail: L("Profil, lalu Hapus akun. Datamu dihapus permanen setelah 30 hari."))]
    }

    var body: some View {
        SmartSheet(tone: .neutral, icon: "hand.raised", title: L("Cara data diproses"), promises: promises) {
            SmartSheetFooter(primary: L("Selesai"), onPrimary: { dismiss() })
        }
    }
}

/// Profil › Smart Tracker › Cara data diproses, as a page of its own: the same section labels and rows as the Smart Tracker settings.
struct SmartTrackerPrivacyPage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                section(L("Dikirim"))
                row("arrow.up.right", L("Apa yang dikirim"), L("Teks, nama dompet, dan nama kategorimu, hanya saat AI menyala, ke Anthropic (penyedia AI Claude) di Amerika Serikat. Tidak dipakai melatih model."))
                row("mic", L("Suara"), L("Dikenali oleh pengenalan suara Apple. Saku hanya mengirim teksnya."))
                row("lock", L("Apa yang dibuang di perangkat"), L("Nomor panjang, kode OTP, dan gambar mentah tidak ikut dikirim."))
                section(L("Disimpan"))
                row("tray", L("Apa yang disimpan"), L("Transaksi yang kamu simpan dan jatah AI (selama AI menyala)."))
                row("doc.text", L("Teks asli dan gambar"), L("Tetap di HP sampai kamu simpan atau buang draf, atau hilang sendiri setelah 30 hari. Server Saku tidak menyimpan kalimatnya; Anthropic menyimpannya paling lama 30 hari untuk keamanan."))
                section(L("Hapus"))
                row("trash", L("Cara menghapus"), L("Profil, lalu Hapus akun. Datamu dihapus permanen setelah 30 hari."))
            }
            .padding(.top, 8).padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(Color.appBackground)
        .navigationTitle(L("Cara data diproses"))
        .navigationBarTitleDisplayMode(.inline)
        .hidesSmartButton()
    }

    private func section(_ text: String) -> some View {
        Text(text).font(.app(13, weight: .semibold)).foregroundStyle(Color.appTextSecondary)
            .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 2)
    }

    private func row(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.system(size: 20)).foregroundStyle(Color.appTextSecondary).frame(width: 24).padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.app(17)).foregroundStyle(Color.appText)
                Text(detail).font(.app(13)).lineSpacing(2).foregroundStyle(Color.appTextSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24).padding(.vertical, 12).frame(minHeight: 64, alignment: .top)
        .accessibilityElement(children: .combine)
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // report the proposed width: placing in a narrower bounds wraps a row the height was not counted for
        let width = proposal.width ?? 320
        let size = arrange(width, subviews).size
        return CGSize(width: proposal.width == nil ? size.width : width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, origin) in arrange(bounds.width, subviews).origins.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return (CGSize(width: maxX, height: y + rowHeight), origins)
    }
}

/// The one AI agreement (design 1a). "Setuju dan aktifkan AI" saves it on the account (and on the device right away);
/// "Nanti saja" leaves AI off, and the sheet opens again from the AI switch.
struct SmartTrackerConsentSheet: View {
    /// Whose agreement this is; it is saved on the profile so it follows the account to every device.
    let profileId: UUID?
    var onAgree: () -> Void
    /// Menu uji: shows the sheet without saving an agreement.
    var isPreview = false
    @Environment(\.dismiss) private var dismiss
    @State private var showsDetails = false

    private var promises: [(String, String)] {
        [("globe", L("Teks yang kamu masukkan dikirim ke Anthropic (penyedia AI Claude) di Amerika Serikat.")),
         ("clock", L("Anthropic menyimpan teks itu paling lama 30 hari untuk keamanan, tidak dipakai melatih model.")),
         ("lock", L("Nomor panjang (rekening, kartu) dan kode OTP dibuang di perangkat sebelum dikirim.")),
         ("camera.fill", L("Hanya teks yang dikirim, bukan gambar mentah."))]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Image(systemName: "sparkles").font(.system(size: 28)).foregroundStyle(Color.appPrimary)
                .frame(width: 56, height: 56).background(Color.appPrimary.opacity(0.12), in: Circle())
            Text(L("Aktifkan AI untuk Smart Tracker")).font(.app(22, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(promises.enumerated()), id: \.offset) { _, promise in
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: promise.0).font(.system(size: 20)).foregroundStyle(Color.appTextSecondary)
                            .frame(width: 24).padding(.top, 1)
                        Text(promise.1).font(.app(16)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Text(L("AI mati. Smart Tracker tetap jalan dengan aturan di perangkat."))
                .font(.app(13)).lineSpacing(2).foregroundStyle(Color.appTextSecondary).fixedSize(horizontal: false, vertical: true)
            Button { showsDetails = true } label: {
                Text(L("Cara data diproses")).font(.app(15, weight: .semibold)).foregroundStyle(Color.appPrimary)
                    .frame(minHeight: 44)
            }
        }
        .foregroundStyle(Color.appText)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24).padding(.top, 8)
        .filterSheet {
            SmartSheetFooter(primary: L("Setuju dan aktifkan AI"), secondary: L("Nanti saja"), onPrimary: agree, onSecondary: decline)
        }
        .background(Color.appBackground)
        .sheet(isPresented: $showsDetails) { SmartTrackerPrivacySheet() }
    }

    private func agree() {
        if isPreview { dismiss(); onAgree(); return }
        // agree now (works offline); the profile is updated in the background and retried at next launch
        SmartTrackerConsent.isGranted = true
        SmartTrackerConsent.since = Date()
        SmartTrackerConsent.markPromptSeen(for: profileId?.uuidString)
        if let profileId {
            Task { try? await SupabaseSDK.recordSmartTrackerConsent(profileId: profileId) }
        }
        onAgree()
    }

    private func decline() {
        if !isPreview {
            SmartTrackerConsent.markPromptSeen(for: profileId?.uuidString)
            if SmartTrackerConsent.isGranted {
                SmartTrackerConsent.isGranted = false
                if let profileId { Task { try? await SupabaseSDK.revokeSmartTrackerConsent(profileId: profileId) } }
            }
        }
        dismiss()
    }
}
