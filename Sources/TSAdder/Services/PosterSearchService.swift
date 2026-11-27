import Foundation

public struct PosterResult: Identifiable, Equatable {
    public var id: String { posterURL }
    public let title: String
    public let posterURL: String
    public let previewURL: String
    public let year: String?
    public let source: String
    public let score: Int

    public init(
        title: String,
        posterURL: String,
        previewURL: String,
        year: String?,
        source: String = "",
        score: Int = 0
    ) {
        self.title = title
        self.posterURL = posterURL
        self.previewURL = previewURL
        self.year = year
        self.source = source
        self.score = score
    }
}

public struct ParsedMediaInfo: Equatable {
    public let primaryTitle: String
    public let originalTitle: String?
    public let year: String?
    public let suggestedCategory: String?

    public var searchQueries: [String] {
        var list: [String] = []
        if let orig = originalTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !orig.isEmpty {
            list.append(orig)
        }
        let prim = primaryTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !prim.isEmpty, !list.contains(where: { $0.caseInsensitiveCompare(prim) == .orderedSame }) {
            list.append(prim)
        }
        return list
    }
}

public final class PosterSearchService {
    public static let shared = PosterSearchService()

    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let customSession = session {
            self.session = customSession
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 5.0
            config.timeoutIntervalForResource = 7.0
            self.session = URLSession(configuration: config)
        }
    }

    // MARK: - Smart Title Parser & Category Detector

    public func cleanTitleForSearch(_ rawTitle: String) -> String {
        let info = parseTorrentTitle(rawTitle)
        return info.primaryTitle
    }

    public func parseTorrentTitle(_ rawTitle: String) -> ParsedMediaInfo {
        var text = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            return ParsedMediaInfo(primaryTitle: "", originalTitle: nil, year: nil, suggestedCategory: nil)
        }

        // Remove file extension if present
        text = text.replacingOccurrences(
            of: "\\.(mkv|mp4|avi|mov|m4v|ts|torrent)$",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )

        // Detect category before stripping tags
        let suggestedCategory = Self.detectCategory(in: text)

        // Extract 4-digit release year (1920..2035) before stripping brackets/tags, ignoring 1080/2160
        let extractedYear = Self.extractYear(from: text)

        // 1. Remove [...] and {...} blocks (e.g. [2024, США, WEB-DL 1080p], [LostFilm])
        text = text.replacingOccurrences(of: "\\[[^\\]]*\\]", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\{[^\\}]*\\}", with: " ", options: .regularExpression)

        // 2. Remove (...) blocks (director names, years, release info like (Дени Вильнёв / Denis Villeneuve), (2024))
        // Keep a backup in case the entire string was inside parentheses
        let withoutParens = text.replacingOccurrences(of: "\\([^\\)]*\\)", with: " ", options: .regularExpression)
        if !withoutParens.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            text = withoutParens
        }

        // 3. Split bilingual titles by '/' or '|' (e.g. "Дюна: Часть вторая / Dune: Part Two")
        let rawSegments = text
            .components(separatedBy: CharacterSet(charactersIn: "/|"))
            .map { Self.cleanSingleSegment($0) }
            .filter { !$0.isEmpty }

        guard !rawSegments.isEmpty else {
            let fallback = Self.cleanSingleSegment(rawTitle)
            return ParsedMediaInfo(
                primaryTitle: fallback,
                originalTitle: nil,
                year: extractedYear,
                suggestedCategory: suggestedCategory
            )
        }

        let primary = rawSegments[0]
        var original: String?

        if rawSegments.count > 1 {
            // Find the best Latin/English title segment if primary contains Cyrillic (or vice versa)
            for candidate in rawSegments.dropFirst() {
                if Self.containsLatin(candidate) && !Self.containsCyrillic(candidate) && candidate.count >= 2 {
                    original = candidate
                    break
                }
            }
            if original == nil, rawSegments[1].caseInsensitiveCompare(primary) != .orderedSame {
                original = rawSegments[1]
            }
        }

        return ParsedMediaInfo(
            primaryTitle: primary,
            originalTitle: original,
            year: extractedYear,
            suggestedCategory: suggestedCategory
        )
    }

    private static func cleanSingleSegment(_ segment: String) -> String {
        var s = segment

        // Replace dots and underscores with spaces (preserve hyphens inside words like Spider-Man)
        s = s.replacingOccurrences(of: "[._]+", with: " ", options: .regularExpression)

        // Cut off everything starting from season/episode markers or scene technical markers
        let cutPatterns = [
            "\\bS\\d{1,2}(?:E\\d{1,3})?\\b.*$",
            "\\b\\d{1,2}x\\d{1,3}\\b.*$",
            "\\bсезон\\s*\\d+.*$",
            "\\b\\d+\\s*(?:-?й)?\\s*сезон.*$",
            "\\bсерии\\s*\\d+.*$",
            "\\b(?:2160p|1080p|1080i|720p|480p|576p|4k|uhd)\\b.*$",
            "\\b(?:web-?dl(?:rip)?|webrip|bdrip|bdremux|remux|blu-?ray|hdrip|dvdrip|tvrip|satrip|iptvrip|hdtv(?:rip)?|camrip|ts)\\b.*$",
            "\\b(?:hevc|x264|x265|h\\s?264|h\\s?265|avc|av1|divx|xvid)\\b.*$",
            "\\b(?:hdr10\\+?|hdr|dolby\\s*vision|dv|sdr|10bit|8bit)\\b.*$",
            "\\b(?:dub|mvo|avo|dvo|sub|rus|eng|ukr|multi|лицензия|дубляж|озвучка)\\b.*$",
            "\\b(?:lostfilm|hdrezka|newstudio|jaskier|kubik|red\\s*head\\s*sound|tvshows|amedia|baibako|coldfilm|anilibria|crunchyroll|repack|proper|extended|unrated|directors\\s*cut)\\b.*$"
        ]

        for pattern in cutPatterns {
            s = s.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }

        // If a standalone year appears after at least one word (e.g. "Dune Part Two 2024 ..."), cut from the year onward
        if let match = s.range(
            of: "^(.+?\\S)\\s+(?:19[2-9]\\d|20[0-3]\\d)\\b.*$",
            options: .regularExpression
        ) {
            let prefixOnly = s.replacingOccurrences(
                of: "\\s+(?:19[2-9]\\d|20[0-3]\\d)\\b.*$",
                with: "",
                options: .regularExpression,
                range: match
            )
            if !prefixOnly.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                s = prefixOnly
            }
        }

        // Clean stray dashes/punctuation at edges and collapse whitespace
        s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        s = s.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-–—:,;.")))
        return s
    }

    private static func extractYear(from text: String) -> String? {
        let pattern = "(?<!\\d)(19[2-9]\\d|20[0-3]\\d)(?!\\d|p|i)"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = regex.matches(in: text, options: [], range: nsRange)
        // Prefer year inside parentheses or brackets, otherwise first valid year after title start
        for match in matches {
            if let range = Range(match.range(at: 1), in: text) {
                let candidate = String(text[range])
                if candidate != "1080" && candidate != "2160" {
                    // Skip if the entire title begins with the year (like "1917" or "2012") unless another year follows
                    if range.lowerBound == text.startIndex && matches.count > 1 {
                        continue
                    }
                    return candidate
                }
            }
        }
        if let first = matches.first, let range = Range(first.range(at: 1), in: text) {
            return String(text[range])
        }
        return nil
    }

    public static func detectCategory(in rawTitle: String) -> String? {
        let lower = rawTitle.lowercased()

        if lower.range(of: "\\b(аниме|anime|anilibria|crunchyroll|shiza|anidub)\\b", options: .regularExpression) != nil {
            return "Аниме"
        }
        if lower.range(of: "\\b(мультсериал|мультфильм|мульт|pixar|dreamworks)\\b", options: .regularExpression) != nil {
            return "Мультфильмы"
        }
        if lower.range(
            of: "(\\bs\\d{1,2}e?\\d{0,3}\\b|\\b\\d{1,2}x\\d{1,3}\\b|\\bсезон\\b|\\bсерии\\b|\\b\\d+\\s*из\\s*\\d+\\b|\\blostfilm\\b|\\bnewstudio\\b|\\btvshows\\b)",
            options: .regularExpression
        ) != nil {
            return "Сериалы"
        }
        if lower.range(of: "\\b(flac|alac|mp3|discography|дискография|320\\s*kbps|lossless)\\b", options: .regularExpression) != nil {
            return "Музыка"
        }
        if lower.range(of: "\\b(fb2|epub|mobi|djvu|аудиокнига)\\b", options: .regularExpression) != nil {
            return "Книги"
        }
        if lower.range(of: "\\b(gog|steam-?rip|fitgirl|dodi|portable|\\[macos\\]|app\\s*store)\\b", options: .regularExpression) != nil {
            return "Игры"
        }
        return nil
    }

    private static func containsCyrillic(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) }
    }

    private static func containsLatin(_ text: String) -> Bool {
        text.unicodeScalars.contains {
            (0x0041...0x005A).contains($0.value) || (0x0061...0x007A).contains($0.value)
        }
    }

    // MARK: - Multi-Source Poster Search

    public func searchPosters(
        title: String,
        cleanQuery: Bool = true,
        config: TorrServerConfig = SettingsManager.shared.config
    ) async -> [PosterResult] {
        let trimmedInput = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedInput.isEmpty else { return [] }

        let parsed: ParsedMediaInfo
        let queries: [String]
        let targetYear: String?

        if cleanQuery {
            parsed = parseTorrentTitle(trimmedInput)
            queries = parsed.searchQueries
            targetYear = parsed.year
        } else {
            parsed = ParsedMediaInfo(primaryTitle: trimmedInput, originalTitle: nil, year: Self.extractYear(from: trimmedInput), suggestedCategory: nil)
            // Also include query stripped of trailing year if user typed e.g. "Интерстеллар 2014"
            let withoutTrailingYear = trimmedInput.replacingOccurrences(
                of: "\\s+(?:19[2-9]\\d|20[0-3]\\d)$",
                with: "",
                options: .regularExpression
            ).trimmingCharacters(in: .whitespacesAndNewlines)
            if !withoutTrailingYear.isEmpty && withoutTrailingYear != trimmedInput {
                queries = [withoutTrailingYear, trimmedInput]
            } else {
                queries = [trimmedInput]
            }
            targetYear = parsed.year
        }

        guard !queries.isEmpty else { return [] }

        // If query is purely Cyrillic and we have no English title, resolve English title via Wikipedia RU in parallel
        var expandedQueries = queries
        let primaryOnlyCyrillic = queries.count == 1 && Self.containsCyrillic(queries[0]) && !Self.containsLatin(queries[0])
        if primaryOnlyCyrillic {
            if let wikiEnglish = await resolveEnglishTitleViaWikipedia(russianTitle: queries[0]) {
                if !expandedQueries.contains(where: { $0.caseInsensitiveCompare(wikiEnglish) == .orderedSame }) {
                    expandedQueries.insert(wikiEnglish, at: 0)
                }
            }
        }

        let kpKey = config.kinopoiskApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let tmdbKey = config.tmdbApiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        let rawResults: [PosterResult] = await withTaskGroup(of: [PosterResult].self) { group in
            // 1. Optional Kinopoisk Unofficial API (best for Russian titles)
            if !kpKey.isEmpty {
                let ruQuery = queries.last ?? expandedQueries[0]
                group.addTask {
                    await self.searchKinopoisk(query: ruQuery, apiKey: kpKey)
                }
            }

            // 2. Optional TMDB API
            if !tmdbKey.isEmpty {
                for q in expandedQueries.prefix(2) {
                    group.addTask {
                        await self.searchTMDB(query: q, apiKey: tmdbKey)
                    }
                }
            }

            // 3. IMDb Suggestion API (free, fast, movies + TV + anime, global Amazon CDN)
            for q in expandedQueries.prefix(2) {
                group.addTask {
                    await self.searchIMDb(query: q)
                }
            }

            // 4. iTunes Movies & TV API (free, RU for Cyrillic, US for Latin)
            for q in expandedQueries.prefix(2) {
                let country = Self.containsCyrillic(q) ? "RU" : "US"
                group.addTask {
                    await self.searchITunes(query: q, country: country)
                }
            }

            // 5. TVMaze API (free, great vertical 2:3 TV & anime posters)
            let latinOrFirst = expandedQueries.first(where: { Self.containsLatin($0) }) ?? expandedQueries[0]
            group.addTask {
                await self.searchTVMaze(query: latinOrFirst)
            }

            var collected: [PosterResult] = []
            for await batch in group {
                collected.append(contentsOf: batch)
            }
            return collected
        }

        return Self.rankAndDeduplicate(
            results: rawResults,
            queries: expandedQueries,
            targetYear: targetYear
        )
    }

    // MARK: - Providers

    private func searchIMDb(query: String) async -> [PosterResult] {
        let normalized = query.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty,
              let encoded = normalized.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            return []
        }

        let firstChar: String = {
            if let scalar = normalized.unicodeScalars.first,
               (0x0061...0x007A).contains(scalar.value) || (0x0030...0x0039).contains(scalar.value) {
                return String(scalar)
            }
            return "x"
        }()

        guard let url = URL(string: "https://v3.sg.media-imdb.com/suggestion/\(firstChar)/\(encoded).json") else {
            return []
        }

        var request = URLRequest(url: url, timeoutInterval: 4.5)
        request.setValue("ru-RU,ru;q=0.9,en-US;q=0.8,en;q=0.7", forHTTPHeaderField: "Accept-Language")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = json["d"] as? [[String: Any]] else {
                return []
            }

            var results: [PosterResult] = []
            for item in items {
                // Keep only title entries (tt...), skip people (nm...) and video games if unrelated
                guard let id = item["id"] as? String, id.hasPrefix("tt"),
                      let title = item["l"] as? String,
                      let imgDict = item["i"] as? [String: Any],
                      let rawImageURL = imgDict["imageUrl"] as? String,
                      rawImageURL.hasPrefix("http") else {
                    continue
                }

                let qid = (item["qid"] as? String)?.lowercased() ?? ""
                if qid == "podcastepisode" || qid == "musicvideo" {
                    continue
                }

                let yearStr: String? = {
                    if let y = item["y"] as? Int { return String(y) }
                    if let yr = item["yr"] as? String, !yr.isEmpty { return String(yr.prefix(4)) }
                    return nil
                }()

                let posterURL = rawImageURL.replacingOccurrences(
                    of: "\\._V1_.*\\.jpg$",
                    with: "._V1_QL85_UX600_.jpg",
                    options: .regularExpression
                )
                let previewURL = rawImageURL.replacingOccurrences(
                    of: "\\._V1_.*\\.jpg$",
                    with: "._V1_QL75_UX240_.jpg",
                    options: .regularExpression
                )

                results.append(
                    PosterResult(
                        title: title,
                        posterURL: posterURL,
                        previewURL: previewURL,
                        year: yearStr,
                        source: "IMDb",
                        score: 35
                    )
                )
            }
            return results
        } catch {
            return []
        }
    }

    private func searchITunes(query: String, country: String) async -> [PosterResult] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://itunes.apple.com/search?term=\(encoded)&country=\(country)&media=movie&entity=movie&limit=8") else {
            return []
        }

        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = json["results"] as? [[String: Any]] else {
                return []
            }

            var posters: [PosterResult] = []
            for item in items {
                let kind = (item["kind"] as? String)?.lowercased() ?? ""
                if kind == "song" || kind == "podcast" { continue }

                guard let artwork100 = item["artworkUrl100"] as? String else { continue }
                let itemName = (item["trackName"] as? String) ?? (item["collectionName"] as? String) ?? query
                let releaseDate = item["releaseDate"] as? String
                let year = releaseDate.map { String($0.prefix(4)) }

                let highResURL = artwork100
                    .replacingOccurrences(of: "100x100bb.jpg", with: "600x900bb.jpg")
                    .replacingOccurrences(of: "100x100bb.png", with: "600x900bb.png")
                let previewURL = artwork100
                    .replacingOccurrences(of: "100x100bb.jpg", with: "300x450bb.jpg")
                    .replacingOccurrences(of: "100x100bb.png", with: "300x450bb.png")

                posters.append(
                    PosterResult(
                        title: itemName,
                        posterURL: highResURL,
                        previewURL: previewURL,
                        year: year,
                        source: "Apple TV",
                        score: 30
                    )
                )
            }
            return posters
        } catch {
            return []
        }
    }

    private func searchTVMaze(query: String) async -> [PosterResult] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://api.tvmaze.com/search/shows?q=\(encoded)") else {
            return []
        }

        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                return []
            }

            var posters: [PosterResult] = []
            for entry in items.prefix(6) {
                guard let show = entry["show"] as? [String: Any],
                      let name = show["name"] as? String,
                      let imageDict = show["image"] as? [String: Any] else {
                    continue
                }
                let originalImg = (imageDict["original"] as? String) ?? (imageDict["medium"] as? String)
                let mediumImg = (imageDict["medium"] as? String) ?? originalImg
                guard let posterURL = originalImg?.replacingOccurrences(of: "http://", with: "https://"),
                      let previewURL = mediumImg?.replacingOccurrences(of: "http://", with: "https://") else {
                    continue
                }
                let premiered = show["premiered"] as? String
                let year = premiered.map { String($0.prefix(4)) }

                posters.append(
                    PosterResult(
                        title: name,
                        posterURL: posterURL,
                        previewURL: previewURL,
                        year: year,
                        source: "TVMaze",
                        score: 28
                    )
                )
            }
            return posters
        } catch {
            return []
        }
    }

    private func searchKinopoisk(query: String, apiKey: String) async -> [PosterResult] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://kinopoiskapiunofficial.tech/api/v2.1/films/search-by-keyword?keyword=\(encoded)&page=1") else {
            return []
        }

        var request = URLRequest(url: url, timeoutInterval: 5.0)
        request.setValue(apiKey, forHTTPHeaderField: "X-API-KEY")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let films = json["films"] as? [[String: Any]] else {
                return []
            }

            var posters: [PosterResult] = []
            for film in films.prefix(8) {
                guard let posterURL = film["posterUrl"] as? String, !posterURL.isEmpty else { continue }
                let previewURL = (film["posterUrlPreview"] as? String) ?? posterURL
                let name = (film["nameRu"] as? String) ?? (film["nameEn"] as? String) ?? query
                let yearStr: String? = {
                    if let y = film["year"] as? String, y != "null" { return String(y.prefix(4)) }
                    if let yInt = film["year"] as? Int { return String(yInt) }
                    return nil
                }()

                posters.append(
                    PosterResult(
                        title: name,
                        posterURL: posterURL,
                        previewURL: previewURL,
                        year: yearStr,
                        source: "Кинопоиск",
                        score: 50
                    )
                )
            }
            return posters
        } catch {
            return []
        }
    }

    private func searchTMDB(query: String, apiKey: String) async -> [PosterResult] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return []
        }

        let isBearer = apiKey.count > 60 && apiKey.contains(".")
        let urlString = isBearer
            ? "https://api.themoviedb.org/3/search/multi?query=\(encoded)&language=ru-RU&include_adult=false"
            : "https://api.themoviedb.org/3/search/multi?api_key=\(apiKey)&query=\(encoded)&language=ru-RU&include_adult=false"

        guard let url = URL(string: urlString) else { return [] }
        var request = URLRequest(url: url, timeoutInterval: 5.0)
        if isBearer {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]] else {
                return []
            }

            var posters: [PosterResult] = []
            for item in results.prefix(8) {
                let mediaType = (item["media_type"] as? String) ?? ""
                if mediaType == "person" { continue }

                guard let posterPath = item["poster_path"] as? String, !posterPath.isEmpty else { continue }
                let name = (item["title"] as? String)
                    ?? (item["name"] as? String)
                    ?? (item["original_title"] as? String)
                    ?? query
                let dateStr = (item["release_date"] as? String) ?? (item["first_air_date"] as? String)
                let year = dateStr.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil }

                posters.append(
                    PosterResult(
                        title: name,
                        posterURL: "https://image.tmdb.org/t/p/w500\(posterPath)",
                        previewURL: "https://image.tmdb.org/t/p/w300\(posterPath)",
                        year: year,
                        source: "TMDB",
                        score: 48
                    )
                )
            }
            return posters
        } catch {
            return []
        }
    }

    private func resolveEnglishTitleViaWikipedia(russianTitle: String) async -> String? {
        guard let encoded = russianTitle.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://ru.wikipedia.org/w/api.php?action=query&prop=langlinks&lllang=en&redirects=1&titles=\(encoded)&format=json") else {
            return nil
        }

        var request = URLRequest(url: url, timeoutInterval: 2.2)
        request.setValue("TSAdder/1.1 (macOS)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let queryDict = json["query"] as? [String: Any],
                  let pages = queryDict["pages"] as? [String: Any] else {
                return nil
            }

            for (_, pageVal) in pages {
                if let page = pageVal as? [String: Any],
                   let langlinks = page["langlinks"] as? [[String: Any]],
                   let first = langlinks.first,
                   let enTitle = (first["*"] as? String) ?? (first["title"] as? String) {
                    // Strip disambiguators like "(film)" or "(TV series)"
                    let cleaned = enTitle.replacingOccurrences(
                        of: "\\s*\\([^\\)]*\\)\\s*$",
                        with: "",
                        options: .regularExpression
                    ).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !cleaned.isEmpty {
                        return cleaned
                    }
                }
            }
            return nil
        } catch {
            return nil
        }
    }

    // MARK: - Ranking & Deduplication

    private static func rankAndDeduplicate(
        results: [PosterResult],
        queries: [String],
        targetYear: String?
    ) -> [PosterResult] {
        let lowerQueries = queries.map { $0.lowercased() }
        let targetYearInt = targetYear.flatMap { Int($0) }

        var scored: [PosterResult] = []
        var seenURLs = Set<String>()

        for item in results {
            guard !seenURLs.contains(item.posterURL) else { continue }
            seenURLs.insert(item.posterURL)

            var totalScore = item.score
            let lowerTitle = item.title.lowercased()

            // Title match boost
            for (idx, q) in lowerQueries.enumerated() {
                let weight = idx == 0 ? 35 : 28
                if lowerTitle == q {
                    totalScore += weight
                    break
                } else if lowerTitle.hasPrefix(q) || q.hasPrefix(lowerTitle) {
                    totalScore += weight / 2
                    break
                } else if lowerTitle.contains(q) {
                    totalScore += weight / 3
                    break
                }
            }

            // Year match boost
            if let wantYear = targetYearInt, let itemYearStr = item.year, let gotYear = Int(itemYearStr) {
                let diff = abs(wantYear - gotYear)
                if diff == 0 {
                    totalScore += 40
                } else if diff == 1 {
                    totalScore += 20
                } else if diff >= 4 {
                    totalScore -= 15
                }
            }

            scored.append(
                PosterResult(
                    title: item.title,
                    posterURL: item.posterURL,
                    previewURL: item.previewURL,
                    year: item.year,
                    source: item.source,
                    score: totalScore
                )
            )
        }

        return scored
            .sorted { $0.score > $1.score }
            .prefix(16)
            .map { $0 }
    }
}
