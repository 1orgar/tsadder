import Foundation

public struct MagnetLink: Identifiable, Equatable {
    public let id: String
    public let rawURL: String
    public var name: String
    public let infoHash: String
    public let trackers: [String]
    public let lengthInBytes: Int64?
    public var posterURL: String?

    public var shortHash: String {
        if infoHash.count > 12 {
            let start = infoHash.prefix(6)
            let end = infoHash.suffix(6)
            return "\(start)...\(end)"
        }
        return infoHash
    }

    public init?(urlString: String) {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "magnet" else {
            if urlString.lowercased().hasPrefix("magnet:?") {
                self.init(rawMagnetString: urlString)
                return
            }
            return nil
        }
        self.init(url: url)
    }

    public init?(url: URL) {
        guard url.scheme?.lowercased() == "magnet" else { return nil }
        self.init(rawMagnetString: url.absoluteString)
    }

    private init?(rawMagnetString: String) {
        let trimmed = rawMagnetString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("magnet:?") else { return nil }

        self.rawURL = trimmed
        let queryPart = String(trimmed.dropFirst("magnet:?".count))
        let pairs = queryPart.components(separatedBy: "&")

        var extractedName: String?
        var extractedHash: String?
        var extractedTrackers: [String] = []
        var extractedLength: Int64?
        var extractedPoster: String?

        for pair in pairs {
            let parts = pair.components(separatedBy: "=")
            guard parts.count >= 2 else { continue }
            let key = parts[0].lowercased()
            let value = parts.dropFirst().joined(separator: "=")

            // Decode percent encoding and '+' as space
            let decodedValue = Self.decodeParameter(value)

            switch key {
            case "dn":
                extractedName = decodedValue
            case "xt":
                let lower = decodedValue.lowercased()
                if lower.hasPrefix("urn:btih:") {
                    extractedHash = String(decodedValue.dropFirst("urn:btih:".count))
                } else if lower.hasPrefix("urn:btmh:") {
                    extractedHash = String(decodedValue.dropFirst("urn:btmh:".count))
                } else if extractedHash == nil {
                    extractedHash = decodedValue
                }
            case "tr":
                if !decodedValue.isEmpty {
                    extractedTrackers.append(decodedValue)
                }
            case "xl":
                if let bytes = Int64(decodedValue) {
                    extractedLength = bytes
                }
            case "poster", "poster_url", "cover", "image", "img", "picture":
                if !decodedValue.isEmpty && (decodedValue.hasPrefix("http://") || decodedValue.hasPrefix("https://") || decodedValue.hasPrefix("data:")) {
                    extractedPoster = decodedValue
                }
            default:
                break
            }
        }

        let hash = extractedHash ?? UUID().uuidString
        self.infoHash = hash
        self.id = hash
        self.trackers = extractedTrackers
        self.lengthInBytes = extractedLength
        self.posterURL = extractedPoster

        if let name = extractedName, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.name = name
        } else {
            self.name = "Торрент (\(hash.prefix(8)))"
        }
    }

    private static func decodeParameter(_ string: String) -> String {
        let withSpaces = string.replacingOccurrences(of: "+", with: " ")
        if let decoded = withSpaces.removingPercentEncoding {
            return decoded
        }
        return withSpaces
    }
}
