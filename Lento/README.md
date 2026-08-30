# Lento

A photo screensaver for macOS with the one control Apple doesn't give you:
**how long each photo stays on screen.**

Built and tested on macOS 26.6.2 (Tahoe), Apple Silicon.

## Why this exists

macOS's built-in photo slideshow (`iLifeSlideshows.appex`) cycles photos every
second or two and offers no way to change it. That isn't a setting you're
missing — the durations are compiled into the style bundles under
`/System/Library/PrivateFrameworks/Slideshows.framework/…/Styles/*.mrbStyle`,
which have no duration keys and sit behind SIP. There is nothing to configure.

Doing it as a classic `.saver` plugin is also a dead end on Tahoe: Apple removed
the Screen Saver pane from System Settings (it's a modal inside **Wallpaper**
now), and the new screensaver engine is private. Third-party savers are on the
way out.

So Lento is a normal app. It sits in the menu bar, watches for idle, and takes
over the screen itself.

## Install

```bash
./build.sh install
```

Launch **Lento** from Applications. It appears in the menu bar (no Dock icon).

## Settings

| Setting | Default | Notes |
|---|---|---|
| Photos | — | Any folder; scanned recursively |
| Seconds each | 12s | 2–120. The reason this app exists |
| Start after | 5 min | Idle time before it takes over |
| Shuffle order | on | Every photo shown once before any repeat |
| Slow zoom | on | Ken Burns drift, so long holds aren't static |
| Show clock | off | Bottom-right |
| Start automatically when idle | on | Uncheck for manual-only |
| Launch at login | off | Via `SMAppService` |

Move the mouse or press a key to exit — see below for when that also locks the
screen. Formats: jpg, jpeg, png, heic, heif, gif, tiff, bmp, webp.

## macOS's own screen saver, sleep and locking

**Turn the system screen saver off**, or you get two of them:

```bash
defaults -currentHost write com.apple.screensaver idleTime -int 0
```

Both run off the same idle clock, and a slideshow window is not user activity —
so with the system saver at 2 minutes and Lento at 5, the system one wins the
race every time and Lento layers on top of it. Two savers stacked, both needing
dismissal. macOS 26 has no Screen Saver pane to do this in, so `defaults` is the
lever; read it back with
`defaults -currentHost read com.apple.screensaver idleTime`.

While the slideshow is up, Lento holds an idle-display-sleep assertion, so
nothing can surface over it:

```bash
pmset -g assertions | grep Lento
#  pid 82461(Lento): PreventUserIdleDisplaySleep named: "Lento slideshow on screen"
```

It is released the instant the slideshow stops.

**Lento gives the screen back at the moment the display would have slept
anyway** — it tears down and then sleeps the display. The deadline is the
display-sleep timeout for whichever power source is active, measured against the
*system* idle clock, because that is the clock powerd would have used. So:

- Keep **Start after** below your display-sleep timeout
  (`pmset -g | grep displaysleep`). If the display would sleep first there is no
  window to show anything in, and the slideshow ends the moment it starts. On
  battery, where the timeout is usually much shorter, this is easy to trip.
- With display sleep set to Never, the slideshow runs until dismissed.

**The slideshow window is not a lock screen.** It is an ordinary borderless
window at shield level, and anyone can dismiss it onto your desktop. So a run
that started *on its own* locks the screen when dismissed, while a run you
started from the menu does not — you are sitting right there. That lock is the
one the Lock Screen menu item gives you: the password prompt appears at once,
with nothing blanked.

The display-sleep deadline is different. There the screen genuinely should go
off, so it sleeps, and macOS applies whatever lock delay you have set:

```bash
sysadminctl -screenLock status
```

If that reports a delay rather than `immediate`, the deadline sleeps the screen
but does not lock it until the delay passes. Dismissal locks either way.

Sleeping the display was the first approach for both, and it is worth knowing
why it is not: macOS ignores input for about five seconds after the screen goes
off, so dismissing a slideshow meant black, a pause, then a second keypress
before the password prompt.

## Where to keep your photos

**`~/Lento Photos`** — a plain folder in your home directory, with no privacy
prompt attached. That is what this install is pointed at.

macOS protects **Downloads, Documents and Desktop** behind Files & Folders
privacy. If you point Lento at one of those by writing the path into defaults,
the scan blocks on a permission prompt and no photos ever appear. Keeping the
folder outside that set sidesteps the whole problem: the scan of 13 photos in
`~/Lento Photos` takes about 2ms, where the same scan of `~/Downloads` hung
indefinitely.

If you do want a protected folder, **pick it with "Choose Folder…" in
Settings** rather than setting the path any other way. The open panel grants
access through Powerbox, and the security-scoped bookmark keeps that grant
across launches. Failing that: System Settings ▸ Privacy & Security ▸
Files and Folders ▸ Lento.

