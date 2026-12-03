import XCTest
@testable import Sakuu

final class ImageParserTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Jakarta")!
        return c
    }()

    private func account(_ id: String, _ name: String, _ type: Account.AccountType) -> Account {
        Account(id: id, name: name, type: type, icon: nil, isArchived: false, isDefault: false, openingBalance: 0, creditLimit: nil, dueDate: nil)
    }

    private var context: SmartParser.Context {
        SmartParser.Context(accounts: [account("gopay", "GoPay", .ewallet), account("bca", "BCA", .bank)],
                            categories: [Category(id: "kopi", name: "Jajan & Kopi", icon: nil, color: nil, type: .expense, systemKey: nil)],
                            now: calendar.date(from: DateComponents(year: 2026, month: 10, day: 14, hour: 14))!, calendar: calendar)
    }

    func testPaymentProofIsOneDraft() {
        let r = ImageParser.parse(lines: ["Pembayaran berhasil", "GoPay", "Kopi Kenangan", "14 Okt 2026", "Total  Rp 25.000", "Saldo GoPay Rp 500.000"], context: context)
        XCTAssertEqual(r.drafts.count, 1)
        XCTAssertEqual(r.drafts[0].amount, 25_000)
        XCTAssertEqual(r.drafts[0].accountId, "gopay")
        XCTAssertEqual(r.drafts[0].source, .photo)
        XCTAssertNil(r.drafts[0].note)
    }

    /// An e-wallet receipt: the shop is the line above "Order Amount", the status bar and "Merchant Area" are not the title,
    /// and the total is the Payment Amount after the discount.
    func testEwalletReceiptTakesShopAndSkipsStatusBar() {
        let lines = ["9.05  !!!! LTE •", "Success", "Rp17.000", "FamilyMart CAPITAL PLACE", "Order Amount  Rp17.000", "Discount Amount  -Rp3",
                     "Payment Amount  Rp16.997", "Payment Details", "Acquirer Name  ShopeePay", "Merchant Area  KOTA JAKARTA SE",
                     "Transaction Time  13 Nov 2026 09:04:58", "Split Bill  Done"]
        let r = ImageParser.parse(lines: lines, context: context)
        XCTAssertEqual(r.drafts.count, 1)
        XCTAssertEqual(r.drafts[0].title, "Familymart Capital Place")
        XCTAssertEqual(r.drafts[0].amount, 16_997)
    }

    /// A bank history whose date is stacked over three lines, as Vision reads it (28 / Oct / 2026).
    func testHistoryWithStackedDatesBecomesOneDraftPerRow() {
        let lines = ["2810/FTSCY/WS95271 50000.00 OJAK", "28", "HOTMATUA SINA", "Oct  TRSF E-BANKING DB", "2026  IDR 50,000.00",
                     "28  TGL: 1028 QR 848 00000.00XL Priorit", "Oct  TRANSAKSI DEBIT", "2026  IDR 65,000.00",
                     "28  TGL: 1028 QR 899 00000.00Fore Coffe", "Oct  TRANSAKSI DEBIT", "2026  IDR 69,250.00"]
        let r = ImageParser.parse(lines: lines, context: context)
        XCTAssertEqual(r.drafts.map(\.amount), [50_000, 65_000, 69_250])
        XCTAssertEqual(r.drafts.map(\.title), ["Ojak Hotmatua Sina", "Xl Priorit", "Fore Coffe"])
        let day = calendar.dateComponents([.year, .month, .day], from: r.drafts[0].date)
        XCTAssertEqual([day.year, day.month, day.day], [2026, 10, 28])
    }

    func testReceiptWithSeveralRpLinesIsStillOneDraft() {
        let r = ImageParser.parse(lines: ["Warung Bu Tini", "14 Okt 2026", "Nasi goreng  Rp 32.000", "Es teh  Rp 8.000", "Total  Rp 40.000"], context: context)
        XCTAssertEqual(r.drafts.count, 1)
        XCTAssertEqual(r.drafts[0].amount, 40_000)
    }

    /// SAKU-868: the sign-off on a shop receipt is not money coming in.
    func testShopReceiptWithThankYouIsAnExpense() {
        let r = ImageParser.parse(lines: ["INDOMARET", "12/10/2026", "Subtotal 90.000", "Total 99.900", "Tunai 100.000", "Terima kasih telah berbelanja"], context: context)
        XCTAssertEqual(r.drafts.first?.kind, .expense)
    }

    func testKindWordKeepsRealIncomeAndIgnoresGreetingsAndEntrances() {
        XCTAssertEqual(ImageParser.kindWord(for: "Terima kasih telah berbelanja"), "bayar")
        XCTAssertEqual(ImageParser.kindWord(for: "Karcis pintu masuk parkir"), "bayar")
        XCTAssertEqual(ImageParser.kindWord(for: "Dana masuk dari Budi"), "terima")
        XCTAssertEqual(ImageParser.kindWord(for: "Transfer diterima BCA"), "terima")
        XCTAssertEqual(ImageParser.kindWord(for: "Top up GoPay berhasil"), "top up")
        XCTAssertEqual(ImageParser.kindWord(for: "Pembayaran berhasil, terima kasih"), "bayar")
    }

    func testReceiptTakesTotalNotSubtotalOrTax() {
        let r = ImageParser.parse(lines: ["INDOMARET", "12/10/2026", "Subtotal 90.000", "PPN 9.900", "Total 99.900", "Tunai 100.000"], context: context)
        XCTAssertEqual(r.drafts.first?.amount, 99_900)
        XCTAssertEqual(r.drafts.first?.title, "Indomaret")
    }

    func testMissingDateUsesTodayAndIsMarked() {
        let r = ImageParser.parse(lines: ["Warung Bu Ani", "Total Rp 30.000"], context: context)
        XCTAssertEqual(r.drafts.first?.date, context.now)
        XCTAssertNotNil(r.drafts.first?.note)
    }

    func testHistoryBecomesOneDraftPerRowAndCapsAtTwenty() {
        var lines = ["Mutasi rekening BCA"]
        for i in 1...22 { lines += ["\(i % 28 + 1)/10/2026", "TRX \(i)", "-\(i + 10).000"] }
        let r = ImageParser.parse(lines: lines, context: context)
        XCTAssertEqual(r.drafts.count, 20)
        XCTAssertTrue(r.truncated)
        XCTAssertEqual(r.totalRows, 22, "how many rows the picture had, for \"20 dari 22 baris\"")
        XCTAssertEqual(r.drafts[0].accountId, "bca")
    }

    func testNothingReadableGivesNoDraft() {
        XCTAssertTrue(ImageParser.parse(lines: ["abc", "xyz"], context: context).drafts.isEmpty)
        XCTAssertTrue(ImageParser.parse(lines: [], context: context).drafts.isEmpty)
    }
}
