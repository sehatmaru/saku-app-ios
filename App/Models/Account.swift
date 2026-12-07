import Foundation

struct Account: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let type: AccountType
    let icon: String?
    var isArchived: Bool
    let isDefault: Bool
    let openingBalance: Double
    var currentBalance: Double? = nil
    let creditLimit: Double?
    let dueDate: String?
    var subscriptionsTotal: Double? = nil
    /// Credit cards: day of the month the statement is printed (cut-off).
    var statementDay: Int? = nil
    /// Card colour as hex (no #), picked when the wallet was added; nil uses the brand colour.
    var color: String? = nil
    /// Credit cards: visa, mastercard, jcb, amex or gpn.
    var cardNetwork: String? = nil
    /// Credit cards: the starting balance wasn't billed yet until this cut-off ("yyyy-MM-dd"); nil = it was.
    var openingUnbilledUntil: String? = nil
    /// When the starting balance was set (the wallet's creation); an ISO timestamp.
    var openedAt: String? = nil

    var isActive: Bool { !isArchived }
    var isCreditCard: Bool { type == .credit }
    var balance: Double { currentBalance ?? openingBalance }
    var dueDay: Int? { dueDate.flatMap { Int($0) } }
    /// A card made in setup has only a name: no bill until its limit and due day are filled in.
    var needsCardDetails: Bool { isCreditCard && ((creditLimit ?? 0) <= 0 || dueDay == nil) }

    var availableCredit: Double? {
        isCreditCard ? creditLimit.map { $0 - (currentBalance ?? 0) } : nil
    }

    var projectedBalance: Double? {
        guard let subs = subscriptionsTotal, isCreditCard else { return nil }
        return (currentBalance ?? openingBalance) + subs
    }

    var adjustedAvailableCredit: Double? {
        guard let limit = creditLimit, let projected = projectedBalance else { return nil }
        return limit - projected
    }

    var creditUtilization: Double? {
        isCreditCard ? creditLimit.map { $0 > 0 ? (currentBalance ?? 0) / $0 : 0 } : nil
    }

    enum AccountType: String, Codable, CaseIterable {
        case cash = "Cash"
        case bank = "Bank"
        case ewallet = "E-Wallet"
        case credit = "Credit Card"
        case investment = "Investment"
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case type = "account_type"
        case icon
        case isArchived = "is_archived"
        case isDefault = "is_default"
        case openingBalance = "opening_balance"
        case currentBalance = "current_balance"
        case creditLimit = "credit_limit"
        case dueDate = "due_date"
        case statementDay = "statement_day"
        case color
        case cardNetwork = "card_network"
        case openingUnbilledUntil = "opening_unbilled_until"
        case openedAt = "opening_balance_at"
    }
}

extension String {
    /// Wallet names clash when they differ only in case, accents or edge spaces ("BCA" and "bca " are the same wallet).
    func isSameWalletName(as other: String) -> Bool {
        trimmingCharacters(in: .whitespacesAndNewlines)
            .compare(other.trimmingCharacters(in: .whitespacesAndNewlines), options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
}
