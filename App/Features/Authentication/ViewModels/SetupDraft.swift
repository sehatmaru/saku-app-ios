import Foundation

/// The answers of the first-run setup, kept on this device so killing the app mid-setup does not lose them (TC-01-018).
/// Cleared once the setup is saved. Stored per account (guests share one key, they have no account yet).
struct SetupDraft: Codable, Equatable {
    var step = 1
    var name = ""
    var selectedCategories: [String] = []
    var payday: Int?
    var picked: [String] = []
    var amounts: [String: Double] = [:]
    var referralCode = ""
    /// The code was already redeemed on the server; it can only be used once, so it must survive a restart.
    var referralAccepted = false
    var referralChecked: String?
    /// Nil for a draft saved before the Budget and Cara mencatat steps were removed (old steps 5 to 8 were
    /// Budget, Cara mencatat, Gajian, Saku Plus; now 5 is Gajian and 6 Saku Plus).
    var version: Int?

    static let currentVersion = 2

    var currentStep: Int {
        guard version == nil, step > 4 else { return step }
        return step >= 8 ? 6 : 5
    }
}

enum SetupDraftStore {
    private static func key(_ owner: String) -> String { "setupDraft." + owner }

    static func load(owner: String, defaults: UserDefaults = .standard) -> SetupDraft? {
        guard let data = defaults.data(forKey: key(owner)) else { return nil }
        return try? JSONDecoder().decode(SetupDraft.self, from: data)
    }

    static func save(_ draft: SetupDraft, owner: String, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(draft) { defaults.set(data, forKey: key(owner)) }
    }

    static func clear(owner: String, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key(owner))
    }
}
