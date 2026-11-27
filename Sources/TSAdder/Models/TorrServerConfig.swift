import Foundation

public struct TorrServerProfile: Codable, Identifiable, Equatable {
    public var id: String
    public var name: String
    public var rawServerURL: String
    public var username: String
    /// Transient in-memory password (persisted in Keychain by SettingsManager)
    public var password: String

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case rawServerURL
        case username
    }

    public init(
        id: String = UUID().uuidString,
        name: String = "Основной",
        rawServerURL: String = "http://127.0.0.1:8090",
        username: String = "",
        password: String = ""
    ) {
        self.id = id
        self.name = name
        self.rawServerURL = rawServerURL
        self.username = username
        self.password = password
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Основной"
        self.rawServerURL = try container.decodeIfPresent(String.self, forKey: .rawServerURL) ?? "http://127.0.0.1:8090"
        self.username = try container.decodeIfPresent(String.self, forKey: .username) ?? ""
        self.password = ""
    }
}

public struct TorrServerConfig: Codable, Equatable {
    public var profiles: [TorrServerProfile]
    public var activeProfileID: String
    public var categories: [String]
    public var lastSelectedCategory: String?
    public var autoCloseEnabled: Bool
    public var autoCloseDelaySeconds: Int
    public var useNativeCategoryKeys: Bool
    public var autoDetectCategory: Bool
    public var autoFetchPosters: Bool
    public var kinopoiskApiKey: String
    public var tmdbApiKey: String

    // Legacy v1.0 decoding keys for seamless migration
    enum CodingKeys: String, CodingKey {
        case profiles
        case activeProfileID
        case rawServerURL
        case username
        case password
        case categories
        case lastSelectedCategory
        case autoCloseEnabled
        case autoCloseDelaySeconds
        case useNativeCategoryKeys
        case autoDetectCategory
        case autoFetchPosters
        case kinopoiskApiKey
        case tmdbApiKey
    }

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

    public static let `default`: TorrServerConfig = {
        let defaultProfile = TorrServerProfile(
            id: "default",
            name: "Основной",
            rawServerURL: "http://127.0.0.1:8090",
            username: "",
            password: ""
        )
        return TorrServerConfig(
            profiles: [defaultProfile],
            activeProfileID: defaultProfile.id,
            categories: defaultCategories,
            lastSelectedCategory: "Фильмы",
            autoCloseEnabled: true,
            autoCloseDelaySeconds: 3,
            useNativeCategoryKeys: true,
            autoDetectCategory: true,
            autoFetchPosters: true,
            kinopoiskApiKey: "",
            tmdbApiKey: ""
        )
    }()

    public init(
        profiles: [TorrServerProfile],
        activeProfileID: String,
        categories: [String] = defaultCategories,
        lastSelectedCategory: String? = "Фильмы",
        autoCloseEnabled: Bool = true,
        autoCloseDelaySeconds: Int = 3,
        useNativeCategoryKeys: Bool = true,
        autoDetectCategory: Bool = true,
        autoFetchPosters: Bool = true,
        kinopoiskApiKey: String = "",
        tmdbApiKey: String = ""
    ) {
        let safeProfiles = profiles.isEmpty ? [TorrServerProfile(id: "default")] : profiles
        self.profiles = safeProfiles
        self.activeProfileID = safeProfiles.contains(where: { $0.id == activeProfileID })
            ? activeProfileID
            : safeProfiles[0].id
        self.categories = categories
        self.lastSelectedCategory = lastSelectedCategory
        self.autoCloseEnabled = autoCloseEnabled
        self.autoCloseDelaySeconds = autoCloseDelaySeconds
        self.useNativeCategoryKeys = useNativeCategoryKeys
        self.autoDetectCategory = autoDetectCategory
        self.autoFetchPosters = autoFetchPosters
        self.kinopoiskApiKey = kinopoiskApiKey
        self.tmdbApiKey = tmdbApiKey
    }

