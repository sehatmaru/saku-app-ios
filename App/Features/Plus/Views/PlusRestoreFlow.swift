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
