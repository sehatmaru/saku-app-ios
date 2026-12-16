import SwiftUI
import UIKit

/// Draws the PDF report of design "Laporan Keuangan v3" (Fitur 8 US3): A4 portrait, 595 × 842 pt, margins 36 / 34.5 pt,
/// every size taken from the design's SwiftUI specification (px × 0.75). Page 1 never changes layout; page 2 only
/// carries the full budget and wallet tables when page 1 had to cut them. The analysis and the three suggestions
/// (Fitur 7) are always three of each and never run onto page 2; in the free preview their detail is left out of the
/// file entirely (a same-length replacement is drawn in pale grey), so what can be copied is the replacement.
@MainActor
enum ReportRenderer {
    // MARK: Page and palette

    private static let page = CGSize(width: 595, height: 842)
    private static let marginX: CGFloat = 48
    private static let marginY: CGFloat = 34.5
    private static var width: CGFloat { page.width - marginX * 2 }

    private static func color(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
    private static let ink = color(0x111111), body = color(0x3A3A3C), secondary = color(0x6E6E73)
    private static let green = color(0x16875A), rule = color(0xEDEDF0), rowRule = color(0xF2F2F4)
    private static let warningText = color(0xA8520A), dangerText = color(0xC22F2F)
    private static let warningBar = color(0xC4610A), dangerBar = color(0xD93636)
    private static let investment = color(0x946200), tagLine = color(0xD2D2D7)
    private static let stripFill = color(0xFAFAFB), scoreTint = color(0xBFE3D1), compareBar = color(0xA1A1A6)
    private static let skeleton = color(0xE5E5EA)
    private static let palette = [color(0x16875A), color(0x1A1F71), color(0xD9A93A), color(0x472B91), color(0xA1A1A6)]

    // MARK: Entry

    /// Two passes: the first counts the pages so every footer can say "dari N".
    static func data(_ model: ReportModel) -> Data {
        let count = render(model, total: 0).pages
        return render(model, total: count).data
    }

    private static func render(_ model: ReportModel, total: Int) -> (data: Data, pages: Int) {
        var pages = 0
        let data = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: page)).pdfData { context in
            let flow = Flow(context: context, model: model, total: total)
            flow.summary()
            flow.details()
            flow.finish()
            pages = flow.pageNumber
        }
        return (data, pages)
    }

    // MARK: Pages

    /// Page 1 is the summary: the headline, three numbers, the score, the findings and the advice, with room around them.
    /// What follows (categories, budgets, wallets) flows onto as many pages as it needs.
    @MainActor private final class Flow {
        let context: UIGraphicsPDFRendererContext
        let model: ReportModel
        let total: Int
        var y: CGFloat = marginY
        var pageNumber = 1
        private let limit = page.height - marginY - 11 - 6.75 - 14

        init(context: UIGraphicsPDFRendererContext, model: ReportModel, total: Int) {
            self.context = context; self.model = model; self.total = total
            context.beginPage()
        }

        func ensure(_ height: CGFloat) {
            guard y + height > limit else { return }
            footer(page: pageNumber, of: total)
            context.beginPage()
            pageNumber += 1
            y = header(model, y: marginY, secondPage: true) + 16
        }

        func finish() {
            let font = UIFont.systemFont(ofSize: 8.5)
            let note = NSAttributedString(string: model.footnote + "\n" + PeriodAnalysis.disclaimer,
                                          attributes: [.font: font, .foregroundColor: secondary])
            let height = ceil(note.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin, context: nil).height)
            ensure(height + 24)
            draw(note, x: marginX, y: y + 18, width: width, lineHeight: 12.5)
            footer(page: pageNumber, of: total)
        }

        /// Text whose right end sits on `edge`, whatever the font measures.
        private func right(_ string: String, _ font: UIFont, _ color: UIColor, edge: CGFloat, y: CGFloat) {
            text(string, font: font, color: color, x: edge - 320, y: y, width: 320, align: .right)
        }

        private func title(_ string: String, caption: String? = nil) {
            ensure(60)
            y += 24
            text(string, font: .systemFont(ofSize: 13, weight: .semibold), color: ink, x: marginX, y: y, width: 300, kern: -0.2)
            if let caption {
                let font = UIFont.systemFont(ofSize: 9)
                text(caption, font: font, color: secondary, x: marginX + width - textWidth(caption, font: font), y: y + 3, width: 300)
            }
            y += 26
        }

        // MARK: Summary

        func summary() {
            y = header(model, y: y, secondPage: false) + 14
            y = periodLine(model, y: y) + 8
            y = headline(model, y: y) + 22
            figures()
            guard let analysis = model.analysis else {
                y = text(PeriodAnalysis.noDataMessage, font: .systemFont(ofSize: 10.5), color: body, x: marginX, y: y + 8, width: width)
                return
            }
            let hidden = model.hidesAnalysisDetail
            if let note = analysis.note {
                y = draw(attributed(note, font: .systemFont(ofSize: 9.5), color: secondary, lineHeight: 14), x: marginX, y: y + 4, width: width) + 4
            }
            if let score = analysis.score { scoreRow(score) }
            title(L("Temuan"))
            for finding in analysis.findings { findingRow(finding, hidden: hidden) }
            title(L("Saran"), caption: L("Perkiraan dampak untuk periode berikutnya"))
            for (index, suggestion) in analysis.suggestions.enumerated() { adviceRow(index, suggestion, hidden: hidden) }
        }

        private func figures() {
            let column = width / 3
            let netTone = model.net < 0 ? dangerText : green
            let items: [(String, String, UIColor)] = [
                (L("Masuk"), ReportModel.rupiah(model.income, hidden: model.isPrivate), green),
                (L("Keluar"), ReportModel.rupiah(model.expense, hidden: model.isPrivate), ink),
                (L("Net"), ReportModel.rupiah(model.net, sign: true, hidden: model.isPrivate), netTone),
            ]
            for (index, item) in items.enumerated() {
                let x = marginX + CGFloat(index) * column
                text(item.0, font: .systemFont(ofSize: 9.5), color: secondary, x: x, y: y, width: column - 12)
                text(item.1, font: .systemFont(ofSize: 17, weight: .medium), color: item.2, x: x, y: y + 15, width: column - 12, kern: -0.4)
            }
            y += 52
        }

        private func scoreRow(_ score: PeriodAnalysis.Analysis.Score) {
            let toneColor: (UIColor, UIColor) = score.value >= 60 ? (green, green) : score.value >= 40 ? (warningText, warningBar) : (dangerText, dangerBar)
            y += 6
            text(L("Skor kesehatan"), font: .systemFont(ofSize: 9.5), color: secondary, x: marginX, y: y, width: 160)
            text("\(score.value)", font: .systemFont(ofSize: 28, weight: .light), color: ink, x: marginX, y: y + 12, width: 80, kern: -1)
            let barX = marginX + 120, barWidth = width - 120
            rule.setFill()
            UIBezierPath(roundedRect: CGRect(x: barX, y: y + 28, width: barWidth, height: 4), cornerRadius: 2).fill()
            toneColor.1.setFill()
            UIBezierPath(roundedRect: CGRect(x: barX, y: y + 28, width: barWidth * CGFloat(min(score.value, 100)) / 100, height: 4), cornerRadius: 2).fill()
            text(score.label ?? L("Sementara"), font: .systemFont(ofSize: 9.5, weight: .semibold), color: toneColor.0, x: barX, y: y + 38, width: 200)
            y += 62
        }

        private func findingRow(_ finding: PeriodAnalysis.Finding, hidden: Bool) {
            ensure(70)
            let heading = fitted(finding.title, finding.title, font: .systemFont(ofSize: 11.5, weight: .semibold), color: ink, lineHeight: 15,
                                 width: width, maxLines: 2)
            y = block(heading, x: marginX, y: y, width: width, lineHeight: 15, maxLines: 2, hidden: false) + 3
            let detail = fitted(finding.body, finding.shortBody, font: .systemFont(ofSize: 10), color: secondary, lineHeight: 14.5, width: width,
                                maxLines: 2, highlights: finding.highlights, highlight: .systemFont(ofSize: 10, weight: .semibold))
            y = block(detail, x: marginX, y: y, width: width, lineHeight: 14.5, maxLines: 2, hidden: hidden) + 16
        }

        private func adviceRow(_ index: Int, _ suggestion: PeriodAnalysis.Suggestion, hidden: Bool) {
            ensure(70)
            let impactWidth: CGFloat = 110, numberWidth: CGFloat = 24
            let textX = marginX + numberWidth, available = width - numberWidth - impactWidth - 12
            text("\(index + 1)", font: .systemFont(ofSize: 15, weight: .light), color: green, x: marginX, y: y, width: numberWidth)
            let action = fitted(suggestion.action, suggestion.shortAction, font: .systemFont(ofSize: 11.5, weight: .semibold), color: ink,
                                lineHeight: 15, width: available, maxLines: 2)
            var bottom = block(action, x: textX, y: y, width: available, lineHeight: 15, maxLines: 2, hidden: hidden) + 3
            let reason = fitted(suggestion.reason, suggestion.shortReason, font: .systemFont(ofSize: 10), color: secondary, lineHeight: 14.5,
                                width: available, maxLines: 2)
            bottom = block(reason, x: textX, y: bottom, width: available, lineHeight: 14.5, maxLines: 2, hidden: hidden)
            if !suggestion.impact.isEmpty {
                line(suggestion.impact, font: .systemFont(ofSize: 10.5, weight: .semibold), color: green, x: marginX + width - impactWidth, y: y + 1,
                     width: impactWidth, hidden: hidden, align: .right)
            }
            y = bottom + 16
        }

        // MARK: Details

        func details() {
            let slices = model.allSlices
            let showsWallets = model.showsWallets && !model.wallets.isEmpty
            guard !slices.isEmpty || model.hasBudgets || showsWallets else { return }
            footer(page: pageNumber, of: total)
            context.beginPage()
            pageNumber += 1
            y = header(model, y: marginY, secondPage: true) + 16
            y = periodLine(model, y: y) - 8

            if !slices.isEmpty {
                title(L("Pengeluaran per kategori"))
                for slice in slices.prefix(10) { categoryRow(slice) }
            }
            if model.hasBudgets {
                title(L("Budget"), caption: L("Terpakai dari budget"))
                for budget in model.budgets { budgetRow(budget) }
                totalRow(L("Total"), "\(ReportModel.rupiah(model.totalSpent, hidden: model.isPrivate)) / \(ReportModel.rupiah(model.totalBudget, hidden: model.isPrivate))")
            } else if !slices.isEmpty {
                ensure(40)
                let invite = NSMutableAttributedString(string: L("Buat budget di Sakuu"),
                                                       attributes: [.font: UIFont.systemFont(ofSize: 10, weight: .semibold), .foregroundColor: green])
                invite.append(NSAttributedString(string: " " + L("agar laporan berikutnya menampilkan status Aman, Mendekati, atau Lewat per kategori."),
                                                 attributes: [.font: UIFont.systemFont(ofSize: 10), .foregroundColor: secondary]))
                y = draw(invite, x: marginX, y: y + 6, width: width, lineHeight: 14.5) + 8
            }
            if showsWallets {
                title(L("Saldo dompet"), caption: L("Saldo per %@", shortDate(model.createdAt)))
                for wallet in model.wallets { walletRow(wallet) }
                totalRow(L("Total saldo"), ReportModel.rupiah(model.totalWallets))
            }
        }

        private func categoryRow(_ slice: ReportModel.Slice) {
            ensure(30)
            let font = UIFont.systemFont(ofSize: 10.5)
            let amount = ReportModel.rupiah(slice.amount, hidden: model.isPrivate)
            let percent = ReportModel.percent(slice.share)
            text(slice.name, font: font, color: body, x: marginX, y: y, width: width - 160)
            text(percent, font: font, color: secondary, x: marginX + width - 34, y: y, width: 34, align: .right)
            right(amount, font, body, edge: marginX + width - 44, y: y)
            rule.setFill()
            UIBezierPath(roundedRect: CGRect(x: marginX, y: y + 18, width: width, height: 2.5), cornerRadius: 1.25).fill()
            green.setFill()
            UIBezierPath(roundedRect: CGRect(x: marginX, y: y + 18, width: max(2, width * CGFloat(slice.share)), height: 2.5), cornerRadius: 1.25).fill()
            y += 30
        }

        private func budgetRow(_ line: ReportModel.BudgetLine) {
            ensure(30)
            let font = UIFont.systemFont(ofSize: 10.5)
            let (label, barColor, textColor) = style(line.status)
            let amounts = "\(ReportModel.rupiah(line.spent, hidden: model.isPrivate)) / \(ReportModel.rupiah(line.amount, hidden: model.isPrivate))"
            let statusX = marginX + width - 56, percentX = statusX - 38
            text(line.name, font: font, color: body, x: marginX, y: y, width: width - 260)
            if line.isProvisional {
                let tag = L("Sementara"), tagFont = UIFont.systemFont(ofSize: 8)
                text(tag, font: tagFont, color: secondary, x: marginX + min(textWidth(line.name, font: font), width - 300) + 6, y: y + 2, width: 60)
            }
            right(amounts, font, secondary, edge: percentX - 8, y: y)
            text(ReportModel.percent(line.progress), font: .systemFont(ofSize: 10.5, weight: .medium), color: body, x: percentX, y: y, width: 34, align: .right)
            text(label, font: .systemFont(ofSize: 10.5, weight: .semibold), color: textColor, x: statusX, y: y, width: 56, align: .right)
            rule.setFill()
            UIBezierPath(roundedRect: CGRect(x: marginX, y: y + 18, width: width, height: 2.5), cornerRadius: 1.25).fill()
            barColor.setFill()
            UIBezierPath(roundedRect: CGRect(x: marginX, y: y + 18, width: max(2, width * CGFloat(min(line.progress, 1))), height: 2.5), cornerRadius: 1.25).fill()
            y += 30
        }

        private func walletRow(_ wallet: ReportModel.WalletLine) {
            ensure(24)
            let font = UIFont.systemFont(ofSize: 10.5)
            let amount = ReportModel.rupiah(wallet.isCreditCard ? -wallet.balance : wallet.balance, hidden: false)
            text(wallet.name, font: font, color: body, x: marginX, y: y, width: width - 160)
            if wallet.isInvestment || wallet.isCreditCard {
                text(wallet.isCreditCard ? L("Tagihan") : L("Investasi"), font: .systemFont(ofSize: 8.5), color: investment,
                     x: marginX + min(textWidth(wallet.name, font: font), width - 220) + 6, y: y + 1.5, width: 70)
            }
            right(amount, font, body, edge: marginX + width, y: y)
            y += 24
        }

        private func totalRow(_ label: String, _ value: String) {
            ensure(30)
            fill(rule, CGRect(x: marginX, y: y, width: width, height: 0.75))
            let bold = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
            text(label, font: bold, color: ink, x: marginX, y: y + 9, width: 160)
            right(value, bold, ink, edge: marginX + width, y: y + 9)
            y += 30
        }
    }

    // MARK: Header and headline

    private static func header(_ model: ReportModel, y: CGFloat, secondPage: Bool) -> CGFloat {
        let logoSize: CGFloat = 21
        if let logo = logoImage() { logo.draw(in: CGRect(x: marginX, y: y - 1, width: logoSize, height: logoSize)) }
        let wordmark = UIFont(name: "PlusJakartaSans-Regular_ExtraBold", size: 14.25) ?? .systemFont(ofSize: 14.25, weight: .heavy)
        text("Sakuu", font: wordmark, color: ink, x: marginX + logoSize + 5.25, y: y + 1, width: 100, kern: -0.3)

        let right = marginX + width
        let title = secondPage ? L("Lanjutan") : L("Laporan Keuangan")
        let titleFont = UIFont.systemFont(ofSize: 9, weight: .semibold)
        var x = right - textWidth(title, font: titleFont)
        text(title, font: titleFont, color: ink, x: x, y: y, width: 200)
        let tags = (model.isPrivate ? [L("Mode privasi")] : []) + (model.isPreview ? [L("Pratinjau")] : [])
        for tag in tags {
            let tagFont = UIFont.systemFont(ofSize: 7.5)
            let w = textWidth(tag, font: tagFont) + 7.5
            x -= w + 4.5
            let box = CGRect(x: x, y: y - 0.5, width: w, height: 12)
            let path = UIBezierPath(roundedRect: box, cornerRadius: 3)
            path.lineWidth = 0.75
            tagLine.setStroke(); path.stroke()
            text(tag, font: tagFont, color: body, x: x + 3.75, y: y + 1.5, width: w)
        }
        let line = secondPage ? model.periodTitle : "\(model.userName) · \(L("Dibuat %@", stamp(model.createdAt)))"
        let small = UIFont.systemFont(ofSize: 8.25)
        text(line, font: small, color: secondary, x: right - textWidth(line, font: small), y: y + 14, width: 300)
        return y + 30
    }

    private static func periodLine(_ model: ReportModel, y: CGFloat) -> CGFloat {
        let font = UIFont.systemFont(ofSize: 9)
        let bold = UIFont.systemFont(ofSize: 9, weight: .semibold)
        let string = NSMutableAttributedString(string: model.periodTitle, attributes: [.font: bold, .foregroundColor: ink])
        string.append(NSAttributedString(string: " · \(model.periodKind)", attributes: [.font: font, .foregroundColor: secondary]))
        return draw(string, x: marginX, y: y, width: width)
    }

    private static func headline(_ model: ReportModel, y: CGFloat) -> CGFloat {
        let font = UIFont.systemFont(ofSize: 20, weight: .semibold)
        let string = NSMutableAttributedString()
        for run in model.headline {
            let tone: UIColor
            switch run.tone {
            case .neutral: tone = ink
            case .positive: tone = green
            case .warning: tone = warningText
            case .danger: tone = dangerText
            }
            string.append(NSAttributedString(string: run.text, attributes: [.font: font, .foregroundColor: tone, .kern: -0.5]))
        }
        return draw(string, x: marginX, y: y, width: 495, lineHeight: 24)
    }

    private static func style(_ status: ReportModel.BudgetStatus) -> (String, UIColor, UIColor) {
        switch status {
        case .safe: (L("Aman"), green, green)
        case .near: (L("Mendekati"), warningBar, warningText)
        case .over: (L("Lewat"), dangerBar, dangerText)
        }
    }

    // MARK: Analysis and suggestions (Fitur 7)

    private static func tone(_ tone: ReportModel.Tone) -> UIColor {
        switch tone {
        case .neutral: ink
        case .positive: green
        case .warning: warningText
        case .danger: dangerText
        }
    }

    private static func barTone(_ tone: ReportModel.Tone) -> UIColor {
        switch tone {
        case .neutral, .positive: green
        case .warning: warningBar
        case .danger: dangerBar
        }
    }

    /// Same length and layout, nothing readable: letters become "x" and digits "0". The free preview draws this in pale
    /// grey instead of the real text, so what can be copied out of the file is the replacement.
    private static func masked(_ string: String) -> String {
        String(string.map { $0.isLetter ? "x" : ($0.isNumber ? "0" : $0) })
    }

    private static func attributed(_ string: String, font: UIFont, color: UIColor, lineHeight: CGFloat, highlights: [String] = [],
                                   highlight: UIFont? = nil) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = lineHeight; style.maximumLineHeight = lineHeight
        let result = NSMutableAttributedString(string: string, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
        for token in highlights where !token.isEmpty {
            var range = NSRange(location: 0, length: result.length)
            while true {
                let found = (result.string as NSString).range(of: token, options: [], range: range)
                if found.location == NSNotFound { break }
                result.addAttribute(.font, value: highlight ?? font, range: found)
                let next = found.location + found.length
                range = NSRange(location: next, length: result.length - next)
            }
        }
        return result
    }

    private static func lineCount(_ string: NSAttributedString, width w: CGFloat) -> Int {
        let storage = NSTextStorage(attributedString: string)
        let container = NSTextContainer(size: CGSize(width: w, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        let layout = NSLayoutManager()
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        var count = 0
        layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) { _, _, _, _, _ in count += 1 }
        return count
    }

    /// Draws `string` in at most `maxLines` lines. Hidden (free preview): the masked text in pale grey.
    @discardableResult
    private static func block(_ string: NSAttributedString, x: CGFloat, y: CGFloat, width w: CGFloat, lineHeight: CGFloat,
                              maxLines: Int, hidden: Bool) -> CGFloat {
        let drawn: NSAttributedString
        if hidden {
            let copy = NSMutableAttributedString(attributedString: string)
            copy.mutableString.setString(masked(string.string))
            copy.addAttribute(.foregroundColor, value: skeleton, range: NSRange(location: 0, length: copy.length))
            drawn = copy
        } else {
            drawn = string
        }
        let shown = min(lineCount(drawn, width: w), maxLines)
        drawn.draw(with: CGRect(x: x, y: y, width: w, height: lineHeight * CGFloat(shown)),
                   options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
        return y + lineHeight * CGFloat(shown)
    }

    /// One line of text, masked in pale grey when hidden.
    @discardableResult
    private static func line(_ string: String, font: UIFont, color: UIColor, x: CGFloat, y: CGFloat, width w: CGFloat, hidden: Bool,
                             align: NSTextAlignment = .left, kern: CGFloat = 0) -> CGFloat {
        text(hidden ? masked(string) : string, font: font, color: hidden ? skeleton : color, x: x, y: y, width: w, align: align, kern: kern)
    }

    /// The long text, or the short one when the long one runs past `maxLines`: the font is never made smaller.
    private static func fitted(_ long: String, _ short: String, font: UIFont, color: UIColor, lineHeight: CGFloat, width w: CGFloat,
                               maxLines: Int, highlights: [String] = [], highlight: UIFont? = nil) -> NSAttributedString {
        let first = attributed(long, font: font, color: color, lineHeight: lineHeight, highlights: highlights, highlight: highlight)
        if lineCount(first, width: w) <= maxLines { return first }
        return attributed(short, font: font, color: color, lineHeight: lineHeight, highlights: highlights, highlight: highlight)
    }

    // MARK: Footnote and footer

    private static func footer(page number: Int, of count: Int) {
        let top = page.height - marginY - 11
        fill(rule, CGRect(x: marginX, y: top - 6.75, width: width, height: 0.75))
        let font = UIFont.systemFont(ofSize: 7.5)
        text(L("Dibuat dengan Sakuu"), font: font, color: secondary, x: marginX, y: top, width: 200)
        let label = L("Halaman %lld dari %lld", number, count)
        text(label, font: font, color: secondary, x: marginX + width - textWidth(label, font: font), y: top, width: 200)
    }

    // MARK: Drawing helpers

    @discardableResult
    private static func text(_ string: String, font: UIFont, color: UIColor, x: CGFloat, y: CGFloat, width: CGFloat,
                             align: NSTextAlignment = .left, kern: CGFloat = 0) -> CGFloat {
        let style = NSMutableParagraphStyle()
        style.alignment = align
        style.lineBreakMode = .byTruncatingTail
        let attributed = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style, .kern: kern])
        attributed.draw(with: CGRect(x: x, y: y, width: width, height: ceil(font.lineHeight)), options: .usesLineFragmentOrigin, context: nil)
        return y + ceil(font.lineHeight)
    }

    @discardableResult
    private static func draw(_ string: NSAttributedString, x: CGFloat, y: CGFloat, width: CGFloat, lineHeight: CGFloat? = nil) -> CGFloat {
        let mutable = NSMutableAttributedString(attributedString: string)
        if let lineHeight {
            let style = NSMutableParagraphStyle()
            style.minimumLineHeight = lineHeight; style.maximumLineHeight = lineHeight
            mutable.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: mutable.length))
        }
        let height = ceil(mutable.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                               options: .usesLineFragmentOrigin, context: nil).height)
        mutable.draw(with: CGRect(x: x, y: y, width: width, height: height), options: .usesLineFragmentOrigin, context: nil)
        return y + height
    }

    private static func textWidth(_ string: String, font: UIFont) -> CGFloat {
        ceil((string as NSString).size(withAttributes: [.font: font]).width)
    }

    private static func fill(_ color: UIColor, _ rect: CGRect) {
        color.setFill()
        UIRectFill(rect)
    }

    private static func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale
        formatter.dateFormat = "d MMM"
        return formatter.string(from: date)
    }

    private static func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale
        formatter.dateFormat = "d MMM yyyy, HH.mm"
        return formatter.string(from: date)
    }

    /// The app's own logo (cards in a green pocket), drawn once as an image.
    private static func logoImage() -> UIImage? {
        let renderer = ImageRenderer(content: PocketLogo(isOpen: true, pocketColor: Color(hex: "16875A"), isPlain: true)
            .frame(width: 21, height: 21))
        renderer.scale = 6
        return renderer.uiImage
    }
}
