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

    private static let platformCap = 50

    /// GamerPower often lists more than 50 games at once. Cap below the size of
    /// the feed and the trimmed ids come back as new on every fetch, so each one
    /// would notify again every 30 minutes. The server keeps 500 for the same reason.
    private static let giveawayCap = 200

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
                var known = Set(seen[platform.rawValue] ?? [])
                for game in section.platforms[platform.rawValue] ?? [] where known.insert(game.id).inserted {
                    result.freeGames.append((platform, game))
                    seen[platform.rawValue, default: []].append(game.id)
                }
                if let ids = seen[platform.rawValue], ids.count > platformCap {
                    seen[platform.rawValue] = Array(ids.suffix(platformCap))
                }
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
            seen[giveawaysKey] = ids.count > giveawayCap ? Array(ids.suffix(giveawayCap)) : ids
        }

        return result
    }
}
