# Glasdeck

Turn any secondary touch monitor (e.g. a 12.3" 1920×720 bar or a Corsair Xeneon Edge) into a dashboard of
grid-based info widgets and Stream Deck style action keys, spread over several pages. The dashboards are
configured in a separate settings window on the main display. Native macOS app in Swift and SwiftUI for macOS 26 and later.

Status: early development, no release yet. Pages, the widget editor, system, weather, calendar and media widgets, action keys, themes and connections (Home Assistant, Proxmox, GitHub, Claude) are built. Tested on a Corsair Xeneon Edge. See [docs/architecture.md](docs/architecture.md) and the project decisions in [docs/project-parameters.md](docs/project-parameters.md).

## Build

Needs macOS 26 on Apple Silicon and Xcode 26 or later.

```sh
echo 'CODE_SIGN_IDENTITY = Apple Development
DEVELOPMENT_TEAM = <your team ID>' > Config/Local.xcconfig   # optional, keeps permissions across builds
xcodebuild -project Glasdeck.xcodeproj -scheme Glasdeck -configuration Release -derivedDataPath build build
open build/Build/Products/Release/Glasdeck.app
```

Glasdeck lives in the menu bar. It asks for **Input Monitoring** to read the touch panel. Hold the page dots on the dashboard to open the settings. Calendar, Reminders, Accessibility (hotkeys) and Automation (Music, Spotify) are only asked for when you use them.

Tests:

```sh
swift test --package-path Packages/GlasdeckKit
# simulated fingers in the real dashboard window; needs a debug build and a connected touch display
build/Build/Products/Debug/Glasdeck.app/Contents/MacOS/Glasdeck --selftest
# the same with --editor (drags widgets in the settings window, takes the focus) or --looks (small sizes, themes, live weather)
```

## Prototypes

`prototype/` holds two clickable HTML prototypes. They are the visual reference for the app, their code is not reused. Both share `prototype/shared/tsd.js`:

- `prototype/display/` – the touch display: Liquid Glass widgets in three looks (Family, Orbit, Console), pages, swipe, action keys
- `prototype/settings/` – the settings app for the main screen: widget editor, pages, glass, display, navigation bar, connections, profile

The simulation shows a few original app icons. They are not part of the repository; generate them on your Mac before the first start:

```sh
swift prototype/shared/extract-icons.swift > prototype/shared/apps.js
cp prototype/shared/apps.js prototype/display/
cp prototype/shared/apps.js prototype/settings/
```

After changing `shared/tsd.js` or `shared/apps.js`, copy it next to both `index.html` files and run `node prototype/shared/check.js`.
To try both with live transfer, run `python3 -m http.server -d prototype` and open `/settings/` and `/display/`.

## License

MIT, see [LICENSE](LICENSE). Adapted code of other projects: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
