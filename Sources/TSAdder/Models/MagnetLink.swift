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
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("magnet:?") else {
            return nil
        }
        self.init(rawMagnetString: trimmed)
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
            guard let eqIndex = pair.firstIndex(of: "=") else { continue }
            let key = String(pair[..<eqIndex]).lowercased()
            let value = String(pair[pair.index(after: eqIndex)...])

            let decodedValue = Self.decodeParameter(value)

            switch key {
            case "dn":
                extractedName = decodedValue
            case "xt":
                let lower = decodedValue.lowercased()
                if lower.hasPrefix("urn:btih:") {
                    let rawHash = String(decodedValue.dropFirst("urn:btih:".count))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if let normalized = Self.normalizeBTIH(rawHash) {
                        extractedHash = normalized
                    }
                } else if lower.hasPrefix("urn:btmh:") {
                    let rawHash = String(decodedValue.dropFirst("urn:btmh:".count))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .lowercased()
                    if rawHash.count >= 32, rawHash.allSatisfy(\.isHexDigit) {
                        extractedHash = rawHash
                    }
                }
            case "tr":
                if !decodedValue.isEmpty, !extractedTrackers.contains(decodedValue) {
                    extractedTrackers.append(decodedValue)
                }
            case "xl":
                if let bytes = Int64(decodedValue), bytes > 0 {
                    extractedLength = bytes
                }
            case "poster", "poster_url", "cover", "image", "img", "picture", "xs_poster":
                if !decodedValue.isEmpty && (
                    decodedValue.hasPrefix("http://") ||
                    decodedValue.hasPrefix("https://") ||
                    decodedValue.hasPrefix("data:image")
                ) {
                    extractedPoster = decodedValue
                }
            default:
                break
            }
        }

        // Require a valid infoHash — never invent a random UUID
        guard let hash = extractedHash, !hash.isEmpty else {
            return nil
        }

        self.infoHash = hash
        self.id = hash
        self.trackers = extractedTrackers
        self.lengthInBytes = extractedLength
        self.posterURL = extractedPoster

        if let name = extractedName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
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

    /// Normalizes a 40-char hex BTIH or 32-char Base32 BTIH to lowercase 40-char hex
    public static func normalizeBTIH(_ raw: String) -> String? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.count == 40, cleaned.allSatisfy(\.isHexDigit) {
            return cleaned.lowercased()
        }
        if cleaned.count == 32, let decoded = decodeBase32(cleaned), decoded.count == 20 {
            return decoded.map { String(format: "%02x", $0) }.joined()
        }
        return nil
    }

    private static func decodeBase32(_ input: String) -> Data? {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        var lookup: [Character: UInt8] = [:]
        for (i, ch) in alphabet.enumerated() {
            lookup[ch] = UInt8(i)
        }

        var buffer: UInt32 = 0
        var bitsLeft = 0
        var output = Data()

        for char in input.uppercased() {
            if char == "=" { break }
            guard let val = lookup[char] else { return nil }
            buffer = (buffer << 5) | UInt32(val)
            bitsLeft += 5
            if bitsLeft >= 8 {
                bitsLeft -= 8
                let byte = UInt8((buffer >> bitsLeft) & 0xFF)
                output.append(byte)
            }
        }
        return output
    }
}
