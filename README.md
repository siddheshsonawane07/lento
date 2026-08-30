# Lento

A photo screensaver for macOS with the one control Apple doesn't give you:
**how long each photo stays on screen.**

Built and tested on macOS 26.6.2 (Tahoe), Apple Silicon.

```bash
cd Lento && ./build.sh install
```

Then launch **Lento** from Applications. It lives in the menu bar — no Dock icon.
Click the icon → **Settings…** to pick a folder and set the interval.

---

## Why this exists

macOS's built-in photo slideshow cycles images every second or two, and there is
no setting anywhere to change it. That isn't an option you're failing to find:

- The screensaver in use is `iLifeSlideshows.appex`, and its durations are
  compiled into the style bundles under
  `/System/Library/PrivateFrameworks/Slideshows.framework/…/Styles/*.mrbStyle`.
  All twelve styles were checked — **no duration keys exist**, and `/System` is
  SIP-protected regardless.
- Writing a classic `.saver` plugin instead is a dead end on Tahoe. Apple removed
  the Screen Saver pane from System Settings (it's a modal inside **Wallpaper**
  now), the URL `x-apple.systempreferences:com.apple.ScreenSaver-Settings.extension`
  no longer resolves, and the new screensaver engine is private to Apple.

So Lento is an ordinary app. It sits in the menu bar, watches for idle, and takes
over the screen itself.

## Settings

| Setting | Default | Notes |
|---|---|---|
| Photos | — | Any folder, scanned recursively |
| Seconds each | 12s | 2–120. The reason this exists |
| Start after | 5 min | Idle time before it takes over |
| Shuffle order | on | Every photo shown once before any repeat |
| Slow zoom | on | Ken Burns drift, so long holds aren't static |
| Show clock | off | Bottom-right |
| Start automatically when idle | on | Uncheck for manual-only |
| Launch at login | off | Via `SMAppService` |

Move the mouse or press a key to exit — see below for when that also locks the
screen. Formats: jpg, jpeg, png, heic, heif, gif, tiff, bmp, webp.

## Screen saver, sleep and locking

Turn macOS's own screen saver off first, or you get two of them stacked. Both
run off the same idle clock, and a slideshow window is not user activity, so the
system saver fires first and Lento comes up on top of it:

```bash
defaults -currentHost write com.apple.screensaver idleTime -int 0
```

While the slideshow is up Lento holds a display-sleep assertion, so nothing can
layer over it. It gives the screen back at the moment the display would have
slept anyway, and sleeps it then — which macOS locks according to your own
screen-lock delay. Dismissing a slideshow that started *on its own* locks
immediately, straight to the password prompt with nothing blanked; one you
started yourself from the menu does not lock at all.

Keep **Start after** below your display-sleep timeout
(`pmset -g | grep displaysleep`). If the display would sleep first there is no
window to show photos in, and the slideshow ends the moment it starts.

## Triggering it

```bash
open lento://start
```

Also `lento://stop` and `lento://settings`. Bind any of them to a hotkey with
Shortcuts or Raycast.

**Not** `open -a Lento --args --start` — macOS only delivers `--args` on a *cold*
launch, so for a resident menu-bar app they are silently dropped and nothing
happens. See [CLAUDE.md](CLAUDE.md) for the full list of platform traps.

## Where to keep photos

**Somewhere outside Downloads, Documents and Desktop** — those are protected by
Files & Folders privacy, and a scan of one blocks on a permission prompt.
`~/Lento Photos` works well.

If you do want a protected folder, pick it with **Choose Folder…** in Settings
rather than setting the path any other way; the open panel grants access through
Powerbox and the bookmark keeps it.

## Repository layout

```
Lento/                   the app — this is the project
archive/nocturne-saver/  an abandoned .saver experiment, kept for its notes
```

`archive/nocturne-saver/` is a generative aurora-and-clock screen saver built as
a classic `.saver` bundle before the Tahoe findings above ruled that route out.
It builds and runs, but macOS 26 will not list it. It is kept because its
[README](archive/nocturne-saver/README.md) documents the `legacyScreenSaver`
lifecycle bugs and the workarounds they need, which is hard-won and not written
down in many places.

## Tests

```bash
cd Lento
swiftc -O -o build/coretest Tools/coretest.swift && ./build/coretest
```

Covers folder scanning, `.DS_Store` exclusion, the no-repeat guarantee across two
full passes, decoding every image, and the pixel cap.

`Tools/viewtest/` renders real photos through the real `SlideshowView` and writes
PNGs — verifies aspect-fit and the crossfade without needing screen-recording
permission. `Tools/settingstest/` lays out the settings window offscreen and
asserts no ambiguous constraints. `Tools/windowcheck/` reports on-screen window
geometry and level, which is how the slideshow is verified to actually appear.

## Limitations

- **Folders only, not Photos.app albums.** Album access needs the PhotosUI
  entitlement and a signed app.
- **Ad-hoc signed, arm64 only.** Fine locally; won't run elsewhere without
  notarising.
- No video support.

## License

MIT — see [LICENSE](LICENSE). The photos you point it at are your own business;
none are included here.
