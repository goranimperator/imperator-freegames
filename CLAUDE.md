# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Is

Imperator FreeGames: a native macOS menu bar app (Swift/SwiftUI, SPM) that polls `https://www.imperatordeals.com/data/free_games_giveaways.json` every 30 minutes, shows free games and giveaways in a menu bar panel, sends desktop notifications for new games, and displays a red badge dot on the menu bar icon. Once a day it also checks GitHub for a newer release of itself.

## Build & Run

Everything goes through the `Makefile`. There is no `build.sh` and no Xcode project.

```bash
# Build release binary, bundle into build/, codesign, install to /Applications, launch
make install

# Build and bundle only, then open from build/
make run

# Remove build/ and dist/
make clean
```

Signing uses the self-signed `Imperator Dev` identity (`CODESIGN_IDENTITY ?= Imperator Dev`). Do not switch to ad-hoc for anything that ships: the app registers a login item through `SMAppService`, and ad-hoc mints a new cdhash on every build, which drops that registration on update.

**Never call `swift build` directly for anything you intend to look at or ship.** The Makefile passes `$(PLATFORM_STAMP)`, and without it the binary is stamped `sdk 13.0` and AppKit draws macOS 13 era controls: the Open at Login switch comes out as a narrow track with a round knob instead of the wide capsule with an oval knob. `platforms:` stays at `.v13` because the public release supports macOS 13, so the SDK stamp has to come from the linker:

```bash
otool -l "build/Imperator FreeGames.app/Contents/MacOS/ImperatorFreeGames" | awk '/LC_BUILD_VERSION/,/^$/' | grep -E "minos|sdk"
```

Expect `minos 13.0` and `sdk` equal to the installed SDK (`27.2` when this was written), never equal to `minos`. The manifest is `swift-tools-version:6.4` with `swiftSettings: [.swiftLanguageMode(.v5)]`, so Swift 6 language mode is off; migrating it is a separate job.

There are no tests. No linter. No CI. The verification loop is: build → run → visually confirm in the panel.

## Release

```bash
# Zip only: touches nothing in git, nothing on the remote
make dist VERSION=1.0.0

# Bump Info.plist, commit, tag, push, publish the GitHub release with the zip
make release VERSION=1.0.0
```

Tags are plain semver (`v1.0.0`). `CFBundleShortVersionString` is set by `make release`, never by hand; `CFBundleVersion` comes from `git rev-list --count HEAD`. The About panel reads both keys out of the bundle, so it must never hardcode a version. Requires `gh` and a clean working tree.

**Re-read the whole README before every release, not after.** This is a gate, not a nice-to-have: v1.0.0 needed three corrective passes on an already-published tag, and each one meant deleting the release and re-cutting it. Check at minimum:

- `Resources/AppIcon.png`, the README header, still matches `Resources/AppIcon.icns`. Nothing in the build touches it, so a new icon leaves it stale. Regenerate in the same commit: `iconutil -c iconset Resources/AppIcon.icns -o /tmp/ic.iconset && cp /tmp/ic.iconset/icon_256x256.png Resources/AppIcon.png`. It renders at 256 physical pixels, so do not downscale to 128.
- No stale app name, binary name, or repo slug anywhere: `git ls-files | grep -v AppIcon | xargs grep -ln "<old name>"`.
- The Layout table lists every file in `Sources/ImperatorFreeGames/`.
- The requirements block matches `platforms:` in `Package.swift` (macOS 13) and the arch the binary actually is (arm64).
- Command blocks match the current Makefile targets.

Verify the header against what GitHub serves, not the local file: `curl -sSL https://raw.githubusercontent.com/goranimperator/imperator-freegames/main/Resources/AppIcon.png`.

## Architecture

**Entry point:** `main.swift`: creates NSApplication with `.accessory` policy (no dock icon), instantiates AppDelegate via `MainActor.assumeIsolated`.

**Data flow:**
```
AppDelegate (NSStatusItem + MenuBarPanel + Timer)
  → GameStore (@MainActor ObservableObject, fetches JSON, diffs against seenIds)
    → NotificationManager (singleton, UNUserNotificationCenter)
    → PopoverContentView (SwiftUI, reads GameStore via @EnvironmentObject)
```

