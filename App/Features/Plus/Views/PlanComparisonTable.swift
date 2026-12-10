import SwiftUI

/// Free next to Plus, in the style of the landing page. Limits come from `FreeLimits`, so the table follows the app.
/// The row for the reason the paywall opened goes first; the rest wait behind "Lihat semua".
struct PlanComparisonTable: View {
    let reason: PlusReason
    @State private var showsAll = false
    @ObservedObject private var workspaces = WorkspaceStore.shared

    private static let visibleCount = 6
    private static let columnWidth: CGFloat = 76

    private struct Row: Identifiable {
        let id: String
        let title: String
        /// The free limit; nil means free does not include it.
        let free: Int?
    }

    private var rows: [Row] {
        // Same order as the landing page. The AI row waits until the free quota is a real number.
        var list = [
            Row(id: "wallets", title: L("Dompet"), free: FreeLimits.moneyWallets),
            Row(id: "investment", title: L("Dompet investasi"), free: FreeLimits.investmentWallets),
            Row(id: "budgets", title: L("Budget"), free: FreeLimits.budgets),
            Row(id: "expense", title: L("Kategori pengeluaran"), free: FreeLimits.expenseCategories),
            Row(id: "income", title: L("Kategori pemasukan"), free: FreeLimits.incomeCategories),
        ]
        // K37: the free plan owns one shared Workspace, once Workspace is open to the person
        if workspaces.showsSwitcher { list.append(Row(id: "workspace", title: L("Workspace bersama milikmu"), free: 1)) }
        list += [
            Row(id: "receipt", title: L("Foto struk atau screenshot"), free: nil),
            Row(id: "notifications", title: L("Notifikasi bank lewat Pintasan"), free: nil),
            Row(id: "pdf", title: L("Laporan PDF lengkap dengan analisis"), free: nil),
        ]
        if let first = focusedID, let index = list.firstIndex(where: { $0.id == first }) {
            list.insert(list.remove(at: index), at: 0)
        }
        return list
    }

    /// The row that answers why the paywall opened.
    private var focusedID: String? {
        switch reason {
        case .moneyWallets: "wallets"
        case .investmentWallets: "investment"
        case .categories(let type): type == .income ? "income" : "expense"
        case .budgets: "budgets"
        case .workspaces: "workspace"
        case .notifications: "notifications"
        case .receiptPhoto: "receipt"
        case .pdfReport: "pdf"
        case .aiHelp, .general: nil
        }
    }

    private var shownRows: [Row] {
        showsAll ? rows : Array(rows.prefix(Self.visibleCount))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ForEach(shownRows) { row in
                rowView(row)
            }
            if rows.count > Self.visibleCount {
                Button {
                    withAnimation(.settle(0.3)) { showsAll.toggle() }
                } label: {
                    Text(showsAll ? L("Lebih sedikit") : L("Lihat semua"))
                        .font(.app(15, weight: .semibold)).foregroundStyle(Color.appPrimary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .padding(.trailing, Self.columnWidth)
            }
        }
        .background(alignment: .trailing) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.appPrimary.opacity(0.10))
                .frame(width: Self.columnWidth)
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            Text(L("Gratis")).font(.app(13, weight: .semibold)).foregroundStyle(Color.appTextSecondary)
                .frame(width: Self.columnWidth)
            Text("Pro").font(.app(13, weight: .semibold)).foregroundStyle(Color.appPrimaryText)
                .frame(width: Self.columnWidth)
        }
        .frame(height: 40)
        .accessibilityHidden(true)
    }

    private func rowView(_ row: Row) -> some View {
        let focused = row.id == focusedID
        return HStack(spacing: 0) {
            HStack(spacing: 8) {
                if focused { Circle().fill(Color.appPrimary).frame(width: 6, height: 6) }
                Text(row.title)
                    .font(.app(15, weight: focused ? .semibold : .regular)).foregroundStyle(Color.appText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            freeCell(row.free).frame(width: Self.columnWidth)
            plusCell(row.free).frame(width: Self.columnWidth)
        }
        .frame(minHeight: 48)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.free.map { L("%@: gratis %lld, Pro tanpa batas", row.title, $0) }
                            ?? L("%@: hanya di Pro", row.title))
    }

    @ViewBuilder private func freeCell(_ limit: Int?) -> some View {
        if let limit {
            Text("\(limit)").font(.app(17, weight: .semibold)).monospacedDigit().foregroundStyle(Color.appText)
        } else {
            Image(systemName: "minus").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.appTextTertiary)
        }
    }

    @ViewBuilder private func plusCell(_ limit: Int?) -> some View {
        if limit != nil {
            Image(systemName: "infinity").font(.system(size: 19, weight: .bold)).foregroundStyle(Color.appPrimary)
        } else {
            Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(Color.appPrimary)
        }
    }
}
