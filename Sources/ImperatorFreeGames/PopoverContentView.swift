import SwiftUI
import ServiceManagement

struct PopoverContentView: View {
    @EnvironmentObject var store: GameStore
    let quitAction: () -> Void
    let refreshAction: () -> Void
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
        .frame(width: 360)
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

    private var headerView: some View {
        HStack(alignment: .center) {
            if let nsImage = SigilIcon.gamepadImage(size: 16) {
                Image(nsImage: nsImage)
            }
            Text("Imperator FreeGames")
                .font(.headline)

            Spacer()

            if let date = store.lastFetched {
                Text(date, style: .relative)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            RefreshButton(action: refreshAction, isLoading: store.isLoading)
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
                    SectionHeader(title: "Free games", count: store.items.count)
                        .padding(.bottom, 8)

                    ForEach(Array(store.items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Divider().opacity(0.5) }
                        FeedRowView(item: item)
                    }
                }
                .padding(16)
            }
            // Two things at once. An NSScrollView draws its own opaque
            // background, which would paint a flat slab over the panel's
            // material, so hide it. Hiding it then punches through the root
            // background as well, and the list samples the raw material at
            // rgb(95) while the header and footer sit at rgb(81), so the
            // brandbook tint has to be restated here rather than inherited.
            .scrollContentBackground(.hidden)
            .background(Color.black.opacity(0.15))
            // 594 puts a full panel at 720 pt with the UPDATES accordion
            // collapsed: the header, the accordion's header, the footer and the
            // dividers add up to 126 pt around the list. Opening the accordion
            // adds its two rows below the list and the panel grows downward
            // with its top edge fixed; the list keeps its height.
            .frame(maxHeight: 594)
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
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 200)
    }

    private var footerView: some View {
        HStack(spacing: 14) {
            LaunchAtLoginToggle()

            Spacer()

            HoverButton {
                NSWorkspace.shared.open(StoreLink.listPage)
            } label: {
                Text("Website")
                    .font(.caption)
            }

            HoverButton { AboutPanel.show() } label: {
                Text("About")
                    .font(.caption)
            }

            HoverButton(action: quitAction) {
                Text("Quit")
                    .font(.caption)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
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
            .padding(.top, 12.5)
            .padding(.bottom, expanded ? 0 : 12.5)
            .accessibilityLabel("Updates")
            .accessibilityValue(expanded ? "expanded" : "collapsed")

            if expanded {
                UpdateRows(available: updates.available)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 13)
            }
        }
        // Single-argument onChange: the two-argument form is macOS 14 only, and
        // this app still deploys to 13.
        .onChange(of: expanded) { _ in remeasure() }
        .onChange(of: updates.status) { status in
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
    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Check for updates")
                    .font(.caption)
                    .foregroundStyle(.primary)
                Spacer()
                // Scaling leaves the layout frame at the full 54 pt, so a switch
                // scaled from its centre sits 12 pt inside the row's right edge.
                // Anchored trailing, its drawn edge lines up with Check Now's.
                Toggle("", isOn: $checkForUpdates)
                    .toggleStyle(.switch)
                    .scaleEffect(0.55, anchor: .trailing)
                    .tint(AppColors.brand)
                    .labelsHidden()
                    .onChange(of: checkForUpdates) { on in
                        if on { UpdateChecker.shared.checkIfDue() }
                    }
            }
            .opacity(isHovered ? 1.0 : 0.45)
            .animation(.easeInOut(duration: 0.2), value: isHovered)
            .onHover { isHovered = $0 }

            HStack(spacing: 8) {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(available == nil ? Color.secondary : AppColors.brand)
                    .lineLimit(1)
                Spacer()
                if let available {
                    HoverButton { UpdateChecker.open(available.page) } label: {
                        Text("Download")
                            .font(.caption)
                    }
                }
                HoverButton { Task { await UpdateChecker.shared.check() } } label: {
                    Text("Check Now")
                        .font(.caption)
                }
                .disabled(updates.status == .checking)
            }
        }
    }

    /// The last result. A 360 pt row has no room for "you have X" as well.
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
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Text("\(count)")
                .font(.system(size: 10, weight: .semibold))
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
                description: game.description,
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
                description: nil,
                image: giveaway.image,
                url: giveaway.url
            )
        }
    }
}

