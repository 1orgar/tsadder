import Testing
@testable import TSAdder

@Suite("MagnetLink Tests")
struct MagnetLinkTests {
    @Test("Test Standard Magnet Link Parsing")
    func testStandardMagnetLinkParsing() {
        let raw = "magnet:?xt=urn:btih:c12fe1c06bba254a9dc9f519b335380dc15a44e3&dn=Ubuntu+22.04+LTS&tr=http%3A%2F%2Ftracker.example.com%3A80%2Fannounce"
        let magnet = MagnetLink(urlString: raw)

        #expect(magnet != nil)
        #expect(magnet?.infoHash == "c12fe1c06bba254a9dc9f519b335380dc15a44e3")
        #expect(magnet?.name == "Ubuntu 22.04 LTS")
        #expect(magnet?.trackers.count == 1)
        #expect(magnet?.trackers.first == "http://tracker.example.com:80/announce")
    }

    @Test("Test Cyrillic Magnet Link Parsing")
    func testCyrillicMagnetLinkParsing() {
        let raw = "magnet:?xt=urn:btih:1234567890abcdef1234567890abcdef12345678&dn=%D0%A4%D0%B8%D0%BB%D1%8C%D0%BC+%D0%9D%D0%B0%D1%87%D0%B0%D0%BB%D0%BE+(2010)"
        let magnet = MagnetLink(urlString: raw)

        #expect(magnet != nil)
        #expect(magnet?.name == "Фильм Начало (2010)")
    }

    @Test("Test Magnet Link Without Display Name")
    func testMagnetLinkWithoutDisplayName() {
        let raw = "magnet:?xt=urn:btih:abcdef1234567890abcdef1234567890abcdef12"
        let magnet = MagnetLink(urlString: raw)

        #expect(magnet != nil)
        #expect(magnet?.name.contains("abcdef12") == true)
    }

    @Test("Test TorrServerConfig Normalization")
    func testTorrServerConfigNormalization() {
        var config = TorrServerConfig()
        config.rawServerURL = "192.168.1.100:8090/"
        #expect(config.normalizedBaseURL?.absoluteString == "http://192.168.1.100:8090")

        config.rawServerURL = "https://torr.myserver.com/"
        #expect(config.normalizedBaseURL?.absoluteString == "https://torr.myserver.com")
    }
}
