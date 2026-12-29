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

Quit a running Glasdeck before the self-test. It uses a temporary profile and leaves yours alone. Start it from a terminal that has Input Monitoring. With `--widget <folder>` it shows a web widget in several sizes. GitHub runs the package tests and a build for every pull request, but not the self-test. With `--editor` it drags widgets in the settings window and takes the focus; with `--looks` it shows small sizes and themes. Do not use mouse and keyboard meanwhile; the last line says whether somebody did.

## Rules

- Code, comments and documentation are in English. Comments explain why, not what.
- User interface texts are in `App/Localizable.xcstrings`, with English as the source. Please add the German text as well, or say that it is missing.
- **Updates must not change an existing configuration.** New fields of the profile are optional, and their default keeps the previous behavior. New enum cases need a new `Profile.currentVersion`. The rules are at the top of `Profile.swift`.
- Everything on the dashboard has to work with one finger and with VoiceOver.
- Adopted code needs a license compatible with MIT and an entry in `THIRD_PARTY_NOTICES.md`.

## Translate Glasdeck

You need Xcode, but no Swift. All texts are in two String Catalogs: `App/Localizable.xcstrings` (the app) and `App/InfoPlist.xcstrings` (the permission questions of macOS).

1. Open `Glasdeck.xcodeproj`, select the project and add your language under **Info › Localizations**.
2. Open both catalogs, choose your language and fill in the texts. Xcode shows how much is done. Missing texts appear in English.
3. Keep placeholders such as `%@`, `%lld` and `%%`. If the order changes, number them: `%2$@ … %1$@`.
4. Leave names as they are: Glasdeck, Family, Orbit, Console, Home Assistant and other products. For macOS terms such as "Input Monitoring", use the wording of System Settings in your language.
5. Keep texts short. Space in the widgets is tight.
6. Build the app and choose your language under **Display › General › Language**; it appears there by itself. Restart Glasdeck and look at the settings and at small widgets.
7. Open a pull request with the two catalogs and the project file. Say whether you are a native speaker and which texts you are unsure about.

To correct an existing translation, change the text in the catalog and open a pull request. An issue with the old and the new text is fine as well.

## Where things are

`App/` holds the app, `Packages/GlasdeckKit/` everything that needs no user interface. [docs/architecture.md](docs/architecture.md) explains the design.

**Add a widget:** a case in `Widget.Kind` (with a new format version), its entry in `App/Widgets/Catalog.swift`, a view, a line in `WidgetView.swift` and its options in `Inspectors.swift`. The compiler points out what is missing.

**Report or add a touch panel:** `TouchDevice.swift` reads any touch screen that macOS reports. An entry in `KnownPanel` (`Display.swift`) makes Glasdeck choose the display by itself and corrects its size. Please add the USB IDs, resolution and real diagonal to your issue.
