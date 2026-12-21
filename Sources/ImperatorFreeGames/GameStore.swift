import Foundation
import Combine

@MainActor
final class GameStore: ObservableObject {
    /// Everything on show, free games and giveaways in one list, newest first.
    @Published var items: [FeedItem] = []
    private var platforms: [(Platform, [FreeGame])] = []
    private var giveaways: [Giveaway] = []
    @Published var hasUnread = false
    @Published var newGameIds: Set<String> = []
    @Published var isLoading = false

    /// Set by --open-panel: the screenshot copy fetches and shows the feed, but
    /// posts no notifications and saves no state, so the installed app is untouched.
    static var isEphemeral = false

    /// The merged feed imperator-deals writes. The old goranimperator.com URL
    /// 308-redirects to a page that returns HTML, so the app pointed there saw no
    /// games at all; this is the file itself, with no redirect to depend on.
    private let feedURL = "https://www.imperatordeals.com/data/free_games_giveaways.json"
    private let stateURL: URL
    private var seenIds: [String: [String]] = [:]

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appDir = appSupport.appending(path: "Imperator FreeGames", directoryHint: .checkFileSystem)
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        stateURL = appDir.appending(path: "state.json", directoryHint: .checkFileSystem)
        loadState()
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

            // A fresh install, or a list this state has never seen, seeds silently
            // inside FeedDiff: nothing here needs to know it is the first fetch.
            let found = FeedDiff.apply(feed, to: &seenIds)

            // A section the feed lacks keeps what is on screen, and so does a
            // platform the section does not list: unknown, not empty. FeedDiff
            // leaves that platform's seen ids alone for the same reason.
            if let section = feed.freeGames {
                self.platforms = FeedItem.platforms(from: section, keeping: platforms)
            }
            if let section = feed.giveaways {
                self.giveaways = section.games
            }
            self.items = FeedItem.merged(platforms: platforms, giveaways: giveaways)

            if !found.freeGames.isEmpty || !found.giveaways.isEmpty {
                hasUnread = true
                newGameIds.formUnion(found.freeGames.map { FeedItem.free($0.0, $0.1).newKey })
                newGameIds.formUnion(found.giveaways.map { FeedItem.giveaway($0).newKey })
                if !Self.isEphemeral {
                    NotificationManager.shared.showNotifications(freeGames: found.freeGames, giveaways: found.giveaways)
                }
            }

            if !Self.isEphemeral { saveState() }
        } catch {
            // Silently fail, retry next interval
        }
    }

    func markAsRead() {
        hasUnread = false
        newGameIds.removeAll()
    }

    private func loadState() {
        guard FileManager.default.fileExists(atPath: stateURL.fileSystemPath),
              let data = try? Data(contentsOf: stateURL),
              let state = try? JSONDecoder().decode(PersistedState.self, from: data) else { return }
        seenIds = state.seen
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
