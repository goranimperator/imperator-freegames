import Foundation

/// What a fetch found that the app has not seen yet, and the seen ids to save.
///
/// Pure on purpose: feed and seen state in, new items and updated state out, so
/// it can be checked without a network or a window.
enum FeedDiff {
    /// Giveaway ids live under this key in the saved `seen` dictionary, next to
    /// the platform keys. A state file written before giveaways existed keeps
    /// loading, and its missing key is how a first sight of the section is told
    /// apart from a quiet day.
    static let giveawaysKey = "giveaways"

    /// How many ids to remember per list. Ids that are in the current feed are
    /// never trimmed, whatever the cap says: a feed bigger than the cap would
    /// otherwise lose the ids of rows still on offer, and those would come back
    /// as new and notify again on every fetch. The cap only limits how long the
    /// ids of rows that have ended are kept.
    private static let platformCap = 50
    private static let giveawayCap = 200

    /// `ids` cut down to `cap`, oldest ended first, never touching `live`.
    private static func trimmed(_ ids: [String], cap: Int, keeping live: Set<String>) -> [String] {
        guard ids.count > cap else { return ids }
        let ended = ids.filter { !live.contains($0) }
        let room = max(0, cap - (ids.count - ended.count))
        let keptEnded = Set(ended.suffix(room))
        return ids.filter { live.contains($0) || keptEnded.contains($0) }
    }

    struct Result {
        var freeGames: [(Platform, FreeGame)] = []
        var giveaways: [Giveaway] = []
    }

    /// Records every id in the feed in `seen` and returns the ones it had not
    /// recorded. A section the feed does not have leaves its part of `seen` alone.
    static func apply(_ feed: FeedResponse, to seen: inout [String: [String]]) -> Result {
        var result = Result()

        if let section = feed.freeGames {
            for platform in Platform.allCases {
                // A platform the feed does not list at all is unknown, not empty:
                // leave its part of `seen` alone, the way a missing section is,
                // or an upstream hiccup would record it as a seen list and
                // announce everything on it when it came back.
                guard let games = section.platforms[platform.rawValue] else { continue }
                // The same rule as for giveaways: a platform with no key has never
                // been seen, so what it lists now is recorded and none of it is
                // announced. A key is written for every platform on the first
                // success, empty or not, so a platform with nothing free today
                // (GOG, mostly) is still "seen" and its first game later is news.
                // This also covers a fresh install, and a first fetch where one
                // section was missing: the other section's lists are not what
                // decides whether this one is quiet.
                let hadKey = seen[platform.rawValue] != nil
                var ids = seen[platform.rawValue] ?? []
                var known = Set(ids)
                for game in games where known.insert(game.id).inserted {
                    if hadKey { result.freeGames.append((platform, game)) }
                    ids.append(game.id)
                }
                seen[platform.rawValue] = trimmed(ids, cap: platformCap, keeping: Set(games.map(\.id)))
            }
        }

        if let section = feed.giveaways {
            // No key means this state has never seen the section: record what is
            // there and report none of it as new. Without this, the first fetch
            // after the upgrade would announce every giveaway that is open.
            let hadKey = seen[giveawaysKey] != nil
            var ids = seen[giveawaysKey] ?? []
            var known = Set(ids)
            for giveaway in section.games where known.insert(String(giveaway.id)).inserted {
                if hadKey { result.giveaways.append(giveaway) }
                ids.append(String(giveaway.id))
            }
            // Written even when empty, so the key exists after the first success.
            seen[giveawaysKey] = trimmed(ids, cap: giveawayCap, keeping: Set(section.games.map { String($0.id) }))
        }

        return result
    }
}
