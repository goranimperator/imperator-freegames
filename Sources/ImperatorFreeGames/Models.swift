import Foundation

/// The merged feed imperator-deals writes every hour: free games from
/// IsThereAnyDeal and giveaways from GamerPower in one file, already deduped.
///
/// This app only reads it. It never calls ITAD or GamerPower itself: ITAD needs
/// an API key that cannot ship in a public binary, and a second dedupe here
/// would drift from the server's. A game that shows up twice is a server bug.
///
/// Each section is optional and decoded on its own, so a feed that lacks one of
/// them, or has one malformed row, still shows everything else.
struct FeedResponse: Decodable {
    let freeGames: FreeGamesSection?
    let giveaways: GiveawaysSection?

    private enum CodingKeys: String, CodingKey { case freeGames, giveaways }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        freeGames = try? container.decode(FreeGamesSection.self, forKey: .freeGames)
        giveaways = try? container.decode(GiveawaysSection.self, forKey: .giveaways)
    }
}

struct FreeGamesSection: Decodable {
    let platforms: [String: [FreeGame]]

    private enum CodingKeys: String, CodingKey { case platforms }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        platforms = try container.decode([String: Lossy<FreeGame>].self, forKey: .platforms).mapValues(\.items)
    }
}

struct GiveawaysSection: Decodable {
    let games: [Giveaway]

    private enum CodingKeys: String, CodingKey { case games }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        games = try container.decode(Lossy<Giveaway>.self, forKey: .games).items
    }
}

/// An array that drops the rows it cannot decode instead of failing as a whole.
struct Lossy<Element: Decodable>: Decodable {
    let items: [Element]

    /// Decoding this always succeeds, which is what moves the container past a
    /// row that failed: a throwing decode leaves the index where it was.
    private struct Skip: Decodable { init(from decoder: Decoder) throws {} }

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var items: [Element] = []
        while !container.isAtEnd {
            if let item = try? container.decode(Element.self) {
                items.append(item)
            } else {
                _ = try? container.decode(Skip.self)
            }
        }
        self.items = items
    }
}

/// A game that is permanently or temporarily 100% off, from IsThereAnyDeal.
struct FreeGame: Decodable, Identifiable {
    let id: String
    let title: String
    let description: String?
    let year: Int?
    let developer: String?
    let url: String
    let regularPrice: String?
    let image: String?
    let endsAt: String?
    let addedAt: String?
}

/// A giveaway from GamerPower. Only the fields the panel shows are decoded, and
/// only the ones a row cannot do without are required.
struct Giveaway: Decodable, Identifiable {
    let id: Int
    let title: String
    let worth: String?
    let platforms: String?
    let image: String?
    let endDate: String?
    let publishedDate: String?
    let addedAt: String?
    let url: String

    private enum CodingKeys: String, CodingKey {
        case id, title, worth, platforms, image, addedAt
        case endDate = "end_date"
        case publishedDate = "published_date"
        case url = "open_giveaway_url"
    }
}

/// One row of the single list: a free game together with the store it is free
/// on, or a giveaway. The list has no section headings, so a row has to say
/// where it is free by itself.
enum FeedItem: Identifiable {
    case free(Platform, FreeGame)
    case giveaway(Giveaway)

    var id: String {
        switch self {
        case .free(_, let game): return "free:\(game.id)"
        case .giveaway(let giveaway): return "giveaway:\(giveaway.id)"
        }
    }

    /// The id this row has in `GameStore.newGameIds`. A giveaway is prefixed so it
    /// can never be read as the id of a free game.
    var newKey: String {
        switch self {
        case .free(_, let game): return game.id
        case .giveaway(let giveaway): return "giveaway:\(giveaway.id)"
        }
    }

    /// When it first showed up in the feed: `addedAt` where the server stamped
    /// one, else GamerPower's own publish time.
    var time: Date? {
        switch self {
        case .free(_, let game):
            return DateText.instant(game.addedAt)
        case .giveaway(let giveaway):
            return DateText.instant(giveaway.addedAt) ?? DateText.published(giveaway.publishedDate)
        }
    }

