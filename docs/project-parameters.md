# Glasdeck – Project Parameters

As of 2026-12-26, all sections decided. Technical details are in [architecture.md](architecture.md).

`[x]` marks what applies, `[ ]` what was rejected or postponed. Later changes are added under **Notes:**.

## Already settled

| Topic | Decision |
|---|---|
| Name | Glasdeck, bundle ID `de.feltedred.glasdeck` |
| Platform | native macOS app, macOS 26 or later, Apple Silicon only; no Windows or Linux version |
| Language | Swift 6 with SwiftUI, AppKit where needed |
| Structure | display and settings strictly separated, shared core |
| Design | Liquid Glass plus a "no glass" style; looks Family, Orbit, Console |
| Grid | cells of 40 px (64 × 17 on the Xeneon Edge, as in Fremkit), adjustable, layout stored per display; text size follows the physical display size (changed on 2026-12-27, before: cells of 20 mm) |
| License | MIT |
| Connections | managed in the settings, stored per computer, not part of the profile |
| Credentials | never in profiles or layout files, always in the macOS Keychain |

## 1. Platform

Status: decided

macOS only. The own touch driver (Touch Bridge) becomes the most important technical risk, because macOS does not support external touch screens. It is therefore tested early, in milestone 2.

Minimum version:

- [x] macOS 26, the first version with Liquid Glass
- [ ] macOS 27

Processors:

- [x] Apple Silicon only
- [ ] also Intel Macs that run macOS 26

**Notes:**

## 2. App structure

Status: decided

Display and settings:

- [x] one app with two windows: dashboard on the touch display, settings on the main display, opened from the menu bar
- [ ] two separate apps that exchange data; the dashboard keeps running if the settings app crashes, but this takes more effort

Third-party packages:

- [ ] none to start with, each addition is a separate decision
- [x] allowed wherever they save work, if their license is compatible with MIT (decided)

Prototype:

- [ ] stays in the repository as the visual reference
- [x] is removed once the app has caught up

Effect on the design: the system controls blur and edge refraction of real Liquid Glass. The two sliders for them in the prototype are dropped; tint, corner radius, clear or regular glass and "no glass" remain.

**Notes:**

## 3. Localization

Status: decided

Languages in version 1:

- [x] German
- [x] English
- [ ] others:

Source language, also the fallback for missing texts:

- [x] English
- [ ] German

Format of the language files:

- [x] String Catalog (`.xcstrings`), Apple's format with plural support, edited in Xcode
- [x] JSON for user widgets (`i18n/de.json`)

Language selection:

- [x] follows the system, can be changed in the settings
- [ ] additionally a separate language for the display

Translations by others:

- [x] by pull request on GitHub
- [ ] through a platform such as Weblate

Suggested rules:

- No visible text is hard-coded. This includes error messages and screen reader texts.
- Dates, times, numbers and units follow the region, not the language.
- User widgets ship their own language files. If a language is missing, the widget's source language is used.

**Notes:**

## 4. User widgets

Status: decided

Types (planned for version 1.1, see section 11):

- [x] **Builder:** value, text or chart from a data source, created in the settings app without programming
- [x] **Web widget:** folder with `manifest.json` and HTML/CSS/JS
- [ ] **Embedded web page:** any URL as a widget (many sites forbid embedding)
- [ ] **Script widget:** shows the output of a shell or Python script

Data sources:

- [x] system values (CPU, memory, temperature, network, …)
- [x] HTTP/JSON request
- [x] Home Assistant
- [ ] MQTT
- [ ] data provider as a separate program

Permissions of web widgets:

- [x] sandboxed; network hosts, data and actions are listed in the manifest and confirmed during installation
- [ ] full access without asking

Distribution:

- [x] `.glasdeckwidget` file and local folder
- [x] installation from a Git URL
- [ ] built-in catalog in the app

Developer support:

- [x] template and automatic reload on save
- [x] shared stylesheet, so that custom widgets pick up glass, colors and light/dark mode
- [ ] supporting all three looks is mandatory (suggestion: optional)

**Notes:**

## 5. Actions and plugins

Status: decided

Actions in version 1:

- [x] website, app, hotkey, shell command, media, switch page
- [x] Apple Shortcuts
- [x] Home Assistant
- [x] HTTP request
- [ ] MQTT
- [ ] multi-action (several steps in sequence)

Custom actions by users:

- [x] after version 1, until then through a shell command or Apple Shortcuts
- [ ] already in version 1, as a plugin

Stream Deck plugins:

- [x] not for now, evaluate the effort later
- [ ] adopt as a goal

