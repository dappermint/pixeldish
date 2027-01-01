[Pixeldish](../README.md) / Development

# Build and test Pixeldish

## Build the app

You’ll need an Apple silicon Mac running macOS Tahoe 26 or later,
Xcode 26 or later and [just](https://github.com/casey/just).
If `xcrun` can’t find the Metal compiler, run
`xcodebuild -downloadComponent MetalToolchain`.

Save any draft and quit Pixeldish from the radio dish menu first. Closing
the window leaves Pixeldish running, so macOS may reopen the installed copy.
Then build and open the app from the repository root.

```sh
just build
open build/Pixeldish.app
```

**The local build shares your usual Pixeldish settings.** It also installs
its bundled screen saver when you open it.

## Run the checks

Before opening a pull request, run both checks. The Nix shell supplies the
project’s versions of SwiftFormat and SwiftLint.

```sh
nix develop -c just lint
nix develop -c just test
```

`just test` runs the [palette and dither audit](../dev/audit.swift) and the
[self-tests](../src/checks/). The tests render each generator with every
dither and check settings, drafts, display assignments and photo storage.

| Task | Command |
| --- | --- |
| Apply formatting and lint fixes | `nix develop -c just fmt` |
| Check brightness, palette coverage and colour counts | `just audit` |
| Compare generators and dithers | `just sheet`, then open `build/contact-sheet.png` |
| Check that two temporary app copies share one editor | `just test-launch` |
| Check that a live Metal window draws a frame | `just test-live` |

**Save your draft before `just test-live`.** It stops running copies of
Pixeldish and briefly opens desktop windows.

### Run the executable directly

These commands leave the editor closed. `--capture` renders a still from
the current settings. The last two arguments set its width and height in pixels.

```sh
app=build/Pixeldish.app/Contents/MacOS/Pixeldish
"$app" --selftest
"$app" --capture build/wallpaper.png 1920 1080
"$app" --sheet build/contact-sheet.png
```

For recipe validation, see [Check a file](configuration.md#check-a-file).

## Install or package a local build

- `just dmg` creates a versioned disk image in `build/` and prints its SHA-256 checksum.
- `just install` replaces `/Applications/Pixeldish.app` with the local build.
- `just run` installs the build, stops any running copy and opens the new one.
- `just uninstall` stops Pixeldish, removes that app and deletes its user defaults.

## Find a shader

Start with [the renderer](../src/render/renderer.swift) for the list of
generators and [the parameter definitions](../src/render/shape_params.swift)
for slider names and ranges.

| Generator | Where to look |
| --- | --- |
| Crust | [Physics and data checks](crust.md), [volume loader](../src/render/crust.swift) and [section shader](../src/render/crust.metal) |
| Echo | [Light travel time and dust layers](../src/render/echo.metal) |
| Wake | [Stellar wind simulation](../src/render/wake.metal) and [Swift driver](../src/render/wake.swift) |
| Protodisk and Magnetar | [Particle simulation](../src/render/particles.swift) and [Metal passes](../src/render/shader.metal) |
| Kerr, Binary and Cygnus | [Black hole rendering](../src/render/shader.metal), [Cygnus geometry](../src/render/cygnus.swift) and [Kerr tests](../src/checks/black_hole_checks.swift) |

Kerr traces light around a rotating black hole. The `kerrChecks` test
compares the shadow against Bardeen’s analytic edge. Binary combines two
Schwarzschild lenses. In Cygnus, a companion star feeds the black hole.

[User guide](guide.md) · [Configuration](configuration.md) · [Back to Pixeldish](../README.md)
