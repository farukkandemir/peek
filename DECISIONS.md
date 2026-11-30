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

1. [x] Empty menu bar app that asks for both permissions and shows whether each is granted.
2. [x] Window list: debug window listing every window (app, title, which desktop).
3. [ ] Thumbnails: saved pictures in the debug list; check speed with 20+ windows.
4. [ ] Switcher on a safe test shortcut (Option+Tab): hold, tap, release, window comes forward.
5. [ ] Reliable focusing: other desktops, minimized windows, multi-window apps.
6. [ ] This Desktop / All Desktops tabs.
7. [ ] Move to Cmd+Tab: turn off Apple's; restore it on quit and after a crash.
8. [ ] Dock hover detection (log only); survives `killall Dock`.
9. [ ] Dock preview popup with click-to-switch.
10. [ ] Polish: compact look, speed, edge cases. Add the "Launch at login" preference.

## Manual checklists

### Step 1 — menu bar app and permissions

Run with Xcode's Run button (Cmd+R) or open `build/DerivedData/Build/Products/Debug/Peek.app`.

1. Peek has no Dock icon; a Peek icon (two overlapping rectangles) appears in the menu bar.
2. With permissions missing, the Peek Preferences window opens by itself and shows both rows as "Not granted".
3. Accessibility "Grant Access" shows Apple's dialog; after allowing in System Settings, the row turns "Granted" within about a second, without restarting Peek.
4. Screen Recording "Grant Access" opens the Screen Recording page in System Settings with Peek in the list; after allowing (and reopening Peek if macOS asks), the row shows "Granted".
5. With both granted, relaunching Peek opens no window.
6. Menu bar icon → Preferences… opens the window in front of other apps.
7. Menu bar icon → Quit Peek quits it (icon disappears).
8. Rebuild and run again: both permissions are still granted.

### Step 2 — window list (debug window)

Run the Debug build, then menu bar icon → Window List (Debug). Press Cmd+R in that window to refresh.

1. Every window you have open, on every desktop, appears once. Nothing you'd not call a window appears.
2. Each window's Desktop column matches where it really is (Desktop 1, 2, …; Full Screen for a full-screen app).
3. The summary line names the desktop you're on. Switch desktops, refresh: it updates.
4. Minimize a window, refresh: it shows "Minimized".
5. Hide an app (Cmd+H), refresh: its windows are still listed.
6. Put an app in full screen, refresh: its window shows "Full Screen".
7. Titles match the real window titles (some apps, like Messages, report no title).
8. "Show filtered out": skim the reasons; no real window should be in that list.
9. Hide an app whose window is on *another* desktop, refresh: its window is still listed.
10. Set a window to appear on all desktops (right-click its Dock icon → Options → All Desktops), refresh: it shows "All Desktops".

## Technical notes

- Private Apple APIs are needed (desktops/Spaces, turning off Apple's Cmd+Tab, cross-desktop focus). Keep them all in `Private/` so macOS updates break one place.
- Window pictures are slow (~650 ms each on macOS 26). Always show saved pictures instantly and refresh in the background; never make the panel wait.
- Use ScreenCaptureKit `captureScreenshot` (not `captureSampleBuffer`, which leaks WindowServer memory). Fullscreen windows on an inactive desktop need `captureSampleBuffer`.
- Dock hover: watch the Dock's Accessibility tree; reconnect when the Dock restarts.
- The window list is read on the main thread (fine for the debug window). Move it off the main thread before the switcher depends on it (step 4), since a slow app can delay each read.
- Accessibility only sees windows on the current desktop, so windows on other desktops skip the window-type check. AltTab works around this with the private `_AXUIElementCreateWithRemoteToken`. Decided 2026-11-29: wait; revisit at step 6 if odd windows show up on other desktops.
