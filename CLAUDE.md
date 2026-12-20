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

**Never call `swift build` directly for anything you intend to look at or ship.** The Makefile passes `$(PLATFORM_STAMP)`. Without it SwiftPM stamps the binary with the minimum from `platforms:` (`sdk 27.3`) instead of the installed SDK, and AppKit draws the controls of the release that stamp names (brandbook, Toolchain and SDK). So the SDK stamp has to come from the linker:

```bash
otool -l "build/Imperator FreeGames.app/Contents/MacOS/ImperatorFreeGames" | awk '/LC_BUILD_VERSION/,/^$/' | grep -E "minos|sdk"
```

Expect `minos 27.3` and `sdk` equal to the installed SDK (`27.3` when this was written); once Xcode moves past 27.3, never equal to `minos`. The manifest is `swift-tools-version:6.4` in Swift 6 language mode, with the Xcode 27 template settings: `.swiftLanguageMode(.v6)`, `.defaultIsolation(MainActor.self)` and the upcoming features `NonisolatedNonsendingByDefault`, `InferIsolatedConformances` and `MemberImportVisibility`. Everything is main actor unless it says `nonisolated`, and what runs off the main thread must say so: `NotificationManager`'s two delegate methods, which the system calls on a queue of its own, with what they call (`StoreLink`, `UpdateChecker.open`, `UpdateChecker.notificationPrefix`), and `StatusItemIcon`, whose drawing handler AppKit may run on any thread. `LaunchAtLogin.readStatus` is `@concurrent` and reads the login item off the main thread. A main actor method called off the main thread stops the app at runtime with no compiler warning.

There are no tests. No linter. No CI. The verification loop is: build → run → visually confirm in the panel.

## Release

```bash
# Zip only: touches nothing in git, nothing on the remote
make dist VERSION=1.0.0

# Bump Info.plist, commit, tag, push, publish the GitHub release with the zip
make release VERSION=1.0.0
```

Tags are `v` plus the version (`v1.0.0`, or `v1.0.0.1` for a small fix). `check-version` and `release` come from `imperator.mk`, the release part every Imperator app shares, copied from the brandbook (`docs/drafts/templates/imperator.mk` in `imperator-apps-brandbook`); change it there, not here. It refuses a dirty tree, a branch other than `main`, a version that is not `x.y.z` or `x.y.z.w` or not newer than the last tag, a signed-out `gh`, and a tag or release that already exists. `CFBundleShortVersionString` is set by `make release`, never by hand; `CFBundleVersion` comes from `git rev-list --count HEAD`, plus one for the release commit. The About panel reads both keys out of the bundle, so it must never hardcode a version. `make readme-screenshot` retakes `Resources/screenshot.png` from the real panel (`--open-panel`, which saves nothing and posts no notifications).

**Re-read the whole README before every release, not after.** This is a gate, not a nice-to-have: v1.0.0 needed three corrective passes on an already-published tag, and each one meant deleting the release and re-cutting it. Check at minimum:

