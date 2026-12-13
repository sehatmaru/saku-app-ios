import SwiftUI

/// "Pulihkan pembelian" for the paywall and the status page: restore, ask before moving a subscription another account holds
/// (PRD P1), and say what happened. `say` shows a message in the host screen's own alert; `done` runs when Pro is open here.
@MainActor
final class PlusRestoreFlow: ObservableObject {
    @Published var isRestoring = false
    @Published var asksToMove = false

    func start(done: @escaping () -> Void, say: @escaping (String) -> Void) { run(transfer: false, done: done, say: say) }
    func move(done: @escaping () -> Void, say: @escaping (String) -> Void) { run(transfer: true, done: done, say: say) }

    private func run(transfer: Bool, done: @escaping () -> Void, say: @escaping (String) -> Void) {
        isRestoring = true
        Task {
            defer { isRestoring = false }
            switch await PlusPurchases.shared.restore(transfer: transfer) {
            case .restored:
                if transfer { say(L("Sakuu Pro sekarang aktif di akun ini.")) }
                done()
            case .noSubscription: say(L("Tidak ada langganan Sakuu Pro di Apple ID ini."))
            case .heldByOther: asksToMove = true
            case .limited(let date):
                say(L("Sakuu Pro baru saja dipindahkan. Kamu bisa memindahkannya lagi mulai %@. Salah akun? Kabari kami di hi@sakuu.app.",
                      PaydayCycle.dayMonth.string(from: date)))
            case .failed: say(L("Pemulihan belum berhasil. Coba lagi sebentar lagi."))
            }
        }
    }
}

private struct PlusRestoreDialog: ViewModifier {
    @ObservedObject var flow: PlusRestoreFlow
    let done: () -> Void
    let say: (String) -> Void

    func body(content: Content) -> some View {
        content.confirmDialog(isPresented: $flow.asksToMove, icon: "arrow.left.arrow.right",
                              title: L("Pindahkan Sakuu Pro ke akun ini?"),
                              message: L("Langganan di Apple ID ini sedang dipakai akun Sakuu lain. Akun itu kembali ke paket Gratis."),
                              confirmTitle: L("Pindahkan")) {
            flow.asksToMove = false
            flow.move(done: done, say: say)
        }
    }
}

extension View {
    /// The move confirmation for `flow`; confirming runs the restore again with the transfer.
    func plusRestoreDialog(_ flow: PlusRestoreFlow, done: @escaping () -> Void, say: @escaping (String) -> Void) -> some View {
        modifier(PlusRestoreDialog(flow: flow, done: done, say: say))
    }
}

/// Told once to the account that lost Sakuu Pro because the subscription was moved to another account.
struct PlusTransferNoticeSheet: View {
    let done: () -> Void

    private var title: AttributedString {
        var text = AttributedString(L("Sakuu Pro dipindahkan"))
        if let range = text.range(of: "Sakuu Pro") { text[range].foregroundColor = Color.appPrimary }
        return text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "crown.fill").font(.system(size: 22)).foregroundStyle(Color.appPrimary)
                .frame(width: 48, height: 48).background(Color.stSuccessBg, in: Circle())
            Text(title).font(.app(22, weight: .bold)).tracking(-0.3).fixedSize(horizontal: false, vertical: true)
            Text(L("Langganan di Apple ID ini sekarang dipakai akun Sakuu lain. Akun ini kembali ke Sakuu Gratis. Semua datamu tetap ada."))
                .font(.app(17)).lineSpacing(3).foregroundStyle(Color.appTextSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Color.appText)
        .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 12)
        .filterSheet { SmartSheetFooter(primary: L("Mengerti"), onPrimary: done) }
        .background(Color.appBackground)
    }
}
