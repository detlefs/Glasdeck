# Web widgets

A web widget is a folder with a manifest and a web page. Glasdeck draws the glass surface; the page is transparent on top of it.

The quickest start: add a **Web Widget** to a page, click **Add example** and then **Show in Finder**. While the settings are open, every change to the files shows up within two seconds. A link to a folder elsewhere on the disk works as well.

```
de.example.load/
  manifest.json
  index.html
  …               scripts, styles, images and fonts
```

A finished widget to look at is in [`Web-Widgets/service-status`](../Web-Widgets/README.md).

A widget can have up to 500 files and 20 MB. Links to files outside its folder are refused.

## manifest.json

```json
{
  "$schema": "../manifest.schema.json",
  "id": "de.example.load",
  "name": {
    "en": "Load",
    "de": "Last"
  },
  "version": "1.0.0",
  "entry": "index.html",
  "permissions": {
    "values": [
      "cpu.*",
      "memory.used"
    ],
    "hosts": [
      "api.example.com"
    ],
    "links": true
  },
  "settings": [
    {
      "key": "city",
      "type": "choice",
      "label": {
        "en": "City",
        "de": "Stadt"
      },
      "choices": [
        "Bonn",
        "Rome"
      ],
       "default": "Bonn"
    }
  ]
}
```

| Field | Meaning |
|---|---|
| `$schema` | optional. Lets text editors such as VS Code complete and check the fields. Glasdeck puts `manifest.schema.json` into its folder of widgets, next to yours |
| `id` | lower case letters, digits, dots and hyphens. Required |
| `name` | a text, or one per language. Required |
| `entry` | the page, `index.html` by default |
| `permissions.values` | values of the Mac the widget may read, see below |
| `permissions.hosts` | servers `glasdeck.fetch` may reach. Exact names without wildcard, port or path |
| `permissions.local` | needed if a host has a public name but leads to an address in the home network or on this Mac. Names such as `localhost`, `nas` or `nas.local` and written-out private addresses do not need it |
| `permissions.links` | allows `glasdeck.open` |
| `settings` | up to 50 fields for the inspector. `type` is `boolean`, `number`, `text` or `choice` |

A widget with `hosts` or `links` only starts after the user has allowed it. Changed permissions have to be allowed again.

Glasdeck reads the manifest at every start, and every two seconds while the settings are open. The settings of the widget are kept. Fields that Glasdeck does not know are ignored, so a widget can keep its own configuration there and read it with `fetch("manifest.json")`.

## glasdeck

The object exists before the scripts of the page run.

| Call | Effect |
|---|---|
| `glasdeck.onSettings(callback)` | calls back with all settings, at the start and after every change |
| `glasdeck.settings` | the settings as they are now; still empty while the page loads |
| `glasdeck.subscribe(name, callback)` | calls back with a number, or `null` while there is none, about once a second. Returns a function that ends it |
| `await glasdeck.fetch(url)` | GET request without cookies. The answer has `status`, `ok`, `text()` and `json()` |
| `await glasdeck.open(url)` | opens a web page in the browser, once per tap and within a second after it |
| `glasdeck.locale` | language of the user, such as `de-DE` |

`fetch` and `open` throw an error if they are not allowed.

| Values | Unit |
|---|---|
| `cpu.usage`, `gpu.usage`, `memory.used`, `memory.pressure`, `disk.used`, `battery.level` | 0 to 100 |
| `memory.swap`, `disk.free` | bytes |
| `network.received`, `network.sent` | bytes per second |
| `temperature.cpu`, `temperature.gpu`, `temperature.ssd` | °C |
| `processes.count` | |

## Style

`<link rel="stylesheet" href="/glasdeck.css">` loads a base style with the classes `title`, `label`, `value` and `bar`. The theme arrives as CSS variables, with or without it: `--accent`, `--ink`, `--muted`, `--track`, `--line`, `--ok`, `--warning`, `--text` (size of normal text) and `--unit` (about 20 mm).

## Limits

- No network except `glasdeck.fetch`, no frames, forms, workers, `eval`, stored data, keyboard input, clipboard or camera. Load everything from the folder of the widget.
- A tap arrives as a `click`. Dragging and scrolling stay with Glasdeck, because a swipe turns the page. The content has to fit.
- The page has to work in every size; use the usual `resize` event or CSS.
- Pages that are far away are hidden, and their timers slow down.
- The settings show a second copy of the widget in the preview.
