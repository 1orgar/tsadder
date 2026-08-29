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

public struct TorrServerTorrentItem: Decodable, Identifiable {
    public var id: String { hash }
    public let hash: String
    public let title: String?
    public let poster: String?
    public let category: String?
    public let timestamp: Int64?

    enum CodingKeys: String, CodingKey {
        case hash
        case title
        case poster
        case category
        case timestamp
    }
}

public struct TorrServerEchoResponse: Decodable {
    public let version: String?
}
