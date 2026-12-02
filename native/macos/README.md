# Lyrico · macOS guide

[← Back to Lyrico](../../README.md) · [Installation](../../README.md#manual-installation) · [Troubleshooting](../../README.md#troubleshooting)

An unofficial Better Lyrics fork for Chrome plus a Swift/AppKit native messaging host.
The host uses macOS WKWebView to run the same pinned braccato WebGL/WASM renderer as
Better Lyrics, in a transparent floating window. Full word/syllable timings reach the renderer
for highlight swipes, glow, wobble and letter wave. No Electron, local HTTP server or extra
lyrics service is used. Renderer assets and the Satoshi font are bundled locally.

The Swift/WebKit host was compiled and smoke-tested on an Apple silicon Mac: the renderer
painted timed lyrics with transparent pixels, animated during playback, and held a stable
frame after a paused seek. Live YouTube Music integration still requires an extension reload
after updating both components. The local app is ad-hoc signed, not notarized.

## Downloadable beta

The [beta installer](../../README.md#download-and-install) bundles a compiled universal app and
Chrome extension for macOS 13+. It installs into the current user's account and registers the
native host automatically. No Node.js or Xcode is needed on the destination Mac.

The packaged extension uses `installer/extension-public-key.txt` to retain its ID across installs.
Keep that key stable. It is public data, not a signing secret. Source builds keep their existing
path-derived IDs. Disable the old extension when moving from a source build to a packaged build.
The packaged extension directory is `~/Applications/LyricoSupport/chrome`.

The installer refuses to overwrite an unrelated app or a Chrome folder with another key. It
stages the new files and restores the old ones if registration fails. It does not change saved
appearance preferences. Quit the running overlay before updating.

To build the package on a Mac, run `npm ci`, `npm run build`, then `node native/macos/package.mjs`.
The build runs native installation checks, verifies the app signatures, and emits a DMG plus
SHA-256 checksum in `dist/macos/`. It is ad-hoc signed; Developer ID signing and notarization
are not configured. Intel is cross-compiled; runtime testing has been on Apple silicon.

## Installation and files

Follow the [installation guide](../../README.md#manual-installation) to build the extension,
load it into Chrome, and assign **Option + Shift + Y** to **Toggle Lyrico desktop lyrics**.
The manifest's default is Option + Shift + L, which can conflict with Loom.

From your checkout, the native installer is:

```sh
node native/macos/install.mjs YOUR_EXTENSION_ID
```

It requires macOS, Node.js 22.12+, and Xcode Command Line Tools. It builds for the Mac running
the installer and allows only the supplied 32-character Chrome extension ID to connect.
If that ID changes, rerun the installer.

| Item | Location |
| --- | --- |
| Native app | `~/Applications/Lyrico.app` |
| Chrome host registration | `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/org.lyrico.overlay.json` |
| Extension build | `dist/chrome/` inside your checkout |
| Diagnostic log | `lyrico-diagnostics.log` inside the macOS temporary directory |

Chrome launches the app through Native Messaging. Opening the app directly does not provide
its input pipe; start it with the extension shortcut while Chrome is focused.

## Menu bar controls

Click the music-note icon in the menu bar to open the Lyrico control panel. It includes:

- Current track, progress, and previous / play-pause / next controls for YouTube Music.
- Lyrics and Drag cards with switches and explicit On/Off states. Drag off means locked/click-through.
- Layout: a 3×3 screen-position picker with automatic left/center/right text alignment.
- Text: a font preview, verified Mac font families plus bundled Satoshi, weight, size, opacity,
  color swatches, custom color, letter spacing and motion toggle.
- Karaoke: fade on/off, upcoming opacity (0–100%, originally 35%), and live word/line timing status.
- Outline: on/off, color, opacity and 0.5–6px width. Classic subtitle sets white text with a 2px black outline and disables glow and shadow.
- Glow: word glow toggle, color, opacity, radius and duration (0.25–3× the original fade timing).
  Glow follows word timing and is easiest to adjust during playback.
- Shadow: toggle, color, opacity, blur and horizontal/vertical offsets.
- Reset style, and Quit.

### Appearance and fonts

Appearance changes apply immediately and are saved locally in macOS preferences. They take
priority over the mirrored browser theme for those properties, so incoming playback frames
cannot reset the chosen font or color. Existing saved settings survive appearance-control upgrades.
The former Hold control was not implemented by the pinned renderer; Duration replaces it and
starts at the original 1× timing.
The font picker checks basic Latin glyph coverage in CoreText and tests regular/bold text widths
in WebKit against fallback fonts before listing a family. Hidden, unavailable and symbol-only
fonts are excluded; unsupported saved families fall back to Satoshi. Coverage of other scripts
still depends on the font. The renderer supports glow radius and shadow blur, but not a separate
hard spread control.

### Karaoke fade and source timing

Upcoming lyrics use 35% opacity by default, matching the version before outline support. The
Karaoke tab exposes this separately from overall text opacity, glow and motion. Turning fade off
sets upcoming opacity to 100%; it does not fabricate or remove lyric timestamps. The outline
is derived from the same painted text alpha. The current renderer reports its actual sync type to the native panel:
`richsync` has word timing, `synced` has line timing, and `none` has no usable synced lyrics.
A line-only source cannot highlight individual words regardless of the fade setting.

### Outline rendering

Outline is an SVG dilation/subtraction filter on the main lyrics surface, merged with the
original text. There is one lyrics renderer and one playback clock. The filter preserves the
text's timed alpha, so upcoming words remain dim and brighten when sung. Width, color and
opacity update the filter without a separate glyph mask or lyric texture rebuild.

Outline, Glow and Shadow are mutually exclusive. Turning one on switches the other two off;
turning the active effect off selects no effect. Each effect retains its saved parameters.
A single stored effect value prevents conflicting combinations. Existing preferences select
Outline first, then Glow, then Shadow if multiple effects were previously enabled. Karaoke,
font settings and motion stay independent. The pinned braccato package is unchanged.

The compact controls keep Layout, Text, Karaoke, Outline, Glow and Shadow in a fixed-height panel.

Slider updates are coalesced to the latest appearance on each animation frame, with only one
native-to-WebKit style request in flight. This avoids a queue of stale combinations when editing
a full song. Adjusting outline or shadow parameters does not relayout the main lyrics.

### Shadow rendering

The host composites one shadow from the visible lyrics, instead of adding
large shadow textures for every word to braccato's atlas. Shadow and opacity adjustments do not
relayout or rasterize the lyrics. Blur retains CSS shadow-radius units; the compositor receives
half that value as its Gaussian standard deviation. Overlapping words share one shadow silhouette.

### Position and visibility

Saved window positions are constrained to the current display when launching or changing displays.
The nine presets anchor the reported lyric bounds 24 points inside the display’s visible area,
with horizontal/vertical centering for the middle cells. Presets and alignment persist between
sessions. Each lyric-layout update reapplies the anchor; dragging clears the preset but retains
alignment. The preset picker also recovers an offscreen window.

Turning Drag on shows a compact drag outline around the renderer’s reported lyric
bounds. The large transparent rendering window remains click-through; only the separate drag
outline receives mouse events. Position limits follow the lyric bounds, so the blank animation
space may extend offscreen. Turn Drag off to hide the outline. Quitting the host disables the extension setting;
use the assigned overlay shortcut to start it again.

### Two-line layout

The host fits each original lyric to at most two rows using the actual WebKit layout. Adjacent
vocals that overlap by more than 150 ms each receive one row. Long lyrics shrink from the chosen
font size, with proportional spacing, without removing words or changing timing. Extra translation
and romanization rows are omitted in the overlay; background words share the original lyric row.

Fitting runs when the song, font, weight, size, spacing or available width changes, and after fonts
load. It does not run on playback ticks or shadow/opacity changes. The pinned braccato renderer
and its animation code are unchanged.

## Scope and limits

- Word and letter effects use real timing from the selected lyrics provider. A line-only
  source cannot provide the same word-level animation; select a word/syllable-synced source.
- Uses Better Lyrics' loaded lyrics and playback updates; the lyrics panel need not stay selected.
- Applies the global, per-song and sync-type offsets and computed `--blyrics-*` theme
  variables, including CSS timing offsets. Stage layout and overlay font size are local.
  Arbitrary page CSS, theme image assets and per-line CSS selectors are not mirrored.
- Unsynced/missing lyrics and ads produce a blank overlay. A connection with no frames for
  eight seconds clears stale lyrics. Instrumental gaps do not repeat the preceding line.
- Use one playing YouTube Music tab for now. Multiple playing tabs can compete for ownership.
- Background-tab timing, pause/seek, music-video remapping, displays, fullscreen Spaces,
  font clipping with long lines and Accessibility should be verified on the target Mac.
- The app uses Chrome Native Messaging (length-prefixed UTF-8 JSON over stdin), with a 2 MB
  per-frame limit. Frames are passed as structured data into local WebKit, not evaluated as code.
  The overlay sends no lyrics over the network.
- The fork retains Better Lyrics' GPL-3.0 license and upstream attribution.

## Mac smoke test

After installation, verify that the shortcut starts/stops one host process, lyrics follow
play/pause/seek and a track change, and remain visible while switching to another app.
Verify that clicking through a locked overlay reaches the app below, unlocked dragging works,
and hiding/quitting leaves no invisible window intercepting clicks. Test an instrumental gap,
a track with no synced lyrics, closing the music tab, and entering/leaving a fullscreen Space.
Also try an incorrect host ID: the background service worker should report the connection
failure and disable the overlay instead of repeatedly launching it.

## Uninstall

Quit the overlay, remove the unpacked Chrome extension, and delete these two items:

- `~/Applications/Lyrico.app`
- `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/org.lyrico.overlay.json`

Re-enable the original Better Lyrics extension if desired.

## Updating

Quit Lyrico from its menu bar panel before installing. See the
[update commands](../../README.md#updating) for pulling, rebuilding and preparing fresh renderer assets.

| What changed | After installing |
| --- | --- |
| Extension and native app | Reload Lyrico at `chrome://extensions`, refresh YouTube Music, then use the shortcut. |
| Native app only | Use the shortcut to start it again. No extension reload is needed. |

Both components must use protocol version 2. Appearance preferences remain saved locally.

## Credits and diagnostics

The popup layout takes inspiration from [LyricFever](https://github.com/aviwadhwa2003/LyricFever)'s
SwiftUI menu-bar player and grouped controls; Lyrico's implementation is independent.
Local diagnostics in the macOS temporary directory (`lyrico-diagnostics.log`) contain renderer
status, line counts and canvas sizes, not lyric text.
