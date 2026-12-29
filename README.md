# Glasdeck

Turn a touch monitor next to your Mac into a dashboard: live widgets and Stream Deck style keys on several pages, drawn in Liquid Glass. A native macOS app in Swift and SwiftUI.

![System page on a Corsair Xeneon Edge](docs/images/dashboard-system.png)

> **Status:** early development. The first version, 0.1.0, is under [releases](https://github.com/detlefs/Glasdeck/releases); see [install](#install).

## Features

- **Widgets:** CPU, GPU, memory, disk, network, temperature, processes, batteries (Mac and Bluetooth devices), clock, weather, calendar, reminders, music, notes
- **Connections:** Home Assistant, Proxmox, GitHub, Claude (API cost, Claude Code sessions, plan limits)
- **Keys:** open websites and apps, run shortcuts and shell commands, press hotkeys, send HTTP requests, call Home Assistant, control media, switch pages. A second action runs when a key is held.
- **Pages:** swipe between them, or let a page appear while a certain app is in front
- **Touch without side effects:** a tap neither moves the mouse pointer nor takes the focus from the app you work in
- **Style:** three looks (Family, Orbit, Console), themes with or without glass, own backgrounds, dimming at night
- **Settings on the main display:** live preview with drag and resize, undo, daily backups, import and export
- **Private:** no account, no telemetry, no server. Tokens are kept in the macOS keychain. See [privacy](docs/privacy.md).
- English and German. Prepared for additional languages.

![Desk page with the looks Family, Orbit and Console](docs/images/dashboard-desk.png)

![Settings window with the live preview](docs/images/settings.png)

## Requirements

- A Mac with Apple silicon and macOS 26 or later
- A second display, ideally with touch. Tested panels:

| Display | Resolution | Touch |
|---|---|---|
| Corsair Xeneon Edge 14.5" | 2560 × 720 | tested, one finger |
| Prechen 12.3FHD | 1920 × 720 | tested, one finger |

Both use the touch controller `27C0:0859`. If both are connected by USB at the same time, assign the touch panel under **Display › Touch**; this is built, but not yet tested with two panels. Glasdeck tries to read any other touch screen as well, but that is untested; [reports](CONTRIBUTING.md) are welcome.

## Install

1. Download `Glasdeck-<version>.zip` from the [latest release](https://github.com/detlefs/Glasdeck/releases/latest), open it and move Glasdeck to the Applications folder.
2. Open Glasdeck. The app is not notarized by Apple, so macOS blocks it the first time. Allow it under **System Settings › Privacy & Security** with **Open Anyway**.

After every update macOS asks for the permissions again.

### Build it yourself

You need Xcode 26 or later.

```sh
git clone https://github.com/detlefs/Glasdeck.git
cd Glasdeck
# Optional: sign with your own team, so that macOS keeps the permissions after every build
printf 'CODE_SIGN_IDENTITY = Apple Development\nDEVELOPMENT_TEAM = <your team ID>\n' > Config/Local.xcconfig
xcodebuild -project Glasdeck.xcodeproj -scheme Glasdeck -configuration Release -derivedDataPath build build
open build/Build/Products/Release/Glasdeck.app
```

## First steps

1. Glasdeck lives in the menu bar and has no Dock icon. Choose **Settings…** there.
2. Allow **Input Monitoring** when asked and restart Glasdeck. Without it, touches move the mouse pointer.
3. Quit other programs that use the panel, such as iCUE.
4. Under **Display**, choose the display. Only the Xeneon Edge is found automatically. Check the size, then start the touch test and calibrate.
5. Under **Widgets**, drag widgets onto the preview.

Holding the page dots on the dashboard opens the settings.

## Documentation

- [User guide](docs/user-guide.md): widgets, keys, connections, permissions, troubleshooting
- [Web widgets](docs/web-widgets.md): how to write your own with HTML and JavaScript
- [Privacy](docs/privacy.md): what is stored and which servers are contacted
- [Architecture](docs/architecture.md)
- [Contributing](CONTRIBUTING.md), [security](SECURITY.md), [changelog](CHANGELOG.md)

## Credits

Touch input builds on [EdgeCompanion](https://github.com/Seol-JY/xeneon-edge-companion) and [EdgeDeck](https://github.com/arxcruz/edgedeck). The looks are modelled on [Dashledge](https://github.com/dgruhin-hrizn/dashledge), the settings on [Fremkit](https://github.com/fdussert/fremkit). Weather data by [Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0).

Glasdeck is an independent project and not affiliated with the makers of the displays, apps and services it mentions.

## License

MIT, see [LICENSE](LICENSE). Adapted code: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
