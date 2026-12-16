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

    private var promises: [(String, String)] {
        [("globe", L("Teks yang kamu catat dikirim ke Anthropic (penyedia AI Claude) di Amerika Serikat, bersama nama dompet dan kategorimu. Saldo tidak ikut.")),
         ("clock", L("Anthropic menyimpan teks itu paling lama 30 hari untuk keamanan, tidak dipakai melatih model.")),
         ("lock", L("Nomor panjang (rekening, kartu) dan kode OTP dibuang di perangkat sebelum dikirim.")),
         ("camera.fill", L("Foto dan tangkapan layar dibaca di perangkat. Hanya teksnya yang dikirim, bukan gambarnya."))]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(L("Aktifkan AI untuk Smart Tracker")).font(.app(22, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 18) {
                ForEach(Array(promises.enumerated()), id: \.offset) { _, promise in
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: promise.0).font(.system(size: 16)).foregroundStyle(Color.appPrimary)
                            .frame(width: 36, height: 36).background(Color.stSuccessBg, in: Circle())
                        Text(promise.1).font(.app(16)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Text(L("AI mati. Smart Tracker tetap jalan dengan aturan di perangkat."))
                .font(.app(13)).lineSpacing(2).foregroundStyle(Color.appTextSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.appText)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 8)
        .filterSheet {
            SmartSheetFooter(primary: L("Setuju dan aktifkan AI"), secondary: L("Nanti saja"), onPrimary: agree, onSecondary: decline)
        }
        .background(Color.appBackground)
    }

    private func agree() {
        if isPreview { dismiss(); onAgree(); return }
        // agree now (works offline); the profile is updated in the background and retried at next launch
        Analytics.track(.aiConsent, ["granted": true])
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
            Analytics.track(.aiConsent, ["granted": false])
            SmartTrackerConsent.markPromptSeen(for: profileId?.uuidString)
            if SmartTrackerConsent.isGranted {
                SmartTrackerConsent.isGranted = false
                if let profileId { Task { try? await SupabaseSDK.revokeSmartTrackerConsent(profileId: profileId) } }
            }
        }
        dismiss()
    }
}
