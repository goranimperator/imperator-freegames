import UserNotifications
import AppKit

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Where the batch notification points: the page that lists both kinds.
    private static let listURL = "https://www.imperatordeals.com/free"

    /// One thing to announce, whichever source it came from.
    private struct Item {
        let identifier: String
        let headline: String
        let title: String
        let price: String?
        let body: String?
        let url: String
    }

    /// Up to three new items go out one by one, more than that as one summary,
    /// so a feed that fills up after a long gap does not bury the user.
    func showNotifications(freeGames: [(Platform, FreeGame)], giveaways: [Giveaway]) {
        let items = freeGames.map { platform, game in
            Item(
                identifier: "game-\(game.id)",
                headline: "🎮 Free on \(platform.displayName)",
                title: game.title,
                price: game.regularPrice,
                body: game.description,
                url: game.url
            )
        } + giveaways.map { giveaway in
            Item(
                identifier: "giveaway-\(giveaway.id)",
                headline: "🎮 Free giveaway",
                title: giveaway.displayTitle,
                price: giveaway.worthText,
                body: nil,
                url: giveaway.url
            )
        }
        guard !items.isEmpty else { return }

        if items.count <= 3 {
            for item in items {
                let content = UNMutableNotificationContent()
                content.title = item.headline
                content.subtitle = item.price.map { "\(item.title) (was \($0))" } ?? item.title
                content.body = item.body.flatMap { $0.isEmpty ? nil : $0 } ?? "Free to claim now"
                content.sound = .default
                content.userInfo = ["url": item.url]

                let request = UNNotificationRequest(identifier: item.identifier, content: content, trigger: nil)
                UNUserNotificationCenter.current().add(request)
            }
        } else {
            let content = UNMutableNotificationContent()
            content.title = "🎮 \(items.count) new free games"

            // Platform order, then giveaways: the same order every time.
            var parts = Platform.allCases.compactMap { platform -> String? in
                let count = freeGames.filter { $0.0 == platform }.count
                return count > 0 ? "\(count) on \(platform.displayName)" : nil
            }
            if !giveaways.isEmpty {
                parts.append("\(giveaways.count) \(giveaways.count == 1 ? "giveaway" : "giveaways")")
            }
            content.body = parts.joined(separator: ", ")
            content.sound = .default
            content.userInfo = ["url": Self.listURL]

            let request = UNNotificationRequest(
                identifier: "games-batch-\(Date().timeIntervalSince1970)",
                content: content,
                trigger: nil
            )
            UNUserNotificationCenter.current().add(request)
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let urlString = response.notification.request.content.userInfo["url"] as? String,
           let url = URL(string: urlString) {
            // An update notification carries a URL that came from a network
            // response, so it goes through UpdateChecker's GitHub-only guard.
            // Game notifications open their store pages as before.
            if response.notification.request.identifier.hasPrefix(UpdateChecker.notificationPrefix) {
                UpdateChecker.open(url)
            } else {
                NSWorkspace.shared.open(url)
            }
        }
        completionHandler()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
