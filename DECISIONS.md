# Peek — Decisions & Plan

Answers to questions SPEC.md doesn't cover. SPEC.md stays the source for *what* to build; this file records *how* we decided the open details.

## Decisions (2026-11-28)

- **macOS version:** macOS 26 and newer only.
- **Who uses it:** just me for now. No App Store, no notarization yet. Builds are signed with my Apple Development certificate so permissions don't reset on every build.
- **Window order:** most recently used first, like Windows. On open, the highlight starts on the *previous* window, so a quick Cmd+Tab flips between the last two.
- **Backwards:** Cmd+Shift+Tab moves the highlight backwards.
- **Switching desktop tabs:** while holding Cmd, press **`** (key above Tab) to flip between This Desktop and All Desktops. Clicking a tab also works.
- **Shortcut (2026-11-30):** the switcher stays on **Option+Tab** (Option+Shift+Tab backwards, Option+` for tabs); Apple's Cmd+Tab is left alone. SPEC.md's "replaces Cmd+Tab" is deferred: step 7 moved to Later, to revisit after using Peek day to day. Where this file says Cmd below, read Option.
- **Desktop tabs (2026-11-29):** every open starts on This Desktop. A minimized window belongs to the desktop Peek last saw it on (Peek notes a window's desktop when it gets focus and when the switcher opens); if Peek never saw it, it shows under This Desktop. A quick tap-and-release (no panel) still flips to the previous window on *any* desktop.
- **Dock preview (2026-11-30):** shows all of that app's windows (every desktop, minimized, hidden), most recently used first like the switcher, wrapping after 6 per row. It stays open while the mouse is on the icon, the preview, or the gap between them (checked by where the mouse really is, every 0.1 s). With a preview open, moving to another app icon switches the preview at once (no second 0.3 s wait). Folders, the Trash and apps that aren't running close it.
- **Which windows show:** normal windows, minimized windows, windows of hidden apps, and fullscreen apps. Apps with no open windows are skipped.
- **Monitors:** single monitor only for now.
- **Dock previews:** appear after the mouse rests on a Dock icon for 0.2 s (was 0.3 s; changed 2026-11-30 to match DockDoor, felt slow). Apps with no open windows show no preview.
- **Dock preview feel (2026-11-30, after trying it):** Windows-like: fades in while rising 8 pt (0.18 s), glides to the next icon when you move along the Dock (0.2 s), fades out (0.2 s). Pictures start being taken the moment the mouse lands on an icon, and the switcher's last pictures fill in until then. An auto-hiding Dock is held up while the preview is open (DockDoor's technique), and the preview is placed where the Dock settles, not where it is mid-slide.
- **Menu bar icon:** Quit Peek and Preferences. (Quit would also turn Apple's Cmd+Tab back on, once step 7 is done.)
- **Preferences (v1):** Launch at login, and permission status (Accessibility, Screen Recording) with a button to open System Settings. Nothing else.

## Later (polish, after v1 works)

- Size options (thumbnail size etc.) and other look-and-feel settings, like AltTab/DockDoor offer.
- Move to Cmd+Tab (was build step 7): turn off Apple's; restore it on quit and after a crash. Only if Option+Tab stops feeling right.
- Dock preview extras from Windows: a close (X) button on each picture, and showing the full window while the mouse rests on its picture (Aero Peek).
- Speed pass: make opening and moving even faster than it is at step 4 (measure first, e.g. time from Tab to panel on screen).

## Build plan

Each step must run and be tested before moving on.

1. [x] Empty menu bar app that asks for both permissions and shows whether each is granted.
2. [x] Window list: debug window listing every window (app, title, which desktop).
3. [x] Thumbnails: saved pictures in the debug list; check speed with 20+ windows.
4. [x] Switcher on a safe test shortcut (Option+Tab): hold, tap, release, window comes forward.
5. [x] Reliable focusing: other desktops, minimized windows, multi-window apps.
6. [x] This Desktop / All Desktops tabs.
7. [—] Move to Cmd+Tab: moved to Later (2026-11-30); the switcher stays on Option+Tab.
8. [x] Dock hover detection (log only); survives `killall Dock`.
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

### Step 3 — thumbnails (in the debug window)

Open menu bar icon → Window List (Debug). The line under the summary shows how many thumbnails exist and how long the last refresh took.

1. Every window in the list has a picture, and each picture matches its window (including windows on other desktops).
2. Minimized windows show a real picture of the window, not a blank or black box.
3. A full-screen app's window gets a picture, also when you're on another desktop.
4. Open 20+ windows (e.g. many Finder/TextEdit windows across desktops), press Cmd+R: the list appears at once, pictures fill in, and "last refresh" stays around a second or less.
5. Change what's in a window (scroll a page), press Cmd+R: its picture updates. While capturing, the old picture stays.
6. Close a window, press Cmd+R: its row and picture are gone.
7. Pictures look sharp, with no cursor and no shadow.
8. Thin or odd pictures (e.g. a 640×55 Chrome strip): tell me which app; it may be a non-window that slipped through.

### Step 4 — switcher on Option+Tab

Focusing works for windows on this desktop; other desktops and minimized windows are step 5.

1. Hold Option, tap Tab: after a moment a panel with window pictures, app icons and titles appears in the middle of the screen.
2. Each Tab moves the highlight; Option+Shift+Tab moves it back. It wraps around at the ends.
3. Release Option: the highlighted window comes to the front and gets the keyboard.
4. A quick Option+Tab (tap and release) flips between your last two windows, with no panel flash. Do it twice: you're back where you started.
5. Escape while holding Option closes the panel and switches nothing.
6. While the panel is open, the app in front keeps its focus (its menu bar stays).
7. Typing Tab, Option+letters (e.g. Option+E for accents) and Cmd+Tab all still work normally.
8. It feels instant: no lag when opening or moving.
9. Switch windows by clicking them, then Option+Tab: the order follows what you used most recently.

### Step 5 — reliable focusing

Use Option+Tab, pick the window, release Option.

1. A window on another desktop: macOS switches to that desktop and the window is in front, ready to type in.
2. A full-screen app (its own desktop): switches to it.
3. A minimized window: comes back out of the Dock, in front.
4. A hidden app (Cmd+H): shows again, with the picked window in front.
5. An app with several windows (e.g. 3 Finder windows): exactly the picked one comes forward, not just the app.
6. Two apps on different desktops: quick Option+Tab flips between them, switching desktops each time.
7. After switching, the keyboard goes to the picked window (type and check).
8. Windows on this desktop still switch as before (no regression).

### Step 6 — This Desktop / All Desktops tabs

Hold Option the whole time.

1. Option+Tab: the panel has **This Desktop | All Desktops** at the top; This Desktop is selected.
2. This Desktop shows only the windows on the desktop you're on.
3. Press the key above Tab (`): it flips to All Desktops (every window); press again to flip back.
4. Clicking a tab also flips, and the panel stays open.
5. In All Desktops, pick a window on another desktop and release: it switches there.
6. Go to another desktop, Option+Tab: This Desktop now shows that desktop's windows.
7. Click a window on desktop 2, minimize it, go to desktop 1, Option+Tab: it is not under This Desktop, but is under All Desktops. On desktop 2 it is under This Desktop.
8. On an empty desktop: "No windows on this desktop"; ` still shows All Desktops.
9. In a full-screen app, This Desktop shows just that app's window.
10. A hidden app (Cmd+H) on this desktop: its window is under This Desktop.
11. Quick Option+Tab still flips between your last two windows, also across desktops.
12. After flipping tabs, the panel resizes to fit and stays centered; nothing is cut off.

### Step 8 — Dock hover detection (log only)

In Terminal, run this and leave it open (it prints what Peek sees):
`/usr/bin/log stream --predicate 'subsystem == "com.farukkandemir.Peek" AND category == "dock"' --style compact --info`

1. Move the mouse slowly across the Dock: one "Dock hover: app(name: …)" line per icon, in order, with no repeats while resting on one icon.
2. A running app shows its pid (a number); an app that isn't running shows `pid: nil`.
3. Trash, folders and minimized windows show as `other(title: …)`.
4. Moving the mouse off the Dock prints "Dock hover: nothing".
5. With the Dock set to auto-hide, it still works once the Dock slides up.
6. Run `killall Dock`: within ~2 s you see "Disconnected" then "Connected", and hovering works again.
7. Change the Dock's size or position in System Settings → Desktop & Dock: hovering still logs (within ~2 s).
8. Rest on a not-running app's icon and click it to launch: a new line shows the same app with a pid.
9. Nothing else changes: no popups yet, Option+Tab works as before.

### Step 9 — Dock preview popup

1. Rest the mouse on a running app's Dock icon: after about 0.2 s a popup with its window pictures fades in, rising slightly, just above the icon. The pictures are there right away (not app icons first, except for a window never seen before).
2. Sliding quickly across the Dock shows no popups.
3. Move the mouse up into the popup: it stays open; each picture highlights under the mouse.
4. Click a picture: that exact window comes forward (also one on another desktop or minimized), and the popup closes.
5. Move the mouse away from both the icon and the popup: it fades out right away.
6. With a popup open, slide to another app's icon: the popup glides over to that app at once.
7. Apps with no open windows, apps that aren't running, folders and the Trash: no popup.
8. An app with several windows (e.g. 3 Finder windows): all show, most recent first; with more than 6 they wrap into a second row and all stay on screen.
9. Option+Tab still works, and its pictures aren't lost after using the Dock preview.
10. With the Dock on auto-hide: the popup sits just above the Dock (not overlapping it), the Dock stays up while the mouse is in the popup, and it slides away once the popup closes (also after clicking a picture). No flicker between apps.
11. With Dock magnification on, the popup sits above the magnified icon, not over it; moving the mouse across a wide popup doesn't make it jump to the app whose icon is underneath.

## Technical notes

- Private Apple APIs are needed (desktops/Spaces, turning off Apple's Cmd+Tab, cross-desktop focus). Keep them all in `Private/` so macOS updates break one place.
- Window pictures: AltTab measured ~650 ms each; on this Mac (macOS 26.6) they took 10–20 ms each (8 windows in 0.16 s). Still: always show saved pictures instantly and refresh in the background; never make the panel wait. Captures run one at a time.
- Switching to another desktop (found 2026-11-29 on macOS 26.6): `_SLPSSetFrontProcessWithOptions` (mode 0x200) brings the app forward but no longer switches desktops by itself. Raising the window's Accessibility element does, so Peek finds that element with `_AXUIElementCreateWithRemoteToken` and raises it.
- Use ScreenCaptureKit `captureScreenshot` (macOS 26). Stream-based one-shot calls (`captureSampleBuffer`, `captureImage`) create a capture stream per call, which AltTab tied to a WindowServer memory leak. Peek falls back to `captureImage` only when `captureScreenshot` fails (full-screen window on a desktop that isn't showing).
- Dock hover: the Dock marks the icon under the mouse as its list's selected child and posts `AXSelectedChildrenChanged` on that list (checked on macOS 26.6). Each icon's `AXURL` is its app bundle, matched to running apps by bundle URL. Peek checks every 2 s that it is connected to the running Dock and that its list still answers, and reconnects if not. Calls into the Dock time out after 0.25 s. The hover is re-read when any app launches or quits, since the Dock announces nothing then.
- The window list is read on the main thread each time the switcher opens: measured 5–13 ms (60 ms the first time) on this Mac, so it stays there for now. A frozen app can add up to 0.25 s per read (Accessibility timeout); revisit if opening ever feels slow. Switching (focus) runs on its own background queue (a minimized window's raise can take ~0.4 s); the switcher remembers the window it just switched to for 1 s so a quick flip back isn't confused while macOS catches up.
- Accessibility only sees windows on the current desktop, so windows on other desktops skip the window-type check. AltTab works around this with the private `_AXUIElementCreateWithRemoteToken`. Decided 2026-11-29: wait; revisit if odd windows show up under All Desktops (step 6 check: none seen yet). Step 5 now uses the same trick, but only when switching to one window (found in ~3 ms).
- The key above Tab sends key code 50 on ANSI keyboards and 10 on ISO keyboards (e.g. Turkish); Peek accepts both while the switcher is open.
- Auto-hiding Dock (checked 2026-11-30 on macOS 26.6): while hidden, the Dock reports its icon list just below the screen (y = screen height); mid-slide, in between. So the preview takes only the icon's position along the Dock and puts it against the screen edge using the Dock's size. To hold the Dock up, Peek listens (listen-only event tap on the Dock's process) for the "mouse left" events the Dock gets and answers each with a pretend mouse move at the screen edge; on close it sends a pretend "mouse left". Auto-hide is read with the private `CoreDockGetAutoHideEnabled` (in `Private/`).
- The Dock preview has its own thumbnail store: sharing the switcher's would make each cancel the other's picture refresh.
