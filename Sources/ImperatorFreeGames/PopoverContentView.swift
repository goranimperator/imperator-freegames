import Observation
import SwiftUI
import ServiceManagement

struct PopoverContentView: View {
    @EnvironmentObject var store: GameStore
    let quitAction: () -> Void
    let layoutChanged: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider()
            gameListView
            Divider()
            UpdatesAccordion(layoutChanged: layoutChanged)
            Divider()
            footerView
        }
        .frame(width: 400)
        // The content keeps its own height and hangs from the top. Without this
        // it is squeezed into the old window while the accordion opens, so the
        // list flashes shorter for one frame before the panel catches up.
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxHeight: .infinity, alignment: .top)
        // The surface itself is MenuBarPanel's NSVisualEffectView on the system
        // `.popover` material, which is what makes this read like every other
        // menu bar popup. Brandbook 6.1's tint goes over it, and nothing here
        // sets a corner radius: the panel masks its own silhouette.
        .background(Color.black.opacity(0.15))
    }

    /// Brand book 9.1: the glyph and the name, nothing else. No refresh button
    /// and no "updated" time: the app fetches every 30 minutes by itself.
    private var headerView: some View {
        HStack(alignment: .center) {
            Image(nsImage: StatusItemIcon.make(size: 16))
                .renderingMode(.template)
                .foregroundStyle(.white)
                // Brand book 9.1: the frame glyph is drawn 1pt inside its 16pt image on each side (measured on a capture);
                // pulled out so it sits 16pt from the panel edge and 8pt from the
                // name as drawn.
                .padding(.horizontal, -1)
            Text("Imperator FreeGames")
                .font(.headline)

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var gameListView: some View {
        if store.items.isEmpty && !store.isLoading {
            emptyStateView
        } else if store.items.isEmpty && store.isLoading {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 200)
        } else {
            ScrollView {
                // One list: free games and giveaways together, under one heading
                // that counts them all. Lazy, so the pictures load as rows come
                // into view. A thin line between rows, not around them, at half
                // strength so it reads lighter than the panel's own dividers.
                // Zero spacing, so the rows' own padding is all the air on each
                // side of it.
                LazyVStack(alignment: .leading, spacing: 0) {
                    // A heading like UPDATES (7.4): 12pt below the divider and 12pt
                    // above the first picture, the row's own gap making up the rest.
                    SectionHeader(title: "Free games", count: store.items.count)
                        .padding(.bottom, 12 - FreebieRow.gap)

                    ForEach(Array(store.items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Divider().opacity(0.5) }
                        FeedRowView(item: item)
                    }
                }
                // Brand book 4.1: every band 16pt at the sides and 12pt above and
                // below. Under the last row, the row's own gap makes up part of it.
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 12 - FreebieRow.gap)
            }
            // An NSScrollView draws its own opaque background, which would paint
            // a flat slab over the panel's material, so hide it. The root's
            // brandbook tint then shows through as it does in every other band:
            // a second tint here drew the list darker (rgb 86 against 99,
            // measured 2026-12-19 on macOS 27).
            .scrollContentBackground(.hidden)
            // 599 puts a full panel at 720 pt with the UPDATES accordion
            // collapsed: the header, the accordion's header, the footer and the
            // dividers add up to 121 pt around the list. Opening the accordion
            // adds its two rows below the list and the panel grows downward
            // with its top edge fixed; the list keeps its height.
            .frame(maxHeight: 599)
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 8) {
            Image(systemName: "gamecontroller")
                .font(.system(size: 32))
                .foregroundStyle(.tertiary)
            Text("No free games right now")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("Check back later!")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 200)
    }

    private var footerView: some View {
        HStack {
            LaunchAtLoginToggle()

            Spacer()

            Button {
                NSWorkspace.shared.open(StoreLink.listPage)
            } label: {
                Text("Website")
                    .font(.caption)
            }
            .buttonStyle(PressedButtonStyle())

            Button { AboutPanel.show() } label: {
                Text("About")
                    .font(.caption)
            }
            .buttonStyle(PressedButtonStyle())

            Button(action: quitAction) {
                Text("Quit")
                    .font(.caption)
            }
            .buttonStyle(PressedButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

/// The update checker's two rows behind an `UPDATES` accordion, collapsed, as the
/// last band of the body above the footer divider (brandbook 7.4 and
/// UPDATE-CHECKER.md). No animation: the panel resizes its window instantly, so an
/// animated disclosure would stand the panel open around an empty gap. It opens
/// itself once per launch when an update first appears, because this is the only
/// place an available update shows when notifications are denied.
struct UpdatesAccordion: View {
    let layoutChanged: () -> Void

    @ObservedObject private var updates = UpdateChecker.shared
    @State private var expanded = false
    @State private var autoExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                expanded.toggle()
            } label: {
                HStack {
                    // Stays .secondary whatever the status. Brandbook 7.4: #A01818
                    // measures 1.04:1 on this material against the 4.5:1 WCAG AA asks
                    // of small text, so red reads worse than the grey it replaces.
                    // The accordion opening itself carries the news.
                    Text("Updates".uppercased())
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.secondary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, expanded ? 0 : 12)
            .accessibilityLabel("Updates")
            .accessibilityValue(expanded ? "expanded" : "collapsed")

            if expanded {
                UpdateRows(available: updates.available)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 12)
            }
        }
        .onChange(of: expanded) { _, _ in remeasure() }
        .onChange(of: updates.status) { _, status in
            if case .available = status, !autoExpanded {
                autoExpanded = true
                expanded = true
            }
            remeasure()
        }
    }

    /// After the state has flipped and rendered, so the panel measures the body it
    /// is about to show rather than the one it is leaving.
    private func remeasure() {
        DispatchQueue.main.async { layoutChanged() }
    }
}