**Notes:**

## 6. Touch input

Status: decided

- [x] tap and swipe with one finger
- [x] multi-finger gestures, available to widgets that benefit from them; no global gestures (decided)
- [x] long press on the page switcher opens the settings on the main display (decided)
- [x] long press as a second action of a key

Limit of the hardware: the Xeneon Edge delivers only one finger on macOS, also after switching its input mode (tested on 2026-12-26). Every function must therefore be reachable with one finger; multi-finger gestures only help on other panels.

Touch driver:

- [x] based on existing open source code under the MIT license, see [architecture.md](architecture.md), section 3.2 (decided)
- [ ] written from scratch

**Notes:**

## 7. Settings, profiles and backup

Status: decided

- [x] stored locally, export and import as a file
- [x] shell commands in an imported profile have to be confirmed once each before they can run (decided)
- [ ] sync between several Macs (iCloud, Git folder, …)
- [ ] access to the settings over the home network, protected by a token

**Notes:**

## 8. Privacy and network

Status: decided

- [x] no telemetry, no user account
- [x] network access only for widgets and actions that need it, and for the update check
- [x] crash reports with consent: saved locally, attached to a GitHub issue by the user; there is no server

**Notes:**

## 9. Distribution and updates

Status: decided

Channels:

- [x] GitHub Releases
- [x] Homebrew cask

The Mac App Store is ruled out: its mandatory sandbox conflicts with the touch driver, hotkeys and shell commands.

Signing:

- [x] at first a development certificate from your own Apple ID, for personal use. Without a stable signature macOS asks for the permissions (Input Monitoring, Accessibility) again after each build
- [ ] signed and notarized for distribution to others (requires the paid Apple Developer Program)

Weather data:

- [ ] WeatherKit (requires the paid Apple Developer Program)
- [x] open web service such as Open-Meteo (check its terms of use)

Updates:

- [x] the app reports that a new version is available
- [ ] the app updates itself

**Notes:**

**Updates should not change an existing configuration. If new features are added, they must be backwards compatible with existing configs**

## 10. Quality and collaboration

Status: decided

- [x] automated tests (Swift Testing) for core, grid and profile validation on every push (GitHub Actions, macOS runner)
- [x] interaction tests for the settings window (XCUITest)
- [x] accessibility: sufficient contrast, settings fully usable by keyboard and VoiceOver
- [x] code, comments, README and wiki in English
- [x] private repository at first; when it becomes public is decided later

Until then the update check, GitHub Releases, the Homebrew cask and translations by pull request only work for people with access to the repository. Before going public: the original app icons in `prototype/shared/apps.js` belong to their vendors and have to be removed, also from the Git history if they were committed.

**Notes:**

## 11. Scope of version 1

Status: decided

Must be included:

- [x] display detection with grid, correction of the physical size, restore after unplugging
- [x] touch: tap, swipe between pages, long press on the page switcher
- [x] pages, navigation bar, backgrounds, themes including "no glass"
- [x] settings window with live preview, undo and redo
- [x] widgets in three looks: clock, weather, CPU, GPU, memory, disk, network, temperature, processes
- [x] battery levels of the Mac and connected Bluetooth devices, as numbers or bars
- [x] widgets: calendar, reminders, media, note, key
- [x] actions as listed in section 5
- [x] connections: Home Assistant, Calendar, Reminders, Music, Spotify, Proxmox, GitHub (decided), Claude
- [x] profiles with export, import, versioning and automatic backup
- [x] German and English

Explicitly later:

- [x] version 1.1: widget builder and web widgets with SDK
- [x] remaining connections (Slack, Mail, Photos, Google, Azure DevOps, Codex, …)
- [x] second action of a key by long press, multi-action, MQTT
- [x] several touch displays at the same time
- [x] page or profile change depending on the active app
- [x] night dimming
- [x] Stream Deck plugins

**Notes:**

## 12. Name

Status: decided

- [ ] TouchScreenDash (former working title)
- [x] Glasdeck: glass and deck, short, works in German and English
- [ ] Fensterbrett: German for windowsill, the shelf below the big window
- [ ] Panewerk: pane and German "Werk"

Checked on 2026-12-26: no repository with one of the three new names on GitHub, no app in the German Mac App Store, no Homebrew cask. Trademarks and domains are not checked.

Bundle ID (cannot be changed later without losing permissions and Keychain access):

- [ ] `io.github.detlefs.glasdeck`
- [x] own domain: `de.feltedred.glasdeck`

**Notes:**

## Further points

Room for anything missing above:

-
