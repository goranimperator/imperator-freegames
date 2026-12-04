import SwiftUI
import ServiceManagement

struct PopoverContentView: View {
    @EnvironmentObject var store: GameStore
    @ObservedObject private var updates = UpdateChecker.shared
    let quitAction: () -> Void
    let refreshAction: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider()
            gameListView
            Divider()
            UpdateCheckRow()
                .padding(16)
            if let update = updates.available {
                Divider()
                UpdateRow(release: update)
            }
            Divider()
            footerView
        }
        .frame(width: 360)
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
        if store.platforms.isEmpty && store.giveaways.isEmpty && !store.isLoading {
            emptyStateView
        } else if store.platforms.isEmpty && store.giveaways.isEmpty && store.isLoading {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 200)
        } else {
            ScrollView {
                LazyVStack(spacing: 16) {
                    ForEach(store.platforms, id: \.0) { platform, games in
                        PlatformSectionView(platform: platform, games: games)
                    }
                    if !store.giveaways.isEmpty {
                        GiveawaySectionView(giveaways: store.giveaways)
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
            // 556 puts a full panel at 720 pt: the header, the two update rows,
            // the footer and the dividers add up to 164 pt around the list.
            .frame(maxHeight: 556)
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
                if let url = URL(string: "https://www.imperatordeals.com/free") {
                    NSWorkspace.shared.open(url)
                }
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

/// The last rows of the body, above the footer: the daily check's switch on
/// one row, its last result and Check Now on the next, which runs even with the
/// switch off because it is asked for. The app has no settings window, so this
/// is where they live. Copied from imperator-hot-corners so every Imperator menu
/// bar app shows the same two rows.
struct UpdateCheckRow: View {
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
                    // Single-argument onChange: the two-argument form is macOS
                    // 14 only, and this app still deploys to 13.
                    .onChange(of: checkForUpdates) { on in
                        if on { UpdateChecker.shared.checkIfDue() }
                    }
            }
            .opacity(isHovered ? 1.0 : 0.45)
            .animation(.easeInOut(duration: 0.2), value: isHovered)
            .onHover { isHovered = $0 }

            HStack {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                HoverButton { Task { await UpdateChecker.shared.check() } } label: {
                    Text("Check Now")
                        .font(.caption)
                }
                .disabled(updates.status == .checking)
            }
        }
    }

    /// The last result, with the running version.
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

/// Shown above the footer while a newer release is out. The button opens the
/// release page; installing the update stays manual.
struct UpdateRow: View {
    let release: UpdateChecker.Release

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 16))
                .foregroundStyle(AppColors.brand)
            VStack(alignment: .leading, spacing: 1) {
                Text("Version \(release.version) is out")
                    .font(.system(size: 12, weight: .medium))
                Text("You have \(UpdateChecker.currentVersion)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HoverButton { UpdateChecker.open(release.page) } label: {
                Text("Download")
                    .font(.caption)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

struct PlatformSectionView: View {
    let platform: Platform
    let games: [FreeGame]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: platform.displayName, count: games.count)

            // A thin line between rows, not around them, at half strength so it
            // reads lighter than the panel's own dividers. Zero spacing here, so
            // the rows' own padding is all the air on each side of it.
            VStack(spacing: 0) {
                ForEach(Array(games.enumerated()), id: \.element.id) { index, game in
                    if index > 0 { Divider().opacity(0.5) }
                    GameRowView(game: game)
                }
            }
        }
    }

}

/// Giveaways from GamerPower, after the platform sections. The server has
/// already dropped any that duplicate a free game above, so a title appears once.
struct GiveawaySectionView: View {
    let giveaways: [Giveaway]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Giveaways", count: giveaways.count)

            VStack(spacing: 0) {
                ForEach(Array(giveaways.enumerated()), id: \.element.id) { index, giveaway in
                    if index > 0 { Divider().opacity(0.5) }
                    GiveawayRowView(giveaway: giveaway)
                }
            }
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

struct GameRowView: View {
    @EnvironmentObject var store: GameStore
    let game: FreeGame

    var body: some View {
        FreebieRow(
            title: game.title,
            isNew: store.newGameIds.contains(game.id),
            price: game.regularPrice,
            details: [game.year.map(String.init), game.developer].compactMap { $0 },
            ends: game.endsText,
            description: game.description,
            url: game.url
        )
    }
}

struct GiveawayRowView: View {
    @EnvironmentObject var store: GameStore
    let giveaway: Giveaway

    var body: some View {
        FreebieRow(
            title: giveaway.displayTitle,
            isNew: store.newGameIds.contains(GameStore.newKey(for: giveaway)),
            price: giveaway.worthText,
            details: [giveaway.platformText],
            ends: giveaway.endsText,
            description: nil,
            url: giveaway.url
        )
    }
}

/// One row of either kind: title and NEW pill, then the price it was, the
/// details and the end date, then an optional description.
/// Clicking it opens the store page in the browser.
struct FreebieRow: View {
    let title: String
    let isNew: Bool
    let price: String?
    let details: [String]
    let ends: String?
    let description: String?
    let url: String

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            rowText
            // Centred against the whole row, whatever number of lines the text
            // takes, so it sits at the same height whether a row has an end
            // date and a description or only a price.
            // A plain Button, not HoverButton: no hover effect on the rows, so
            // this stays at full strength instead of dimming to 45% at rest.
            Button(action: open) {
                Text("Claim")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(AppColors.brand)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
    }

    private func open() {
        if let url = URL(string: url) {
            NSWorkspace.shared.open(url)
        }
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
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(AppColors.badgeRed)
                        .clipShape(Capsule())
                }

                Spacer()
            }

            HStack(spacing: 4) {
                if let price {
                    Text("was \(price)")
                        .foregroundStyle(AppColors.badgeRed)
                }
                ForEach(Array(details.enumerated()), id: \.offset) { index, detail in
                    if price != nil || index > 0 {
                        Text("·").foregroundStyle(.quaternary)
                    }
                    Text(detail)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let ends {
                    if price != nil || !details.isEmpty {
                        Text("·").foregroundStyle(.quaternary)
                    }
                    // The lighter red, not AppColors.brand: #A01818 is close to
                    // unreadable on the panel's grey material. fixedSize keeps the
                    // date whole when a long developer name has to give way.
                    Text(ends)
                        .foregroundStyle(AppColors.badgeRed)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .font(.system(size: 9))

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
