<p align="center">
  <img src="tools/AppIcon.png" width="112" height="112" alt="A pixel art radio dish under a starry sky">
</p>

<h1 align="center">Pixeldish</h1>

<p align="center">
  Animated pixel art wallpapers for macOS.
</p>

<p align="center">
  <a href="https://github.com/dappermint/pixeldish/releases/latest"><strong>Download for Mac</strong></a> ·
  <a href="#homebrew">Homebrew</a> ·
  <a href="docs/guide.md">User guide</a> ·
  <a href="docs/configuration.md#nix-darwin">nix-darwin</a>
</p>

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="assets/echo.gif" width="100%" alt="Blue rings of light pick out wisps of dust around a flashing star">
      <br>
      <strong><a href="docs/guide.md#light-echo">Light Echo</a></strong><br>
      One flash lights up a cloud of dust, layer by layer.
    </td>
    <td width="50%" valign="top">
      <img src="assets/wake.gif" width="100%" alt="A ribbon of orange plasma streams from a giant star and curls around a smaller star">
      <br>
      <strong><a href="docs/guide.md#ember-wake">Ember Wake</a></strong><br>
      A young star leaves a glowing wake in the wind from its neighbour.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <img src="assets/protodisk.gif" width="100%" alt="Bright orange spiral arms and dark gaps circle a newborn star">
      <br>
      <strong><a href="docs/guide.md#protodisk">Protodisk</a></strong><br>
      Three orbiting planets carve gaps in a disc of gas and dust.
    </td>
    <td width="50%" valign="top">
      <img src="assets/magnetar.gif" width="100%" alt="Violet loops flare and turn around a bright white star">
      <br>
      <strong><a href="docs/guide.md#magnetar">Magnetar</a></strong><br>
      A spinning neutron star lights up loops of plasma.
    </td>
  </tr>
</table>

Click a name above, copy the recipe and press **⇧⌘V** in Pixeldish to try it.
Your Mac draws the animation live with Metal. Pick from 36 generators, or
turn a favourite photo into a dithered still. Try [Crust](docs/guide.md#crust)
to scan through a 3D model of matter inside a neutron star.

## Install

Pixeldish 1.0.1 requires **Apple silicon and macOS Tahoe 26 or later**.
On an Apple silicon Mac running Sonoma or Sequoia, use
[version 0.9.9](https://github.com/dappermint/pixeldish/releases/tag/v0.9.9).

[Download the DMG](https://github.com/dappermint/pixeldish/releases/latest),
open it and drag **Pixeldish** into **Applications**.

Pixeldish is signed ad hoc. Apple hasn’t notarised it. If macOS blocks the
app, [Apple explains what the warning means](https://support.apple.com/en-us/102445).

### Homebrew

```sh
brew tap dappermint/tap
brew trust --cask dappermint/tap/pixeldish
brew install --cask pixeldish
```

The [trust command](https://docs.brew.sh/Manpage#trust-options-target-) applies
only to the Pixeldish cask. To update, run `brew upgrade --cask pixeldish`.

## Try Light Echo

The first time you open Pixeldish, **Light Echo** is already in the preview.
If you have more than one screen, click **Displays** above the preview
and choose one first.

Turn down **Pulse width** and watch the thin rings catch the edges of the
clouds. Scroll down to **Reseed** for a different patch of sky. Liked the
last one better? Press **⌘Z**.

Your desktop stays as it is until you click **Set Wallpaper**. Close the
window and the wallpaper keeps moving. The little radio dish in the menu
bar opens the editor again.

Pixeldish also installs a [screen saver](docs/guide.md#screen-saver).
You can turn it on in System Settings.

## Guides

- [Save a pattern](docs/guide.md#keep-a-pattern) · [Set up a second display](docs/guide.md#set-up-a-second-display) · [Use a photo](docs/guide.md#use-a-photo)
- [Keyboard shortcuts](docs/guide.md#keyboard-shortcuts) · [Share a pattern](docs/configuration.md) · [Build and test Pixeldish](docs/development.md)

## Licence

Pixeldish is licensed under the [GNU General Public License, version 3 only](LICENSE)
(`GPL-3.0-only`). The [Crust data](docs/crust.md) are licensed under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). See [NOTICE](NOTICE)
for copyright and third-party credits.

For releases **0.2.0 through 0.9.9**, you can choose [GPLv3 only](LICENSE)
or the [original MIT licence](https://github.com/dappermint/pixeldish/blob/v0.9.9/LICENSE).
The [grant for earlier releases](NOTICE) covers the original Pixeldish work.