/// One row of either kind: the game's picture, then a column of text, then the
/// button that opens the store page. The text is the title with a NEW pill, a
/// red line with the price it was and the end date, a grey line with the store
/// and details, and an optional description. Clicking anywhere on the row opens
/// the store page too.
struct FreebieRow: View {
    let title: String
    let isNew: Bool
    let price: String?
    let details: [String]
    let ends: String?
    let description: String?
    let image: String?
    let url: String

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            artwork
            rowText
            // Centred against the whole row, whatever number of lines the text
            // takes, so it sits at the same height whether a row has an end
            // date and a description or only a price.
            // A plain Button, not HoverButton: no hover effect on the rows, so
            // this stays at full strength instead of dimming to 45% at rest.
            // Icon only, so the tooltip and the VoiceOver label say what it does,
            // in the same words. If the inline SVG ever fails to decode, a system
            // symbol stands in: an empty label would leave the row with no button
            // at all.
            Button(action: open) {
                (SigilIcon.externalLinkImage(size: 12).map(Image.init(nsImage:))
                    ?? Image(systemName: "arrow.up.right.square"))
                    .foregroundStyle(AppColors.onBrand)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(AppColors.brand)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .help("Open the store page")
            .accessibilityLabel("Open the store page")
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
    }

    /// The game's own banner, as the feed gives it: three text lines tall, the
    /// same corner radius as the button. ITAD and GamerPower both serve 2.14:1,
    /// so 86x40 shows it whole. The grey block holds the slot while it loads,
    /// and when a row has no usable image, so the text never shifts sideways.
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
        .frame(width: 86, height: 40)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func open() {
        NSWorkspace.shared.open(StoreLink.destination(url))
    }

    private var rowText: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)

                if isNew {
                    Text("NEW")
                        .font(.system(size: 9, weight: .bold))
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
                            Text("·").foregroundStyle(.quaternary)
                        }
                        Text(ends)
                            .foregroundStyle(AppColors.badgeRed)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .font(.system(size: 9))
            }

            // The grey line: where it is free, and for free games the year and
            // the developer. On a line of its own, so a long name can only
            // truncate itself.
            if !details.isEmpty {
                HStack(spacing: 4) {
                    ForEach(Array(details.enumerated()), id: \.offset) { index, detail in
                        if index > 0 {
                            Text("·").foregroundStyle(.quaternary)
                        }
                        Text(detail)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .font(.system(size: 9))
            }

            if let description, !description.isEmpty {
                Text(description)
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct LaunchAtLoginToggle: View {
    @State private var isEnabled = SMAppService.mainApp.status == .enabled
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            Text("Open at Login")
                .font(.caption)
                .lineLimit(1)
                .fixedSize()
            Toggle("", isOn: $isEnabled)
                .toggleStyle(.switch)
                .scaleEffect(0.55)
                .tint(AppColors.brand)
                .labelsHidden()
        }
        .foregroundStyle(.primary)
        .opacity(isHovered ? 1.0 : 0.45)
        .animation(.easeInOut(duration: 0.2), value: isHovered)
        .onHover { isHovered = $0 }
        // Single-argument onChange: the two-argument form the brandbook shows is
        // macOS 14 only, and this app still deploys to 13.
        .onChange(of: isEnabled) { newValue in
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                isEnabled = SMAppService.mainApp.status == .enabled
            }
        }
    }
}

struct HoverButton<Label: View>: View {
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            label()
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .opacity(isHovered ? 1.0 : 0.45)
        .animation(.easeInOut(duration: 0.2), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

struct RefreshButton: View {
    let action: () -> Void
    let isLoading: Bool
    @State private var isHovered = false
    @State private var rotation: Double = 0

    var body: some View {
        Button {
            action()
            withAnimation(.interpolatingSpring(stiffness: 60, damping: 8)) {
                rotation += 360
            }
        } label: {
            if let nsImage = SigilIcon.refreshImage(size: 14) {
                Image(nsImage: nsImage)
                    .rotationEffect(.degrees(rotation))
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .opacity(isHovered ? 1.0 : 0.45)
        .animation(.easeInOut(duration: 0.2), value: isHovered)
        .onHover { isHovered = $0 }
        .disabled(isLoading)
    }
}
