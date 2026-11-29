# Peek — Decisions & Plan

Answers to questions SPEC.md doesn't cover. SPEC.md stays the source for *what* to build; this file records *how* we decided the open details.

## Decisions (2026-11-28)

- **macOS version:** macOS 26 and newer only.
- **Who uses it:** just me for now. No App Store, no notarization yet. Builds are signed with my Apple Development certificate so permissions don't reset on every build.
- **Window order:** most recently used first, like Windows. On open, the highlight starts on the *previous* window, so a quick Cmd+Tab flips between the last two.
- **Backwards:** Cmd+Shift+Tab moves the highlight backwards.
- **Switching desktop tabs:** while holding Cmd, press **`** (key above Tab) to flip between This Desktop and All Desktops. Clicking a tab also works.
- **Which windows show:** normal windows, minimized windows, windows of hidden apps, and fullscreen apps. Apps with no open windows are skipped.
- **Monitors:** single monitor only for now.
- **Dock previews:** appear after the mouse rests on a Dock icon for 0.3 s. Apps with no open windows show no preview.
- **Menu bar icon:** Quit Peek (which also turns Apple's Cmd+Tab back on) and Preferences.
- **Preferences (v1):** Launch at login, and permission status (Accessibility, Screen Recording) with a button to open System Settings. Nothing else.

## Later (polish, after v1 works)

- Size options (thumbnail size etc.) and other look-and-feel settings, like AltTab/DockDoor offer.

## Build plan

Each step must run and be tested before moving on.

1. [ ] Empty menu bar app that asks for both permissions and shows whether each is granted.
2. [ ] Window list: debug window listing every window (app, title, which desktop).
3. [ ] Thumbnails: saved pictures in the debug list; check speed with 20+ windows.
4. [ ] Switcher on a safe test shortcut (Option+Tab): hold, tap, release, window comes forward.
5. [ ] Reliable focusing: other desktops, minimized windows, multi-window apps.
6. [ ] This Desktop / All Desktops tabs.
7. [ ] Move to Cmd+Tab: turn off Apple's; restore it on quit and after a crash.
8. [ ] Dock hover detection (log only); survives `killall Dock`.
9. [ ] Dock preview popup with click-to-switch.
10. [ ] Polish: compact look, speed, edge cases.

## Technical notes

- Private Apple APIs are needed (desktops/Spaces, turning off Apple's Cmd+Tab, cross-desktop focus). Keep them all in `Private/` so macOS updates break one place.
- Window pictures are slow (~650 ms each on macOS 26). Always show saved pictures instantly and refresh in the background; never make the panel wait.
- Use ScreenCaptureKit `captureScreenshot` (not `captureSampleBuffer`, which leaks WindowServer memory). Fullscreen windows on an inactive desktop need `captureSampleBuffer`.
- Dock hover: watch the Dock's Accessibility tree; reconnect when the Dock restarts.
