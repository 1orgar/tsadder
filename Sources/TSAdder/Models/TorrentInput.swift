import Foundation
import CryptoKit

public struct TorrentFile: Identifiable, Equatable {
    public let id: String
    public let fileURL: URL
    public let fileData: Data
    public var name: String
    public let infoHash: String
    public let trackers: [String]
    public let lengthInBytes: Int64?

    public init?(fileURL: URL) {
        guard let data = try? Data(contentsOf: fileURL), !data.isEmpty else {
            return nil
        }
        self.init(fileURL: fileURL, data: data)
    }

    public init?(fileURL: URL, data: Data) {
        guard let parsed = BencodeTorrentParser.parse(data: data) else {
            return nil
        }
        self.fileURL = fileURL
        self.fileData = data
        self.infoHash = parsed.infoHash
        self.id = parsed.infoHash
        self.trackers = parsed.trackers
        self.lengthInBytes = parsed.totalLength

        let fallbackName = fileURL.deletingPathExtension().lastPathComponent
        let chosenName = parsed.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.name = chosenName.isEmpty ? fallbackName : chosenName
    }
}

public enum TorrentInput: Identifiable, Equatable {
    case magnet(MagnetLink)
    case file(TorrentFile)

    public var id: String {
        switch self {
        case .magnet(let m): return m.id
        case .file(let f): return f.id
        }
    }

    public var name: String {
        switch self {
        case .magnet(let m): return m.name
        case .file(let f): return f.name
        }
    }

    public var infoHash: String {
        switch self {
        case .magnet(let m): return m.infoHash
        case .file(let f): return f.infoHash
        }
    }

    public var shortHash: String {
        let h = infoHash
        if h.count > 12 {
            return "\(h.prefix(6))...\(h.suffix(6))"
        }
        return h
    }

    public var trackers: [String] {
        switch self {
        case .magnet(let m): return m.trackers
        case .file(let f): return f.trackers
        }
    }

    public var lengthInBytes: Int64? {
        switch self {
        case .magnet(let m): return m.lengthInBytes
        case .file(let f): return f.lengthInBytes
        }
    }

    public var formattedSize: String? {
        guard let bytes = lengthInBytes, bytes > 0 else { return nil }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB, .useTB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    public var initialPosterURL: String? {
        switch self {
        case .magnet(let m): return m.posterURL
        case .file: return nil
        }
    }

    public var isTorrentFile: Bool {
        if case .file = self { return true }
        return false
    }
}

// MARK: - Lightweight Bencode Parser for .torrent Metadata & SHA-1 InfoHash

public enum BencodeTorrentParser {
    public struct ParsedTorrent {
        public let infoHash: String
        public let name: String?
        public let trackers: [String]
        public let totalLength: Int64?
    }

    indirect enum BValue {
        case int(Int64)
        case bytes(Data)
        case list([BValue])
        case dict([String: BValue], rawRange: Range<Int>)

        var stringValue: String? {
            guard case .bytes(let data) = self else { return nil }
            return String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .windowsCP1251)
                ?? String(data: data, encoding: .isoLatin1)
        }

        var intValue: Int64? {
            if case .int(let v) = self { return v }
            return nil
        }
    }

    public static func parse(data: Data) -> ParsedTorrent? {
        let bytes = [UInt8](data)
        var index = 0
        var infoRange: Range<Int>?

        guard let root = parseValue(bytes: bytes, index: &index, captureInfoRange: &infoRange),
              case .dict(let rootDict, _) = root,
              let infoSliceRange = infoRange else {
            return nil
        }

        let infoData = data.subdata(in: infoSliceRange)
        let digest = Insecure.SHA1.hash(data: infoData)
        let infoHash = digest.map { String(format: "%02x", $0) }.joined()

        var trackers: [String] = []
        if let announce = rootDict["announce"]?.stringValue, !announce.isEmpty {
            trackers.append(announce)
        }
        if case .list(let tiers) = rootDict["announce-list"] {
            for tier in tiers {
                if case .list(let urls) = tier {
                    for u in urls {
                        if let tr = u.stringValue, !tr.isEmpty, !trackers.contains(tr) {
                            trackers.append(tr)
                        }
                    }
                }
            }
        }

        var name: String?
        var totalLength: Int64?

        if case .dict(let infoDict, _) = rootDict["info"] {
            name = infoDict["name.utf-8"]?.stringValue ?? infoDict["name"]?.stringValue
            if let singleLength = infoDict["length"]?.intValue {
                totalLength = singleLength
            } else if case .list(let files) = infoDict["files"] {
                var sum: Int64 = 0
                for fileItem in files {
                    if case .dict(let fDict, _) = fileItem, let len = fDict["length"]?.intValue {
                        sum += len
                    }
                }
                if sum > 0 {
                    totalLength = sum
                }
            }
        }

        return ParsedTorrent(
            infoHash: infoHash,
            name: name,
            trackers: trackers,
            totalLength: totalLength
        )
    }

    private static func parseValue(
        bytes: [UInt8],
        index: inout Int,
        captureInfoRange: inout Range<Int>?,
        isRootDict: Bool = true
    ) -> BValue? {
        guard index < bytes.count else { return nil }
        let token = bytes[index]

        switch token {
        case UInt8(ascii: "i"):
            index += 1
            guard let endIdx = bytes[index...].firstIndex(of: UInt8(ascii: "e")) else { return nil }
            guard let str = String(bytes: bytes[index..<endIdx], encoding: .ascii),
                  let number = Int64(str) else { return nil }
            index = endIdx + 1
            return .int(number)

        case UInt8(ascii: "l"):
            index += 1
            var items: [BValue] = []
            while index < bytes.count && bytes[index] != UInt8(ascii: "e") {
                var dummy: Range<Int>?
                guard let val = parseValue(bytes: bytes, index: &index, captureInfoRange: &dummy, isRootDict: false) else {
                    return nil
                }
                items.append(val)
            }
            guard index < bytes.count && bytes[index] == UInt8(ascii: "e") else { return nil }
            index += 1
            return .list(items)

        case UInt8(ascii: "d"):
            let start = index
            index += 1
            var dict: [String: BValue] = [:]
            while index < bytes.count && bytes[index] != UInt8(ascii: "e") {
                var dummyKey: Range<Int>?
                guard let keyVal = parseValue(bytes: bytes, index: &index, captureInfoRange: &dummyKey, isRootDict: false),
                      let key = keyVal.stringValue else {
                    return nil
                }
                let valStart = index
                var nestedRange: Range<Int>?
                guard let val = parseValue(bytes: bytes, index: &index, captureInfoRange: &nestedRange, isRootDict: false) else {
                    return nil
                }
                let valEnd = index
                if isRootDict && key == "info" {
                    captureInfoRange = valStart..<valEnd
                }
                dict[key] = val
            }
            guard index < bytes.count && bytes[index] == UInt8(ascii: "e") else { return nil }
            index += 1
            return .dict(dict, rawRange: start..<index)

        case UInt8(ascii: "0")...UInt8(ascii: "9"):
            guard let colonIdx = bytes[index...].firstIndex(of: UInt8(ascii: ":")) else { return nil }
            guard let lenStr = String(bytes: bytes[index..<colonIdx], encoding: .ascii),
                  let length = Int(lenStr), length >= 0 else { return nil }
            let dataStart = colonIdx + 1
            let dataEnd = dataStart + length
            guard dataEnd <= bytes.count else { return nil }
            let slice = Data(bytes[dataStart..<dataEnd])
            index = dataEnd
            return .bytes(slice)

        default:
            return nil
        }
    }
}
