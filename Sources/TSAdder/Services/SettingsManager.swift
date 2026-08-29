import Foundation
import Combine

public final class SettingsManager: ObservableObject {
    public static let shared = SettingsManager()

    private let userDefaultsKey = "com.tsadder.torrserver.config"

    @Published public var config: TorrServerConfig {
        didSet {
            save()
        }
    }

    public init() {
        if let data = UserDefaults.standard.data(forKey: userDefaultsKey),
           let saved = try? JSONDecoder().decode(TorrServerConfig.self, from: data) {
            self.config = saved
        } else {
            self.config = .default
        }
    }

    public func save() {
        if let encoded = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(encoded, forKey: userDefaultsKey)
        }
    }

    public func addCategory(_ categoryName: String) {
        let trimmed = categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !config.categories.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            config.categories.append(trimmed)
            config.lastSelectedCategory = trimmed
            save()
        }
    }

    public func removeCategory(at offsets: IndexSet) {
        config.categories.remove(atOffsets: offsets)
        if let last = config.lastSelectedCategory, !config.categories.contains(last) {
            config.lastSelectedCategory = config.categories.first
        }
        save()
    }

    public func removeCategory(_ categoryName: String) {
        config.categories.removeAll { $0 == categoryName }
        if config.lastSelectedCategory == categoryName {
            config.lastSelectedCategory = config.categories.first
        }
        save()
    }

    public func setLastCategory(_ categoryName: String) {
        config.lastSelectedCategory = categoryName
        save()
    }
}
