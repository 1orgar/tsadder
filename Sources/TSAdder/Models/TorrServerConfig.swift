import Foundation

public struct TorrServerConfig: Codable, Equatable {
    public var rawServerURL: String
    public var username: String
    public var password: String
    public var categories: [String]
    public var lastSelectedCategory: String?
    public var autoCloseEnabled: Bool
    public var autoCloseDelaySeconds: Int

    public static let defaultCategories = [
        "Фильмы",
        "Сериалы",
        "Мультфильмы",
        "Аниме",
        "Передачи",
        "Музыка",
        "Игры",
        "Книги",
        "Другое"
    ]

    public static let `default` = TorrServerConfig(
        rawServerURL: "http://127.0.0.1:8090",
        username: "",
        password: "",
        categories: defaultCategories,
        lastSelectedCategory: "Фильмы",
        autoCloseEnabled: true,
        autoCloseDelaySeconds: 3
    )

    public init(
        rawServerURL: String = "http://127.0.0.1:8090",
        username: String = "",
        password: String = "",
        categories: [String] = defaultCategories,
        lastSelectedCategory: String? = "Фильмы",
        autoCloseEnabled: Bool = true,
        autoCloseDelaySeconds: Int = 3
    ) {
        self.rawServerURL = rawServerURL
        self.username = username
        self.password = password
        self.categories = categories
        self.lastSelectedCategory = lastSelectedCategory
        self.autoCloseEnabled = autoCloseEnabled
        self.autoCloseDelaySeconds = autoCloseDelaySeconds
    }

    /// Normalized Base URL (e.g. "http://192.168.1.100:8090")
    public var normalizedBaseURL: URL? {
        var trimmed = rawServerURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }

        if !trimmed.lowercased().hasPrefix("http://") && !trimmed.lowercased().hasPrefix("https://") {
            trimmed = "http://" + trimmed
        }

        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }

        return URL(string: trimmed)
    }

    /// Returns basic auth header string if credentials are provided
    public var authHeaderValue: String? {
        let trimmedUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedUser.isEmpty else { return nil }
        let credentialString = "\(trimmedUser):\(password)"
        guard let data = credentialString.data(using: .utf8) else { return nil }
        return "Basic \(data.base64EncodedString())"
    }
}
