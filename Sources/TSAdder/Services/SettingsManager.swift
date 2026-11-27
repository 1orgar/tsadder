import Foundation
import Combine

public final class SettingsManager: ObservableObject {
    public static let shared = SettingsManager()

    private let userDefaultsKey = "com.tsadder.torrserver.config"
    private let defaults: UserDefaults
    private var isLoading = false

    @Published public var config: TorrServerConfig {
        didSet {
            guard !isLoading else { return }
            save()
        }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.isLoading = true
        defer { self.isLoading = false }

        if let data = defaults.data(forKey: userDefaultsKey),
           var saved = try? JSONDecoder().decode(TorrServerConfig.self, from: data) {
            var didMigrateLegacyPassword = false
            for idx in saved.profiles.indices {
                let profileID = saved.profiles[idx].id
                let accountKey = "profile.\(profileID)"
                if !saved.profiles[idx].password.isEmpty {
                    // Migrate legacy v1.0 plaintext password to Keychain
                    KeychainHelper.savePassword(saved.profiles[idx].password, account: accountKey)
                    didMigrateLegacyPassword = true
                } else if let keychainPass = KeychainHelper.readPassword(account: accountKey) {
                    saved.profiles[idx].password = keychainPass
                }
            }
            self.config = saved
            if didMigrateLegacyPassword {
                // Re-save to strip legacy plaintext password from UserDefaults
                if let encoded = try? JSONEncoder().encode(saved) {
                    defaults.set(encoded, forKey: userDefaultsKey)
                }
            }
        } else {
            self.config = .default
        }
    }

    public func save() {
        for profile in config.profiles {
            let accountKey = "profile.\(profile.id)"
            KeychainHelper.savePassword(profile.password, account: accountKey)
        }
        if let encoded = try? JSONEncoder().encode(config) {
            defaults.set(encoded, forKey: userDefaultsKey)
        }
    }

    public func selectProfile(id: String) {
        guard config.profiles.contains(where: { $0.id == id }) else { return }
        config.activeProfileID = id
    }

    public func addProfile(name: String, url: String = "http://127.0.0.1:8090") -> TorrServerProfile {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let profile = TorrServerProfile(
            name: trimmedName.isEmpty ? "Сервер \(config.profiles.count + 1)" : trimmedName,
            rawServerURL: url
        )
        config.profiles.append(profile)
        config.activeProfileID = profile.id
        return profile
    }

    public func removeProfile(id: String) {
        guard config.profiles.count > 1 else { return }
        KeychainHelper.deletePassword(account: "profile.\(id)")
        config.profiles.removeAll { $0.id == id }
        if !config.profiles.contains(where: { $0.id == config.activeProfileID }),
           let first = config.profiles.first {
            config.activeProfileID = first.id
        }
    }

    public func addCategory(_ categoryName: String) {
        let trimmed = categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !config.categories.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            config.categories.append(trimmed)
            config.lastSelectedCategory = trimmed
        }
    }

    public func removeCategory(at offsets: IndexSet) {
        config.categories.remove(atOffsets: offsets)
        if let last = config.lastSelectedCategory, !config.categories.contains(last) {
            config.lastSelectedCategory = config.categories.first
        }
    }

    public func removeCategory(_ categoryName: String) {
        config.categories.removeAll { $0 == categoryName }
        if config.lastSelectedCategory == categoryName {
            config.lastSelectedCategory = config.categories.first
        }
    }

    public func setLastCategory(_ categoryName: String) {
        config.lastSelectedCategory = categoryName
    }
}
