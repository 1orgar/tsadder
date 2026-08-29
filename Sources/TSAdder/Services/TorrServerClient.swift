import Foundation

public enum TorrServerError: LocalizedError {
    case invalidServerURL
    case connectionFailed(String)
    case unauthorized
    case serverError(statusCode: Int, message: String)
    case emptyResponse

    public var errorDescription: String? {
        switch self {
        case .invalidServerURL:
            return "Некорректный адрес сервера TorrServer. Проверьте настройки."
        case .connectionFailed(let message):
            return "Не удалось подключиться к TorrServer: \(message)"
        case .unauthorized:
            return "Ошибка авторизации (401). Проверьте логин и пароль в настройках."
        case .serverError(let code, let msg):
            return "Ошибка сервера (код \(code)): \(msg)"
        case .emptyResponse:
            return "TorrServer вернул пустой ответ."
        }
    }
}

public final class TorrServerClient {
    public static let shared = TorrServerClient()

    private let session: URLSession

    public init(session: URLSession = .shared) {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 10.0
        configuration.timeoutIntervalForResource = 15.0
        self.session = URLSession(configuration: configuration)
    }

    /// Tests connection to TorrServer and returns version string if available
    public func testConnection(config: TorrServerConfig) async throws -> String {
        guard let baseURL = config.normalizedBaseURL else {
            throw TorrServerError.invalidServerURL
        }

        // 1. Try GET /echo (standard in TorrServer MatriX)
        let echoURL = baseURL.appendingPathComponent("echo")
        var request = URLRequest(url: echoURL)
        request.httpMethod = "GET"
        if let auth = config.authHeaderValue {
            request.setValue(auth, forHTTPHeaderField: "Authorization")
        }

        do {
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse {
                if http.statusCode == 401 {
                    throw TorrServerError.unauthorized
                }
                if (200...299).contains(http.statusCode) {
                    if let versionString = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !versionString.isEmpty {
                        return versionString
                    }
                    return "OK (v1.x / MatriX)"
                }
            }
        } catch let error as TorrServerError {
            throw error
        } catch {
            // Fallback: try POST /torrents with action=list
        }

        // 2. Fallback: POST /torrents {"action": "list"}
        let torrentsURL = baseURL.appendingPathComponent("torrents")
        var fallbackRequest = URLRequest(url: torrentsURL)
        fallbackRequest.httpMethod = "POST"
        fallbackRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let auth = config.authHeaderValue {
            fallbackRequest.setValue(auth, forHTTPHeaderField: "Authorization")
        }
        fallbackRequest.httpBody = "{\"action\":\"list\"}".data(using: .utf8)

        do {
            let (data, response) = try await session.data(for: fallbackRequest)
            guard let http = response as? HTTPURLResponse else {
                throw TorrServerError.emptyResponse
            }
            if http.statusCode == 401 {
                throw TorrServerError.unauthorized
            }
            guard (200...299).contains(http.statusCode) else {
                let msg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
                throw TorrServerError.serverError(statusCode: http.statusCode, message: msg)
            }
            return "Подключено успешно"
        } catch let err as TorrServerError {
            throw err
        } catch {
            throw TorrServerError.connectionFailed(error.localizedDescription)
        }
    }

    /// Adds a torrent (magnet link) to TorrServer
    public func addTorrent(
        magnet: String,
        title: String,
        category: String,
        poster: String = "",
        config: TorrServerConfig
    ) async throws {
        guard let baseURL = config.normalizedBaseURL else {
            throw TorrServerError.invalidServerURL
        }

        let torrentsURL = baseURL.appendingPathComponent("torrents")
        var request = URLRequest(url: torrentsURL)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        if let auth = config.authHeaderValue {
            request.setValue(auth, forHTTPHeaderField: "Authorization")
        }

        let payload = TorrServerAddRequest(
            link: magnet,
            title: title,
            category: category,
            saveToDb: true,
            poster: poster
        )

        let encoder = JSONEncoder()
        request.httpBody = try encoder.encode(payload)

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw TorrServerError.connectionFailed(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw TorrServerError.emptyResponse
        }

        if http.statusCode == 401 {
            throw TorrServerError.unauthorized
        }

        guard (200...299).contains(http.statusCode) else {
            let errorMsg = String(data: data, encoding: .utf8) ?? "Код ответа: \(http.statusCode)"
            throw TorrServerError.serverError(statusCode: http.statusCode, message: errorMsg)
        }
    }
}