/// The daily check's switch on one row, its last result, Download when there is a
/// newer release, and Check Now on the next. Check Now runs even with the switch
/// off because it is asked for. The app has no settings window, so this is where
/// they live. Installing stays manual: Download opens the release page.
struct UpdateRows: View {
    let available: UpdateChecker.Release?
    @ObservedObject private var updates = UpdateChecker.shared
    @AppStorage(UpdateChecker.enabledKey) private var checkForUpdates = true

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text("Check for updates")
                    .font(.caption)
                    .foregroundStyle(.primary)
                Spacer()
                // Scaling leaves the layout frame at the full 54 pt, so a switch
                // scaled from its centre sits 12 pt inside the row's right edge.
                // Anchored trailing, its drawn edge lines up with Check Now's.
                Toggle("Check for updates", isOn: $checkForUpdates)
                    .toggleStyle(.switch)
                    .scaleEffect(0.55, anchor: .trailing)
                    .tint(AppColors.brand)
                    .labelsHidden()
                    .onChange(of: checkForUpdates) { _, on in
                        if on { UpdateChecker.shared.checkIfDue() }
                    }
            }
            // The switch keeps a 24pt layout height; the row is held to 16 (7.2).
            .frame(height: 16)

            HStack(spacing: 8) {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(available == nil ? Color.secondary : Color.primary)
                    .lineLimit(1)
                Spacer()
                if let available {
                    Button { UpdateChecker.open(available.page) } label: {
                        Text("Download")
                            .font(.caption)
                    }
                    .buttonStyle(PressedButtonStyle())
                }
                Button { Task { await UpdateChecker.shared.check() } } label: {
                    Text("Check Now")
                        .font(.caption)
                }
                .buttonStyle(PressedButtonStyle())
                .disabled(updates.status == .checking)
            }
        }
    }

    /// The last result. A 400 pt row has no room for "you have X" as well.
    private var status: String {
        let current = UpdateChecker.currentVersion
        switch updates.status {
        case .idle: return "Version \(current)"
        case .checking: return "Checking\u{2026}"
        case .upToDate: return "Up to date, version \(current)"
        case .failed: return "Could not reach GitHub"
        case .available(let release): return "Version \(release.version) is available"
        }
    }
}

struct SectionHeader: View {
    let title: String
    let count: Int

    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Text("\(count)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
        }
    }
}

/// One row of the list. A free game says which store it is free on in its grey
/// line, because the list has no per-store headings to say it for it.
struct FeedRowView: View {
    @EnvironmentObject var store: GameStore
    let item: FeedItem