    public init(
        rawServerURL: String = "http://127.0.0.1:8090",
        username: String = "",
        password: String = "",
        categories: [String] = defaultCategories,
        lastSelectedCategory: String? = "Фильмы",
        autoCloseEnabled: Bool = true,
        autoCloseDelaySeconds: Int = 3,
        useNativeCategoryKeys: Bool = true,
        autoDetectCategory: Bool = true,
        autoFetchPosters: Bool = true,
        kinopoiskApiKey: String = "",
        tmdbApiKey: String = ""
    ) {
        let profile = TorrServerProfile(
            id: "default",
            name: "Основной",
            rawServerURL: rawServerURL,
            username: username,
            password: password
        )
        self.init(
            profiles: [profile],
            activeProfileID: profile.id,
            categories: categories,
            lastSelectedCategory: lastSelectedCategory,
            autoCloseEnabled: autoCloseEnabled,
            autoCloseDelaySeconds: autoCloseDelaySeconds,
            useNativeCategoryKeys: useNativeCategoryKeys,
            autoDetectCategory: autoDetectCategory,
            autoFetchPosters: autoFetchPosters,
            kinopoiskApiKey: kinopoiskApiKey,
            tmdbApiKey: tmdbApiKey
        )
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)

        if let decodedProfiles = try c.decodeIfPresent([TorrServerProfile].self, forKey: .profiles),
           !decodedProfiles.isEmpty {
            self.profiles = decodedProfiles
            let activeID = try c.decodeIfPresent(String.self, forKey: .activeProfileID) ?? decodedProfiles[0].id
            self.activeProfileID = decodedProfiles.contains(where: { $0.id == activeID }) ? activeID : decodedProfiles[0].id
        } else {
            // Migrate v1.0 single-server format
            let url = try c.decodeIfPresent(String.self, forKey: .rawServerURL) ?? "http://127.0.0.1:8090"
            let user = try c.decodeIfPresent(String.self, forKey: .username) ?? ""
            let legacyPass = try c.decodeIfPresent(String.self, forKey: .password) ?? ""
            let migrated = TorrServerProfile(
                id: "default",
                name: "Основной",
                rawServerURL: url,
                username: user,
                password: legacyPass
            )
            self.profiles = [migrated]
            self.activeProfileID = migrated.id
        }

