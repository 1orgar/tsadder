import Foundation
import Testing
@testable import TSAdder

@Suite("MagnetLink & TorrentFile Tests")
struct MagnetLinkTests {
    @Test("Standard Magnet Link Parsing")
    func testStandardMagnetLinkParsing() {
        let raw = "magnet:?xt=urn:btih:C12FE1C06BBA254A9DC9F519B335380DC15A44E3&dn=Ubuntu+22.04+LTS&tr=http%3A%2F%2Ftracker.example.com%3A80%2Fannounce"
        let magnet = MagnetLink(urlString: raw)

        #expect(magnet != nil)
        #expect(magnet?.infoHash == "c12fe1c06bba254a9dc9f519b335380dc15a44e3")
        #expect(magnet?.name == "Ubuntu 22.04 LTS")
        #expect(magnet?.trackers.count == 1)
        #expect(magnet?.trackers.first == "http://tracker.example.com:80/announce")
    }

    @Test("Cyrillic Magnet Link & Poster Parameter Parsing")
    func testCyrillicMagnetLinkParsing() {
        let raw = "magnet:?xt=urn:btih:1234567890abcdef1234567890abcdef12345678&dn=%D0%A4%D0%B8%D0%BB%D1%8C%D0%BC+%D0%9D%D0%B0%D1%87%D0%B0%D0%BB%D0%BE+(2010)&poster=https%3A%2F%2Fexample.com%2Fposter.jpg"
        let magnet = MagnetLink(urlString: raw)

        #expect(magnet != nil)
        #expect(magnet?.name == "Фильм Начало (2010)")
        #expect(magnet?.posterURL == "https://example.com/poster.jpg")
    }

    @Test("Base32 BTIH Magnet Link Normalization")
    func testBase32MagnetHash() {
        // 32-char Base32 for 20 zero bytes -> 40 '0' hex chars
        let raw = "magnet:?xt=urn:btih:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&dn=ZeroTest"
        let magnet = MagnetLink(urlString: raw)

        #expect(magnet != nil)
        #expect(magnet?.infoHash == String(repeating: "0", count: 40))
    }

    @Test("Reject Magnet Link Without Valid Hash")
    func testRejectMagnetWithoutHash() {
        #expect(MagnetLink(urlString: "magnet:?dn=Broken+Link+No+Hash") == nil)
        #expect(MagnetLink(urlString: "magnet:?xt=urn:btih:not_a_valid_hash") == nil)
        #expect(MagnetLink(urlString: "https://example.com") == nil)
    }

    @Test("Magnet Link Without Display Name Uses Hash Prefix")
    func testMagnetLinkWithoutDisplayName() {
        let raw = "magnet:?xt=urn:btih:abcdef1234567890abcdef1234567890abcdef12"
        let magnet = MagnetLink(urlString: raw)

        #expect(magnet != nil)
        #expect(magnet?.name.contains("abcdef12") == true)
    }

    @Test("Bencode .torrent File Parser & SHA-1 InfoHash")
    func testBencodeTorrentFileParsing() {
        // Construct minimal valid bencoded torrent:
        // d8:announce23:http://tracker.test/ann4:infod6:lengthi1048576e4:name8:test.mkvee
        let bencoded = "d8:announce23:http://tracker.test/ann4:infod6:lengthi1048576e4:name8:test.mkvee"
        let data = Data(bencoded.utf8)
        let url = URL(fileURLWithPath: "/tmp/sample.torrent")

        let parsed = TorrentFile(fileURL: url, data: data)
        #expect(parsed != nil)
        #expect(parsed?.name == "test.mkv")
        #expect(parsed?.lengthInBytes == 1_048_576)
        #expect(parsed?.trackers == ["http://tracker.test/ann"])
        #expect(parsed?.infoHash.count == 40)
    }
}

@Suite("Title Cleaning & Category Detection Tests")
struct PosterTitleParserTests {
    let service = PosterSearchService()

    @Test("RuTracker Bilingual Movie Title Cleaning")
    func testRuTrackerTitleParsing() {
        let raw = "Дюна: Часть вторая / Dune: Part Two (Дени Вильнёв / Denis Villeneuve) [2024, США, Канада, фантастика, WEB-DLRip-AVC] Dub"
        let info = service.parseTorrentTitle(raw)

        #expect(info.primaryTitle == "Дюна: Часть вторая")
        #expect(info.originalTitle == "Dune: Part Two")
        #expect(info.year == "2024")
    }

    @Test("Scene Series Title Cleaning & Auto-Category")
    func testSceneSeriesTitleParsing() {
        let raw = "The.Bear.S03E01.2024.2160p.WEB-DL.DDP5.1.DV.HDR.H.265.mkv"
        let info = service.parseTorrentTitle(raw)

        #expect(info.primaryTitle == "The Bear")
        #expect(info.suggestedCategory == "Сериалы")
    }

    @Test("Numeric Movie Title Like 1917 Preserved")
    func testNumericMovieTitlePreserved() {
        let raw = "1917 (2019) BDRip 1080p [HEVC] Dub"
        let info = service.parseTorrentTitle(raw)

        #expect(info.primaryTitle == "1917")
        #expect(info.year == "2019")
    }

    @Test("Category Detection for Anime, Cartoons, and Music")
    func testCategoryDetection() {
        #expect(PosterSearchService.detectCategory(in: "[AniLibria] Дандадан / Dandadan [ТВ-1] [2024, WEBRip 1080p]") == "Аниме")
        #expect(PosterSearchService.detectCategory(in: "Головоломка 2 / Inside Out 2 [2024, Мультфильм, WEB-DL 1080p]") == "Мультфильмы")
        #expect(PosterSearchService.detectCategory(in: "Daft Punk - Discography (1997-2013) [FLAC] Lossless") == "Музыка")
    }
}

