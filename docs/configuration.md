[Pixeldish](../README.md) / Configuration

# Share a pattern

Choose **Edit → Copy Pattern** (⇧⌘C) and send the line to a friend. They
can press **⇧⌘V** in Pixeldish to preview it. Here are
[five recipes to try](guide.md#try-the-wallpapers).

The recipe includes the generator, colours, controls and seed. The seed
puts the stars and clouds back in the same places. To catch a particular
moment in the animation, use **Export PNG**.

**Paste Pattern** also accepts a **Pattern ID** from the bottom of the
editor. An ID only works if the recipient already has that pattern in
their library. Renaming a pattern keeps its ID. Editing the recipe changes it.

## Edit the configuration file

Pixeldish reads `~/.config/pixeldish/config.kyaml` and reloads it when you
save. If you set `XDG_CONFIG_HOME`, the file lives at
`$XDG_CONFIG_HOME/pixeldish/config.kyaml`.

This example puts a black hole on the main display and a magnetar in your
library. **Keep your existing `saved` entries** when you add the magnetar.
Replacing the list replaces your local collection.

```yaml
{
  settings: {animate: true, autoShuffle: false},
  pattern: {
    shape: "Kerr",
    palette: "Dracula",
    dither: "Bayer 8",
    params: {spin: 0.95, inclination: 84, temperature: 1.3},
  },
  saved: [
    {name: "Violet flares", shape: "Magnetar", palette: "Mocha", seed: 2.1, pixelSize: 1},
  ],
}
```

[KYAML](https://kubernetes.io/docs/reference/encodings/kyaml/) uses braces
around groups, double quotes for strings and commas between items.

- In `settings`, set `autoShuffle` to `true` for hourly changes. Add
  `shuffleSavedOnly: true` to shuffle your library. Use `hyper: true`
  for the display’s maximum refresh rate.
- `pattern` sets the main generator. Use a recipe or the quoted ID of a
  saved pattern. Omit it to leave the wallpaper alone.
- `saved` holds recipes. Give each one a `name` to label it in the sidebar.

Omitted controls use their defaults. The [parameter list](../src/render/shape_params.swift)
gives the key and range for each slider. For example, Echo’s **Pulse width**
is `params.width`. For a custom palette, set `palette` to `"Custom"` and
put five `"#rrggbb"` strings in `custom`.

For [Crust](crust.md), `params.sample` selects one of five grids, numbered
0 to 4. The default is 1 (rods). `params.field` chooses total density (0),
neutrons (1) or protons (2). Both keys take whole numbers. `tilt` and
`azimuth` are in degrees and `depth` is in femtometres.

### Check a file

Run `--check` on a configuration file or a single recipe. It prints the
pattern IDs and flags misspelt names and values outside a slider’s range.

```sh
/Applications/Pixeldish.app/Contents/MacOS/Pixeldish --check "${XDG_CONFIG_HOME:-$HOME/.config}/pixeldish/config.kyaml"
```

For nix-darwin, replace `/Applications/` with `/run/current-system/Applications/`.
For a local build, use `build/`.

### Local photos and history

Recipes leave out display assignments, wallpaper history and photo paths.
Pixeldish keeps photos for the current wallpaper and up to 24 previous
changes per display in `~/Library/Application Support/Pixeldish/Photos`.
If a copy goes missing, open the original again and choose **Set Wallpaper**.

## nix-darwin

The flake supports Apple silicon (`aarch64-darwin`) on macOS Tahoe 26 or
later. Add Pixeldish to the inputs in `flake.nix`.

```nix
inputs.pixeldish.url = "github:dappermint/pixeldish";
```

Add `pixeldish` to the arguments of your flake’s `outputs` function, then
put this module in your Mac’s `modules` list. Leave out `pattern` and
`saved` if you want to pick your wallpapers in the app.

```nix
{
  imports = [ pixeldish.darwinModules.default ];
  services.pixeldish = {
    enable = true;
    settings.animate = true;
    pattern = {
      shape = "Echo";
      palette = "Void";
      seed = 128.641;
      pixelSize = 1;
      params = { period = 30; width = 0.7; };
    };
    saved = [
      ''{name: "Violet flares", shape: "Magnetar", palette: "Mocha", seed: 2.1, pixelSize: 1}''
    ];
  };
}
```

The example uses Nix attributes for Light Echo and a recipe pasted from
Pixeldish for the magnetar. Either format works in both places. You can
also set `pattern` to the ID of an entry in `saved`.

Rebuild with your usual nix-darwin command. Nix needs access to Xcode’s
[Swift and Metal tools](development.md#build-the-app), so the build requires
`sandbox = false` or `sandbox = relaxed`.

The [module](../nix/module.nix) checks the recipes during the build, writes
`/etc/pixeldish/config.kyaml` and starts Pixeldish through launchd. Leave
**Open at Login** off in the app.

If a wallpaper keeps coming back after a rebuild, check `pattern`. Pixeldish
reapplies managed settings and the main generator at launch and whenever it
reloads the configuration. Save a local copy to keep your edits. Removing
a managed entry reveals any local version it had hidden.

## Generator and colour reference

Pixeldish has 36 generators, 13 dithers and 20 built-in palettes. Custom
colours are sorted from dark to light. Reducing **Colours** still uses
the full range from the darkest to the lightest.

<details>
<summary>Names you can use in recipes</summary>

**Generators** — Drift, Shepard, Sines, Fringe, Curtain, Voronoi, Contour,
Vortex, Sweep, Glitch, Twill, Belts, Circuit, Julia, Kali, Torus, Kerr,
Binary, Cygnus, Pipes, Drape, Mercury, Tyndall, Corona, Streamer, Borealis,
Pulsar, Limelight, Shutter, Limb, Luxfer, Protodisk, Magnetar, Wake, Echo and Crust.

**Dithers** — Smooth, Poster, Bayer 4, Bayer 8, Noise, Halftone, Lines,
Diamond, ASCII, Benday, Bayer 2, Bayer 16 and R2.

**Palettes** — Ember, Dusk, Mono, Rust, Moss, Iris, Candy, Void, Sand, Neon,
Ink, Amber, Dracula, Van Helsing, Mocha, Latte, Nord, Gruvbox, Tokyo and Rose Pine.

</details>

[User guide](guide.md) · [Build and test](development.md) · [Back to Pixeldish](../README.md)