    /// Both kinds, newest first, so the list reads as one feed. Rows with no
    /// time sort last, and rows with the same time keep the feed's own order.
    static func merged(platforms: [(Platform, [FreeGame])], giveaways: [Giveaway]) -> [FeedItem] {
        let items = platforms.flatMap { platform, games in games.map { FeedItem.free(platform, $0) } }
            + giveaways.map { FeedItem.giveaway($0) }
        return items.enumerated()
            .sorted { lhs, rhs in
                let (a, b) = (lhs.element.time ?? .distantPast, rhs.element.time ?? .distantPast)
                return a == b ? lhs.offset < rhs.offset : a > b
            }
            .map(\.element)
    }
}

/// A picture is only ever loaded from the two hosts the README names. The address
/// comes from a network response, so anything else shows the grey block instead:
/// a bad or hijacked feed entry must not make every installed app contact a host
/// nobody agreed to.
enum PictureURL {
    static let allowedHosts: Set<String> = ["assets.isthereanydeal.com", "www.gamerpower.com"]

    static func make(_ string: String?) -> URL? {
        guard let string, let url = URL(string: string),
              url.scheme == "https",
              let host = url.host?.lowercased(),
              allowedHosts.contains(host) else { return nil }
        return url
    }
}

enum Platform: String, CaseIterable {
    case steam, epic, gog

    var displayName: String {
        switch self {
        case .steam: return "Steam"
        case .epic: return "Epic Games"
        case .gog: return "GOG"
        }
    }

}

struct PersistedState: Codable {
    var seen: [String: [String]]
    var lastFetched: String?
}

// MARK: - What a row shows

extension FreeGame {
    /// "Ends 2026-12-10" for the weekly Epic games and other limited deals, nil
    /// for a permanent freebie.
    var endsText: String? {
        guard let endsAt, let date = DateText.iso.date(from: endsAt) else { return nil }
        return "Ends \(DateText.day.string(from: date))"
    }
}

extension Giveaway {
    /// GamerPower writes "Dwarven Realms (Steam) Key Giveaway" and "Game (Epic
    /// Games) Giveaway". The store and the word Giveaway are feed noise: the row
    /// already says where it is free and which section it sits in.
    var displayTitle: String {
        title.replacingOccurrences(
            of: #"\s*(?:\([^)]*\)\s*)?(?:Key\s*)?Giveaways?\s*$"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
    }

    /// The value, or nil when GamerPower gives none ("N/A").
    var worthText: String? {
        guard let worth = worth?.trimmingCharacters(in: .whitespaces), !worth.isEmpty, worth != "N/A" else { return nil }
        return worth
    }

    /// "PC, Steam" reads as "Steam"; "Android, iOS" and a bare "PC" stay as they are.
    var platformText: String {
        let text = (platforms ?? "").replacingOccurrences(
            of: #"^PC,\s*"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        return text.isEmpty ? "PC" : text
    }

    /// GamerPower writes "2026-12-04 23:59:00" with no time zone, or "N/A" for an
    /// open-ended offer. Only the day is shown, so it is taken from the text as
    /// written: parsing it would mean guessing a zone and could move the day.
    var endsText: String? {
        guard let endDate, endDate.range(of: #"^\d{4}-\d{2}-\d{2}"#, options: .regularExpression) != nil else { return nil }
        return "Ends \(endDate.prefix(10))"
    }
}

private enum DateText {
    static let iso = ISO8601DateFormatter()

    /// The server stamps `addedAt` with fractional seconds ("...T17:00:05.077Z").
    private static let isoFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    static func instant(_ string: String?) -> Date? {
        guard let string else { return nil }
        return isoFractional.date(from: string) ?? iso.date(from: string)
    }

    /// GamerPower's "2026-12-03 13:09:24" has no zone. It is read as UTC, which
    /// is what the server's own clock stamps next to it ("addedAt" at 19:00 for a
    /// row published at 13:09). Only used to order rows, never shown.
    static func published(_ string: String?) -> Date? {
        guard let string else { return nil }
        return publishedFormatter.date(from: string)
    }

    private static let publishedFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    /// yyyy-MM-dd in the user's own zone, which is what a deadline means to them.
    static let day: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
