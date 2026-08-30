# CLAUDE.md — Lento

Menu-bar photo screensaver for macOS. The app is `Lento/`;
`archive/nocturne-saver/` is an abandoned `.saver` experiment kept for its notes.

This repo has **no vault entry** — it is not in the table in `protocol.md`, so
there are no session logs or `Docs/` for it. Say so rather than inventing a
project folder; offer to add one if it starts to warrant it.

## Build

```bash
cd Lento && ./build.sh install     # compile, ad-hoc sign, copy to /Applications
```

No Xcode project. `swiftc -emit-library -Xlinker -bundle` for the `.saver`,
plain `swiftc` for the app; the whole build is one script each. Keep it that way
unless there is a concrete reason not to.

## Platform facts that cost real time to find

These are not general Cocoa knowledge. Every one of them presented as "nothing
happens", with no error anywhere.

**`open -a App --args …` only delivers arguments on a cold launch.** For a
resident `LSUIElement` app the args are silently dropped and `open` still exits
0. Use the `lento://` URL scheme, or invoke the binary directly — a second
process detects the resident one, posts a distributed notification and exits.

**`application(_:open:)` alone is not reliably called for accessory apps.** The
`kAEGetURL` Apple Event is claimed explicitly in `applicationDidFinishLaunching`.
Keep both paths.

**`NSLog` from an ad-hoc signed accessory app does not reach the unified log.**
`log show` returns nothing while the app is plainly running, which makes
diagnosis actively misleading. Use `dlog()` → `~/Library/Logs/Lento.log`. The
file is capped at 256KB, newest half kept.

**Downloads, Documents and Desktop block on a TCC prompt.** A scan of
`~/Downloads` hung *indefinitely*; the same scan of an unprotected folder took
2ms. Scanning therefore runs off the main thread with a 6s watchdog — doing it on
the main thread froze the entire app, menu bar included, with no way to recover.
A path written into defaults carries no grant; only `NSOpenPanel` does.

**A fullscreen window appearing under a stationary cursor makes macOS synthesise
`mouseMoved`.** The slideshow dismissed itself ~1.5s after starting. Dismissal is
therefore measured as cursor *travel* (>12pt), not by an event arriving. Keys,
clicks and scrolls still dismiss immediately.

**macOS's own screen saver and display sleep keep counting while Lento is up,
and surface on top of it.** They run off the same idle clock, and a slideshow
window is not user activity — so with `com.apple.screensaver idleTime` at 120 and
`idleMinutes` at 5, the system saver wins the race every time and Lento layers
over it. The slideshow therefore holds `.idleDisplaySleepDisabled` for exactly
its own lifetime, and stops itself at the moment the display would have slept —
measured against the *system* idle clock, so a display that sleeps sooner than
`idleMinutes` leaves no window to show anything in. Releasing the assertion does
not blank the screen on its own; `pmset displaysleepnow` does. There is no public
API for reading the display-sleep timeout either — IOKit's preference readers are
not in the SDK — so that comes from parsing `pmset -g`.

**Any stop that input did not cause will be undone by `IdleWatcher` in twelve
seconds.** Idle only grows once the screen is off, so the deadline teardown
immediately satisfied every condition for starting again — the slideshow rebuilt
itself behind a sleeping, locked display, forever, and nothing on screen showed
it. `deadlineStopIdle` records the idle reading at that teardown and blocks a
restart until it drops, which only happens when someone comes back.

**macOS 26 removed the Screen Saver pane.** It is a modal inside Wallpaper
settings; `x-apple.systempreferences:com.apple.ScreenSaver-Settings.extension` no
longer resolves. The new engine is private, so third-party `.saver` bundles are a
dead end — that is why `archive/nocturne-saver/` is archived rather than shipped.

## Rules for changes here

- **Never do filesystem work on the main thread.** Any folder the user picks may
  be protected, network-mounted, or slow. Async plus a watchdog that reports.
- **Decode through ImageIO's thumbnail path, capped to the largest display.**
  Never `NSImage` a full-resolution photo every interval.
- **Adding a trigger means adding it to the URL router**, not a new CLI flag.
  Flags only work cold.
- **Verify on-screen behaviour with `Tools/windowcheck`**, not by assuming.
  `screencapture` needs a Screen Recording grant this environment does not have,
  so window geometry, level and alpha are the available ground truth — say so
  when reporting, rather than implying the pixels were seen.
- **The slideshow window is not a lock screen.** It is an ordinary borderless
  window at shield level, so dismissing it lands on the desktop. A run
  `IdleWatcher` started therefore locks on dismissal, through
  `SACLockScreenImmediate` in `login.framework` (private, `dlsym`, falls back to
  sleeping the display). A run the user started from the menu does not, because
  they are sitting there. Do not lock by sleeping the display: macOS ignores
  input for about five seconds afterwards, so dismissal meant black, a pause,
  then a second keypress before the password prompt.
- **Do not commit `build/`.** It holds signed binaries and rendered frames, and
  some frames contain third-party wallpaper art that must not be redistributed.

## Testing

`Tools/coretest.swift` is headless and fast — run it after touching
`PhotoLibrary` or the decode path. `Tools/viewtest/` renders through the real
view; `Tools/settingstest/` catches Auto Layout breakage before a user clicks.
Prefer adding to these over manual checking.

When a bug is "nothing happens", add a `dlog()` at each phase and read the file.
Three separate causes hid behind that same symptom already; guessing was slower
than instrumenting every time.
