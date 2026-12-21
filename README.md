# glass-mac-suite

Three small native macOS apps built around the Liquid Glass look of macOS 26 and later: a notch hub, a keyboard launcher and a desktop app launcher with focus modes. Each is a single SwiftUI/AppKit binary with no dependencies.

| | App | What it does |
|---|---|---|
| <img src="Icons/NotchHub.png" width="64"> | **Notch Hub** | Turns the MacBook notch into a hub. It stays hidden behind the notch until something is live, and opens into a clear glass panel on hover. |
| <img src="Icons/GlassBar.png" width="64"> | **Glass Bar** | A launcher on ⌥Space: apps, maths, units, currency, clipboard history, web search and quick actions. |
| <img src="Icons/Core.png" width="64"> | **Core** | A round glowing launcher that sits on the desktop, with up to 10 apps around it and three modes: Study, Chill, Code & Write. |

## Notch Hub

<p align="center"><img src="docs/screenshots/notchhub-music.png" width="80%" alt="Notch Hub playing a song from the Spotify web player"></p>
<p align="center">
  <img src="docs/screenshots/notchhub-system.png" width="49%" alt="Notch Hub, System tab">
  <img src="docs/screenshots/notchhub-focus.png" width="49%" alt="Notch Hub, Focus tab">
</p>

- **Now Playing:** artwork and controls for Music, the Spotify app and the Spotify web player in Chrome, with a small equalizer beside the notch while music plays. The Spotify desktop app gets full controls. For the web player, song and artist come from the tab title, play state from macOS Now Playing (through a tiny helper loaded by the system Perl, because macOS 15.4+ blocks ordinary apps from it) and artwork from the iTunes Search API. Its buttons only work if Chrome's View → Developer → Allow JavaScript from Apple Events is on; otherwise they bring Spotify to the front.
- **Shelf:** drag files onto the notch to hold them, then drag them out later. AirDrop and Show in Finder buttons included.
- **Clipboard:** your last 20 copies (text, links, images, files). Kept in memory only; items marked concealed by password managers are skipped.
- **Focus:** 25/50 minute sessions and 5/15 minute breaks, with a countdown next to the notch.
- **System:** battery, CPU, memory, network speed and free disk space.
- **Claude:** Claude Code usage from `~/.claude/projects` logs: today's stats, a 7-day chart and live sessions. The 5-hour and weekly limit rings need a Claude Code status line script that writes `rate_limits` to `~/.claude/notch-limits.json`.

## Glass Bar

<p align="center"><img src="docs/screenshots/glassbar.png" width="80%" alt="Glass Bar converting 50 USD to INR"></p>

Press **⌥Space** and type:

- an app name (`saf` opens Safari)
- maths: `25*4+10`, `2^10`, `5x3`
- units and currency: `10 km to miles`, `50 usd to inr` (live rates from open.er-api.com, cached for 12 hours)
- quick actions: `dark mode`, `lock`, `empty trash`, `quit <app>`, and the Core modes `study`, `chill`, `code`

Actions that are hard to undo need ↩ pressed twice.

## Core

<p align="center"><img src="docs/screenshots/core.png" width="400" alt="Core in Code &amp; Write mode"></p>

Click an app to open it; right-click for Hide, Quit, Show in Finder or Remove. Add apps with the **+** slot or by dragging them onto the core. Right-click the centre for colour, size and mode. The rings only animate while the pointer is over the widget, so it uses almost no CPU when idle.

**Modes:** switch with **⌃⌥1 / ⌃⌥2 / ⌃⌥3**, from Glass Bar, or from Core's right-click menu.

| Mode | Colour | On switch |
|---|---|---|
| Study | Ember | Hides Music and Photos; closes Discord and WhatsApp and keeps them closed until you leave Study (leaving asks to confirm) |
| Chill | Violet | Hides VS Code, Terminal, Preview and Ollama |
| Code & Write | Arc Blue | Hides Discord, WhatsApp, Music and Photos |

Switching never opens apps. Each mode keeps its own set of apps around the core and sets its own wallpaper from `~/Pictures/Wallpapers/` (`studying.jpg`, `chilling.png`, `coding-writing.jpg`). Wallpapers aren't included; use your own images with those names. To change what each mode hides or locks, edit `CoreLauncher/Sources/Modes.swift`.

Screenshots are from a MacBook running macOS 27.

## Install

Needs macOS 14 or later and the Xcode Command Line Tools (`xcode-select --install`). Liquid Glass panels appear on macOS 26+; on older versions the apps fall back to standard blur.

```sh
git clone https://github.com/pramanik-souvik/glass-mac-suite.git
cd glass-mac-suite
./install.sh             # builds all three into ~/Applications and starts them at login
./install.sh uninstall   # stops them and removes the apps and login items
```

To rebuild a single app, run its own script, for example `./GlassBar/build.sh`, then restart it with `launchctl kickstart -k gui/$(id -u)/local.glassbar`.

**Permissions:** the first time, macOS may ask to let Notch Hub control Music or Spotify, and Glass Bar to control System Events (for actions like dark mode). The apps are ad-hoc signed, so macOS may ask again after a rebuild.

## Icons

`Icons/render.swift` draws every app icon and the three mode logos with SwiftUI:

```sh
cd Icons && swiftc -O render.swift -o render && ./render .
```

Logs go to `~/Library/Logs/NotchHub.log`, `GlassBar.log` and `Core.log`.

## License

MIT. See [LICENSE](LICENSE).
