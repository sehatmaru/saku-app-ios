import XCTest
@testable import Sakuu

final class TransactionFilterTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)

    private func txn(_ type: Transaction.TransactionType, category: String? = nil, at date: Date = Date()) -> Transaction {
        Transaction(id: UUID().uuidString, accountId: "a", counterpartyAccountId: nil, categoryId: category, amount: 10_000,
                    type: type, description: nil, note: nil, date: date, delta: nil)
    }

    private func day(_ d: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: d, hour: hour))!
    }

    func testCategoryFilterKeepsOnlyThePickedCategories() {
        var filter = TransactionFilter()
        filter.expenseCategoryIds = ["food"]
        XCTAssertTrue(filter.matches(txn(.expense, category: "food")))
        XCTAssertFalse(filter.matches(txn(.expense, category: "bills")))
        XCTAssertFalse(filter.matches(txn(.expense, category: nil)), "uncategorized does not pass a category filter")
        XCTAssertFalse(filter.matches(txn(.income, category: "salary")))
        XCTAssertFalse(filter.matches(txn(.transfer)))
        XCTAssertFalse(filter.matches(txn(.adjustment)))
    }

    func testExpenseAndIncomeCategoriesCombine() {
        var filter = TransactionFilter()
        filter.expenseCategoryIds = ["food"]
        filter.incomeCategoryIds = ["salary"]
        XCTAssertTrue(filter.matches(txn(.expense, category: "food")))
        XCTAssertTrue(filter.matches(txn(.income, category: "salary")))
        XCTAssertFalse(filter.matches(txn(.income, category: "gift")))
    }

    func testDateRangeCountsWholeDays() {
        var filter = TransactionFilter()
        filter.dateFrom = day(14, hour: 11)   // "Hari Ini" sets now, not midnight
        filter.dateTo = day(14, hour: 11)
        XCTAssertTrue(filter.matches(txn(.expense, at: day(14, hour: 8))), "earlier the same day is in")
        XCTAssertTrue(filter.matches(txn(.expense, at: day(14, hour: 23))), "later the same day is in")
        XCTAssertFalse(filter.matches(txn(.expense, at: day(13, hour: 23))))
        XCTAssertFalse(filter.matches(txn(.expense, at: day(15, hour: 1))))
    }

    func testTypesRecurringAndRecorderStillApply() {
        var filter = TransactionFilter()
        filter.transactionTypes = [.income, .expense]
        XCTAssertTrue(filter.matches(txn(.income)))
        XCTAssertFalse(filter.matches(txn(.transfer)))
        filter.reset()
        filter.recorderId = "someone"
        XCTAssertFalse(filter.matches(txn(.expense)))
    }
}
