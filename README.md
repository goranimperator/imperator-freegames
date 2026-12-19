<p align="center">
  <img src="Resources/AppIcon.png" width="128" height="128" alt="Imperator FreeGames app icon">
</p>

<h1 align="center">Imperator FreeGames</h1>

<p align="center">
  A macOS menu bar watcher for free games. It polls a public feed of games that
  are free to keep on Steam, Epic and GOG, plus giveaways from other stores,
  notifies you when a new one shows up, and lists them all in a menu bar panel.
</p>

<p align="center">
  <img src="Resources/screenshot.png" width="400" alt="The Imperator FreeGames menu bar panel, listing free games and giveaways with pictures">
</p>

## Install

Download the latest zip from [Releases](https://github.com/goranimperator/imperator-freegames/releases),
unzip, and move `Imperator FreeGames.app` to `/Applications`.

The app is signed with a self-signed certificate and is not notarized, so
Gatekeeper blocks the first launch with a dialog that offers only **Move to
Trash** and **Done**. Choose **Done**, then clear the quarantine flag:

```bash
xattr -dr com.apple.quarantine "/Applications/Imperator FreeGames.app"
```

Type the command rather than pasting it from a chat window: a pasted line can
carry curly quotes or a non-breaking space, and `xattr` then answers "No such
file". A build fetched with `gh` or `curl` carries no quarantine flag and starts
without the dialog.

Requires macOS 13 or later, Apple silicon. Built and tested on macOS 27 only --
older versions are expected to work but have not been verified.

Install at your own risk. The app is not notarized and carries no Apple
Developer signature, so macOS cannot vouch for it. It is provided as is, with no
warranty, under the [MIT license](LICENSE).

## Permissions

No Accessibility, Input Monitoring, or Automation grants. The app declares no
`NSUsage` keys and reads nothing on your machine.

Two system integrations:

| Integration | What it does |
|-------------|--------------|
| **Notifications** | On first launch the app asks for notification permission through `UNUserNotificationCenter`, for the free game and giveaway alerts. The update alert uses the same grant. Decline it and everything still works: you lose the alerts, and keep the badge dot and the update row in the panel. |
| **Open at Login** | The footer toggle calls `SMAppService.mainApp.register()`, which adds the app to Login Items in System Settings. Turning it off unregisters it. |

The app makes three kinds of outbound HTTPS request, and nothing else:

| Request | How often | What it sends |
|---------|-----------|---------------|
| The free games feed, `https://www.imperatordeals.com/data/free_games_giveaways.json` | Every 30 minutes | Nothing |
| The update check, `GET https://api.github.com/repos/goranimperator/imperator-freegames/releases/latest` | Once a day | The app's name and version as the User-Agent, which GitHub requires |
| The game pictures, from `assets.isthereanydeal.com` and `www.gamerpower.com` | When a row is drawn, then cached by macOS; the zoomed copy is the same file | Nothing of mine. Like any web request it shows your IP address to those two hosts |

No identifiers, no telemetry, no analytics, no account. The update check is on
by default; turn it off with **Check for updates** under **UPDATES** in the panel,
just above the footer. Clicking a game opens its store page in your default browser.

The feed is one file that a server of mine fills every hour. It merges two
sources, [IsThereAnyDeal](https://isthereanydeal.com) for 100% off games on
Steam, Epic and GOG, and [GamerPower](https://www.gamerpower.com) for giveaways,
and removes games that both list. The app reads that file and calls neither
service's API. It does load each game's picture straight from their image
servers, which is why those two hosts appear in the table above.

## Use

Click the menu bar icon to open the panel. It shows one list headed **Free
games**, with the total on the right. The list mixes games that are free to keep
on Steam, Epic and GOG with giveaways from other stores, newest first.

Each row has the game's picture on the left, then the title, a red line with the
price it was before and, when there is a deadline, "Ends 2026-12-10", and a grey
line with the store and details. Free games add release year and developer. A
click anywhere on the row opens the store page. Pointing at the picture shows it
larger to the right of it, out to the end of the lines between the rows, like the
zoom on imperatordeals.com. It leaves when the pointer does, when the list scrolls
and when the panel closes.

A red dot on the menu bar icon means something new arrived since you last
looked. Opening the panel clears it, and the new titles keep a red **NEW**
pill until then.

The footer holds the controls:

| Control | What it does |
|---------|--------------|
| Open at Login | Register or unregister the login item |
| Website | Open the full list on imperatordeals.com |
| About | Version, build and copyright panel |
| Quit | Terminate the app |

The list refreshes itself every 30 minutes; there is no refresh button.

### Updates

Once a day the app asks GitHub for the latest release and compares it with its
own version. When a newer one is out, the **UPDATES** section above the footer opens by itself and macOS
shows one notification for that version. **Download** in the row, and a click on
the notification, open the release page in your browser. Nothing installs by
itself: download the zip and replace the app in `/Applications` the same way as
the first install. The update is not notarized either, so Gatekeeper stops it
again, and you run the `xattr` command again after each update.

The **UPDATES** section above the footer is folded by default. Open it for two
rows: **Check for updates** turns the daily check on or off, and the row under it
shows the last result, such as "Up to date" with the running version, next to
**Check Now**, which checks immediately, even with the daily check switched off.
When a newer release is out, the status line turns red and **Download** appears
next to **Check Now**. The panel grows downward to make room.

State lives in
`~/Library/Application Support/Imperator FreeGames/state.json`: the IDs already
seen. It remembers up to 50 per platform and 200 giveaways, counting those still
on offer, which it never forgets even when there are more of them than that. Each
list seeds silently the first time the app sees it. A fresh install does not announce every game already on
offer, and neither does an upgrade from a version that had no giveaways list. A
platform with nothing free yet is still counted as seen, so its first game later
is announced.

## Build from source

```bash
make install
```

Builds release, bundles, codesigns, installs to `/Applications`, and launches.
Other targets:

```bash
make run
```

```bash
make clean
```

Signing uses the self-signed `Imperator Dev` identity by default. Override it:

```bash
make build CODESIGN_IDENTITY=-
```

Ad-hoc signing (`-`) mints a new code hash on every build, which drops the
login-item registration on update. Fine for local iteration, wrong for a
release.

Building needs Swift 6.4 or later, because `Package.swift` declares
`swift-tools-version:6.4`. That is a build requirement only; the app itself
still runs on macOS 13.

### Why the build passes a linker flag

AppKit decides which generation of a control to draw from the `sdk` field in the
binary's `LC_BUILD_VERSION`, and SwiftPM fills that field from `platforms:`
rather than from the SDK it compiled against. Left alone, a package pinned to
macOS 13 would ship macOS 13 era controls on every system, so the Open at Login
switch would be a narrow track with a round knob instead of the wide capsule
with an oval knob that macOS 27 draws.

Raising `platforms:` would fix the drawing and lock out every Mac below macOS
27, so the Makefile stamps the SDK through the linker instead and leaves the
minimum alone:

```bash
swift build -c release -Xlinker -platform_version -Xlinker macos -Xlinker 13.0 -Xlinker "$(xcrun --sdk macosx --show-sdk-version)"
```

Check the result on any build:

```bash
otool -l "build/Imperator FreeGames.app/Contents/MacOS/ImperatorFreeGames" | awk '/LC_BUILD_VERSION/,/^$/' | grep -E "minos|sdk"
```

It has to print `minos 13.0` and `sdk` equal to the installed SDK (`27.2` at the
time of writing). If `sdk` matches `minos`, the app
is drawing the old controls.

## Release

Build a zip without touching git or the remote:

```bash
make dist VERSION=1.0.0
```

Cut a full release -- bumps `Info.plist`, commits, tags `v1.0.0`, pushes, and
publishes a GitHub release with the zip attached:

```bash
make release VERSION=1.0.0
```

Requires the [GitHub CLI](https://cli.github.com) (`brew install gh`, then
`gh auth login`). Everything is checked before anything changes: a clean
working tree, the branch `main`, a version `x.y.z` or `x.y.z.w` newer than the
last tag, `gh` signed in, and neither the tag nor the release already there. The
`check-version` and `release` targets live in `imperator.mk`, the release part
every Imperator app shares. Tags are `v` plus the version (`v1.0.0`, or
`v1.0.0.1` for a small fix); the release title carries the app name.
`CFBundleVersion` is set from `git rev-list --count HEAD` and is never edited by
hand.

```bash
make readme-screenshot
```

Replaces `Resources/screenshot.png` with the real panel, captured from its own
window. The copy it starts posts no notifications and saves nothing. The terminal
that runs it needs Screen Recording permission.

## Layout

| Path | Role |
|------|------|
| `Sources/ImperatorFreeGames/main.swift` | Entry point, `.accessory` activation policy |
| `Sources/ImperatorFreeGames/AppDelegate.swift` | Status item, panel lifecycle, 30-minute timer, badge dot |
| `Sources/ImperatorFreeGames/GameStore.swift` | Feed fetch, diff against seen IDs, state persistence |
| `Sources/ImperatorFreeGames/Models.swift` | Feed, game and giveaway types, and the text a row shows |
| `Sources/ImperatorFreeGames/FeedDiff.swift` | Which games and giveaways in a fetch are new, and the seen ids to save |
| `Sources/ImperatorFreeGames/NotificationManager.swift` | Notification authorization, delivery, click handling |
| `Sources/ImperatorFreeGames/PopoverContentView.swift` | SwiftUI panel layout and controls |
| `Sources/ImperatorFreeGames/MenuBarPanel.swift` | The panel surface: system popover material, 17.5pt corner, click and Escape dismissal |
| `Sources/ImperatorFreeGames/ZoomPreview.swift` | The larger copy of a row's picture shown while the pointer is on its thumbnail |
| `Sources/ImperatorFreeGames/AboutPanel.swift` | About panel |
| `Sources/ImperatorFreeGames/UpdateChecker.swift` | Daily GitHub release check, update row state, one notification per version |
| `Sources/ImperatorFreeGames/AppColors.swift` | Brand colours |
| `Sources/ImperatorFreeGames/StatusItemIcon.swift` | The menu bar and header glyph: the shared Imperator frame with a plus and two dots |
| `Resources/` | `Info.plist`, app icon, panel screenshot for this README |
| `imperator.mk` | The release targets every Imperator app shares, copied from the brandbook |
| `BRANDBOOK-EXCEPTIONS.md` | Deliberate deviations from the brandbook, read by its check |

A SwiftPM executable with no dependencies. `LSUIElement` is true, so there is no
Dock icon and no menu -- the status item is the entire interface. Because
SwiftPM does not compile asset catalogs, the panel and menu bar icons are
inline SVG strings decoded through `NSImage(data:)` with `isTemplate = true`, so
they follow the system appearance.

The menu bar panel is drawn by the app, in `MenuBarPanel.swift`, rather than by
`NSPopover`. `NSPopover` gives no way to set its radius, and neither radius it
draws is the one macOS uses in the menu bar: a binary stamped `sdk 27.0` gets a
26.25pt squircle and one stamped `sdk 14.0` gets a 9.5pt circular corner.

The target is the system's own menu bar panel. On macOS 27.3, Control Centre's
Sound panel, captured with `screencapture -o -l` and read on its alpha
silhouette, has a continuous corner of 16.75pt: test panels with continuous
corners match it within 0.24px rms at that radius, and no circular corner comes
within 0.7px.

`MenuBarPanel` is therefore a borderless `NSPanel` holding an
`NSVisualEffectView` on the `.popover` material, with a continuous layer corner
of 16.75pt. Captured the same way, this app's panel matches the system's within
0.24px.

There is no arrow and no open or close animation, because macOS 27 gives its own
menu bar panels neither. The panel owns its own dismissal, a global click
monitor plus an Escape key monitor, which is what `NSPopover`'s `.transient`
behaviour used to provide.

## License

[MIT](LICENSE) &copy; Goran Imperator
