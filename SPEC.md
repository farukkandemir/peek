# Peek — Spec

Windows-style window switching for macOS.

## v1

### 1. Cmd+Tab switcher
- Works like Windows Alt+Tab.
- Shows one thumbnail per **window** (not per app), each with a small app icon and the window title.
- Hold Cmd and tap Tab to move through the windows. Release Cmd to switch.
- Replaces the built-in Mac Cmd+Tab.

### 2. Desktop tabs
- Two tabs at the top of the switcher: **This Desktop | All Desktops**.
- Opens on **This Desktop** by default.

### Look & feel
- Small icons, clean and compact.
- Smooth and fast.

## v2 (maybe)
- Dock previews: hovering an app in the Dock shows previews of its windows, like the Windows taskbar; clicking a preview switches to that window. (Moved here 2026-11-30; work in progress saved on branch `wip/dock-preview`.)
- Drag a window thumbnail onto another desktop to move it there, but only if we can make it smooth.
