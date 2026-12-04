<p align="center">
  <img src="docs/icon.png" width="128" alt="peek icon">
</p>

<h1 align="center">peek</h1>

<p align="center">
  A window switcher for macOS that works the way Alt+Tab does on Windows.<br>
  One thumbnail per window, not per app.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-26%2B-black?logo=apple" alt="macOS 26+">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/SwiftUI-AppKit-0A84FF" alt="SwiftUI + AppKit">
</p>

<p align="center">
  <img src="docs/switcher.png" alt="peek's switcher showing six windows as thumbnails">
</p>

---

The built-in Cmd+Tab switches between apps. If you have three Chrome windows and two Finder windows, getting to the right one means Cmd+Tab, then Cmd+`, then guessing. peek shows every window as its own tile, with a live picture and its title, so you can see where you're going.

## Features

- **Every window, not every app.** Each tile has a thumbnail, the app's icon and the window title.
- **Recent first.** Windows are ordered by when you last used them. A quick tap flips between the last two.
- **This Desktop / All Desktops.** Two tabs at the top. It opens on the windows of the desktop you're on, and one key shows everything.
- **Goes anywhere.** Switching to a window on another desktop, a minimized window or a hidden app brings it forward and takes you there.
- **Stays out of the way.** A small menu bar app with no Dock icon, idling at 0% CPU and around 15 MB of memory.
- **Launch at login**, from Preferences.

## Shortcuts

| Keys | Action |
| --- | --- |
| <kbd>⌥ Option</kbd> + <kbd>Tab</kbd> | Open the switcher; tap Tab again to move forward |
| <kbd>⌥ Option</kbd> + <kbd>⇧ Shift</kbd> + <kbd>Tab</kbd> | Move backward |
| <kbd>⌥ Option</kbd> + <kbd>`</kbd> | Flip between This Desktop and All Desktops |
| Release <kbd>⌥ Option</kbd> | Switch to the highlighted window |
| <kbd>Esc</kbd> | Close without switching |

A quick tap-and-release switches straight to your previous window without showing the panel.

## Install

peek isn't notarized or on the App Store yet, so for now you build it yourself. You'll need macOS 26 and Xcode 26 or later.

```bash
git clone https://github.com/farukkandemir/peek.git
cd peek
xcodebuild build -project Peek.xcodeproj -scheme Peek -configuration Release -derivedDataPath build.noindex/ReleaseData
ditto build.noindex/ReleaseData/Build/Products/Release/peek.app /Applications/peek.app
open /Applications/peek.app
```

To sign it with your own Apple ID, open `Peek.xcodeproj` and pick your team under *Signing & Capabilities*.

## Permissions

On first launch, peek asks for two permissions in System Settings → Privacy & Security:

- **Accessibility**, to see your windows and bring them forward.
- **Screen Recording**, to draw window thumbnails and read titles.

The Preferences window shows the status of each and links straight to the right setting. Nothing leaves your Mac.

## How it works

The window list comes from the window server, combined with Accessibility to tell real windows from helpers, toolbars and popovers. Thumbnails are taken with ScreenCaptureKit at the tile's size and reused for a few seconds, so opening the switcher twice in a row doesn't take them again.

macOS has no public way to find which desktop a window is on, or to reach windows on other desktops, so peek uses a few private SkyLight calls (`Peek/Private/`). This is the same approach used by open-source switchers like [AltTab](https://github.com/lwouis/alt-tab-macos). It means a future macOS update could break something.

## Development

```bash
# Unit tests (Swift Testing)
xcodebuild test -project Peek.xcodeproj -scheme Peek -derivedDataPath build.noindex/DerivedData -only-testing:PeekTests

# UI tests (XCUITest), using a fake window list instead of your real windows
xcodebuild test -project Peek.xcodeproj -scheme Peek -derivedDataPath build.noindex/DerivedData -only-testing:PeekUITests
```

UI tests drive real key presses, so leave the keyboard alone while they run. They also quit any running peek.

- `SPEC.md`: what peek should do
- `DECISIONS.md`: the decisions behind it, the build plan and manual test checklists
- `Tools/MakeIcons.swift`: draws the app and menu bar icons (`swift Tools/MakeIcons.swift`)
- `docs/switcher.png`: retaken by a UI test that opens the real switcher over made-up windows (see `PeekUITests/ShowcaseScreenshot.swift`)

## Roadmap

- Replace Cmd+Tab itself (peek uses Option+Tab for now)
- Dock previews: hover an app in the Dock to see its windows (work in progress on `wip/dock-preview`)
