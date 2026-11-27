import Foundation
import AppKit

public enum TorrServerError: LocalizedError, Equatable {
    case invalidServerURL
    case connectionFailed(String)
    case unauthorized
    case notTorrServer(String)
    case serverError(statusCode: Int, message: String)
    case invalidResponse(String)
    case emptyResponse

    public var errorDescription: String? {
        switch self {
        case .invalidServerURL:
            return "Некорректный адрес сервера TorrServer. Проверьте настройки (например: http://192.168.1.50:8090)."
        case .connectionFailed(let message):
            return message
        case .unauthorized:
            return "Ошибка авторизации (401/403). Проверьте логин и пароль в настройках."
        case .notTorrServer(let hint):
            return hint
        case .serverError(let code, let msg):
            let cleanMsg = msg.trimmingCharacters(in: .whitespacesAndNewlines)
            if cleanMsg.isEmpty {
                return "TorrServer вернул ошибку (HTTP \(code))."
            }
            return "Ошибка сервера (HTTP \(code)): \(String(cleanMsg.prefix(180)))"
        case .invalidResponse(let details):
            return "Некорректный ответ от сервера: \(details)"
        case .emptyResponse:
            return "TorrServer вернул пустой ответ."
        }
    }
}

private final class RedirectPreservingDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let original = task.originalRequest else {
            completionHandler(request)
            return
        }

        // Preserve POST method, body, Content-Type, and Authorization across 301/302/307/308 redirects
        // when the redirect points to the same endpoint path (e.g. HTTP -> HTTPS upgrade).
        var updated = request
        if original.httpMethod == "POST",
           original.url?.path == request.url?.path {
            updated.httpMethod = "POST"
            updated.httpBody = original.httpBody
            if let contentType = original.value(forHTTPHeaderField: "Content-Type") {
                updated.setValue(contentType, forHTTPHeaderField: "Content-Type")
            }
        }
        if let auth = original.value(forHTTPHeaderField: "Authorization"),
           updated.value(forHTTPHeaderField: "Authorization") == nil {
            updated.setValue(auth, forHTTPHeaderField: "Authorization")
        }
        completionHandler(updated)
    }
}

public final class TorrServerClient {
    public static let shared = TorrServerClient()

    private let session: URLSession
    private let delegate = RedirectPreservingDelegate()

    public init(session: URLSession? = nil) {
        if let customSession = session {
            self.session = customSession
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 6.0
            configuration.timeoutIntervalForResource = 10.0
            configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            self.session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        }
    }

    /// Tests connection to TorrServer and returns server version string
    public func testConnection(config: TorrServerConfig, timeout: TimeInterval = 4.5) async throws -> String {
        guard let baseURL = config.normalizedBaseURL else {
            throw TorrServerError.invalidServerURL
        }

        // 1. Try GET /echo (standard in TorrServer MatriX)
        let echoURL = baseURL.appendingPathComponent("echo")
        var request = URLRequest(url: echoURL, timeoutInterval: timeout)
        request.httpMethod = "GET"
        if let auth = config.authHeaderValue {
            request.setValue(auth, forHTTPHeaderField: "Authorization")
        }

        let echoStatusCode: Int
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw TorrServerError.emptyResponse
            }
            echoStatusCode = http.statusCode

            if http.statusCode == 401 || http.statusCode == 403 {
                throw TorrServerError.unauthorized
            }

            if (200...299).contains(http.statusCode) {
                if Self.looksLikeHTML(data: data, response: http) {
                    throw TorrServerError.notTorrServer(
                        "По адресу \(config.displayHost) отвечает веб-страница, а не API TorrServer. Проверьте порт (обычно 8090)."
                    )
                }
                let text = String(data: data, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !text.isEmpty && text.count <= 100 {
                    return text
                }
                // If /echo returned an unexpectedly long body or empty body, verify via /torrents list
            } else if http.statusCode != 404 && http.statusCode != 405 {
                let msg = Self.extractErrorMessage(from: data, statusCode: http.statusCode)
                throw TorrServerError.serverError(statusCode: http.statusCode, message: msg)
            }
        } catch let error as TorrServerError {
            throw error
        } catch {
            // Do NOT fall back on TCP/DNS/timeout network errors — fail immediately with clear message
            throw Self.mapNetworkError(error, host: config.displayHost)
        }

