import Foundation

public struct PosterResult: Identifiable, Equatable {
    public var id: String { posterURL }
    public let title: String
    public let posterURL: String
    public let previewURL: String
    public let year: String?
}

public final class PosterSearchService {
    public static let shared = PosterSearchService()

    private let session: URLSession

    public init(session: URLSession = .shared) {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 6.0
        config.timeoutIntervalForResource = 8.0
        self.session = URLSession(configuration: config)
    }

    /// Cleans raw torrent title to extract a readable search query
    public func cleanTitleForSearch(_ rawTitle: String) -> String {
        var text = rawTitle

        // Remove bracketed content like [1080p], [DUB], [LostFilm]
        text = text.replacingOccurrences(of: "\\[[^\\]]*\\]", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\([^\\)]*(?:rip|web|dl|1080|720|2160|hevc|x264|x265|bluray)[^\\)]*\\)", with: " ", options: .regularExpression, range: nil)

        // Split by '/' or '|' if bilingual (e.g. "Интерстеллар / Interstellar")
        if text.contains("/") {
            let parts = text.components(separatedBy: "/")
            if let first = parts.first?.trimmingCharacters(in: .whitespacesAndNewlines), first.count >= 2 {
                text = first
            }
        }

        // Remove common technical keywords
        let keywords = [
            "1080p", "720p", "2160p", "4k", "uhd", "hdr", "hdr10", "sdr",
            "bdrip", "hdrip", "web-dl", "webrip", "bluray", "blu-ray", "dvdrip", "tvrip",
            "x264", "x265", "hevc", "avc", "h264", "h265", "aac", "ac3", "dts",
            "dub", "sub", "mvo", "avo", "lostfilm", "newstudio", "hdrezka", "kuraj-bambey",
            "сезон", "серии", "s01", "s02", "s03", "e01", "e02", "repack", "proper"
        ]

        for kw in keywords {
            text = text.replacingOccurrences(of: "\\b\(kw)\\b", with: " ", options: .caseInsensitive, range: nil)
        }

        // Clean extra punctuation and multiple spaces
        text = text.replacingOccurrences(of: "[._-]+", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Searches iTunes for movie / TV posters
    public func searchPosters(title: String) async -> [PosterResult] {
        let cleaned = cleanTitleForSearch(title)
        guard !cleaned.isEmpty,
              let encoded = cleaned.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://itunes.apple.com/search?term=\(encoded)&media=all&limit=8") else {
            return []
        }

        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return []
            }

            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]] else {
                return []
            }

            var posters: [PosterResult] = []
            for item in results {
                guard let artwork100 = item["artworkUrl100"] as? String else { continue }
                let itemName = (item["trackName"] as? String) ?? (item["collectionName"] as? String) ?? cleaned
                let releaseDate = item["releaseDate"] as? String
                let year = releaseDate?.prefix(4).description

                // Upscale to high-res poster (600x600 or 1000x1000)
                let highResURL = artwork100
                    .replacingOccurrences(of: "100x100bb.jpg", with: "600x600bb.jpg")
                    .replacingOccurrences(of: "100x100bb.png", with: "600x600bb.png")

                posters.append(
                    PosterResult(
                        title: itemName,
                        posterURL: highResURL,
                        previewURL: artwork100,
                        year: year
                    )
                )
            }

            return posters
        } catch {
            return []
        }
    }
}
