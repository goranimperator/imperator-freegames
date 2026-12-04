import Foundation
import Combine

@MainActor
final class GameStore: ObservableObject {
    /// Everything on show, free games and giveaways in one list, newest first.
    @Published var items: [FeedItem] = []
    private var platforms: [(Platform, [FreeGame])] = []
    private var giveaways: [Giveaway] = []
    @Published var hasUnread = false
    @Published var lastFetched: Date?
    @Published var newGameIds: Set<String> = []
    @Published var isLoading = false

    /// The merged feed imperator-deals writes. The old goranimperator.com URL
    /// 308-redirects to a page that returns HTML, so the app pointed there saw no
    /// games at all; this is the file itself, with no redirect to depend on.
    private let feedURL = "https://www.imperatordeals.com/data/free_games_giveaways.json"
    private let stateURL: URL
    private var seenIds: [String: [String]] = [:]
    private var isInitialFetch: Bool

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appDir = appSupport.appendingPathComponent("Imperator FreeGames")
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        stateURL = appDir.appendingPathComponent("state.json")
        isInitialFetch = true
        isInitialFetch = !loadState()
    }

    func fetch() async {
        isLoading = true
        defer { isLoading = false }

        guard let url = URL(string: "\(feedURL)?t=\(Int(Date().timeIntervalSince1970))") else { return }

        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let feed = try JSONDecoder().decode(FeedResponse.self, from: data)
            // JSON, but neither section: not the feed. Keep what is on screen and
            // the seen ids as they are, the same as for a failed request.
            guard feed.freeGames != nil || feed.giveaways != nil else { return }

            var found = FeedDiff.apply(feed, to: &seenIds)

            // A section the feed lacks keeps what is on screen.
            if let section = feed.freeGames {
                self.platforms = Platform.allCases.compactMap { platform in
                    guard let games = section.platforms[platform.rawValue], !games.isEmpty else { return nil }
                    return (platform, games)
                }
            }
            if let section = feed.giveaways {
                self.giveaways = section.games
            }
            self.items = FeedItem.merged(platforms: platforms, giveaways: giveaways)
            self.lastFetched = Date()

            // No state file means this is the very first fetch: record what is
            // free and announce none of it. Giveaways seed themselves in FeedDiff.
            if isInitialFetch { found.freeGames = [] }

            if !found.freeGames.isEmpty || !found.giveaways.isEmpty {
                hasUnread = true
                newGameIds.formUnion(found.freeGames.map { FeedItem.free($0.0, $0.1).newKey })
                newGameIds.formUnion(found.giveaways.map { FeedItem.giveaway($0).newKey })
                NotificationManager.shared.showNotifications(freeGames: found.freeGames, giveaways: found.giveaways)
            }

            if isInitialFetch {
                isInitialFetch = false
            }

            saveState()
        } catch {
            // Silently fail, retry next interval
        }
    }

    func markAsRead() {
        hasUnread = false
        newGameIds.removeAll()
    }

    private func loadState() -> Bool {
        guard FileManager.default.fileExists(atPath: stateURL.path) else { return false }
        do {
            let data = try Data(contentsOf: stateURL)
            let state = try JSONDecoder().decode(PersistedState.self, from: data)
            seenIds = state.seen
            return true
        } catch {
            return false
        }
    }

    private func saveState() {
        let state = PersistedState(
            seen: seenIds,
            lastFetched: ISO8601DateFormatter().string(from: Date())
        )
        do {
            let data = try JSONEncoder().encode(state)
            try data.write(to: stateURL, options: .atomic)
        } catch {
            // Silently fail
        }
    }
}
