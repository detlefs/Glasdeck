# Privacy

Glasdeck has no account, no telemetry, no advertising and no server of its own. It opens no port.

## Servers it contacts

| Server | When | What is sent |
|---|---|---|
| `api.github.com` | once a day, for the version check | a normal request without personal data. Can be turned off under Display › General |
| `api.open-meteo.com` | while a weather widget is in use, every 15 minutes | the place, rounded to two decimals (about one kilometre) |
| `air-quality-api.open-meteo.com` | together with the weather | the same rounded place |
| `geocoding-api.open-meteo.com` | when you search for a place | the text you search for and your language |
| Image server of Spotify | when a title starts in Spotify while a music widget is in use | a request for the cover. The address comes from Spotify. Covers of Music are read on your Mac |
| `api.radioparadise.com`, `img.radioparadise.com` | when a title starts in the Radio Paradise app while a music widget is in use | the number of the channel, and a request for the cover |
| Your Home Assistant, your Proxmox, `api.github.com`, `api.anthropic.com` | only if you set up the connection and use its widget or key | your token and the request |
| Any address you choose | when you press a key with an HTTP request | what you have entered |
| Web addresses in your own widgets | regularly, after you have allowed the address on this Mac | a normal request, no cookies |
| Servers of a web widget | when the widget asks, after you have allowed it. Its manifest names them | what the widget puts into the address, which can include the values it reads |

As with every request, these servers see your IP address. Glasdeck does not follow redirects of connections, so a token stays with its server. For web addresses it follows them only on the same server.

Starting an app, shortcut, website or command with a key can cause traffic of its own.

## What is stored on your Mac

| Place | Content |
|---|---|
| `~/Library/Application Support/Glasdeck` | profiles, backups, connections without tokens, your web widgets, the last limits of Claude Code |
| Keychain | the tokens of your connections |
| Settings of the app (`de.feltedred.glasdeck`) | chosen display, calibration, and fingerprints of the shell commands, HTTP requests, web addresses and web widgets you have allowed |

Events, reminders, track titles, covers, battery levels and system values are only shown, not stored. macOS saves crash reports on your Mac; they leave it only if you send them.

The login token of Claude Code is never read.
