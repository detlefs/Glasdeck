# Glasdeck – Software Design

Status: draft 4, 2026-12-26: native macOS app in Swift for Apple Silicon. Windows, Linux and Intel Macs are not planned. Prototypes: display https://claude.ai/artifact/YSh5ETKpwD6GeUJ55tX7uv, settings app https://claude.ai/artifact/28AFTKMLbpHAQinYbHAWLU.

## 1. Goal

Turn any secondary touch monitor (12.3" 1920×720 bar, Corsair Xeneon Edge 2560×720, generic 10–16" touch panels) into a dashboard of
user-placeable widgets on macOS 26 and later:

- **Info widgets** – CPU, temperatures, memory, disk, network, clock, processes, …
- **Action widgets** – Stream Deck style keys that trigger actions and can show state.
- **Grid layout** – widgets are placed and resized on a fine grid of cells measured in pixels.
- **Extensible** – users build widgets without code or write them in HTML/JS; custom actions run through Apple Shortcuts or shell commands.
- **Themeable** – one shared design schema (tokens), exportable and importable.

### Prior art

| Product | Takeaway |
|---|---|
| [Fremkit](https://fremkit.app/) (macOS, Xeneon Edge) | Web widgets (`manifest.json` + `index.html`) with a JS bridge, kiosk + live editor, **native helper for the touch panel** (needs Input Monitoring) because macOS has no external touch support. Closest model. |
| Elgato Stream Deck | Plugin = backend process + property inspector (HTML), talks to the host via WebSocket; actions have settings, state, title/image updates. Model for action plugins. |
| Corsair iCUE (Xeneon Edge) | Widgets arranged on the Edge; touch and iCUE integration Windows-only – the gap this project fills. |
| OpenDeck (open source) | Hosts Elgato Stream Deck plugins outside the Elgato app – evidence that SDK compatibility is feasible (to evaluate). |

## 2. Technology choice

**Swift 6 and SwiftUI, with AppKit where SwiftUI is not enough. macOS 26 or later.**

- **Real Liquid Glass** from the system: `glassEffect`, `GlassEffectContainer`, `NSGlassEffectView`. The web prototype can only imitate it.
- **Direct access** to displays, HID touch panels, sensors, Calendar, Reminders, Photos, Keychain and Shortcuts, without a bridge layer.
- **Small footprint** for an app that runs around the clock: no browser engine for the built-in widgets.
- **User widgets stay web based** (HTML/CSS/JS in a `WKWebView`), so writing one needs neither Xcode nor Swift.
- Third-party packages are allowed if their license is compatible with MIT. Charts use Swift Charts and `Canvas`.

Rejected: Tauri, Electron and other cross-platform stacks. Their only advantage was Windows and Linux support, and they would cost native glass and direct system access.

The HTML prototypes of the design phase were removed on 2026-12-28, after the app had caught up; they remain in the Git history. Their code is not reused.

### 2.1 Known platform limits

| Topic | Limit | Consequence |
|---|---|---|
| CPU/GPU temperature | [no supported API](https://developer.apple.com/forums/thread/743133); tools read it through private IOKit calls (`IOHIDEventSystemClient`) | isolated in one provider; the widget shows "not available" if it fails; `ProcessInfo.thermalState` as the public fallback |
| "Now playing" across all apps | since macOS 15.4 the private MediaRemote framework [is restricted to entitled system processes](https://github.com/ungive/mediaremote-adapter) | the media widget talks to Music and Spotify directly through Apple events |
| Mail, Notes | no framework for reading them | Apple events, needs the user's Automation permission |
| Liquid Glass in inactive windows | AppKit draws it dull, and the dashboard panel is never active | the panel overrides the private `_hasActiveAppearance`; without it only the look suffers |
| App Sandbox | conflicts with shell commands, sending hotkeys and seizing the touch panel | distribution outside the Mac App Store |

## 3. Architecture

```
┌───────────────────────── Glasdeck.app (Swift, one process) ──────────────────────────┐
│                                                                                             │
│  Dashboard window (touch display)               Settings window (main display)              │
│  pages, navigation bar, no edit mode            pages, library, inspector, connections, …   │
│          │                                              │                                   │
│          └───────────────── ProfileStore (@Observable) ─┘                                   │
│                                      │                                                      │
│  DisplayManager    TouchBridge    DataBus    ActionEngine    ConnectionStore    WidgetHost  │
│  CoreGraphics      IOHIDManager   topics     app, URL, …     Keychain           WKWebView   │
└─────────────────────────────────────────────────────────────────────────────────────────────┘
```

### 3.0 Two front ends, strictly separated

The dashboard and the settings UI are separate front ends of the same core. Suggested: two windows of one app, which needs no communication between processes. Two separate apps remain possible, see [project-parameters.md](project-parameters.md).

| | Dashboard | Settings |
|---|---|---|
| Runs on | the touch display, borderless and full size, started at login (`SMAppService`) | the main display as an ordinary window with menus, keyboard and mouse |
| Window | non-activating `NSPanel`, so a tap does not take the focus away from the app in use | regular SwiftUI window, opened from the menu bar item |
| Purpose | show pages, swipe between them, run actions | manage dashboards: pages, widgets, settings, display, themes, profiles |
| Edits layout | never | yes: drag/resize on a live preview, inspector, undo/redo, keyboard shortcuts |
| Uses the core | observes profile and data topics | reads and changes the profile |

- **Pages:** a profile holds several pages (dashboards); the dashboard switches by swipe, by the dots of the navigation bar, by an action key ("switch page") by optional auto-rotation, or by the app in front: a page can name apps (bundle identifiers, `NSWorkspace.didActivateApplicationNotification`, no permission needed) and is shown while one of them is active; afterwards the previous page returns, unless the page was turned by hand. The navigation bar can carry small widgets (CPU, RAM, temperature, network, clock) left and right of the dots.
- **Live sync:** both windows observe the same `ProfileStore`, so every change shows up on the dashboard at once. Closing the settings window leaves the dashboard running.
- **Profile file:** `glasdeck.profile` (display, nav bar, theme, pages) is the unit of export/import and backup – the same format the core stores per display.
- Inspired by Fremkit's admin (live page in the middle, pages and widget library on the left, inspector on the right, screen dialog for grid and nav bar), but as a native window.
- Prototypes: display https://claude.ai/artifact/YSh5ETKpwD6GeUJ55tX7uv · settings app https://claude.ai/artifact/28AFTKMLbpHAQinYbHAWLU.

### 3.1 Display Manager

1. Enumerate displays with `NSScreen` and follow `NSApplication.didChangeScreenParametersNotification`.
2. Physical size: a table of known displays first, then `CGDisplayScreenSize`, and always a manual correction (diagonal). The reported value cannot be trusted: the Xeneon Edge reports 707 × 201 mm, while 14.5" at 32:9 is about 355 × 100 mm. The grid would have 35×10 instead of 18×5 cells.
3. Identity: vendor, model and serial number from CoreGraphics → **display profile**. Some displays report no serial number; `CGDisplayCreateUUIDFromDisplayID` helps to tell identical ones apart. Layouts are stored per profile, so swapping monitors restores the matching layout.
4. Grid: `cols = round(width / cell)`, `rows = round((height - bar) / cell)`; `cell` defaults to 40 px and is user adjustable, the navigation bar is 40 px (small) or 80 px (large) high. Examples with the small bar: Xeneon Edge → 64×17, 12.3" 1920×720 → 48×17. Text, controls and the minimum sizes of widgets follow a separate unit of about 20 mm, so they stay readable and touchable whatever the cell size. Changing the cell size or the bar rescales all pages. Profiles of version 3 (cells of 20 mm) are converted when they are loaded; the old file is kept as a backup.
5. When the grid changes, a fit pass clamps widgets into range, relocates colliding ones to the first free spot, and **hides** (never deletes) those that do not fit.
6. Opens the dashboard window on the target display and re-attaches it when the display is plugged in again.

### 3.2 Touch Bridge

macOS has no support for external touch screens: the digitizer acts as an absolute mouse, usually on the main display. The app therefore reads the panel itself. Several open source projects already do this for the Xeneon Edge (USB `27C0:0859`):

| Project (all MIT) | Language | Reads | Delivers | Use for this project |
|---|---|---|---|---|
| [EdgeCompanion](https://github.com/Seol-JY/xeneon-edge-companion) by Seol-JY (code read in the [Dimnikol92 fork](https://github.com/Dimnikol92/xeneon-edge-companion)) | Swift | one finger, seizes every touch interface separately on its own thread | directly into its own window, the pointer does not move | **Basis:** opening the interfaces, delivery into the own window |
| [Fremkit](https://github.com/fdussert/fremkit) | Swift | one finger | system-wide mouse events, moves the pointer | permission handling (`TouchAccessGate`), lost-touch timeout, tests |
| [Dashledge](https://github.com/dgruhin-hrizn/dashledge) | Rust | every finger by HID collection, uses the first; ranges from the descriptor | into its own window | approach for other panels and rotation |
| [EdgeDeck](https://github.com/arxcruz/edgedeck) | Swift | one finger | own window and system-wide | `touch-probe` for milestone 2 |
| [MacXeneonEdgeTouchDriver](https://github.com/ajvwhite/MacXeneonEdgeTouchDriver) | Swift | one finger | system-wide mouse events | not needed; a separate driver would be a second app to install |

How it works:

1. Each interface of the touch controller is opened and seized with `IOHIDDeviceOpen` (`kIOHIDOptionsTypeSeizeDevice`), so that the mouse pointer does not jump. This needs the **Input Monitoring** permission.
2. The Xeneon Edge sends its data as report 7 of the mouse interface (`buttons, x, y`; X 0–16383, Y 0–9599).
   The 12.3" bar ("12.3FHD") contains the same touch controller (`27C0:0859`) and the same interfaces. For a panel that is not in the list of known ones, the app looks for touch screens and also seizes the mouse interface of the same USB device (same location, vendor and product); other mice are left alone. Tested on 2026-12-27 with real fingers: it also delivers only one finger.
   Two panels with the same controller differ only in their USB location. The user assigns one by touching it; the location is stored per display, and only that panel is seized while it is connected. Not tested with two panels yet.
3. The positions of the fingers inside a report are read from the HID report descriptor, not hard-coded, so other panels work the same way.
4. The first finger goes to the dashboard window as mouse events inside the app. SwiftUI recognizes tap, long press and swipe itself, so finger and mouse behave the same and no gesture engine is needed. The system pointer stays where it is.
5. A finger that disappears without being lifted (no report for 1 s, panel unplugged) never counts as a tap.
6. If the permission is missing or another program holds the panel (Fremkit, Dashledge, iCUE), the app says so and tries again. The dashboard stays usable with the mouse.

**Several fingers:** the Xeneon Edge delivers one finger on macOS. Tested on 2026-12-26 with real fingers: the app sets the input mode (feature report `0x21`) to multi-input, the panel accepts the command, but still sends only report 7 of the mouse interface; the multitouch interface stays silent. Taps land about 15 points (2 mm) from their target. The touch layer nevertheless passes on a list of contacts, so widgets can offer multi-finger gestures on panels that deliver them. Every function must also work with one finger.

**Long press on the page switcher** opens the settings window on the main display. **Long press on a key** (0.6 s) runs its second action; lifting the finger then does not run the first one.

**Night dimming** (off by default, stored in the profile) lays a black layer over the dashboard between two times of day. It darkens the picture, not the backlight: macOS has no public way to control the brightness of external displays (DDC).

Adopted code keeps its copyright notice; the projects are listed in [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).

Every touch device gets a **calibration** (offset, scale, rotation, swapped axes) stored with the display profile (milestone 6). Real panels report slightly off, and the pairing of device and display is confirmed by "touch the target".

### 3.3 Widgets

| Kind | Built with | For |
|---|---|---|
| Built-in | SwiftUI, Swift Charts, `Canvas` | the widgets of the prototype, in all three looks |
| Builder | settings app, no code | value, text or chart from a data source |
| Web widget | HTML/CSS/JS in a folder with a manifest | everything else |

#### Builder

`Widget.Options.parts` holds up to twelve `BuilderPart`s: a `ValueSource` (value of the Mac, reading of a connection, web address with a JSON path) and a style (number, bar, ring, chart). `ValueFeed` runs one loop per web address, however many values come from it, and keeps the last 60 numbers for charts. Values of connections come from the requests `ConnectionStore` makes anyway.

A web address is only requested after the user has allowed exactly this address on this Mac (`ApprovedList`, fingerprints in the user defaults), because an imported profile could otherwise make the Mac call addresses in the home network. Answers are limited to 2 MB, redirects to the same host.

#### Web widgets

A folder in `~/Library/Application Support/Glasdeck/widgets` with `manifest.json` and `index.html`; [web-widgets.md](web-widgets.md) is the reference for authors.

- Each one runs in a `WKWebView` with a non-persistent data store. A `WKURLSchemeHandler` serves only files from its folder and sends a strict CSP. A content rule list blocks http and WebSocket as a second fence, peer connections, clipboard and camera are removed, and every navigation away from the start page is refused. The web view cannot take the keyboard focus, because the preview shares a window with text fields. Files are read outside the main thread and limited to 100 MB a minute, and a widget that floods the bridge is cut off.
- The bridge `glasdeck.js` offers settings, values of the Mac, the theme as CSS variables, `fetch` for the servers in the manifest (done by the app) and `open` right after a tap. Servers and links need the consent of the user; the stored fingerprint covers all permissions, so a changed manifest asks again.
- The web view gets no mouse events. SwiftUI recognizes the tap and passes it on as a click, so a swipe that starts on a web widget still turns the page. Dragging and scrolling inside a widget are therefore not possible.
- The glass surface is drawn natively behind the transparent web view.
- Web views on pages that are not next to the current one are hidden, which slows their timers down.
- While the settings are open, the folder is checked every two seconds and changed widgets are loaded again.
- Left out until somebody needs it: packages (`.glasdeckwidget`), installation from a Git URL, actions of Home Assistant and values of connections in web widgets.

### 3.4 Data Bus and providers

- Topics with typed payloads: `cpu.usage`, `cpu.temp`, `mem.used`, `net.<if>.rx`, `disk.<mount>.used`, `gpu.*`, `proc.top`, `time` …
- Only subscribed topics are sampled; rate per topic (default 1 s).
- Built-in providers (Swift): CPU and memory from the Mach host statistics, memory pressure from `kern.memorystatus_level` and `kern.memorystatus_vm_pressure_level` (the values of the `memory_pressure` tool), network from the interface counters, disks from `URLResourceValues`, processes from `ps` (`libproc` hides processes of other users), GPU load from the IOKit registry (undocumented keys), temperatures as described in 2.1.
- Batteries: the Mac and a UPS come from the public `IOPSCopyPowerSourcesInfo`, connected Bluetooth devices from its private sibling `IOPSCopyPowerSourcesByType` (used by `pmset -g accps`), looked up at run time. No Bluetooth permission is needed; devices that do not report a level to macOS are missing.
- Personal data: EventKit (Calendar, Reminders) and PhotoKit (Photos), each after the system's permission prompt.
- Weather: [Open-Meteo](https://open-meteo.com/), no key, free for non-commercial use (data CC BY 4.0, named in the settings); air quality (European index, data from CAMS) from its second service, optional. Only the place rounded to two decimals is sent.
- Third-party systems (Home Assistant, Proxmox, GitHub, …) are Swift providers that use a connection, see 3.7. External provider programs are left out of version 1.

### 3.5 Action Engine (Stream Deck style)

- A key widget binds to an action instance `{ actionId, settings }`; the key shows icon, title and state (toggle/multi-state), all of which the action can update.
- Built-in actions: open URL/app/file (`NSWorkspace`), hotkey (`CGEvent`, needs the **Accessibility** permission), shell command (explicit confirmation on first run), HTTP request (without credentials), media control, switch page, Home Assistant service call. A key can have a second action on long press. Candidates for later: MQTT publish, multi-action.
- **Shortcut action:** runs `shortcuts run "<name>"`; the editor lists the names from `shortcuts list`.
- **Key picture** (`src`): `app` = original icon of the entered app (`NSWorkspace.icon(forFile:)`), `sym` = built-in symbol, `img` = uploaded image, rasterized to max. 256 px and stored in the profile. Unknown app icons fall back to the symbol.
- **Custom actions** in version 1 go through Apple Shortcuts or shell commands. A plugin protocol, possibly compatible with Elgato Stream Deck plugins (WebSocket, as OpenDeck does), is evaluated later.

### 3.6 Design schema (themes)

The theme is part of the profile and can be exported on its own (`format: glasdeck.theme`):

| Field | Meaning | Native counterpart |
|---|---|---|
| `mode` | dark or light | `preferredColorScheme` |
| `accent` | accent color; lightness is clamped per mode so that it stays readable | `tint` |
| `glass` | clear, regular or off | `Glass.clear`, `Glass.regular`, opaque surface |
| `tint` | strength of the surface tint; opacity when glass is off | `Glass.tint(_:)` |
| `radius` | corner radius | shape passed to `glassEffect` |

**Difference to the prototype:** blur and edge refraction are controlled by the system. `glassEffect` offers no values for them, so the sliders "Unschärfe" and "Lichtbrechung am Rand" (`blur`, `lens` in the prototype profile v2) have no counterpart and are dropped. The app starts with profile version 3 and does not read prototype profiles.

Reduced transparency and increased contrast in the system settings are respected.

**Looks:** system widgets, clock and weather offer three looks per placement, modelled on Dashledge (MIT): *Family* (solid hero panel + charts),
*Orbit* (clock-face charts, now at 12 o'clock), *Console* (monospace telemetry). A widget instance stores `look`, `rate` (redraw interval),
`accent` and `tint`; `null` means "from the theme".

- Export/import as `.json`. A `font` field can follow later; missing fields keep their default.
- Imports are untrusted: validate format/version, colors (`#RRGGBB`), numeric ranges, size-limit assets.
- Optional per-widget token overrides (accent fill), never free CSS from the theme.
- **Flat style** (`glass: off`): opaque surfaces instead of glass; combines with light/dark mode and any accent.

### 3.7 Storage and security

- Bundle ID: `de.feltedred.glasdeck`.
- Data folder: `~/Library/Application Support/Glasdeck`.
- `profiles/<display-id>.json` (pages, grid, widget instances), `themes/`, `widgets/`, `connections.json` (without secrets).
- **Updates never change an existing configuration.** Every stored file has a schema version. New fields are optional and their defaults keep the previous behavior. Before a migration the app saves a backup; files from a newer version are left untouched and reported. Tests load sample profiles of every released version.
- **Imported profiles** can contain shell commands. Each one has to be confirmed once, with its full text, before it can run.
- **Connections** to third-party systems (Proxmox, Slack, Apple apps, Google, GitHub, Azure DevOps, Claude, Codex, …) are managed in their own section of the settings app and stored per computer, outside the profile, so a shared profile never carries accounts. Several accounts per system are possible; each connection has a name, an on/off switch and a state (setup pending, connected, paused). Version 1 supports Home Assistant, Calendar, Reminders, Music, Spotify, Proxmox, GitHub and Claude. Setup and sign-in per system are designed during development.
- Secrets (API tokens, passwords) are stored in the macOS Keychain, never in layout files.
- Web widgets are isolated; the installation shows the hosts, data and actions they ask for.
- Crash reports are saved locally and only leave the Mac if the user attaches them to an issue.
- No server and no open port. Access to the settings over the home network is not part of version 1.
- The app is not sandboxed (see 2.1) but uses the hardened runtime.
- Permissions are requested only when a feature needs them:

| Permission | Needed for |
|---|---|
| Input Monitoring | reading the touch panel |
| Accessibility | sending hotkeys |
| Automation | Music, Spotify, Mail, Notes |
| Calendars, Reminders, Photos | the widgets of the same name |

## 4. Repository layout

```
Glasdeck.xcodeproj
App/               app entry point, model, self-test
  Dashboard/       dashboard window, pages, navigation bar, touch controller, touch test and calibration
  Widgets/         built-in widgets (SwiftUI), looks, catalog
  Data/            feeds: system, weather, calendar, media, connections, Keychain
  Actions/         what a key does
  WebWidgets/      bridge script, base style and example of the web widgets
  Settings/        settings window, preview editor, inspectors
Config/            build settings; Local.xcconfig with the signing team is not in Git
Packages/GlasdeckKit/   Swift package without UI: grid, profile, system sampler, weather, connections, touch bridge, with tests
docs/
```

## 5. Milestones

1. **Walking skeleton** (done) – Xcode project, display detection with physical size, dashboard window on the chosen display, static grid, clock widget with Liquid Glass.
2. **Touch** (done) – adopt the EdgeCompanion code, tap, swipe and long press in the dashboard, test of the multi-input mode. Early, because the project depends on it.
3. **Settings + pages** (done) – live preview with drag and resize, pages and navigation bar, inspector, undo/redo, storage per display.
4. **Core widgets** (done) – CPU, GPU, memory, disk, network, temperature, processes, clock, weather in three looks; themes with export and import.
5. **Actions and connections** (built; Home Assistant and GitHub run with real accounts, Proxmox, the Claude API and Spotify are untested) – key widget, built-in actions, Shortcuts, connection management with Keychain, first third-party systems.
6. **Release 1.0** (in progress) – calibration, permission onboarding, language, start at login, update check, tests and draft releases on GitHub are built; signing for others, XCUITest and the Homebrew cask are open.
7. **User widgets** (built) – builder, web widget host with example. Packaging is open.

## 6. Open questions

Project-level decisions (language, i18n, user widgets, distribution) are collected in [project-parameters.md](project-parameters.md).

- How much memory and GPU time do many glass surfaces and web views need in continuous operation? First value (2026-12-26, page with three clocks, two of them with seconds): 154 MB, 1.4 % of one CPU core; GPU not measured.

Answered: Claude subscriptions have no API token. **Claude Sessions** runs `claude agents --json` every 5 s ([docs](https://code.claude.com/docs/en/agent-view)). **Claude Limits** reads the 5-hour and 7-day usage, which Claude Code hands only to its [status line](https://code.claude.com/docs/en/statusline): a small script in Application Support stores `rate_limits` and passes the input on to the user's own status line command. The user adds the entry to `~/.claude/settings.json`. The login token of Claude Code is never read; Anthropic [does not allow that](https://code.claude.com/docs/en/legal-and-compliance) for third-party apps.

Answered: the Claude connection reads the cost of the current month from the [Usage and Cost Analytics API](https://platform.claude.com/docs/en/manage-claude/usage-cost-analytics-api). It needs an Admin API key of a Console organization; there is no official source for individual accounts and claude.ai plans.
