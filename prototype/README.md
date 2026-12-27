# Prototypes

This folder holds two clickable HTML prototypes. They are the visual reference for the app, their code is not reused. Both share `prototype/shared/tsd.js`:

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

Run all commands from the root of the repository.
