import SwiftUI

/// Free next to Pro, in the style of the landing page. Limits come from `FreeLimits`, so the table follows the app.
/// The row for the reason the paywall opened goes first.
struct PlanComparisonTable: View {
    let reason: PlusReason
    @ObservedObject private var workspaces = WorkspaceStore.shared

    private static let columnWidth: CGFloat = 76

    private struct Row: Identifiable {
        let id: String
        let title: String
        /// The free limit; nil means free does not include it.
        let free: Int?
    }

    private var rows: [Row] {
        var list = [
            Row(id: "wallets", title: L("Dompet"), free: FreeLimits.moneyWallets),
            Row(id: "ai", title: L("Bantuan AI per bulan"), free: FreeLimits.aiHelpsPerMonth),
            Row(id: "categories", title: L("Kategori"), free: FreeLimits.expenseCategories),
        ]
        // K37: the free plan owns one shared Workspace, once Workspace is open to the person
        if workspaces.showsSwitcher { list.append(Row(id: "workspace", title: L("Workspace bersama"), free: 1)) }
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
        case .moneyWallets, .investmentWallets: "wallets"
        case .categories: "categories"
        case .aiHelp: "ai"
        case .workspaces: "workspace"
        case .notifications: "notifications"
        case .receiptPhoto: "receipt"
        case .pdfReport: "pdf"
        case .budgets, .general: nil
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ForEach(rows) { row in
                rowView(row)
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
        .accessibilityLabel(row.free.map { L("%@: gratis %lld, Sakuu Pro tanpa batas", row.title, $0) }
                            ?? L("%@: hanya di Sakuu Pro", row.title))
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