If a scan takes more than 6 seconds Lento stops waiting and says so, rather
than sitting there looking broken.

## Starting it manually

```bash
open lento://start
```

Also `lento://stop` and `lento://settings`. Bind any of them to a hotkey with
Shortcuts or Raycast.

**Do not use `open -a Lento --args --start`.** macOS only delivers `--args` on a
*cold* launch; if Lento is already running (the normal state for a menu-bar app)
the arguments are silently dropped and nothing happens. The URL scheme works
either way. So does invoking the binary directly, which signals the resident
instance over a distributed notification and exits:

```bash
/Applications/Lento.app/Contents/MacOS/Lento --start
```

## Troubleshooting

Lento logs to `~/Library/Logs/Lento.log`. `NSLog` from an ad-hoc signed accessory
app does not reliably reach the unified log, so `log show` shows nothing — read
the file instead.

```bash
tail -f ~/Library/Logs/Lento.log
```

## Uninstall

```bash
pkill -x Lento; rm -rf /Applications/Lento.app
defaults delete com.siddhesh.Lento
```

## Layout

```
Sources/Prefs.swift               UserDefaults wrapper
Sources/PhotoLibrary.swift        folder scan + no-repeat shuffle
Sources/SlideshowView.swift       two CALayers, crossfade + Ken Burns
Sources/SlideshowController.swift fullscreen windows, timers, display-sleep
                                  deadline, input dismissal, locking
Sources/IdleWatcher.swift         CGEventSource idle polling
Sources/SettingsWindow.swift      the settings UI
Sources/main.swift                menu bar app
```

## Notes on the implementation

- **Decoding is capped.** Photos go through ImageIO's thumbnail path at the size
  of the largest display, not `NSImage`. A 40MP shot would otherwise put a
  full-size bitmap in memory every interval. `kCGImageSourceCreateThumbnailWithTransform`
  applies EXIF orientation, or phone photos arrive sideways.
- **One decode serves every display.** Multi-monitor shows the same photo on each.
- **Idle detection needs no permissions.** `CGEventSource.secondsSinceLastEventType`
  polled at 5s, rather than an event tap that would require Accessibility access.
- **Dismissal is measured in distance, not events.** A fullscreen window appearing
  under a stationary cursor makes macOS synthesise `mouseMoved`, which dismissed
  the slideshow ~1.5s after it started. The mouse must now travel >12pt; keys,
  clicks and scrolls still dismiss immediately. A 0.7s startup grace period
  remains on top of that.
- **Scanning runs off the main thread.** A protected folder blocks on a TCC
  prompt, and doing that on the main thread froze the whole app — menu bar
  included — with no way to recover.
- **A 10s cooldown after dismissal** stops IdleWatcher from relaunching a
  slideshow you just left, while system idle time is still above the threshold.
- **The display-sleep timeout is parsed from `pmset -g`.** There is no public
  API for reading it — IOKit's preference readers are not in the SDK. Releasing
  the assertion is not enough to darken the screen either, hence the explicit
  `pmset displaysleepnow`.
- **Locking on dismissal uses a private symbol.** `SACLockScreenImmediate` in
  `login.framework`, resolved through `dlsym` and falling back to sleeping the
  display if it ever goes away. There is no public API for locking the screen,
  and `CGSession -suspend` — the usual scripting answer — no longer exists on
  macOS 26.
- **Any stop that input did not cause would be undone in twelve seconds.** Idle
  only grows once the screen is off, so the display-sleep teardown immediately
  satisfied every condition for starting again: the slideshow rebuilt itself
  every twelve seconds behind a sleeping, locked display, forever, with nothing
  on screen to show it. `deadlineStopIdle` records the idle reading at that
  teardown and refuses a restart until it drops, which happens only when someone
  comes back.
- **Windows sit at `CGShieldingWindowLevel()`**, above the Dock and menu bar.

## Tests

```bash
swiftc -O -o build/coretest Tools/coretest.swift && ./build/coretest
```

Covers folder scanning, `.DS_Store` exclusion, the no-repeat guarantee across two
full passes, decoding every image, and the pixel cap.

`Tools/viewtest/` renders real photos through the real `SlideshowView` and writes
PNGs — verifies aspect-fit and the crossfade without screen-recording permission.
`Tools/settingstest/` lays out the settings window offscreen and asserts no
ambiguous constraints.

## Not done

- Photos.app albums aren't supported — folders only. Reading a Photos library
  needs the PhotosUI entitlement and a signed app.
- Ad-hoc signed and arm64-only. Fine here; won't run elsewhere without notarising.