        self.categories = try c.decodeIfPresent([String].self, forKey: .categories) ?? Self.defaultCategories
        self.lastSelectedCategory = try c.decodeIfPresent(String.self, forKey: .lastSelectedCategory) ?? "Фильмы"
        self.autoCloseEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoCloseEnabled) ?? true
        self.autoCloseDelaySeconds = try c.decodeIfPresent(Int.self, forKey: .autoCloseDelaySeconds) ?? 3
        self.useNativeCategoryKeys = try c.decodeIfPresent(Bool.self, forKey: .useNativeCategoryKeys) ?? true
        self.autoDetectCategory = try c.decodeIfPresent(Bool.self, forKey: .autoDetectCategory) ?? true
        self.autoFetchPosters = try c.decodeIfPresent(Bool.self, forKey: .autoFetchPosters) ?? true
        self.kinopoiskApiKey = try c.decodeIfPresent(String.self, forKey: .kinopoiskApiKey) ?? ""
        self.tmdbApiKey = try c.decodeIfPresent(String.self, forKey: .tmdbApiKey) ?? ""
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(profiles, forKey: .profiles)
        try c.encode(activeProfileID, forKey: .activeProfileID)
        try c.encode(categories, forKey: .categories)
        try c.encode(lastSelectedCategory, forKey: .lastSelectedCategory)
        try c.encode(autoCloseEnabled, forKey: .autoCloseEnabled)
        try c.encode(autoCloseDelaySeconds, forKey: .autoCloseDelaySeconds)
        try c.encode(useNativeCategoryKeys, forKey: .useNativeCategoryKeys)
        try c.encode(autoDetectCategory, forKey: .autoDetectCategory)
        try c.encode(autoFetchPosters, forKey: .autoFetchPosters)
        try c.encode(kinopoiskApiKey, forKey: .kinopoiskApiKey)
        try c.encode(tmdbApiKey, forKey: .tmdbApiKey)
    }

    // MARK: - Active Profile Convenience Accessors

    public var activeProfileIndex: Int {
        profiles.firstIndex(where: { $0.id == activeProfileID }) ?? 0
    }

    public var activeProfile: TorrServerProfile {
        get { profiles[activeProfileIndex] }
        set { profiles[activeProfileIndex] = newValue }
    }

    public var rawServerURL: String {
        get { activeProfile.rawServerURL }
        set { profiles[activeProfileIndex].rawServerURL = newValue }
    }

    public var username: String {
        get { activeProfile.username }
        set { profiles[activeProfileIndex].username = newValue }
    }

    public var password: String {
        get { activeProfile.password }
        set { profiles[activeProfileIndex].password = newValue }
    }

    /// Normalized Base URL (e.g. "http://192.168.1.100:8090")
    public var normalizedBaseURL: URL? {
        Self.normalizeServerURL(rawServerURL)
    }

    public static func normalizeServerURL(_ raw: String) -> URL? {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Strip fragments (e.g. "/#/torrents" pasted from browser)
        if let hashIdx = trimmed.firstIndex(of: "#") {
            trimmed = String(trimmed[..<hashIdx])
        }

        if !trimmed.lowercased().hasPrefix("http://") && !trimmed.lowercased().hasPrefix("https://") {
            trimmed = "http://" + trimmed
        }

        guard var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = components.host,
              !host.isEmpty else {
            return nil
        }

        components.query = nil
        components.fragment = nil

        // Strip known TorrServer endpoint suffixes if user accidentally pasted them
        var path = components.path
        while path.hasSuffix("/") {
            path.removeLast()
        }
        let knownEndpoints = ["/echo", "/torrents", "/torrent/upload", "/playlist", "/playlistall/all.m3u"]
        for endpoint in knownEndpoints where path.lowercased().hasSuffix(endpoint) {
            path = String(path.dropLast(endpoint.count))
        }
        while path.hasSuffix("/") {
            path.removeLast()
        }
        components.path = path

        return components.url
    }

    /// Display host:port string for compact UI status pills
    public var displayHost: String {
        guard let url = normalizedBaseURL, let host = url.host else {
            return rawServerURL.isEmpty ? "Не настроен" : rawServerURL
        }
        if let port = url.port {
            return "\(host):\(port)"
        }
        return host
    }

    /// Returns basic auth header string if credentials are provided
    public var authHeaderValue: String? {
        let trimmedUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedUser.isEmpty else { return nil }
        let credentialString = "\(trimmedUser):\(password)"
        guard let data = credentialString.data(using: .utf8) else { return nil }
        return "Basic \(data.base64EncodedString())"
    }

    /// Maps human-readable UI category to TorrServer native API key when enabled
    public func resolveAPICategory(for uiCategory: String) -> String {
        let trimmed = uiCategory.trimmingCharacters(in: .whitespacesAndNewlines)
        guard useNativeCategoryKeys else { return trimmed }

        switch trimmed.lowercased() {
        case "фильмы", "фильм", "кино", "movies", "movie":
            return "movie"
        case "сериалы", "сериал", "тв", "шоу", "передачи", "series", "tv":
            return "tv"
        case "музыка", "аудио", "music":
            return "music"
        case "другое", "прочее", "разное", "игры", "книги", "other":
            return "other"
        default:
            return trimmed
        }
    }

    /// Maps TorrServer API category back to display name
    public func displayCategoryName(for apiCategory: String) -> String {
        switch apiCategory.lowercased() {
        case "movie": return "Фильмы"
        case "tv", "series": return "Сериалы"
        case "music": return "Музыка"
        case "other": return "Другое"
        default: return apiCategory
        }
    }
}