- `Resources/AppIcon.png`, the README header, still matches `Resources/AppIcon.icns`. Nothing in the build touches it, so a new icon leaves it stale. Regenerate in the same commit: `iconutil -c iconset Resources/AppIcon.icns -o /tmp/ic.iconset && cp /tmp/ic.iconset/icon_256x256.png Resources/AppIcon.png`. It renders at 256 physical pixels, so do not downscale to 128.
- No stale app name, binary name, or repo slug anywhere: `git ls-files | grep -v AppIcon | xargs grep -ln "<old name>"`.
- The Layout table lists every file in `Sources/ImperatorFreeGames/`.
- The requirements block matches `platforms:` in `Package.swift` (macOS 27.3) and the arch the binary actually is (arm64).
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
- The panel header glyph is drawn 1pt inside its 16pt image on each side and pulled out by `.padding(.horizontal, -1)`, so it sits 16pt from the panel edge and 8pt from the name as drawn (brandbook 9.1)
- The menu bar glyph and the panel header glyph are `StatusItemIcon.make(size:)`: the frame every Imperator menu bar app shares (WidgetClock's formula, 16x12pt on an 18pt canvas, 1.125pt stroke, 1.7pt outer radius, copied from `imperator-hot-corners`/`imperator-finder-terminal`, verified pixel-identical to theirs) with a plus and two dots inside, the plus as thick as a dot is wide (1.5pt). Do not redraw the frame; change only the marks
- The app bundle is assembled by the `Makefile` (not Xcode): copies binary + Info.plist + AppIcon.icns, then codesigns
- The menu bar panel is `MenuBarPanel`, not `NSPopover`. `NSPopover` exposes no radius, and neither radius it draws is the one macOS uses in the menu bar: 26.25pt from a binary stamped `sdk 27.0`, 9.5pt from one stamped `sdk 14.0`. The target is the corner macOS 27.3 draws on its own menu bar panels: continuous, 16.75pt, measured off Control Centre's Sound panel on its alpha silhouette. Do not go back to `NSPopover`
- `MenuBarPanel.cornerRadius = 16.75` with `cornerCurve = .continuous` is measured, not a round number: test panels with continuous corners match the macOS 27.3 Sound panel within 0.24px rms at 16.75, and this app's own panel, captured with `screencapture -x -o -l`, matches it the same (0.23 and 0.24px). The effect view draws exactly the radius it is given, so nothing is added. It was 18.25 circular until 2026-12-19, fitted on macOS 27.0's Wi-Fi panel; re-measure on each macOS release rather than trusting either number
- No arrow and no open or close animation, on purpose: macOS 27 gives its own menu bar panels neither, so the panel sets `animationBehavior = .none`
- The panel owns its dismissal: a global and a local click monitor, an Escape monitor and a `didResignActiveNotification` observer, all in `MenuBarPanel`, replacing what `.transient` used to give. `AppDelegate` keeps none of its own, and must not add any back. `hidesOnDeactivate` is false and the observer closes the panel when the app goes to the back (Cmd-Tab, another app in front): a panel AppKit hid kept its monitors, and every click in every other app woke it. The observer skips the close while the mouse button is down on the status item, because that click resigns the app before the item's toggle runs, and the local monitor leaves any click in a menu bar to the toggle (brandbook 6.1)
- `NSPopover` highlighted the status item for free; a panel does not. `AppDelegate` drives `button.isHighlighted` on show and clears it from `panel.onClose`
- `ScrollView` inside the panel needs `.scrollContentBackground(.hidden)`, or it paints an opaque slab over the material. It gets no tint of its own: the root's brandbook tint shows through it as through every other band, and the second tint it used to carry drew the list darker (rgb 86 against 99, measured 2026-12-19 on macOS 27)
- **The update check is deliberate, not stray network code. Do not remove it, and do not widen what it sends.** `UpdateChecker.swift` makes one `GET https://api.github.com/repos/goranimperator/imperator-freegames/releases/latest` a day, sending nothing but `Imperator-FreeGames/<version>` as the User-Agent GitHub requires. Together with the free games feed and the game pictures it is the app's only network traffic, and the README's Permissions table promises exactly that list. Ported from `imperator-dockfolders` (the shared guide is `imperator-update-checker.md`), with two changes for this app: `ObservableObject` instead of `@Observable`, and no notification delegate of its own
- The checker is on by default (`checkForUpdates`, read with `object(forKey:)` so unset means true). Its switch and **Check Now** are `UpdateRows` in `PopoverContentView.swift`, behind the `UpdatesAccordion` (brandbook 7.4): folded by default, no animation, last band above the footer, opens itself once per launch when an update first appears, because the app has no settings window and that is the only place an update shows when notifications are denied. The panel grows downward through `MenuBarPanel.layoutChanged()` (brandbook 6.1), which lays the change out, sets the new content size and puts the top edge back where it was, and the content keeps its own height (`.fixedSize`) so the list is not squeezed for a frame. Download sits in the status row; Check Now runs even with the switch off. The rows are copied from `imperator-hot-corners` so every Imperator menu bar app shows the same check: label "Check for updates", status "Up to date, version X", switch scaled from its trailing anchor so its drawn edge lines up with Check Now's. The About panel stays at brandbook 10's 300x260 and holds no update controls. An hourly timer checks once 24 hours have passed since the last *successful* check (`lastUpdateCheck`), so failures retry within the hour. Anything but a 200 from GitHub, including the 404 that briefly follows overwriting a release, counts as a failed check
- Versions compare numerically per component (`isNewer`), so `1.0.10` is newer than `1.0.9`. One notification per version (`notifiedUpdateVersion`), with the identifier prefix `update-`
- `NotificationManager` is the only `UNUserNotificationCenterDelegate`. It routes notifications whose identifier starts with `update-` through `UpdateChecker.open`, which opens nothing but `https://github.com`, because that URL came from a network response. Game notifications open their store pages as before. Do not let `UpdateChecker` set itself as the delegate: that silently breaks clicks on game notifications
- Updating stays manual. The app is not notarized, so a downloaded update meets Gatekeeper exactly like the first install: **Done**, then `xattr -dr com.apple.quarantine`. README and release notes say so. Sparkle was rejected for the Imperator apps on 2026-11-07 (third-party library, EdDSA key per app)

## Brandbook

This app follows the **Imperator Apps BrandBook** (separate repo: `imperator-apps-brandbook`). Key rules:

- **AppColors enum**: all colors reference `AppColors.brand`, `.badgeRed`, etc. Never use hardcoded color literals or bare `Color.accentColor`
- **Forced dark mode**: `NSApp.appearance = NSAppearance(named: .darkAqua)` at launch
- **Accent color override**: `UserDefaults.standard.set(0, forKey: "AppleAccentColor")` at launch
- **PressedButtonStyle** (brandbook 7.1): full opacity at rest, 0.7 only while pressed. No hover state on any button, switch or row: no tint, no dimming, no animation
- **Toggle spec**: `.switch` style, `.scaleEffect(0.55)`, `.tint(AppColors.brand)`, `.labelsHidden()`. No `.frame` on the switch: it is 54x24pt on macOS 27, so 0.55 gives 29.7x13.2 and a frame only adds invisible padding. The row holding it (Open at Login, Check for updates) is held to `.frame(height: 16)`, so its band gets the same 12pt as every other (brandbook 7.2). The scale keeps the 54pt layout width, so the switch is scaled from the side that faces its neighbour: `.trailing` at the end of the Check for updates row, `.leading` with 8pt spacing beside the Open at Login label, so that gap is 8pt as drawn
- **No custom hover cursor anywhere**: every element keeps the macOS default arrow, the same as System Settings. Never push `NSCursor.pointingHand` and never add a `.cursor()` helper back
- **Panel**: 400pt wide, 720pt tall with UPDATES folded (the list scrolls at 599pt, and the header, the UPDATES header, the footer and the dividers add 121pt around it), growing by the two update rows when UPDATES opens; `.black.opacity(0.15)` tint over the `.popover` material. Every band is 16pt at the sides and 12pt above and below (brandbook 4.1). The header holds the glyph and the name only (9.1): no refresh button and no "updated" time, decided by Goran on 2026-12-19. Brandbook 5 says 340pt wide; this app is wider on purpose, set to 400 by Goran on 2026-12-08 (it was 360, then 318 for a few hours after the row button went) and declared as FG-001 in `BRANDBOOK-EXCEPTIONS.md` on 2026-12-19
- **Rows**: no hover background, no tooltip (it came up all the time and covered the list, Goran 2026-12-20), and a thin divider at half opacity between rows. A picture sits 8pt from those lines and 12pt from the band's dividers and from the FREE GAMES heading, which has the UPDATES heading style (11pt semibold, `.secondary`). The title is 13pt like the names on every Imperator row; the red and grey lines are 10pt (the size of `.caption`, the book's small text in rows), with grey separator dots on both, and the NEW pill is 10pt. Every size on the row is on the brandbook's scale (3.2). The picture is as tall as the three text lines (`FreebieRow.pictureHeight`, 48pt worked out from the fonts the way SwiftUI rounds them) and 2.14:1 wide (103pt), centred with the text, so a row that lacks a line keeps the same picture. No description on the row: the feed's description is the notification's body only. There is no button: the whole row opens the store page (`onTapGesture`), and it carries the `.isButton` trait and the hint "Opens the store page", so VoiceOver still says what a click does. The 32pt button and its 10pt gap were removed on 2026-12-08, which is where the panel's 42pt narrower width comes from
- **Picture zoom**: `ZoomPreview.swift` is imperator-deals' "zoom on hover" (`AppIcon.jsx`). Pointing at a row's thumbnail shows the picture in a window of its own, 16pt right of the thumbnail and centred on its height, like deals. The width differs: it runs to the right end of the lines between the rows (16pt short of the panel's edge), at 2.14:1, where deals shows 460x215 because its list is wider. The window is `.popUpMenu + 1` so it draws over `MenuBarPanel`, because it is taller than the thumbnail and the list would clip it. It stays inside `visibleFrame`, ignores the pointer, fades in over 200ms, and goes on exit, on scroll and in `panel.onClose`. The URL has already been through `PictureURL`, so the hosts stay the two in the README. It is the same file as the thumbnail, so it adds no new request. `ZoomHover` is an `NSViewRepresentable` behind the thumbnail whose `hitTest` returns nil, so the row's tap still works. deals' soft red glow on the image is not ported: it hangs on hovering the title link, and rows here have no hover state. deals' "Zoom image on hover" switch is not ported either, because the app has no settings window. The zoom is the one hover effect the brandbook allows here (7.1, "Hover effects that stay", decided by Goran on 2026-12-19)
- **No blue anywhere**: all accent colors are brand red (#A01818) or badge red (#D93333)
- **About panel copyright**: `© 1986-\(currentYear)`, computed from `Calendar`, never a hardcoded end year
- **About panel**: the app icon, loaded by name (`NSApp.applicationIconImage` is empty in an LSUIElement app), never the sigil; the link reads `www.goranimperator.com` in `.secondary`, a Button in `PressedButtonStyle`, never red or underlined (brandbook 10.3)

## Git

- Remote: `git@github.com:goranimperator/imperator-freegames.git` (SSH)
- Commit messages in English; all filenames, comments and file content in English
- Push to `main` directly (no branches/PRs)
