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
- **Dock previews (2026-11-30):** moved to SPEC.md's "v2 (maybe)". Step 9 was nearly done (all tests passing, not yet checked on the real Dock); it is saved as one commit on branch `wip/dock-preview`, with its decisions, checklist and notes (auto-hide Dock hold, Windows-style fade/glide, early pictures) in that branch's DECISIONS.md. Picking it up again: merge that branch, then finish its real-Dock check. The Dock hover detection from step 8 stays in main's code (`Peek/Dock/`) but isn't started (2026-11-30, step 10a): it only logged, and cost idle work (a Dock check every 2 s, a wake-up on every Dock hover). Dock previews would start it again.
- **Pictures (2026-11-30):** a window isn't recaptured if it was tried less than 5 s ago (also when that capture failed), so a quick second Option+Tab reuses its pictures. A quick tap-and-release stops taking pictures, since no one sees them. Pictures are kept at most 320×220 pixels, the tile's size on a Retina screen (was 640×400: ~1 MB per window, now ~0.3 MB). The debug window's Cmd+R always retakes.
- **Step 10b scope (2026-11-30):** opening speed is fine (window list 4–11 ms, drawing 2–3 ms, plus the deliberate 0.1 s); no speed work. Edge cases: (1) too many windows for the screen: tiles keep their size, the panel stops at the screen's height and scrolls, keeping the highlighted window in view; (2) a window closing while the switcher is open: while the panel is up, Peek checks every 0.5 s and drops closed windows' tiles; picking a window that closed since then brings its app forward instead (nothing if the app quit). Known gap: a few apps (e.g. Messages, Music) only hide a window when you close it, so the window server still lists it and its tile stays until the next open (the next open's list is right).
- **Which windows show:** normal windows, minimized windows, windows of hidden apps, and fullscreen apps. Apps with no open windows are skipped.
- **Monitors:** single monitor only for now.
- **Dock previews:** appear after the mouse rests on a Dock icon for 0.3 s. Apps with no open windows show no preview.
- **Menu bar icon:** Quit Peek and Preferences. (Quit would also turn Apple's Cmd+Tab back on, once step 7 is done.)
- **Preferences (v1):** Launch at login, and permission status (Accessibility, Screen Recording) with a button to open System Settings. Nothing else.
- **Launch at login (2026-12-01, step 10c):** a switch at the top of Preferences, off until you turn it on. It uses Apple's login item API (`SMAppService.mainApp`), which adds the copy of Peek that is running (the installed copy in `/Applications/peek.app`) to System Settings → General → Login Items. If you turn Peek off there, the switch stays on with a short note and an "Open Login Items" button; if macOS refuses a change, the switch snaps back and shows why. While Preferences is open it re-reads the setting every second, so changes made in System Settings show up.
- **Icons (2026-12-02):** design "D, Desktop fan": three white windows fanned out on orange. The menu bar icon is the same three windows in one color (macOS tints it for light and dark menu bars). Both are drawn by `Tools/MakeIcons.swift` (run `swift Tools/MakeIcons.swift` from the repo root after changing it) into `Peek/Assets.xcassets`. macOS 26 shows the app icon in its normal shape with its own glass edge, so no Icon Composer file for now.
- **Name and install (2026-12-03):** the app is called **peek** (lower case): file `peek.app`, menu bar, Preferences and Login Items. The bundle ID stays `com.farukkandemir.Peek` (so permissions and settings carry over), and the Xcode target, scheme and code module keep the name Peek. The everyday copy is a Release build in `/Applications/peek.app`; update it with `xcodebuild build -project Peek.xcodeproj -scheme Peek -configuration Release -derivedDataPath build.noindex/ReleaseData`, quit peek, then `ditto build.noindex/ReleaseData/Build/Products/Release/peek.app /Applications/peek.app`. Builds live in `build.noindex/` (the `.noindex` ending keeps Spotlight from listing the build copies as apps). Tests use the Debug build in `build.noindex/DerivedData` and quit the running peek, so reopen it from Applications after running tests.
- **README screenshot (2026-12-03):** `docs/switcher.png` is taken by a UI test, not by hand. With `-PeekShowcase YES` (Debug builds only, `Peek/Debug/Showcase.swift`) peek shows six made-up windows with drawn pictures and real app icons over a drawn wallpaper; the switcher itself is the real one. Retake it with `TEST_RUNNER_PEEK_SHOWCASE=1 xcodebuild test -project Peek.xcodeproj -scheme Peek -derivedDataPath build.noindex/DerivedData -only-testing:PeekUITests/ShowcaseScreenshot`, then copy the file it prints ("Wrote …") to `docs/switcher.png`. The test is skipped in normal runs.

## Later (polish, after v1 works)

- Size options (thumbnail size etc.) and other look-and-feel settings, like AltTab/DockDoor offer.
- Move to Cmd+Tab (was build step 7): turn off Apple's; restore it on quit and after a crash. Only if Option+Tab stops feeling right.
- Closing a window in apps that only hide it (Messages, Music): drop its tile while the switcher is open too (step 10b only notices windows that are really destroyed).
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
9. [—] Dock preview popup: moved to v2 (maybe) (2026-11-30); work saved on branch `wip/dock-preview`.
10. [x] Polish, split into parts (2026-11-30), each with the full Definition of done:
    - [x] 10a. Resources: CPU, memory, leaks.
    - [x] 10b. Speed and edge cases. (The look is fine as is; no compact-look work unless something comes up.)
    - [x] 10c. "Launch at login" preference (last, 2026-11-30).

## Manual checklists

### Step 10c — launch at login

1. Menu bar icon → Preferences…: "Launch at login" is off at first.
2. Turn it on: Peek appears in System Settings → General → Login Items ("Open at Login").
3. With it on, log out and back in (or restart): Peek starts on its own, with its menu bar icon.
4. With Preferences open, turn Peek off in Login Items: within about a second, Peek's switch shows the note and "Open Login Items"; the button opens that page.
5. Turn the switch off: Peek disappears from Login Items.
6. Leave it the way you want it. (It points at this build; if you later move Peek, e.g. into Applications, turn it off and on again from the new copy.)

### Step 10a — resources

1. Use Peek normally for a while (Option+Tab many times, switch desktops). Then in Terminal: `footprint $(pgrep -x peek) | head -3` stays roughly the same (tens of MB), not climbing.
2. `top -l 2 -s 5 -pid $(pgrep -x peek) -stats cpu,mem` while idle: CPU 0.0.
3. Two Option+Tabs within a few seconds: pictures are still right (the second reuses the first's).
4. Change a window's content, wait 5 s, Option+Tab: its picture updates.
5. Hold Option+Tab and flip This Desktop / All Desktops with ` many times: the panel changes size centered, with no flash of a bigger or off-center panel.
6. Pictures still look sharp (they are smaller now).
7. Many quick Option+Tab taps in a row: no slowdown, flips still work.
8. The Dock watcher is off: `/usr/bin/log stream --predicate 'subsystem == "com.farukkandemir.Peek" AND category == "dock"'` prints nothing while hovering the Dock.

### Step 10b — edge cases

1. Open 35+ windows (e.g. Finder windows: Cmd+N many times), Option+Tab → All Desktops: the panel fits on the screen and scrolls; the highlighted window is always visible while tapping Tab through all of them, also past the end (wrap to the top) and with Option+Shift+Tab.
2. With few windows, the panel looks exactly as before (no scroll area).
3. Hold Option+Tab with the panel open, close a window with the mouse… (or quit an app from the Dock with right-click → Quit): within half a second its tile disappears and the panel resizes, centered.
4. Close the highlighted window's app while the panel is open, release Option: nothing odd happens (no error, no stuck panel).
5. Option+Tab works normally afterwards.
6. With 35+ windows: scroll the panel with the mouse wheel, then tap Tab: the highlight comes back into view.
7. Change the screen resolution (or move the Dock) and open the switcher with many windows: it still fits.

### Fix — helper windows from other desktops (2026-11-30)

1. Chrome open on Desktop 3 (with the address bar used at least once), Messages too. Go to Desktop 1, wait a second, Option+Tab, press ` for All Desktops: exactly one Chrome tile for each real Chrome window.
2. On Desktop 3, Option+Tab: still one Chrome and Messages, as before.
3. A real window on another desktop (e.g. a second Chrome window on Desktop 2) still shows under All Desktops, and switching to it works.
4. Open a new Chrome window on Desktop 2, go to Desktop 1, Option+Tab: it shows (at once, or at the latest on the next open).
5. Option+Tab still opens instantly.
6. A frozen app keeps its windows: with a window of some app on Desktop 2, run `kill -STOP <pid>` on it, go to Desktop 1, Option+Tab → All Desktops: its window still shows. `kill -CONT <pid>` afterwards.
7. Desktop swipes stay smooth.

### Step 1 — menu bar app and permissions

Run with Xcode's Run button (Cmd+R) or open `build.noindex/DerivedData/Build/Products/Debug/peek.app`.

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

## Technical notes

- Private Apple APIs are needed (desktops/Spaces, turning off Apple's Cmd+Tab, cross-desktop focus). Keep them all in `Private/` so macOS updates break one place.
- Window pictures: AltTab measured ~650 ms each; on this Mac (macOS 26.6) they took 10–20 ms each (8 windows in 0.16 s). Still: always show saved pictures instantly and refresh in the background; never make the panel wait. Captures run one at a time.
- Switching to another desktop (found 2026-11-29 on macOS 26.6): `_SLPSSetFrontProcessWithOptions` (mode 0x200) brings the app forward but no longer switches desktops by itself. Raising the window's Accessibility element does, so Peek finds that element with `_AXUIElementCreateWithRemoteToken` and raises it.
- Resources (measured 2026-11-30, macOS 26.6): idle Peek uses 0% CPU, ~15–27 MB, ~7 wakeups/s. Reading the window list leaks nothing. Apple's `SCScreenshotManager.captureScreenshot` leaks one small dictionary (~112 bytes) per picture inside ScreenCaptureKit (`serializePropertiesWithScreenshotConfiguration` → `CGSizeCreateDictionaryRepresentation`); Peek can't fix that, so it takes fewer pictures (5 s rule). Soak test, 30 opens 1 s apart on 8 windows: 48 pictures instead of 240, ~4 KB leaked, memory flat. Check with `leaks <pid>` and `footprint <pid>`; run Peek with `open --env MallocStackLogging=1` to see where a leak comes from.
- Use ScreenCaptureKit `captureScreenshot` (macOS 26). Stream-based one-shot calls (`captureSampleBuffer`, `captureImage`) create a capture stream per call, which AltTab tied to a WindowServer memory leak. Peek falls back to `captureImage` only when `captureScreenshot` fails (full-screen window on a desktop that isn't showing).
- Dock hover: the Dock marks the icon under the mouse as its list's selected child and posts `AXSelectedChildrenChanged` on that list (checked on macOS 26.6). Each icon's `AXURL` is its app bundle, matched to running apps by bundle URL. Peek checks every 2 s that it is connected to the running Dock and that its list still answers, and reconnects if not. Calls into the Dock time out after 0.25 s. The hover is re-read when any app launches or quits, since the Dock announces nothing then.
- The window list is read on the main thread each time the switcher opens: measured 5–13 ms (60 ms the first time) on this Mac, so it stays there for now. A frozen app can add up to 0.25 s per read (Accessibility timeout); revisit if opening ever feels slow. Switching (focus) runs on its own background queue (a minimized window's raise can take ~0.4 s); the switcher remembers the window it just switched to for 1 s so a quick flip back isn't confused while macOS catches up.
- Accessibility only sees windows on the current desktop, so windows on other desktops skip the window-type check. AltTab works around this with the private `_AXUIElementCreateWithRemoteToken`. Decided 2026-11-29: wait; revisit if odd windows show up under All Desktops. Revisited 2026-11-30: Chrome's hidden 1041×89 helper window (no title; likely the address-bar dropdown) showed as a second Chrome from other desktops. Now each window on another desktop that Accessibility can't see is looked up with that trick, in the background (one at a time, up to 1 s each), and a clear answer is remembered until the window closes: found → judged by its subrole like any window; not found while the app answered every try, and the window has no title → dropped. Anything unclear (app too slow or frozen, subrole unreadable, a titled window not found) is not remembered, so the window stays shown; it is tried again a minute later (each try can keep the app busy for 1 s). What Accessibility lists on the current desktop replaces an earlier answer. Checks start once Accessibility works and 0.7 s after each desktop change (after the slide; reading the list costs 5–13 ms on the main thread), so they're usually done before the switcher opens. A real Chrome window took 0.16–0.26 s to find; a helper uses the whole budget.
- Switcher panel sizing (2026-11-30): the SwiftUI content must not resize the panel itself (`sizingOptions = []`): it grew the panel from its corner on a tab flip, and the re-centering one screen update later showed as a flash. Peek measures the content from the model at once (a throwaway `NSHostingController.sizeThatFits`) and sets size and position in one step, without an immediate redraw.
- The key above Tab sends key code 50 on ANSI keyboards and 10 on ISO keyboards (e.g. Turkish); Peek accepts both while the switcher is open.
