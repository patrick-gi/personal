import Foundation

public enum ContentError: Error, Equatable, CustomStringConvertible {
    case resourceMissing
    case decodingFailed(String)
    case unsupportedSchema(Int)

    public var description: String {
        switch self {
        case .resourceMissing: return "content.json is missing from the bundle"
        case .decodingFailed(let reason): return "content.json could not be decoded: \(reason)"
        case .unsupportedSchema(let v): return "content.json schema version \(v) is not supported"
        }
    }
}

/// Immutable, indexed view of all bundled content.
public struct ContentLibrary: Sendable {
    public static let supportedSchemaVersion = 1

    public let items: [ContentItem]
    private let byID: [String: ContentItem]

    public init(items: [ContentItem]) {
        self.items = items
        var index: [String: ContentItem] = [:]
        for item in items where index[item.id] == nil { index[item.id] = item }
        self.byID = index
    }

    /// Decodes content.json data.
    public static func decode(_ data: Data) throws -> ContentLibrary {
        let file: ContentFile
        do {
            file = try JSONDecoder().decode(ContentFile.self, from: data)
        } catch {
            throw ContentError.decodingFailed(String(describing: error))
        }
        guard file.schemaVersion == supportedSchemaVersion else {
            throw ContentError.unsupportedSchema(file.schemaVersion)
        }
        return ContentLibrary(items: file.items)
    }

    /// Loads the content shipped inside this package.
    public static func bundled() throws -> ContentLibrary {
        guard let url = Bundle.module.url(forResource: "content", withExtension: "json") else {
            throw ContentError.resourceMissing
        }
        return try decode(try Data(contentsOf: url))
    }

    public func item(id: String) -> ContentItem? { byID[id] }

    public func items(for game: GameID) -> [ContentItem] {
        items.filter { $0.gameId == game }
    }

    /// The 30 numbered daily activities, ordered by day.
    public var dailyActivities: [ContentItem] {
        items.filter { $0.gameId == .thirtyDays && $0.dayNumber != nil }
            .sorted { ($0.dayNumber ?? 0) < ($1.dayNumber ?? 0) }
    }

    /// The featured game for a given calendar day rotates deterministically through the games that suit the stage.
    public func featuredGame(on date: Date, stage: RelationshipStage? = nil, calendar: Calendar = .current) -> GameID {
        let day = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        let games = GameCatalog.featuredRotation(for: stage)
        return games[day % games.count]
    }
}