    var body: some View {
        switch item {
        case .free(let platform, let game):
            FreebieRow(
                title: game.title,
                isNew: store.newGameIds.contains(item.newKey),
                price: game.regularPrice,
                details: [platform.displayName, game.year.map(String.init), game.developer].compactMap { $0 },
                ends: game.endsText,
                image: game.image,
                url: game.url
            )
        case .giveaway(let giveaway):
            FreebieRow(
                title: giveaway.displayTitle,
                isNew: store.newGameIds.contains(item.newKey),
                price: giveaway.worthText,
                details: giveaway.details,
                ends: giveaway.endsText,
                image: giveaway.image,
                url: giveaway.url
            )
        }
    }
}

/// One row of either kind: the game's picture, then a column of text. The text
/// is the title with a NEW pill, a red line with the price it was and the end
/// date, and a grey line with the store and details. The feed's description is
/// not shown on the row; the notification still carries it as its body.
/// Clicking anywhere on the row opens the store page; there is no button.
struct FreebieRow: View {
    let title: String
    let isNew: Bool
    let price: String?
    let details: [String]
    let ends: String?
    let image: String?
    let url: String

    /// The type on a row, all of it on the brand book's scale (3.2): the title at
    /// 13pt like the names on every row (Imperator CRT Overlay's presets), the red
    /// and grey lines at 10pt, the size of `.caption`, the book's small text in rows.
    private static let titleSize: CGFloat = 13
    private static let lineSize: CGFloat = 10
    private static let lineSpacing: CGFloat = 3

    /// The space between a row's picture and the line above or below it: the 8pt
    /// the brand book keeps between the parts of a row (7.5). Padding inside the
    /// row, so a click in the gap still opens the store page.
    static let gap: CGFloat = 8

    /// The text column with all three lines, as SwiftUI lays them out. SwiftUI
    /// rounds a line's ascent and its descent up to whole points separately, so
    /// 13pt is 13 + 3 and 10pt is 10 + 3: 16 + 13 + 13 with the two 3pt gaps,
    /// 48pt (measured with NSHostingView.fittingSize on 2026-12-19, macOS 27;
    /// rounding the sum instead gives 46 and leaves the picture short). The
    /// picture takes this height on every row, so a row that lacks a line keeps
    /// the same picture and its text sits centred beside it.
    static let pictureHeight: CGFloat = {
        func line(_ size: CGFloat) -> CGFloat {
            let font = NSFont.systemFont(ofSize: size)
            return ceil(font.ascender) + ceil(-font.descender) + ceil(font.leading)
        }
        return line(titleSize) + 2 * line(lineSize) + 2 * lineSpacing
    }()

    /// ITAD and GamerPower both serve 460 x 215 banners, so this width shows the
    /// whole picture at the height above.
    static let pictureWidth: CGFloat = (pictureHeight * 460 / 215).rounded()

    var body: some View {
        // 8pt between the picture and the text, as between every part of a row
        // (brand book 7.5). Centred, so the text sits on the picture's middle.
        HStack(alignment: .center, spacing: 8) {
            artwork
            rowText
        }
        .padding(.vertical, Self.gap)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        // No button on the row, so the row is the control. Without these a
        // screen reader reads text and offers nothing to press.
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the store page")
        // No `.help`: a tooltip on every row came up all the time and covered the
        // list (Goran, 2026-12-20). VoiceOver keeps the hint above.
    }

    /// The game's own banner, as the feed gives it: as tall as the three text
    /// lines beside it, rounded at 6 pt, wide enough to show the whole banner.
    /// The grey block holds the slot while it loads, and when a row has no usable
    /// image, so the text never shifts sideways.
    private var artwork: some View {
        // Only the two hosts the README names: see PictureURL.
        AsyncImage(url: PictureURL.make(image)) { phase in
            if let loaded = phase.image {
                loaded
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                AppColors.picturePlaceholder
            }
        }
        .frame(width: Self.pictureWidth, height: Self.pictureHeight)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        // The pointer on the thumbnail shows it larger beside it (ZoomPreview).
        // Behind the picture and never takes a click. A row with no usable
        // picture has nothing bigger to show, so it gets no zoom.
        .background(ZoomHover(url: PictureURL.make(image)))
    }

