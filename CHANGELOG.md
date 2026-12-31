# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

- GitHub widget: entries with 0 can be hidden
- Glasdeck asks once before a key sends a new HTTP request, also for keys you already have. These requests follow redirects only on the same server
- The question before a new shell command shows its length and invisible characters, and it can be allowed after scrolling to the end
- Web widgets need the new permission `permissions.local` if a public host name leads into the home network
- The settings point out that address and body of an HTTP key are part of the profile
- Fixed: Glasdeck stood still while macOS asked for access to the keychain, and asked again after a refusal
- Fixed: crashes caused by extreme numbers from a server
- Fixed: holding a key with two actions also ran the first action when the finger was lifted, for example with two websites

## [0.2.0] - 2026-12-30

- Music widget: cover, album, progress, volume display, and buttons for shuffle, repeat and favorite, in the looks Family, Orbit and Console; the cover can fill the background
- Music widget: shows and controls the Radio Paradise app
- Fixed: the music widget showed "Nothing is playing" if the music was already running when Glasdeck started

## [0.1.1] - 2026-12-30

- Fixed: the settings opened with "Glasdeck" as title and an untranslated page number instead of the name of the page
- Fixed: the icon of Safari on a key had the arrow of a link
- Fixed: a click on a widget in the preview under "Style and color" or "Navigation bar" selected nothing and pressed keys; it now opens the settings of the widget

## [0.1.0] - 2026-12-29

First release.

- Dashboard with pages, navigation bar and Liquid Glass on a second touch display
- Touch input for the Corsair Xeneon Edge and the 12.3" bar, with touch test and calibration
- Settings window with live preview, undo, daily backups, import and export
- Widgets for system values, batteries, clock, weather, calendar, reminders, music and notes
- Keys with nine kinds of actions and a second action when held
- Connections to Home Assistant, Proxmox, GitHub and Claude; widgets for Claude Code and the GitHub contribution calendar
- Own widgets: a builder for values of the Mac, connections and web addresses, and web widgets with HTML and JavaScript
- Assignment of the touch panel if several with the same controller are connected
- Pages that appear while a certain app is in front
- Themes, three looks, dimming at night
- English and German
