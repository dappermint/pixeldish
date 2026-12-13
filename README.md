# <img src="tools/AppIcon.png" alt="" width="44" align="absmiddle"> Pixeldish

Animated, dithered wallpapers for macOS. Pick a generator or open a photo,
tune it in a live Metal preview, then choose **Set Wallpaper** for the display
you want to change.

[Download for Mac](https://github.com/dappermint/pixeldish/releases/latest) ·
[Homebrew](#install) · [Keyboard shortcuts](#keyboard-shortcuts) · [nix-darwin](#nix-darwin)

<p align="center">
  <img src="assets/echo.gif" width="640" alt="A blue-white flash illuminates successive rings of interstellar dust around a star.">
  <br>
  <em>Light Echo · Void palette · Bayer 8 · one 30-second pulse shown in 10 seconds</em>
</p>

## Install

The release build is for **Apple silicon Macs running macOS 14 Sonoma or later**.
Download the [latest DMG](https://github.com/dappermint/pixeldish/releases/latest) and
drag Pixeldish into Applications, or install it with Homebrew.

```sh
brew tap dappermint/tap
brew trust --cask dappermint/tap/pixeldish
brew install --cask pixeldish
```

The [trust command](https://docs.brew.sh/Manpage#trust-options-target-) applies
to the Pixeldish cask. Update with `brew upgrade --cask pixeldish`.

The DMG contains an ad hoc signed app without Apple notarization. If macOS
blocks it, review [Apple’s guidance on opening apps safely](https://support.apple.com/en-us/102445)
before deciding whether to open it.

**Upgrading from 0.9.5?** Open Pixeldish from Applications or the new radio
dish in the menu bar. Gallery and Editor now share one window. Your existing
wallpaper and saved patterns load automatically. **⌘R** shuffles the preview.
Use **Shuffle** in the menu bar to change the desktop directly.

## Make your first wallpaper

1. **Choose a starting point.** Click **New Pattern** above the sidebar
   or press **⌘N** to browse all 35 generators. Pick one to start with its
   default controls and a fresh seed. You can also pick a pattern from your
   library or choose **File → Open Photo**. A fresh install previews
   **Light Echo** and leaves the desktop alone.
2. **Experiment in the preview.** It stays above the controls as you scroll.
   Try increasing **Dust depth** to separate the light fronts, then narrow
   **Pulse width** to pick out fine filaments. **Reseed** changes the clouds.
   Undo rolls back a whole slider drag.
3. **Decide what to keep.** **Save Pattern** adds the generator recipe to
   your library. **Export PNG** renders the draft at the selected display’s
   resolution. Only **Set Wallpaper** applies your edits to the desktop.

### Pattern library

**Light Echo** and **Ember Wake** start your library. On upgrade, Pixeldish
adds only the missing starters and keeps your existing patterns and names.
You can edit, rename or delete either starter. Deleted patterns stay deleted.

Select a pattern to customise it in the preview. Use **Save Pattern** (⌘S)
to keep a new copy. To update an existing pattern, open its **…** menu,
choose **Replace with Preview** and confirm. This keeps its name and position.
The same menu offers **Variations**, **Rename** and **Delete**. Patterns marked
**Managed** come from Nix. Edit one and save a local copy to customise it.
Library changes leave the desktop alone until you choose **Set Wallpaper**.

Closing the editor discards unapplied changes. When the last window closes,
the Dock icon disappears and the wallpaper keeps running. Click the radio dish
to reopen the editor on the current wallpaper, pause animation, shuffle,
go back or quit. Quitting leaves a still image on the desktop.

### Displays and shuffle

Click **Displays** above the preview to see each connected monitor, its
wallpaper and whether it follows the main display. Select a monitor to edit
it. If you have unapplied changes, **Keep Preview** carries the draft to
that monitor. **Discard Edits** loads its current wallpaper instead.

| To do this | Choose |
| --- | --- |
| Give a new monitor the same look as the main display | Connect it. It follows the main display automatically. |
| Give one monitor its own wallpaper | Select it, edit a pattern and choose **Set Wallpaper**, or shuffle that monitor from the menu bar. |
| Link the monitor again | **Mirror Main Display** followed by **Set Wallpaper** |
| Shuffle all independent wallpapers and keep mirrors linked | **Shuffle → All Displays** in the menu bar |
| Go back one wallpaper on a monitor | **Previous Wallpaper** in the menu bar, then the display |

Pixeldish remembers physical displays by their macOS UUID. Adapters reporting
duplicate identities can make monitors hard to distinguish after reconnection.

In **Settings → Shuffle**, choose **Generated Patterns** or **Library** and turn
on hourly shuffle if you want it. Each independent display remembers its own
place in the library across restarts. Managed patterns count too.
An empty collection leaves the wallpaper unchanged.

### Photos, screen saver and power

- **Photos.** Applying a photo keeps a local copy under
  `~/Library/Application Support/Pixeldish/Photos`. You can move the original.
  Copies referenced by the last 24 changes per display stay available for
  **Previous Wallpaper**. If a local copy goes missing, choose a replacement.
- **Sharing.** Photo drafts support **Export PNG**. **Save Pattern** and **Copy
  Pattern** are disabled for photos. To share colours from an image, choose
  **Palette from Photo** on a generator. Only the five colours go into the recipe.
- **Screen saver.** Pixeldish installs and updates `Pixeldish.saver` in
  `~/Library/Screen Savers` on launch. Select it in System Settings to use
  the main generator while idle. The saver never loads private photos.
- **Power.** Low Power Mode pauses animation. The preview starts paused with
  Reduce Motion. **Settings → Wallpaper** controls desktop animation, maximum
  refresh rate and the frame rate for Pipes, Protodisk, Magnetar and Wake.
  These simulations slow down as windows cover the display.

To remove the Homebrew app, use `brew uninstall --cask pixeldish`.
Adding `--zap` also removes the configuration, saved patterns, local photo
copies, screen saver and wallpaper stills. Keep any files you need first.

## Gallery

Pixeldish includes **35 generators, 13 dithers and 20 palettes**. You can
also mix five custom colours. The renderer orders them by luminance and
uses the full range even when you reduce the number of colours.

<p>
  <img src="assets/cells.gif" width="32%" alt="Iris Voronoi cells in Bayer 8">
  <img src="assets/circuit.gif" width="32%" alt="Dracula Circuit in Bayer 8">
  <img src="assets/pipes.gif" width="32%" alt="Van Helsing Pipes in Bayer 8">
  <img src="assets/protodisk.gif" width="32%" alt="Ember Protodisk with spiral dust lanes">
  <img src="assets/magnetar.gif" width="32%" alt="Mocha Magnetar with flaring magnetic loops">
  <img src="assets/wake.gif" width="32%" alt="Stellar wind flowing around a protostar in Ember Wake">
</p>

<details>
<summary>How the astronomy generators work</summary>

- **Echo** lights three fixed layers of dust. The extra distance light
  travels via each dust cloud determines when that part of the cloud glows.
  Pulse period ranges from 12 to 60 seconds at the default speed.
- **Kerr** traces light around a rotating black hole onto a Page–Thorne
  disk. The self-test checks its shadow against Bardeen’s analytic edge.
  **Binary** combines two Schwarzschild lenses. **Cygnus** models a black
  hole fed by a companion star.
- **Protodisk** simulates gas pressure, the disk’s own gravity, three
  orbiting planets and dust drifting toward pressure peaks. The simulation
  produces the spiral arms and gaps.
- **Magnetar** follows plasma along a tilted, spinning magnetic dipole.
  Adjust the number of loops, tilt and flare period.
- **Wake** sends a hypergiant’s wind past a protostar. The companion’s
  gravity bends the stream. Try wind speed and gravity first, then open
  **Advanced** for viscosity and jets.

</details>

<details>
<summary>All generator and dither names</summary>

**Generators** — Drift, Shepard, Sines, Fringe, Curtain, Voronoi, Contour,
Vortex, Sweep, Glitch, Twill, Belts, Circuit, Julia, Kali, Torus, Kerr,
Binary, Cygnus, Pipes, Drape, Mercury, Tyndall, Corona, Streamer, Borealis,
Pulsar, Limelight, Shutter, Limb, Luxfer, Protodisk, Magnetar, Wake and Echo.

**Dithers** — Smooth, Poster, Bayer 2, Bayer 4, Bayer 8, Bayer 16, Noise,
R2, Halftone, Lines, Diamond, ASCII and Benday.

</details>

## Keyboard shortcuts

| Editor command | Shortcut |
| --- | --- |
| New Pattern | ⌘N |
| Displays | ⇧⌘D |
| Open Photo | ⌘O |
| Save Pattern | ⌘S |
| Export PNG | ⌘E |
| Set Wallpaper | ⌘Return |
| Undo / Redo | ⌘Z / ⇧⌘Z |
| Shuffle Preview | ⌘R |
| Copy / Paste Pattern | ⇧⌘C / ⇧⌘V |
| Settings | ⌘, |
| Show Pixeldish | ⌘0 |
| Close window | ⌘W |
| Quit | ⌘Q |

## Share and configure patterns

**Copy Pattern** puts a one-line [KYAML](https://kubernetes.io/docs/reference/encodings/kyaml/)
recipe on the clipboard. **Paste Pattern** previews a recipe or the ID of a
saved pattern. Try copying this line to recreate the Light Echo starter.

```yaml
{shape: "Echo", palette: "Void", dither: "Bayer 8", seed: 128.641, pixelSize: 1, grain: 0, vignette: 0, warp: 0.5, params: {period: 30, width: 1, depth: 1, density: 1}}
```

Pixeldish stores settings, saved patterns and the main generator in
`~/.config/pixeldish/config.kyaml` or under `$XDG_CONFIG_HOME`. You can omit
`pattern` to save preferences without choosing a wallpaper. Display assignments,
history and photo paths stay local.

```yaml
{
  settings: {animate: true, autoShuffle: false, hyper: false},
  pattern: {
    shape: "Kerr",
    palette: "Dracula",
    dither: "Bayer 8",
    params: {spin: 0.95, inclination: 84, temperature: 1.3},
  },
  saved: [],
}
```

Omitted fields take their defaults. A `Custom` palette includes five
`#rrggbb` strings in `custom`. The UUIDv5 pattern ID comes from the normalized
recipe, so renaming a pattern preserves its ID. Check a file and print its IDs with

```sh
/Applications/Pixeldish.app/Contents/MacOS/Pixeldish --check ~/.config/pixeldish/config.kyaml
```

### nix-darwin

Add Pixeldish to your flake inputs.

```nix
inputs.pixeldish.url = "github:dappermint/pixeldish";
```

Import the module in your Darwin configuration with the `pixeldish` input in scope.

```nix
{
  imports = [ pixeldish.darwinModules.default ];
  services.pixeldish = {
    enable = true;
    settings.animate = true;
    pattern = {
      shape = "Kerr";
      palette = "Dracula";
      dither = "Bayer 8";
      params = { spin = 0.95; inclination = 84; };
    };
    saved = [ ''{shape: "Torus", palette: "Dusk", params: {windings: 9}}'' ];
  };
}
```

The module starts Pixeldish in the background through launchd. Opening
Pixeldish from Applications or a launcher brings up that same instance’s
editor. Leave **Open at Login** off in the app. The module writes
`/etc/pixeldish/config.kyaml` and validates it with `--check` during the build.
The `pattern` option also accepts a copied recipe or the ID of a saved entry.

Managed settings and the main generator take precedence at launch and on
config reload. Independent assignments and photos stay local. Removing a
managed setting or saved pattern reveals the local version again. Building the
package needs `sandbox = false` or `relaxed` so Nix can use the Mac’s toolchain.

## Build and test

Use macOS 14 or later, [just](https://github.com/casey/just) and Xcode with
the Metal Toolchain. If needed, install the shader compiler with
`xcodebuild -downloadComponent MetalToolchain`.

```sh
just build       # build/Pixeldish.app, including the screen saver
just test        # offscreen self-tests and palette/dither audit
just test-launch # open two isolated copies and verify they share one editor
just audit       # palette/dither audit only
just sheet       # build/contact-sheet.png with every shape and dither
just dmg         # build/Pixeldish-<version>.dmg
just install     # copy the app to /Applications
just run         # install and launch
just uninstall   # remove the installed app and its preferences
```

Run `nix develop` for pinned SwiftFormat and SwiftLint versions. Before a
pull request, run `just lint` and `just test`. The separate `just test-live`
probe stops the running app and briefly creates desktop windows. Save any
draft first.

The app binary also supports `--selftest`, `--sheet <path>` and
`--capture <path> [width height]`. The [self-tests](src/checks/) exercise the
[renderer](src/render/) offscreen. The [development audit](dev/) checks
luminance ramps, palette coverage, colour counts and dithering. It builds
separately from the app.

## License

[MIT](LICENSE)