    private func open() {
        NSWorkspace.shared.open(StoreLink.destination(url))
    }

    private var rowText: some View {
        VStack(alignment: .leading, spacing: Self.lineSpacing) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: Self.titleSize))
                    .lineLimit(1)

                if isNew {
                    Text("NEW")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppColors.onBrand)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(AppColors.badgeRed)
                        .clipShape(Capsule())
                }

                Spacer()
            }

            // The red line: what it was worth and, when there is a deadline, the
            // end date next to it. With no price the date is the first red text
            // and stands alone. The lighter red, not AppColors.brand: #A01818 is
            // close to unreadable on the panel's grey material.
            if price != nil || ends != nil {
                HStack(spacing: 4) {
                    if let price {
                        Text("was \(price)")
                            .foregroundStyle(AppColors.badgeRed)
                    }
                    if let ends {
                        if price != nil {
                            // Grey on both lines, the colour of the grey line's text.
                            Text("·").foregroundStyle(.secondary)
                        }
                        Text(ends)
                            .foregroundStyle(AppColors.badgeRed)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .font(.system(size: Self.lineSize))
            }

            // The grey line: where it is free, and for free games the year and
            // the developer. On a line of its own, so a long name can only
            // truncate itself.
            if !details.isEmpty {
                HStack(spacing: 4) {
                    ForEach(Array(details.enumerated()), id: \.offset) { index, detail in
                        if index > 0 {
                            // Grey on both lines, the colour of this line's text.
                            Text("·").foregroundStyle(.secondary)
                        }
                        Text(detail)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .font(.system(size: Self.lineSize))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Brandbook 7.2: the login item behind the Open at Login switch, one shared value.
@MainActor
@Observable
final class LaunchAtLogin {
    static let shared = LaunchAtLogin()

    private(set) var isEnabled = SMAppService.mainApp.status == .enabled
    @ObservationIgnored private var observer: NSObjectProtocol?
    /// Each read takes a ticket, and only the newest may write: a read started before a
    /// click could otherwise land after it and turn the switch back.
    @ObservationIgnored private var generation = 0

    /// One observer for the whole app: each switch used to refresh on every activation.
    private init() {
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    /// Asks the login items service off the main thread; the answer lands on main.
    func refresh() {
        generation += 1
        let ticket = generation
        Task {
            let enabled = await Self.readStatus()
            guard ticket == generation, isEnabled != enabled else { return }
            isEnabled = enabled
        }
    }

    @concurrent
    nonisolated private static func readStatus() async -> Bool {
        return SMAppService.mainApp.status == .enabled
    }

    /// The click, and the only path that writes.
    func set(_ enabled: Bool) {
        isEnabled = enabled   // the switch follows the click at once
        let service = SMAppService.mainApp
        do {
            if enabled { try service.register() } else { try service.unregister() }
        } catch {}
        // A login item switched off in System Settings needs the user's approval there.
        if enabled, service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        refresh()   // what macOS did, not what was asked
    }
}

struct LaunchAtLoginToggle: View {
    private let login = LaunchAtLogin.shared

    var body: some View {
        let isOn = login.isEnabled
        // Brand book 7.2: 8pt from the label to the drawn switch, scaled from the
        // label's side.
        HStack(spacing: 8) {
            Text("Open at Login")
                .font(.caption)
                .lineLimit(1)
                .fixedSize()
            // A binding with an action, never onChange: the click is the only write.
            Toggle("Open at Login", isOn: Binding(get: { isOn }, set: { login.set($0) }))
                .toggleStyle(.switch)
                .scaleEffect(0.55, anchor: .leading)
                .tint(AppColors.brand)
                .labelsHidden()
        }
        .foregroundStyle(.primary)
        // The switch keeps a 24pt layout height; the row is held to 16 (7.2).
        .frame(height: 16)
        // Login Items can change in System Settings: read macOS again whenever it shows.
        .onAppear { login.refresh() }
    }
}

/// Brand book 7.1: full opacity at rest, 0.7 only while pressed. No hover state
/// anywhere: no tint, no dimming, no animation.
struct PressedButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1.0) : 0.4)
    }
}
