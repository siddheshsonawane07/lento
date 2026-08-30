# Nocturne

A custom macOS screen saver: a slow aurora, a parallax starfield, and a clock.
Built and tested on macOS 26.6.2 (Tahoe), Apple Silicon.

![Nocturne](build/preview/t20.png)

## Install

```bash
./build.sh install
```

Then **System Settings ▸ Screen Saver**, scroll to the bottom, pick **Nocturne**
under *Other*. Hit **Options…** for the settings sheet.

`./build.sh` alone just builds into `build/` without touching the system.

## Settings

| Setting | Notes |
|---|---|
| Colour | Midnight, Ember, Forest, Mono |
| Clock | 12- or 24-hour, optional seconds |
| Date | On/off |
| Message | Optional line above the time — a name, a reminder |
| Stars | 0 = none, 2 = a dense field |
| Clock size | 0.6×–1.5× |

Settings are stored per-machine via `ScreenSaverDefaults`, in
`~/Library/Preferences/ByHost/com.siddhesh.Nocturne.*.plist`.

## Uninstall

```bash
rm -rf ~/Library/Screen\ Savers/Nocturne.saver
defaults -currentHost delete com.siddhesh.Nocturne
```

## Layout

```
Sources/Preferences.swift   palettes + ScreenSaverDefaults wrapper
Sources/Scene.swift         aurora, starfield, vignette
Sources/NocturneView.swift  the ScreenSaverView subclass, clock typography
Sources/ConfigSheet.swift   the Options… sheet (programmatic, no nib)
Tools/render.swift          loads the built .saver and writes PNG frames
build.sh                    build, ad-hoc sign, optionally install
```

There is no Xcode project. `swiftc -emit-library -Xlinker -bundle` produces the
Mach-O bundle a `.saver` needs directly, which keeps the whole build one script.

## Testing without waiting for the screen saver

`Tools/render.swift` loads the bundle exactly as macOS does — `Bundle(path:)`,
`load()`, `principalClass` — instantiates the view, runs it through its own
`startAnimation()` timer for real wall-clock seconds, and writes PNGs. It catches
the failure that otherwise shows up only as a black screen: a bundle that builds
fine but whose principal class doesn't resolve.

```bash
swiftc -O -o build/render Tools/render.swift
./build/render build/Nocturne.saver build/preview 1600 1000 0 "Hello"
#              bundle              outDir        w    h   palette message
```

## Why the code has odd-looking defensive bits

`ScreenSaverView` is still the only supported API for a custom macOS screen
saver, but since Sonoma it runs inside a `legacyScreenSaver` host with known
lifecycle bugs that have not improved through Sequoia and Tahoe. Three
workarounds in `NocturneView.swift` exist purely because of that host — they are
not general Cocoa practice:

- **`com.apple.screensaver.willstop`** — the host stops calling `stopAnimation()`
  when the saver exits. This undocumented distributed notification is what
  actually fires, so it is observed directly.
- **Lame-duck neutering** — every wake creates a *new* `ScreenSaverView` without
  releasing the old one. Left alone you accumulate copies, all animating. Each
  new instance posts a notification; older ones set `lameDuck`, kill their timer
  and unhook themselves.
- **`exit(0)` on an idle timer** — nothing ever releases the process, so it would
  sit resident burning CPU until logout. 65 seconds after stopping, it exits.

Also: `animateOneFrame()` is driven unreliably by the host, so the animation runs
on its own `Timer` in `.common` mode instead.

Sources: [Wade Tregaskis, *How to make a macOS screen saver*](https://wadetregaskis.com/how-to-make-a-macos-screen-saver/) ·
[Michael Tsai's roundup](https://mjtsai.com/blog/2025/12/10/how-to-make-a-macos-screen-saver/)

## Performance

The aurora is rasterised at 1/8 scale into a reused bitmap and scaled back up —
radial gradients are smooth by construction, so nothing is lost, and a 5K display
costs the same as a small one. Stars and type are drawn at full resolution. 30fps.
