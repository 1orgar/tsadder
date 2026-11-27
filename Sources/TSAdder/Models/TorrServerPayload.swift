import Foundation

public struct TorrServerAddRequest: Encodable {
    public let action: String
    public let link: String
    public let title: String
    public let poster: String
    public let data: String
    public let saveToDb: Bool
    public let category: String

    enum CodingKeys: String, CodingKey {
        case action
        case link
        case title
        case poster
        case data
        case saveToDb = "save_to_db"
        case category
    }

    public init(
        link: String,
        title: String,
        category: String,
        saveToDb: Bool = true,
        poster: String = "",
        data: String = ""
    ) {
        self.action = "add"
        self.link = link
        self.title = title
        self.category = category
        self.saveToDb = saveToDb
        self.poster = poster
        self.data = data
    }
}

public struct TorrServerSetRequest: Encodable {
    public let action: String
    public let hash: String
    public let title: String
    public let poster: String
    public let category: String
    public let data: String
    public let saveToDb: Bool

    enum CodingKeys: String, CodingKey {
        case action
        case hash
        case title
        case poster
        case category
        case data
        case saveToDb = "save_to_db"
    }

    public init(
        hash: String,
        title: String,
        category: String,
        poster: String = "",
        data: String = "",
        saveToDb: Bool = true
    ) {
        self.action = "set"
        self.hash = hash
        self.title = title
        self.category = category
        self.poster = poster
        self.data = data
        self.saveToDb = saveToDb
    }
}

public struct TorrServerTorrentItem: Decodable, Identifiable, Equatable {
    public var id: String { hash }
    public let hash: String
    public let title: String?
    public let name: String?
    public let poster: String?
    public let category: String?
    public let timestamp: Int64?
    public let totalSize: Int64?

    enum CodingKeys: String, CodingKey {
        case hash
        case title
        case name
        case poster
        case category
        case timestamp
        case totalSize = "total_size"
    }
}