**Key design decisions:**
- `GameStore` persists seen game IDs to `~/Library/Application Support/Imperator FreeGames/state.json` capped at 50 per platform and 200 for giveaways. The cap is a total that counts the ids still on offer, so with many live rows fewer ended ones are kept, and it only decides how long ended ids are remembered: an id still in the current feed is never trimmed, because a feed bigger than the cap would otherwise lose ids of live rows, which would come back as new and notify again every 30 minutes (`FeedDiff.trimmed`)
- **The feed is the merged file from `imperator-deals`: ITAD free games plus GamerPower giveaways, already deduped by the server. The app never calls the ITAD or GamerPower APIs, and never dedupes.** ITAD needs an API key that cannot ship in a public binary, and a second dedupe would drift from the server's. A game that shows up twice is a server bug, fix it there. The app does load each row's `image` straight from their image servers, from `assets.isthereanydeal.com` and `www.gamerpower.com` only (`PictureURL`), over https, because the address comes from a network response. That is a real third-party request that shows the user's IP address to those hosts, so the README's network table lists it; do not drop that row without dropping the pictures. Use the final URL: `goranimperator.com/data/free-games.json` 308-redirects to a page that returns HTML, which silently emptied every installed app from the migration until this feed replaced it
- The panel is one list under one heading, **Free games**, with the total count on the right. `FeedItem.merged` puts free games and giveaways together, newest first (`addedAt`, else GamerPower's `published_date` read as UTC), with ties in feed order. There are no per-store headings, so a free game's grey line starts with its store; without that an Epic game would not say it is Epic
- `FeedResponse` decodes each section on its own and `Lossy` drops a malformed row instead of failing the array, so one bad giveaway or a missing section never blanks the panel. A response with neither section is treated as a failed fetch. Giveaway ids live under the `"giveaways"` key of `seen`, next to the platform keys, so old state files still load. A list with no key in `seen` has never been seen, and `FeedDiff` records what it holds without announcing any of it; a key is written for every platform the feed lists, and for giveaways, on the first success, empty or not, so a quiet platform (GOG, mostly) is still "seen" and its first game later is news. A platform the feed does not list at all is unknown, not empty: its part of `seen` is left alone and its rows stay on screen, the way a missing section is. One known one-time cost: a state file written before this build has keys only for platforms that ever had a game, so on the first fetch after the upgrade a platform with no key (GOG, mostly) seeds silently even if something is free there by then. Telling it apart would need a format marker in `seen`, and a cost that happens once is not worth one. The decision is per list, not per fetch, so a first fetch where one section failed to decode cannot make the other section announce everything on the next good one
- `FeedDiff.apply` is pure (feed and seen in, new items and updated seen out) so it can be tested without a network. Keep it free of UI and `UserNotifications`
- A giveaway title drops the store tag (`(IndieGala) Giveaway`), and `Giveaway.store` puts that tag first on the grey line, because for most giveaways the platform text ("DRM-Free", "PC") does not name the store and the list has no headings to say it. It is left out when the platform text already names it as whole words ("Steam" in "PC, Steam", but "EA" is not inside "Steam") or the tag only names a device (`Mobile`). Every tag seen on GamerPower's `type=game` list is a store or a device (IndieGala, itch.io, Epic Games, Mobile, GOG, Steam, Stove, Rift); `type=game` leaves out DLC, betas and loot, so there is no list of tags to ignore beyond `Mobile` and `PC`. `PC, ` is stripped from the platform; a title that would come out empty keeps its original text. End dates are shown as written ("2026-12-04 23:59:00" has no time zone, so it is never parsed)
- Links from the feed are opened only through `StoreLink.destination`, from the row and a notification click: https goes where it says, http is upgraded to https, and anything else (`file:`, a custom scheme, junk) falls back to the list page `StoreLink.listPage`, so a click never launches anything and never does nothing. The update link is stricter, github.com only (`UpdateChecker.open`). There is no host list for store links on purpose: ITAD can return a direct store address as well as `itad.link`, and a store missing from a list would be a dead click
- There is no first-fetch flag. A fresh install has an empty `seen`, so every list is unseen and seeds silently; see the `FeedDiff` bullet above
- `newGameIds` accumulates with `formUnion` and clears on `markAsRead()` when the panel opens
- Badge dot is an NSView subview on the status bar button, not a SwiftUI overlay
- All inline SVGs (sigil, refresh) use `isTemplate = true` for system appearance adaptation. The menu bar glyph and the panel header glyph are `StatusItemIcon.make(size:)`, not an SVG: the frame every Imperator menu bar app shares (WidgetClock's formula, 16x12pt on an 18pt canvas, 1.125pt stroke, 1.7pt outer radius, copied from `imperator-hot-corners`/`imperator-finder-terminal`, verified pixel-identical to theirs) with a plus and two dots inside, the plus as thick as a dot is wide (1.5pt). Do not redraw the frame; change only the marks
- The app bundle is assembled by the `Makefile` (not Xcode): copies binary + Info.plist + AppIcon.icns, then codesigns
- The menu bar panel is `MenuBarPanel`, not `NSPopover`. `NSPopover` exposes no radius, and neither radius it draws is the one macOS uses in the menu bar: 26.25pt from a binary stamped `sdk 27.0`, 9.5pt from one stamped `sdk 14.0`. The target is Control Centre's Wi-Fi panel, measured at 17.50pt. Do not go back to `NSPopover`
- `MenuBarPanel.cornerRadius = 18.25` is measured, not a round number, and must not be "corrected" to 17.5. `NSVisualEffectView` blends its edge and draws about 0.75pt tighter than the radius it is given: at 17.5 this panel drew 16.75, at 18.25 it draws 17.50. Circular, not `.continuous`: the Wi-Fi panel fits a circle at n=2.2. The full derivation is in the doc comments of `MenuBarPanel.swift`; read it there rather than restating it from memory
- No arrow and no open or close animation, on purpose: macOS 27 gives its own menu bar panels neither
- The panel owns its dismissal. The global click monitor and the Escape monitor live in `MenuBarPanel`, replacing what `.transient` used to give. `AppDelegate` keeps none of its own, and must not add any back
- `NSPopover` highlighted the status item for free; a panel does not. `AppDelegate` drives `button.isHighlighted` on show and clears it from `panel.onClose`
- `ScrollView` inside the panel needs both `.scrollContentBackground(.hidden)` and its own `.background(Color.black.opacity(0.15))`. Hiding the scroll background stops an opaque slab covering the material, but it also punches through the root background, so the brandbook tint has to be restated on the scroll view
- **The update check is deliberate, not stray network code. Do not remove it, and do not widen what it sends.** `UpdateChecker.swift` makes one `GET https://api.github.com/repos/goranimperator/imperator-freegames/releases/latest` a day, sending nothing but `Imperator-FreeGames/<version>` as the User-Agent GitHub requires. Together with the free games feed and the game pictures it is the app's only network traffic, and the README's Permissions table promises exactly that list. Ported from `imperator-dockfolders` (the shared guide is `imperator-update-checker.md`), with two changes for this app: `ObservableObject` instead of `@Observable`, which is macOS 14 only, and no notification delegate of its own
- The checker is on by default (`checkForUpdates`, read with `object(forKey:)` so unset means true). Its switch and **Check Now** are `UpdateRows` in `PopoverContentView.swift`, behind the `UpdatesAccordion` (brandbook 7.4): folded by default, no animation, last band above the footer, opens itself once per launch when an update first appears, because the app has no settings window and that is the only place an update shows when notifications are denied. The panel grows downward through `MenuBarPanel.refit()`, which sets one frame with the top edge fixed, and the content keeps its own height (`.fixedSize`) so the list is not squeezed for a frame. Download sits in the status row; Check Now runs even with the switch off. The rows are copied from `imperator-hot-corners` so every Imperator menu bar app shows the same check: label "Check for updates", status "Up to date, version X", switch scaled from its trailing anchor so its drawn edge lines up with Check Now's. The About panel stays at brandbook 10's 300x260 and holds no update controls. An hourly timer checks once 24 hours have passed since the last *successful* check (`lastUpdateCheck`), so failures retry within the hour. Anything but a 200 from GitHub, including the 404 that briefly follows overwriting a release, counts as a failed check
- Versions compare numerically per component (`isNewer`), so `1.0.10` is newer than `1.0.9`. One notification per version (`notifiedUpdateVersion`), with the identifier prefix `update-`
- `NotificationManager` is the only `UNUserNotificationCenterDelegate`. It routes notifications whose identifier starts with `update-` through `UpdateChecker.open`, which opens nothing but `https://github.com`, because that URL came from a network response. Game notifications open their store pages as before. Do not let `UpdateChecker` set itself as the delegate: that silently breaks clicks on game notifications
- Updating stays manual. The app is not notarized, so a downloaded update meets Gatekeeper exactly like the first install: **Done**, then `xattr -dr com.apple.quarantine`. README and release notes say so. Sparkle was rejected for the Imperator apps on 2026-11-07 (third-party library, EdDSA key per app)

## Brandbook

This app follows the **Imperator Apps BrandBook** (separate repo: `imperator-apps-brandbook`). Key rules:

- **AppColors enum**: all colors reference `AppColors.brand`, `.badgeRed`, etc. Never use hardcoded color literals or bare `Color.accentColor`
- **Forced dark mode**: `NSApp.appearance = NSAppearance(named: .darkAqua)` at launch
- **Accent color override**: `UserDefaults.standard.set(0, forKey: "AppleAccentColor")` at launch
- **HoverButton** pattern: opacity 0.45→1.0, `.easeInOut(duration: 0.2)`
- **Toggle spec**: `.switch` style, `.scaleEffect(0.55)`, `.tint(AppColors.brand)`, `.labelsHidden()`. No `.frame`: the switch is 54x24pt on macOS 27, so 0.55 gives 29.7x13.2 and a frame only adds invisible padding
- **No custom hover cursor anywhere**: every element keeps the macOS default arrow, the same as System Settings. Never push `NSCursor.pointingHand` and never add a `.cursor()` helper back
- **Panel**: 400pt wide, 720pt tall with UPDATES folded (the list scrolls at 594pt, and header, the UPDATES header, footer and dividers add 126pt around it), 778pt with it open, `.black.opacity(0.15)` tint over the `.popover` material. Brandbook 5 says 340pt wide; this app is wider on purpose, set to 400 by Goran on 2026-12-08 (it was 360, then 318 for a few hours after the row button went)
- **Rows**: no hover background, a thin divider at half opacity between rows, and the title at 10pt medium with everything else on the row at 9pt. There is no button: the whole row opens the store page (`onTapGesture`), and it carries the `.isButton` trait, the hint "Opens the store page" and `.help` so VoiceOver and the tooltip still say what a click does. The 32pt button and its 10pt gap were removed on 2026-12-08, which is where the panel's 42pt narrower width comes from. Brandbook 23 asks for a row hover background; that is a deliberate deviation here
- **Picture zoom**: `ZoomPreview.swift` is imperator-deals' "zoom on hover" (`AppIcon.jsx`). Pointing at a row's thumbnail shows the picture in a window of its own, 16pt right of the thumbnail and centred on its height, like deals. The width differs: it runs to the right end of the lines between the rows (266pt in a 400pt panel, 16pt short of the panel's edge), at 2.14:1 (124pt tall), where deals shows 460x215 because its list is wider. The window is `.popUpMenu + 1` so it draws over `MenuBarPanel`, because it is taller than the thumbnail and the list would clip it. It stays inside `visibleFrame`, ignores the pointer, fades in over 200ms, and goes on exit, on scroll and in `panel.onClose`. The URL has already been through `PictureURL`, so the hosts stay the two in the README. It is the same file as the thumbnail, so it adds no new request. `ZoomHover` is an `NSViewRepresentable` behind the thumbnail whose `hitTest` returns nil, so the row's tap still works. deals' soft red glow on the image is not ported: it hangs on hovering the title link, and rows here have no hover state. deals' "Zoom image on hover" switch is not ported either, because the app has no settings window
- **No blue anywhere**: all accent colors are brand red (#A01818) or badge red (#D93333)
- **About panel copyright**: `© 1986-\(currentYear)`, computed from `Calendar`, never a hardcoded end year

## Git

- Remote: `git@github.com:goranimperator/imperator-freegames.git` (SSH)
- Commit messages in English; all filenames, comments and file content in English
- Push to `main` directly (no branches/PRs)
