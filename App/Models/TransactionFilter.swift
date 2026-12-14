import Foundation

struct TransactionFilter: Equatable {
    var transactionTypes: Set<Transaction.TransactionType> = []
    var expenseCategoryIds: Set<String> = []
    var incomeCategoryIds: Set<String> = []
    var dateFrom: Date?
    var dateTo: Date?
    /// Only transactions posted from recurring bills.
    var recurringOnly = false
    /// Only what this member recorded (K17); a profile id.
    var recorderId: String?

    var hasActiveFilters: Bool {
        !transactionTypes.isEmpty
            || !expenseCategoryIds.isEmpty
            || !incomeCategoryIds.isEmpty
            || dateFrom != nil
            || dateTo != nil
            || recurringOnly
            || recorderId != nil
    }

    var activeFilterCount: Int {
        var count = 0
        if !transactionTypes.isEmpty { count += 1 }
        if !expenseCategoryIds.isEmpty { count += 1 }
        if !incomeCategoryIds.isEmpty { count += 1 }
        if dateFrom != nil || dateTo != nil { count += 1 }
        if recurringOnly { count += 1 }
        if recorderId != nil { count += 1 }
        return count
    }

    /// Whether a transaction passes every filter here (the text search is separate).
    /// A category filter keeps only expenses in the chosen expense categories and income in the chosen income categories;
    /// an uncategorized entry or another type does not pass it. Dates count whole days.
    func matches(_ tx: Transaction, calendar: Calendar = .current) -> Bool {
        if !transactionTypes.isEmpty, !transactionTypes.contains(tx.type) { return false }
        if recurringOnly, !tx.isRecurring { return false }
        if let recorderId, tx.recorderId != recorderId { return false }
        if !expenseCategoryIds.isEmpty || !incomeCategoryIds.isEmpty {
            guard let id = tx.categoryId else { return false }
            switch tx.type {
            case .expense: if !expenseCategoryIds.contains(id) { return false }
            case .income: if !incomeCategoryIds.contains(id) { return false }
            default: return false
            }
        }
        // a date picked with a time of day (the presets use "now") must not cut off the same day's earlier entries
        if let dateFrom, tx.date < calendar.startOfDay(for: dateFrom) { return false }
        if let dateTo, let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: dateTo)), tx.date >= end { return false }
        return true
    }

    mutating func reset() {
        transactionTypes = []
        expenseCategoryIds = []
        incomeCategoryIds = []
        dateFrom = nil
        dateTo = nil
        recurringOnly = false
        recorderId = nil
    }
}
