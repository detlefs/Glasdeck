# User guide

- [Display and touch](#display-and-touch)
- [Pages](#pages)
- [Widgets](#widgets)
- [Own widgets](#own-widgets)
- [Keys](#keys)
- [Connections](#connections)
- [Style, night and navigation bar](#style-night-and-navigation-bar)
- [Profile and backups](#profile-and-backups)
- [Permissions](#permissions)
- [Troubleshooting](#troubleshooting)
- [Uninstall](#uninstall)

## Display and touch

Glasdeck finds a Corsair Xeneon Edge by itself. Choose any other display under **Display**. The main display is not offered, because the dashboard would cover it.

- **Size:** some panels report a wrong size to macOS. Enter the real diagonal if text and controls look too large or too small.
- **Cell size:** widgets sit on a grid of cells, 40 pixels by default. That gives 64 × 17 cells on the Xeneon Edge.
- **Touch test:** shows where the panel sees your finger. Tap the six crosses in their middle, then **Calibrate** to remove the offset.
- **Touch panel:** appears when several touch panels are connected. Click **Assign …** and touch the display of the dashboard. The other panels go back to macOS. Glasdeck remembers the USB port; after you have changed it, assign the panel again.

Everything works with one finger:

| Gesture | Effect |
|---|---|
| Tap | press a key, open an entry, switch something |
| Swipe left or right | next or previous page |
| Tap a page dot | go to that page |
| Hold the page dots | open the settings |
| Hold a key | run its second action, if it has one |

Each display has its own profile. It returns when you connect the display again.

## Pages

Add a page with **+** in the toolbar. Click an empty spot of the preview to see the settings of the page: name, background and apps. Reorder pages by dragging them in the sidebar; duplicate or delete them with a right click.

**Pages for apps:** add one or more apps to a page, for example Safari. The page appears while one of them is in front, and the previous page returns afterwards. If you turn the page by hand, Glasdeck leaves it there until the next app with a page of its own comes to the front. An app belongs to one page only.

**Automatic change:** under **Navigation bar** you can let the pages change every few seconds. This pauses while the settings are open or the page of the current app is shown, and it leaves out pages that belong to apps.

## Widgets

Click a widget in the library to add it, or drag it onto the preview. The preview is the page as shown on the display. In the sections **Style and color** and **Navigation bar**, a click on a widget leads back to its settings. **Test** in the toolbar makes it behave like the display.

| Key | Effect |
|---|---|
| Arrow keys | move the selected widget |
| ⇧ + arrow keys | resize it |
| ⌫ | delete it |
| ⎋ | deselect |
| ⌘Z, ⇧⌘Z | undo, redo |

Every widget has a title that you can change or hide, an accent color and a surface tint. System widgets, clock, weather, music and Claude Limits come in the looks Family, Orbit and Console.

| Widget | Shows | Notes |
|---|---|---|
| CPU, GPU, Memory, Disk, Network, Processes | load and history | memory includes the memory pressure |
| Temperature | chip, GPU, SSD, battery | macOS has no official source for these values; sensors that are missing are left out |
| Batteries | Mac and connected Bluetooth devices, as percent or bar | only devices that report their level to macOS. Low levels are red. The Mac comes first, then the lowest levels |
| Clock | time, date, seconds | |
| Weather | now, lowest and highest temperature of the day, forecast for 9, 11, 13 … 21 o'clock with the chance of rain, air quality, wind, humidity, UV index | from Open-Meteo; the name of the place can be changed; the smallest size shows only the temperature, larger ones add values as they fit; times are those of the place, the chance of rain is the highest of the next 24 hours |
| Calendar, Reminders | next events, open tasks | tap the circle of a reminder to complete it |
| Music | cover, title, progress and volume of Music or Spotify, or what plays in the Radio Paradise app, with buttons for play, next, previous, shuffle, repeat and favorite (Music only) | Cover, progress and volume need the permission to control the player: tap "Allow cover" in the widget. Before that, only the title is shown. The volume is the one of the player and is only displayed. Radio Paradise needs the permission for Accessibility instead; previous and next change the channel there. Smaller widgets leave out some of it. The cover can also fill the background. Other players are not possible, macOS does not allow it |
| Note | your text | |
| Key | an action | see [Keys](#keys) |
| Home Assistant, Proxmox, GitHub, Claude API | values of a connection | see [Connections](#connections) |
| GitHub Contributions | contribution calendar of the last 12 months | wider widgets show more weeks; tap to open your profile. Private repositories only count if private contributions are turned on in your GitHub profile |
| Claude Sessions, Claude Limits | Claude Code on this Mac | no token needed |
| Own Widget, Web Widget | whatever you want | see [Own widgets](#own-widgets) |

## Own widgets

### Builder

**Own Widget** shows up to twelve values, each as number, bar, ring or chart. Wide widgets put them side by side, others one below the other.

| Source | What it offers |
|---|---|
| This Mac | CPU, GPU, memory, disk, network, temperatures, processes, battery |
| Connection | an entity of Home Assistant, or a value of Proxmox, GitHub or Claude |
| Web address | a value from a JSON answer or plain text |

For a web address, enter it and click **Allow and load**. Glasdeck lists the values of the answer; click the one you want. It only requests addresses you have allowed on this Mac, also when a profile was imported. Addresses are part of the profile, so do not enter passwords or keys. Servers that need a sign-in are not supported; use a Home Assistant sensor for those.

**Format and limits** sets the unit, decimals and the ends of the scale, and the limit from which a value turns red.

Charts show the last 60 measurements since Glasdeck was started: one per second for this Mac, and one per request for the others.

### Web widgets

A web widget is a folder with HTML and JavaScript, made by you or somebody else. **Add example** installs a small one to start with, **Add folder …** copies one from disk, and **Show in Finder** opens the folder where they are. [Web widgets](web-widgets.md) describes how to write one.

A web widget has no access to your files or the network. If its manifest names servers, Glasdeck shows them and asks you first. When an update asks for more, it asks again.

A profile contains only the name and settings of a web widget, not its files.

## Keys

A key shows the icon of an app, an SF Symbol or your own image, SVG included. **When tapped** is its action, **When held** an optional second one that runs after 0.6 seconds.

| Action | Notes |
|---|---|
| Open website | web links and links of apps, not files |
| Open app | |
| Run shortcut | any shortcut of the Shortcuts app |
| Press hotkey | goes to the app in front; needs a [permission](#permissions) |
| Shell command | runs in zsh with your rights. Glasdeck asks once before a new command runs |
| HTTP request | GET, POST, PUT, PATCH or DELETE with an optional body. Glasdeck asks once before a new request is sent |
| Home Assistant | calls a service, see below |
| Media | play, pause, next, previous, volume, mute |
| Switch page | |

## Connections

Connections stay on this Mac. They are not part of the profile, and tokens are stored in the keychain. Use **Test connection** before you save.

### Home Assistant

Address: for example `http://homeassistant.local:8123`. Token: create a long-lived access token in Home Assistant under your profile › Security.

In the widget, search for entities by name or ID; several words narrow the search. You can give each one a name of your own. Entities that can be switched, such as lights and switches, get a switch. A tap starts scripts, scenes and buttons.

For a key, choose the entity and then the service from the list. The usual one is set already: a light toggles, a script starts, a lock locks. For any other service, choose **Other …** and enter its name. Home Assistant lists them under Developer tools › Actions; the YAML mode shows the technical name.

Glasdeck sends only the entity. For a service that needs more values, such as a target temperature, create a script in Home Assistant and start that.

### Proxmox

Address: for example `https://pve.example.lan:8006`. Create an API token under Datacenter › Permissions › API Tokens and enter it as `user@realm!name=secret`. The role PVEAuditor is enough. Proxmox usually has a self-signed certificate; Glasdeck shows its fingerprint and asks before it trusts it.

### GitHub

Create a fine-grained token with read access to pull requests and issues. The widget counts open pull requests and issues. By default it shows review requests, your pull requests and issues assigned to you. In its settings you can also choose your pull requests with failed checks, requested changes or an approval, pull requests from others in your repositories, and all issues in your repositories. **Hide entries with 0** leaves out rows without hits. It counts only what the token may see. Tap a row to open the list in the browser.

### Claude

- **Claude API** shows the cost of today and of this month. It needs an Admin API key of an organization in the Claude Console.
- **Claude Sessions** lists the running sessions of Claude Code.
- **Claude Limits** shows the 5-hour and 7-day usage of a plan. Claude Code passes these values only to its status line. The settings of the widget show the entry for `~/.claude/settings.json`; you add it yourself, and your own status line keeps working.

## Style, night and navigation bar

- **Style and color:** themes, light or dark, clear or regular glass or none, tint and corner radius. Themes can be exported and imported.
- **Display › Night:** dims the dashboard every day between two times. It darkens the picture, not the backlight.
- **Navigation bar:** two sizes, with small values for CPU, memory, temperature, network and time on either side.

## Profile and backups

The profile holds the pages, widgets and style of a display and is saved automatically. Before the first change of a day Glasdeck keeps a copy, for the last 14 days. Under **Profile** you can restore, export and import.

Exported profiles contain the texts, addresses, commands and request bodies of your keys as plain text. The tokens of your connections are not part of them, but a token or secret webhook address you have entered in a key is. Look through a profile before you share it. An imported shell command or HTTP request still needs your confirmation before it runs.

## Permissions

macOS asks only when a feature needs one.

| Permission | Needed for |
|---|---|
| Input Monitoring | reading the touch panel |
| Accessibility | pressing hotkeys, showing and controlling Radio Paradise |
| Calendars, Reminders | the widgets of the same name |
| Automation | controlling Music and Spotify |
| Local network | Home Assistant, Proxmox and other devices at home |

In macOS 27, System Settings shows the Accessibility list under a different name (German: "Umgehen von Schutzfunktionen für System und Apps"). The button **Allow access …** under Connections opens the right page.

## Troubleshooting

**A touch moves the mouse pointer.** Input Monitoring is missing, or another program uses the panel. **Display › Touch** shows the state. Restart Glasdeck after you have given the permission.

**"In use by another program".** Quit iCUE, Fremkit, Dashledge or similar programs.

**Touches land beside the target.** Correct the diagonal under **Display**, then calibrate in the touch test.

**The built-in trackpad stops working when the panel is connected.** Touch panels such as the Prechen 12.3FHD also register as a mouse, and macOS can turn off the trackpad while a mouse is connected. In System Settings › Accessibility › Pointer Control, turn off **Ignore built-in trackpad when mouse or wireless trackpad is present**. This does not depend on Glasdeck.

**"Allow access …" for hotkeys shows no question.** macOS stays silent if the request was denied recently. Turn on Glasdeck in the list that opens. If it is missing, add it with the plus button.

**macOS asks for permissions again after every build.** The app is signed ad hoc. Sign it with your own team, see [Install](../README.md#install).

**A Bluetooth device is missing in Batteries.** It has to be connected and report its level to macOS. `pmset -g accps` in Terminal lists what macOS knows.

**The dashboard does not appear.** Check **Show dashboard** in the menu bar and the chosen display under **Display**. The display must not be the main display or mirrored.

**Crash reports** are saved by macOS on your Mac only. **Display › General** opens the folder.

## Uninstall

1. Turn off **Start at login** and quit Glasdeck.
2. If you use Claude Limits, restore the `statusLine` entry in `~/.claude/settings.json`.
3. Delete the app and the folder `~/Library/Application Support/Glasdeck`.
4. In Keychain Access, delete the entries that start with "Glasdeck:".
5. Run `defaults delete de.feltedred.glasdeck` in Terminal to remove the remaining settings.
