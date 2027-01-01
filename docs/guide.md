[Pixeldish](../README.md) / User guide

# Make a wallpaper

[Recipes](#try-the-wallpapers) · [Library](#keep-a-pattern) ·
[Displays](#set-up-a-second-display) · [Shuffle](#shuffle-or-go-back) ·
[Photos](#use-a-photo) · [Shortcuts](#keyboard-shortcuts)

Click **New Pattern** (⌘N) above the sidebar to browse the 36 generators.
Try typing “Echo” and pressing Return. To start from a pattern you’ve
already saved, pick it in **Library**.

If you have several screens, click **Displays** (⇧⌘D) to choose one.
As you change the controls, watch the preview above them. Your edits
stay there until you click **Set Wallpaper**.

## Try the wallpapers

Copy a recipe below and press **⇧⌘V** in Pixeldish (**Edit → Paste Pattern**).
Click **Revert** to get back to the current wallpaper.

### Light Echo

Watch one wisp of blue dust through two flashes. It stays put. The rings
seem to move because some of the light takes a longer route from the star
through the dust to you.

```yaml
{shape: "Echo", palette: "Void", dither: "Bayer 8", seed: 128.641, pixelSize: 1, grain: 0, vignette: 0}
```

Turn up **Dust depth** to spread the rings apart. At normal speed,
**Pulse period** sets the time between flashes, from 12 to 60 seconds.
The [gallery](../README.md) shows the default 30-second pulse in 10 seconds.

### Ember Wake

A hypergiant blows a stream of gas past a young star. Turn **Gravity** down
to zero, then bring it back up to see the stream bend around the smaller star.

```yaml
{shape: "Wake", palette: "Ember", dither: "Bayer 8", seed: 2.1, pixelSize: 1, grain: 0, vignette: 0.15}
```

To see the young star blow gas back out, open **Advanced** and turn up
**Companion jets**.

### Protodisk

Three planets orbit inside a disc of gas and dust. Gas gathers in spiral
arms and dust drifts towards pockets of higher pressure.

```yaml
{shape: "Protodisk", palette: "Ember", seed: 2.1, pixelSize: 1}
```

Set **Inclination** to 0° to look straight down on the spirals. Raise
**Planet mass** and give the planets a few orbits to clear wider gaps.

### Magnetar

Plasma follows the magnetic field of a spinning star. Shorten **Flare period**
to see more flashes, or reduce **Loops** to follow individual arcs.

```yaml
{shape: "Magnetar", palette: "Mocha", seed: 2.1, pixelSize: 1}
```

**Obliquity** tilts the magnetic field relative to the star’s spin.
**Inclination** changes where you’re watching from.

### Crust

Look through the inner crust of a neutron star. Watch the knots along one
rod. The view moves through a fixed [3D calculation](crust.md) of neutron
and proton densities.

```yaml
{shape: "Crust", palette: "Dracula", dither: "Bayer 4", pixelSize: 1, seed: 2.1, grain: 0, vignette: 0.2}
```

Set **Depth** to 0 fm for a flat slice. Turn **Tilt** from 0° to 90° to
go from looking down the rods to looking across them. Under **Advanced**,
switch **Density field** to **Protons** to pick out the clusters. Compare
**Slabs** and **Alternate state** for two solutions at the same mean density.

## Keep a pattern

Choose **Save Pattern** (⌘S) to add a copy to your library. If you want a
single frame, **Export PNG** saves it at the selected display’s resolution.
For Wake, Magnetar and Protodisk, the export uses the simulation you see
when you click the button. You can pause the preview to pick a moment.
The dither is drawn again at the output resolution.

At **Pixel Size** 1, Halftone, Lines, Diamond, ASCII and Benday use the
nearest palette colour. Choose a larger size to see the pattern inside each cell.

In **Library**, open the **…** menu beside a pattern to change it.

- **Replace with Preview** updates the pattern in place, keeping its name.
- **Variations** shows the same frame in different palettes or dithers. The first thumbnail is the original.
- **Rename** and **Delete** work on your own patterns, including **Light Echo** and **Ember Wake**.

When you upgrade, Pixeldish adds those two starters once, skipping any you
already have. If you delete one, it stays deleted. For patterns marked
**Managed**, edit the preview and press **⌘S** to keep a copy of your own.

## Set up a second display

A new monitor follows the main display’s wallpaper. You can still use the
screens as separate desktops.

To give the monitor its own wallpaper, select it above the preview, pick a
different pattern and click **Set Wallpaper**. Pixeldish remembers it when
you reconnect the monitor.

To link the wallpapers again, choose **Mirror Main Display**, then **Set Wallpaper**.

If you switch displays while editing, choose **Keep Preview** to take your
draft with you or **Discard Edits** to load the other display’s wallpaper.
If you disconnect the selected display, Pixeldish carries your unsaved
preview to the main display. Press **⌘Z** to return to its previous look.

If two monitors swap wallpapers after you reconnect them, their adapters
may be reporting the same display ID.

## Shuffle or go back

Press **⌘R** to try something else in the preview. **Shuffle** in the
radio dish menu changes the desktop immediately.

- Pick a second monitor to give it its own wallpaper, even if it was following the main display.
- Pick **All Displays** to shuffle each independent wallpaper once. Linked displays stay together.
- To undo a shuffle, choose **Previous Wallpaper** from the dish menu and select the display.

Turn on **Shuffle Every Hour** in **Settings → Shuffle** for automatic
changes. Choose **Generated Patterns** for fresh combinations or **Library**
to cycle through your collection. Each independent display remembers its
place across restarts. If the collection is empty, the wallpaper stays put.

## Use a photo

Choose **File → Open Photo** (⌘O) to turn a picture into a dithered still.
Try a different palette or lower **Colours** to two. When you click
**Set Wallpaper**, Pixeldish keeps a local copy, so you can move the original.

Use **Export PNG** to share the result. You can’t save or copy a photo as a
pattern.

To borrow just the colours, start with a generator. Under **Colour**, click
the photo icon beside **Custom**. **Palette from Photo** picks five colours
you can share with the recipe.

## Close, pause or quit

Closing the editor discards the draft. After the last window closes, the
Dock icon disappears and the wallpaper keeps running. Choose **Open Pixeldish**
from the radio dish menu to return to the current wallpaper.

To pause the desktop, choose **Pause Animation** in the dish menu. The play
button under the preview controls just the preview. Quitting Pixeldish
leaves a still image on the desktop.

Turn on **Settings → Open at Login** to start the wallpaper when you sign in.
If you use the [nix-darwin module](configuration.md#nix-darwin), leave it off.
The module handles startup for you.

### Screen saver

Pixeldish installs and updates `Pixeldish.saver` in `~/Library/Screen Savers`
when it opens. To use it, search for “Screen Saver” in System Settings and
choose Pixeldish. The saver uses the main generator and never displays photos.

### Power and motion

Low Power Mode pauses animation. If you use Reduce Motion, the preview
starts paused. Press play below the preview when you want to see it move.

In **Settings → Wallpaper**, **Simulation Frame Rate** controls Pipes,
Protodisk, Magnetar and Wake. These slow down when other windows cover them.
**Use Maximum Refresh Rate** overrides the slider and uses more power.

**Scale Detail with Pixel Size** is off by default. Turn it on to save GPU
time on this Mac when **Pixel Size** is 2 or higher. Pixeldish draws a
softer wallpaper but keeps the dither sharp. Photos, Pipes, Protodisk,
Magnetar, editor previews and PNG exports keep their full detail.

## Keyboard shortcuts

| Action | Shortcut |
| --- | --- |
| New Pattern | ⌘N |
| Displays | ⇧⌘D |
| Open Photo | ⌘O |
| Save a pattern | ⌘S |
| Export PNG | ⌘E |
| Set Wallpaper | ⌘Return |
| Undo or redo | ⌘Z or ⇧⌘Z |
| Shuffle Preview | ⌘R |
| Copy or paste a pattern | ⇧⌘C or ⇧⌘V |
| Settings | ⌘, |
| Show Pixeldish | ⌘0 |
| Close window | ⌘W |
| Quit | ⌘Q |

## Remove Pixeldish

Quit from the radio dish menu. If you installed the DMG, move Pixeldish
from Applications to the Bin. For Homebrew, run `brew uninstall --cask pixeldish`.

The [Homebrew cask](https://github.com/dappermint/homebrew-tap/blob/main/Casks/pixeldish.rb)
also supports `--zap`. That removes your default configuration, library,
local photo copies, wallpaper stills and screen saver. Back up anything you
want to keep first.

[Patterns and configuration](configuration.md) · [Back to Pixeldish](../README.md)
