# Contributing

Issues and pull requests are welcome. For a larger change, please open an issue first. Contributions are published under the [MIT license](LICENSE).

## Build and test

See [Install](README.md#install) for the build. `Config/Local.xcconfig` with your team ID is ignored by Git; never commit it.

```sh
# Grid, profiles, system values, connections; needs no display
swift test --package-path Packages/GlasdeckKit

# Simulated fingers in the real dashboard window; needs a connected touch display
xcodebuild -project Glasdeck.xcodeproj -scheme Glasdeck -configuration Debug -derivedDataPath build build
build/Build/Products/Debug/Glasdeck.app/Contents/MacOS/Glasdeck --selftest
```

Quit a running Glasdeck before the self-test. It uses a temporary profile and leaves yours alone. Start it from a terminal that has Input Monitoring. With `--editor` it drags widgets in the settings window and takes the focus; with `--looks` it shows small sizes and themes.

## Rules

- Code, comments and documentation are in English. Comments explain why, not what.
- User interface texts are in `App/Localizable.xcstrings`, with English as the source. Please add the German text as well, or say that it is missing.
- **Updates must not change an existing configuration.** New fields of the profile are optional, and their default keeps the previous behavior. New enum cases need a new `Profile.currentVersion`. The rules are at the top of `Profile.swift`.
- Everything on the dashboard has to work with one finger and with VoiceOver.
- Adopted code needs a license compatible with MIT and an entry in `THIRD_PARTY_NOTICES.md`.

## Where things are

`App/` holds the app, `Packages/GlasdeckKit/` everything that needs no user interface. [docs/architecture.md](docs/architecture.md) explains the design.

**Add a widget:** a case in `Widget.Kind` (with a new format version), its entry in `App/Widgets/Catalog.swift`, a view, a line in `WidgetView.swift` and its options in `Inspectors.swift`. The compiler points out what is missing.

**Report or add a touch panel:** `TouchDevice.swift` reads any touch screen that macOS reports. An entry in `KnownPanel` (`Display.swift`) makes Glasdeck choose the display by itself and corrects its size. Please add the USB IDs, resolution and real diagonal to your issue.
