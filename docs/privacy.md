# Privacy

Glasdeck has no account, no telemetry, no advertising and no server of its own. It opens no port.

## Servers it contacts

| Server | When | What is sent |
|---|---|---|
| `api.github.com` | once a day, for the version check | a normal request without personal data. Can be turned off under Display › General |
| `api.open-meteo.com` | while a weather widget is in use, every 15 minutes | the place, rounded to two decimals (about one kilometre) |
| `geocoding-api.open-meteo.com` | when you search for a place | the text you search for and your language |
| Your Home Assistant, your Proxmox, `api.github.com`, `api.anthropic.com` | only if you set up the connection and use its widget or key | your token and the request |
| Any address you choose | when you press a key with an HTTP request | what you have entered |

As with every request, these servers see your IP address. Glasdeck does not follow redirects of connections, so a token stays with its server.

Starting an app, shortcut, website or command with a key can cause traffic of its own.

## What is stored on your Mac

| Place | Content |
|---|---|
| `~/Library/Application Support/Glasdeck` | profiles, backups, connections without tokens, the last limits of Claude Code |
| Keychain | the tokens of your connections |
| Settings of the app (`de.feltedred.glasdeck`) | chosen display, calibration, and fingerprints of the shell commands you have allowed |

Events, reminders, track titles, battery levels and system values are only shown, not stored. macOS saves crash reports on your Mac; they leave it only if you send them.

The login token of Claude Code is never read.