        // 2. Fallback ONLY when /echo returned 404/405 or ambiguous 200: verify POST /torrents {"action":"list"}
        let list = try await listTorrents(config: config, timeout: timeout)
        _ = echoStatusCode
        return "TorrServer (\(list.count) раздач)"
    }

    /// Fetches all saved/active torrents from TorrServer
    public func listTorrents(config: TorrServerConfig, timeout: TimeInterval = 4.5) async throws -> [TorrServerTorrentItem] {
        guard let baseURL = config.normalizedBaseURL else {
            throw TorrServerError.invalidServerURL
        }

        let torrentsURL = baseURL.appendingPathComponent("torrents")
        var request = URLRequest(url: torrentsURL, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        if let auth = config.authHeaderValue {
            request.setValue(auth, forHTTPHeaderField: "Authorization")
        }
        request.httpBody = Data("{\"action\":\"list\"}".utf8)

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw Self.mapNetworkError(error, host: config.displayHost)
        }

        guard let http = response as? HTTPURLResponse else {
            throw TorrServerError.emptyResponse
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw TorrServerError.unauthorized
        }
        guard (200...299).contains(http.statusCode) else {
            let msg = Self.extractErrorMessage(from: data, statusCode: http.statusCode)
            throw TorrServerError.serverError(statusCode: http.statusCode, message: msg)
        }
        if Self.looksLikeHTML(data: data, response: http) {
            throw TorrServerError.notTorrServer(
                "По адресу \(config.displayHost) отвечает веб-страница, а не API TorrServer. Проверьте порт (обычно 8090)."
            )
        }

        let trimmed = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty || trimmed == "null" {
            return []
        }

        do {
            return try JSONDecoder().decode([TorrServerTorrentItem].self, from: data)
        } catch {
            throw TorrServerError.notTorrServer(
                "Ответ от \(config.displayHost) не похож на JSON TorrServer. Проверьте адрес и порт сервера."
            )
        }
    }

    /// Checks whether a torrent with the given infoHash already exists on TorrServer
    public func findExistingTorrent(infoHash: String, config: TorrServerConfig) async throws -> TorrServerTorrentItem? {
        let items = try await listTorrents(config: config, timeout: 3.5)
        return items.first { $0.hash.caseInsensitiveCompare(infoHash) == .orderedSame }
    }

    /// Adds a magnet link to TorrServer and validates the returned torrent object
    @discardableResult
    public func addTorrent(
        magnet: String,
        title: String,
        category: String,
        poster: String = "",
        config: TorrServerConfig
    ) async throws -> TorrServerTorrentItem {
        guard let baseURL = config.normalizedBaseURL else {
            throw TorrServerError.invalidServerURL
        }

        let torrentsURL = baseURL.appendingPathComponent("torrents")
        var request = URLRequest(url: torrentsURL, timeoutInterval: 8.0)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        if let auth = config.authHeaderValue {
            request.setValue(auth, forHTTPHeaderField: "Authorization")
        }

        let resolvedCategory = config.resolveAPICategory(for: category)
        let payload = TorrServerAddRequest(
            link: magnet,
            title: title,
            category: resolvedCategory,
            saveToDb: true,
            poster: poster
        )

        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw Self.mapNetworkError(error, host: config.displayHost)
        }

        return try Self.validateTorrentMutationResponse(data: data, response: response, host: config.displayHost)
    }

    /// Uploads a local .torrent file to TorrServer (/torrent/upload) and applies metadata
    @discardableResult
    public func uploadTorrentFile(
        torrentFile: TorrentFile,
        title: String,
        category: String,
        poster: String = "",
        config: TorrServerConfig
    ) async throws -> TorrServerTorrentItem {
        guard let baseURL = config.normalizedBaseURL else {
            throw TorrServerError.invalidServerURL
        }

        let uploadURL = baseURL.appendingPathComponent("torrent/upload")
        let boundary = "Boundary-TSAdder-\(UUID().uuidString)"

        var request = URLRequest(url: uploadURL, timeoutInterval: 12.0)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        if let auth = config.authHeaderValue {
            request.setValue(auth, forHTTPHeaderField: "Authorization")
        }

        let resolvedCategory = config.resolveAPICategory(for: category)
        var body = Data()

        func appendField(_ name: String, value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }

        appendField("save", value: "true")
        appendField("title", value: title)
        appendField("category", value: resolvedCategory)
        if !poster.isEmpty {
            appendField("poster", value: poster)
        }

        let filename = torrentFile.fileURL.lastPathComponent.replacingOccurrences(of: "\"", with: "")
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/x-bittorrent\r\n\r\n".data(using: .utf8)!)
        body.append(torrentFile.fileData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        request.httpBody = body

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw Self.mapNetworkError(error, host: config.displayHost)
        }

        let uploaded = try Self.validateTorrentMutationResponse(data: data, response: response, host: config.displayHost)

        // Ensure category/poster/title are persisted even on older TorrServer builds where /torrent/upload ignores category
        if (uploaded.category ?? "") != resolvedCategory || ( !poster.isEmpty && (uploaded.poster ?? "").isEmpty ) {
            try? await updateTorrentMetadata(
                hash: uploaded.hash,
                title: title,
                category: resolvedCategory,
                poster: poster,
                config: config
            )
        }

        return uploaded
    }

    /// Updates metadata of an existing torrent via POST /torrents {"action": "set"}
    public func updateTorrentMetadata(
        hash: String,
        title: String,
        category: String,
        poster: String,
        config: TorrServerConfig
    ) async throws {
        guard let baseURL = config.normalizedBaseURL else {
            throw TorrServerError.invalidServerURL
        }

        let torrentsURL = baseURL.appendingPathComponent("torrents")
        var request = URLRequest(url: torrentsURL, timeoutInterval: 6.0)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        if let auth = config.authHeaderValue {
            request.setValue(auth, forHTTPHeaderField: "Authorization")
        }

        let payload = TorrServerSetRequest(
            hash: hash,
            title: title,
            category: category,
            poster: poster,
            saveToDb: true
        )
        request.httpBody = try JSONEncoder().encode(payload)
        _ = try await session.data(for: request)
    }

    /// Downloads M3U playlist for a torrent and opens it in the user's default media player (IINA / VLC / Infuse)
    @MainActor
    public func openPlaylistInPlayer(hash: String, title: String, config: TorrServerConfig) async throws {
        guard let baseURL = config.normalizedBaseURL,
              var components = URLComponents(url: baseURL.appendingPathComponent("playlist"), resolvingAgainstBaseURL: false) else {
            throw TorrServerError.invalidServerURL
        }
        components.queryItems = [URLQueryItem(name: "hash", value: hash)]
        guard let playlistURL = components.url else {
            throw TorrServerError.invalidServerURL
        }

        var request = URLRequest(url: playlistURL, timeoutInterval: 8.0)
        request.httpMethod = "GET"
        if let auth = config.authHeaderValue {
            request.setValue(auth, forHTTPHeaderField: "Authorization")
        }

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw Self.mapNetworkError(error, host: config.displayHost)
        }

        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              var m3uContent = String(data: data, encoding: .utf8),
              m3uContent.contains("#EXTM3U") else {
            // Fallback: open TorrServer Web UI if playlist isn't ready yet (magnet metadata still resolving)
            if let webURL = config.normalizedBaseURL {
                NSWorkspace.shared.open(webURL)
            }
            return
        }

        // Inject Basic Auth into stream URLs inside M3U if credentials are set
        let trimmedUser = config.username.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedUser.isEmpty,
           let encodedUser = trimmedUser.addingPercentEncoding(withAllowedCharacters: .urlUserAllowed),
           let encodedPass = config.password.addingPercentEncoding(withAllowedCharacters: .urlPasswordAllowed),
           let scheme = baseURL.scheme,
           let host = baseURL.host {
            let hostWithPort = baseURL.port.map { "\(host):\($0)" } ?? host
            m3uContent = m3uContent.replacingOccurrences(
                of: "\(scheme)://\(hostWithPort)",
                with: "\(scheme)://\(encodedUser):\(encodedPass)@\(hostWithPort)"
            )
        }

        let safeName = title
            .replacingOccurrences(of: "[/\\\\:*?\"<>|]+", with: "_", options: .regularExpression)
            .prefix(80)
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(safeName.isEmpty ? hash : String(safeName)).m3u")

        try m3uContent.write(to: tempURL, atomically: true, encoding: .utf8)
        NSWorkspace.shared.open(tempURL)
    }

    // MARK: - Validation & Error Formatting Helpers

    private static func validateTorrentMutationResponse(
        data: Data,
        response: URLResponse,
        host: String
    ) throws -> TorrServerTorrentItem {
        guard let http = response as? HTTPURLResponse else {
            throw TorrServerError.emptyResponse
        }

        if http.statusCode == 401 || http.statusCode == 403 {
            throw TorrServerError.unauthorized
        }

        guard (200...299).contains(http.statusCode) else {
            let msg = extractErrorMessage(from: data, statusCode: http.statusCode)
            throw TorrServerError.serverError(statusCode: http.statusCode, message: msg)
        }

        if looksLikeHTML(data: data, response: http) {
            throw TorrServerError.notTorrServer(
                "Вместо API TorrServer получена HTML-страница от \(host). Проверьте порт (обычно 8090) и отсутствие редиректа на страницу входа."
            )
        }

        guard !data.isEmpty else {
            throw TorrServerError.emptyResponse
        }

        do {
            let item = try JSONDecoder().decode(TorrServerTorrentItem.self, from: data)
            guard !item.hash.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw TorrServerError.invalidResponse("Отсутствует hash добавленного торрента.")
            }
            return item
        } catch let tsError as TorrServerError {
            throw tsError
        } catch {
            let preview = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw TorrServerError.invalidResponse(
                preview.isEmpty
                    ? "Ожидался JSON от TorrServer."
                    : "Сервер вернул неожиданный ответ: \(String(preview.prefix(120)))"
            )
        }
    }

    private static func looksLikeHTML(data: Data, response: HTTPURLResponse) -> Bool {
        if let contentType = response.value(forHTTPHeaderField: "Content-Type")?.lowercased(),
           contentType.contains("text/html") {
            return true
        }
        guard let snippet = String(data: data.prefix(512), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() else {
            return false
        }
        return snippet.hasPrefix("<!doctype html") ||
               snippet.hasPrefix("<html") ||
               snippet.contains("<head>") ||
               snippet.contains("<body")
    }

    private static func extractErrorMessage(from data: Data, statusCode: Int) -> String {
        guard let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return ""
        }
        if raw.lowercased().contains("<html") || raw.lowercased().contains("<!doctype") {
            return "Получена HTML-страница ошибки (проверьте адрес и порт TorrServer)"
        }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let message = (json["message"] as? String) ?? (json["error"] as? String) {
                return message
            }
        }
        return raw
    }

    public static func mapNetworkError(_ error: Error, host: String) -> TorrServerError {
        if let tsError = error as? TorrServerError {
            return tsError
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cannotConnectToHost:
                return .connectionFailed("Не удалось подключиться к \(host). Проверьте, запущен ли TorrServer и открыт ли порт.")
            case .timedOut:
                return .connectionFailed("Сервер \(host) не отвечает (таймаут соединения). Проверьте IP-адрес, Wi-Fi или VPN.")
            case .cannotFindHost, .dnsLookupFailed:
                return .connectionFailed("Хост «\(host)» не найден. Проверьте правильность адреса сервера.")
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return .connectionFailed("Нет сетевого соединения с \(host).")
            case .appTransportSecurityRequiresSecureConnection:
                return .connectionFailed("macOS заблокировала незашифрованное соединение http:// к \(host).")
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid:
                return .connectionFailed("Ошибка SSL/HTTPS при подключении к \(host). Если сервер без SSL, используйте http://.")
            case .badURL, .unsupportedURL:
                return .invalidServerURL
            case .userAuthenticationRequired:
                return .unauthorized
            default:
                return .connectionFailed("Сетевая ошибка (\(host)): \(urlError.localizedDescription)")
            }
        }
        return .connectionFailed("Ошибка соединения с \(host): \(error.localizedDescription)")
    }
}
