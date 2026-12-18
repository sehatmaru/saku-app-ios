import Foundation

enum CategoryType: String, Codable {
    case income
    case expense

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        self = CategoryType(rawValue: rawValue) ?? .expense
    }
}

struct Category: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let icon: String?
    let color: String?
    let type: CategoryType
    let systemKey: String?
    /// "system" for the built-in ones everybody shares, "user" for the user's own.
    var ownerType: String? = nil
    /// The shared name of a built-in category the user renamed; nil when the name is untouched.
    var defaultName: String? = nil

    /// Built-in: can be hidden and renamed, but not restyled or deleted.
    var isBuiltIn: Bool { ownerType != "user" }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case icon
        case color
        case type = "category_kind"
        case systemKey = "system_key"
        case ownerType = "owner_type"
    }
}

/// The user's own settings for a category (built-in ones included): hidden from pickers
/// and its place in the list. No row means shown, in default order.
struct CategoryPreference: Codable, Hashable {
    let categoryId: String
    var isHidden: Bool
    var sortOrder: Int?
    /// The user's own name for the category.
    var customName: String? = nil

    enum CodingKeys: String, CodingKey {
        case categoryId = "category_id"
        case isHidden = "is_hidden"
        case sortOrder = "sort_order"
        case customName = "custom_name"
    }
}

extension Category {
    /// A copy under the user's own name; `defaultName` keeps the shared one so it can be restored.
    func named(_ newName: String) -> Category {
        let shared = defaultName ?? name
        return Category(id: id, name: newName, icon: icon, color: color, type: type, systemKey: systemKey,
                        ownerType: ownerType, defaultName: newName == shared ? nil : shared)
    }
}

extension Array where Element == Category {
    /// What a picker offers: the shown categories, plus the one already in use even when it is hidden.
    func offered(by preferences: [CategoryPreference], keeping id: String?) -> [Category] {
        let lists = arranged(by: preferences)
        return lists.shown + lists.hidden.filter { $0.id == id }
    }

    /// Splits categories into the ones to offer and the hidden ones, each in the user's order
    /// (custom order first, then by name). Hidden ones still resolve in history.
    func arranged(by preferences: [CategoryPreference]) -> (shown: [Category], hidden: [Category]) {
        let byId = Dictionary(preferences.map { ($0.categoryId, $0) }, uniquingKeysWith: { _, last in last })
        let sorted = self.sorted { a, b in
            switch (byId[a.id]?.sortOrder, byId[b.id]?.sortOrder) {
            case let (x?, y?) where x != y: x < y
            case (_?, nil): true
            case (nil, _?): false
            default: a.name.localizedCompare(b.name) == .orderedAscending
            }
        }
        let hidden = Set(preferences.filter(\.isHidden).map(\.categoryId))
        return (sorted.filter { !hidden.contains($0.id) }, sorted.filter { hidden.contains($0.id) })
    }
}
