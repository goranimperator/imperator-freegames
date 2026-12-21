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
        case .free(let platform, let game): return "free:\(platform.rawValue):\(game.id)"
        case .giveaway(let giveaway): return "giveaway:\(giveaway.id)"
        }
    }

    /// The id this row has in `GameStore.newGameIds`. The same as `id`, so a game
    /// that is free on two stores at once is two rows with two identities, and
    /// marking one as read does not clear the other.
    var newKey: String { id }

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

    /// The platforms to show after a fetch, in platform order, with the empty
    /// ones left out. A platform the section does not list at all is unknown,
    /// not empty, so it keeps what it had: an upstream hiccup must not make its
    /// rows flicker out of the panel and back.
    static func platforms(
        from section: FreeGamesSection,
        keeping before: [(Platform, [FreeGame])]
    ) -> [(Platform, [FreeGame])] {
        let previous = Dictionary(uniqueKeysWithValues: before.map { ($0.0, $0.1) })
        return Platform.allCases.compactMap { platform in
            let games = section.platforms[platform.rawValue] ?? previous[platform] ?? []
            return games.isEmpty ? nil : (platform, games)
        }
    }

    /// Both kinds, newest first, so the list reads as one feed. Rows with no
    /// time sort last, and rows with the same time keep the feed's own order.
    static func merged(platforms: [(Platform, [FreeGame])], giveaways: [Giveaway]) -> [FeedItem] {
        let items = platforms.flatMap { platform, games in games.map { FeedItem.free(platform, $0) } }
            + giveaways.map { FeedItem.giveaway($0) }
        // The time of each row is parsed once, here: a comparator that asked for
        // it on every comparison would run a date formatter n log n times.
        struct Keyed {
            let offset: Int
            let time: Date
            let item: FeedItem
        }
        var keyed: [Keyed] = []
        for (offset, item) in items.enumerated() {
            keyed.append(Keyed(offset: offset, time: item.time ?? .distantPast, item: item))
        }
        keyed.sort { (a: Keyed, b: Keyed) -> Bool in
            if a.time != b.time { return a.time > b.time }
            return a.offset < b.offset
        }
        return keyed.map { $0.item }
    }
}

/// The only way a link taken from the feed is opened. The address comes from a
/// network response, so only https is followed: a row with a file: or a custom
/// app scheme never launches anything.
///
/// A click still goes somewhere. An http address is upgraded to https, and
/// anything else falls back to the list page, so the red button never does
/// nothing. A host that serves only http gives the browser's own error page for
/// the upgraded address: that is accepted, since every link the feed has ever
/// carried is https, and the alternative is opening a page that is not the game's.
/// Not narrowed to a list of hosts: ITAD can return a direct store
/// address as well as its own itad.link, and a store missing from a list would
/// be a dead click.
///
/// Nonisolated: a click on a notification reaches it off the main thread.
nonisolated enum StoreLink {
    /// The full list on imperatordeals.com: the Website button, the summary
    /// notification and the fallback for a link that cannot be used.
    static let listPage = URL(string: "https://www.imperatordeals.com/free")!

    /// The address if it is already a usable https link.
    static func url(_ string: String) -> URL? {
        guard let url = URL(string: string),
              url.scheme?.lowercased() == "https",
              url.host(percentEncoded: false) != nil else { return nil }
        return url
    }

    /// Where a click on this address goes.
    static func destination(_ string: String) -> URL {
        if let url = url(string) { return url }
        if var parts = URLComponents(string: string),
           parts.scheme?.lowercased() == "http", parts.host != nil {
            parts.scheme = "https"
            if let upgraded = parts.url { return upgraded }
        }
        return listPage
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
              let host = url.host(percentEncoded: false)?.lowercased(),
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
    // Compiled once. These run for every row on every SwiftUI body evaluation.
    private static let titleTag = try! NSRegularExpression(
        pattern: #"\s*(?:\([^)]*\)\s*)?(?:Key\s*)?Giveaways?\s*$"#, options: [.caseInsensitive])
    private static let storeTag = try! NSRegularExpression(
        pattern: #"\(([^)]*)\)\s*(?:Key\s*)?Giveaways?\s*$"#, options: [.caseInsensitive])
    private static let leadingPC = try! NSRegularExpression(
        pattern: #"^PC,\s*"#, options: [.caseInsensitive])

    /// GamerPower writes "Dwarven Realms (Steam) Key Giveaway" and "Game (Epic
    /// Games) Giveaway". The store and the word Giveaway are feed noise: the row
    /// already says where it is free and which section it sits in.
    var displayTitle: String {
        let stripped = Self.titleTag.stringByReplacingMatches(
            in: title, range: NSRange(location: 0, length: (title as NSString).length), withTemplate: "")
        // A row titled only "(Steam) Key Giveaway" would come out blank.
        return stripped.trimmingCharacters(in: .whitespaces).isEmpty ? title : stripped
    }

    /// The store named in the title's tag, "IndieGala" in "Die Young (IndieGala)
    /// Giveaway". `displayTitle` drops it, and for many giveaways the platform
    /// text ("DRM-Free", "PC") does not name the store, so without this the row
    /// would not say where the key is redeemed.
    var store: String? {
        let text = title as NSString
        guard let match = Self.storeTag.firstMatch(in: title, range: NSRange(location: 0, length: text.length)),
              match.numberOfRanges > 1 else { return nil }
        let tag = text.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)
        return tag.isEmpty ? nil : tag
    }

    /// The grey line: the store first, then the platforms. The store is left out
    /// when the platform text already says it ("Steam" in "PC, Steam") and when
    /// the tag only names a kind of device ("Mobile"), which the platforms say
    /// better.
    var details: [String] {
        let platform = platformText
        guard let store, !["mobile", "pc"].contains(store.lowercased()) else { return [platform] }
        // Whole words, not a substring test: "EA" is inside "Steam" and must not
        // count as already said. "Epic Games" against "Epic Games Store" does.
        let tag = Self.words(store)
        let said = platform.split(separator: ",").contains { part in
            let words = Self.words(String(part))
            return Self.contains(words, tag) || Self.contains(tag, words)
        }
        return said ? [platform] : [store, platform]
    }

    /// Lowercased letters and digits only: "Itch.io" is ["itch", "io"].
    private static func words(_ text: String) -> [String] {
        text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    /// Whether `needle` appears in `haystack` as consecutive whole words.
    private static func contains(_ haystack: [String], _ needle: [String]) -> Bool {
        guard !needle.isEmpty, needle.count <= haystack.count else { return false }
        for start in 0...(haystack.count - needle.count)
        where Array(haystack[start..<start + needle.count]) == needle {
            return true
        }
        return false
    }

    /// The value, or nil when GamerPower gives none ("N/A").
    var worthText: String? {
        guard let worth = worth?.trimmingCharacters(in: .whitespaces), !worth.isEmpty, worth != "N/A" else { return nil }
        return worth
    }

    /// "PC, Steam" reads as "Steam"; "Android, iOS" and a bare "PC" stay as they are.
    var platformText: String {
        let raw = platforms ?? ""
        let text = Self.leadingPC.stringByReplacingMatches(
            in: raw, range: NSRange(location: 0, length: (raw as NSString).length), withTemplate: "")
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
