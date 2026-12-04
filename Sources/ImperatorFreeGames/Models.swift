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
    let endDate: String?
    let url: String

    private enum CodingKeys: String, CodingKey {
        case id, title, worth, platforms
        case endDate = "end_date"
        case url = "open_giveaway_url"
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

    /// yyyy-MM-dd in the user's own zone, which is what a deadline means to them.
    static let day: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