@Suite("TorrServerConfig & Networking Validation Tests", .serialized)
struct TorrServerClientTests {
    @Test("Server URL Normalization & Invalid Host Rejection")
    func testURLNormalization() {
        var config = TorrServerConfig()
        config.rawServerURL = "192.168.1.100:8090/"
        #expect(config.normalizedBaseURL?.absoluteString == "http://192.168.1.100:8090")

        config.rawServerURL = "http://192.168.1.100:8090/#/torrents"
        #expect(config.normalizedBaseURL?.absoluteString == "http://192.168.1.100:8090")

        config.rawServerURL = "https://torr.myserver.com/echo"
        #expect(config.normalizedBaseURL?.absoluteString == "https://torr.myserver.com")

        config.rawServerURL = "http://"
        #expect(config.normalizedBaseURL == nil)

        config.rawServerURL = "   "
        #expect(config.normalizedBaseURL == nil)
    }

    @Test("Native TorrServer Category Mapping & Legacy Migration")
    func testCategoryMappingAndMigration() throws {
        let config = TorrServerConfig()
        #expect(config.resolveAPICategory(for: "Фильмы") == "movie")
        #expect(config.resolveAPICategory(for: "Сериалы") == "tv")
        #expect(config.resolveAPICategory(for: "Музыка") == "music")
        #expect(config.resolveAPICategory(for: "Другое") == "other")
        #expect(config.resolveAPICategory(for: "Аниме") == "Аниме")

        let legacyJSON = """
        {
          "rawServerURL": "http://10.0.0.5:8090",
          "username": "admin",
          "password": "secret",
          "categories": ["Фильмы", "Сериалы"],
          "lastSelectedCategory": "Сериалы",
          "autoCloseEnabled": true,
          "autoCloseDelaySeconds": 2
        }
        """.data(using: .utf8)!

        let migrated = try JSONDecoder().decode(TorrServerConfig.self, from: legacyJSON)
        #expect(migrated.rawServerURL == "http://10.0.0.5:8090")
        #expect(migrated.username == "admin")
        #expect(migrated.password == "secret")
        #expect(migrated.lastSelectedCategory == "Сериалы")
    }

    @Test("Client Rejects HTML 200 OK Page Instead of False Success")
    func testRejectsHTML200Response() async {
        let session = MockURLProtocol.makeSession { request in
            let html = Data("<!DOCTYPE html><html><body>Router Login</body></html>".utf8)
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "text/html"]
            )!
            return (response, html)
        }

        let client = TorrServerClient(session: session)
        let config = TorrServerConfig(rawServerURL: "http://192.168.1.1:80")

        await #expect(throws: TorrServerError.self) {
            _ = try await client.testConnection(config: config)
        }

        await #expect(throws: TorrServerError.self) {
            _ = try await client.addTorrent(
                magnet: "magnet:?xt=urn:btih:c12fe1c06bba254a9dc9f519b335380dc15a44e3",
                title: "Test",
                category: "Фильмы",
                config: config
            )
        }
    }

    @Test("Client Fails Immediately Without Fallback When Server Is Unreachable")
    func testFailsImmediatelyOnUnreachableHost() async {
        var requestCount = 0
        let session = MockURLProtocol.makeSession { _ in
            requestCount += 1
            throw URLError(.cannotConnectToHost)
        }

        let client = TorrServerClient(session: session)
        let config = TorrServerConfig(rawServerURL: "http://192.168.1.99:8090")

        await #expect(throws: TorrServerError.self) {
            _ = try await client.testConnection(config: config)
        }
        // Must NOT perform a second fallback request when TCP connection itself failed
        #expect(requestCount == 1)
    }

    @Test("Client Validates JSON Hash and Sends Native Category on Add")
    func testAddTorrentValidJSON() async throws {
        var capturedBody: [String: Any]?
        let session = MockURLProtocol.makeSession { request in
            if let bodyData = request.httpBody ?? Self.readStream(request.httpBodyStream) {
                capturedBody = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any]
            }
            let json = Data("{\"hash\":\"c12fe1c06bba254a9dc9f519b335380dc15a44e3\",\"title\":\"Interstellar\"}".utf8)
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )!
            return (response, json)
        }

        let client = TorrServerClient(session: session)
        let config = TorrServerConfig(rawServerURL: "http://127.0.0.1:8090")

        let added = try await client.addTorrent(
            magnet: "magnet:?xt=urn:btih:c12fe1c06bba254a9dc9f519b335380dc15a44e3",
            title: "Interstellar",
            category: "Фильмы",
            poster: "https://example.com/p.jpg",
            config: config
        )

        #expect(added.hash == "c12fe1c06bba254a9dc9f519b335380dc15a44e3")
        #expect(capturedBody?["category"] as? String == "movie")
        #expect(capturedBody?["poster"] as? String == "https://example.com/p.jpg")
        #expect(capturedBody?["save_to_db"] as? Bool == true)
    }

    private static func readStream(_ stream: InputStream?) -> Data? {
        guard let stream = stream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 4096
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: bufferSize)
            if read > 0 {
                data.append(buffer, count: read)
            } else {
                break
            }
        }
        return data
    }
}

// MARK: - MockURLProtocol for Deterministic Network Unit Testing

final class MockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    static func makeSession(handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)) -> URLSession {
        Self.handler = handler
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
