import SwiftUI

/// Free next to Pro, in the style of the landing page. Limits come from `FreeLimits`, so the table follows the app.
struct PlanComparisonTable: View {
    @ObservedObject private var workspaces = WorkspaceStore.shared
    /// Sakuu Pro accounts see only what Pro includes, without the Gratis column.
    var proOnly = false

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
        return list
    }

    var body: some View {
        let table = VStack(spacing: 0) {
            header
            ForEach(rows) { row in
                rowView(row)
            }
        }
        .background(alignment: .trailing) {
            RoundedRectangle(cornerRadius: proOnly ? 24 : 16, style: .continuous)
                .fill(proOnly ? Color.appPrimary : Color.appPrimary.opacity(0.10))
                .frame(width: Self.columnWidth)
        }
        if proOnly {
            // Pro accounts: one grey card, "Manfaat paket" on the left and the Pro column filled in green
            table.padding(.horizontal, 16).padding(.vertical, 8)
                .background(Color.appFill, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        } else {
            table
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            if proOnly {
                Text(L("Manfaat paket")).font(.app(15, weight: .semibold)).foregroundStyle(Color.appText)
                Spacer(minLength: 0)
            } else {
                Spacer(minLength: 0)
                Text(L("Gratis")).font(.app(13, weight: .semibold)).foregroundStyle(Color.appTextSecondary)
                    .frame(width: Self.columnWidth)
            }
            Text("Pro").font(.app(proOnly ? 15 : 13, weight: .semibold)).foregroundStyle(proOnly ? Color.white : Color.appPrimaryText)
                .frame(width: Self.columnWidth)
        }
        .frame(height: proOnly ? 48 : 40)
        .accessibilityHidden(true)
    }

    private func rowView(_ row: Row) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(row.title)
                    .font(.app(15, weight: .regular)).foregroundStyle(Color.appText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !proOnly { freeCell(row.free).frame(width: Self.columnWidth) }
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
            Image(systemName: "infinity").font(.system(size: 19, weight: .bold)).foregroundStyle(proOnly ? Color.white : Color.appPrimary)
        } else {
            Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(proOnly ? Color.white : Color.appPrimary)
        }
    }
}
