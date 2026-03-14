# MagicMouse Scroll Click

A lightweight macOS menu bar app that adds **middle-click support** to the Magic Mouse.

The Magic Mouse has no middle button, so this app lets you trigger a middle-click via a keyboard+mouse combo or a double right-click — useful for opening links in a new tab, closing tabs, and anything else that relies on middle-click.

---

## Features

- Lives in the menu bar — no Dock icon, runs silently in the background
- Three trigger modes:
  - `⌘ Cmd + Right-click`
  - `⌥ Option + Right-click`
  - `Double Right-click`
- Enable / disable without quitting
- Remembers your settings across restarts
- Auto-starts at login (via LaunchAgent)

---

## Requirements

- macOS 11 or later
- Apple Silicon or Intel Mac

---

## Installation

### 1. Clone the repository

```bash
git clone https://github.com/Adenosine92/MagicMouse_Scroll_Click.git
cd MagicMouse_Scroll_Click
```

### 2. Compile the app

```bash
swiftc middle_click.swift -o middle_click
```

### 3. Grant Accessibility permission

Run it once to trigger the permission prompt:

```bash
./middle_click
```

Then go to:

> **System Settings → Privacy & Security → Accessibility**

Click **+**, navigate to the `middle_click` binary, and enable it.

Quit the app (`Ctrl+C`) and proceed to the next step.

### 4. Set up auto-start at login

Copy the LaunchAgent plist, replacing the path if you cloned somewhere other than `~/middle_click`:

```bash
cp com.middleclick.plist ~/Library/LaunchAgents/
launchctl load ~/Library/LaunchAgents/com.middleclick.plist
```

The app will now start automatically on every login.

---

## Usage

Once running, a mouse icon appears in your menu bar:

| Icon | State |
|------|-------|
| ![on](https://img.shields.io/badge/-ON-black) filled mouse | App is active |
| ![off](https://img.shields.io/badge/-OFF-lightgrey) outline mouse | App is disabled |

Click the icon to:
- **Toggle on/off** without quitting
- **Switch the trigger** between the three modes

### Default: `⌘ Cmd + Right-click`
Hold `Command`, then right-click a link → opens in a new tab.

---

## Uninstall

```bash
launchctl unload ~/Library/LaunchAgents/com.middleclick.plist
rm ~/Library/LaunchAgents/com.middleclick.plist
rm -rf ~/middle_click
```

Then remove it from **System Settings → Privacy & Security → Accessibility**.

---

## How it works

The app registers a `CGEventTap` at the HID level, intercepting right-click events system-wide before they reach any application. When the configured trigger is detected, it swaps the event for a middle-click (`otherMouseDown`/`otherMouseUp`, button 2).

---

## License

MIT
