<h1 align="center">Lyrico</h1>

<p align="center">
  <strong>Your YouTube Music lyrics, floating on your Mac.</strong><br />
  A transparent desktop overlay with word animations and a native menu bar player.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS-242428?logo=apple&logoColor=white" alt="Platform: macOS" />
  <img src="https://img.shields.io/badge/browser-Chrome-242428?logo=googlechrome&logoColor=white" alt="Browser: Chrome" />
  <img src="https://img.shields.io/badge/runtime-Swift%20%2B%20WebKit-ff7a66" alt="Runtime: Swift and WebKit" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL_v3-ff7a66" alt="License: GPL v3" /></a>
</p>

<p align="center">
  <a href="#download-and-install">Download</a> ·
  <a href="#make-it-yours">Customize</a> ·
  <a href="#troubleshooting">Troubleshoot</a> ·
  <a href="native/macos/README.md">Technical guide</a>
</p>

---

Lyrico brings [Better Lyrics](https://github.com/better-lyrics/better-lyrics)' timed lyrics
out of the browser and onto your desktop. Keep YouTube Music playing in Chrome, place the
lyrics where you like, and control playback from the macOS menu bar.

It uses a **Chrome extension + a small native macOS app** built with Swift, AppKit and WebKit.
No Electron. The overlay has a transparent background and becomes click-through when locked.

> [!NOTE]
> Lyrico is an experimental, unofficial Better Lyrics fork. The desktop overlay currently
> targets **macOS + Google Chrome**. A downloadable beta installer is available; building from source is also supported. Better Lyrics' store listings
> do not include this overlay. The native app is locally signed and is not notarized.

## Features

| Feature | What you get |
| --- | --- |
| **Desktop lyrics** | A transparent floating window that stays above other apps. |
| **Word animations** | Highlight swipes, glow, wobble and letter wave using Better Lyrics' pinned braccato renderer. |
| **Move it anywhere** | Nine screen positions with matching text alignment, or drag to a custom position. |
| **Menu bar player** | Track details, progress, previous, play/pause and next controls. |
| **Verified fonts** | Bundled Satoshi plus Mac fonts checked for availability in the overlay's WebKit view. |
| **Your own style** | Font weight, size, spacing, color, opacity, outline, glow and detailed shadow controls. |
| **Saved preferences** | Appearance and window position are saved locally between sessions. |

Word and letter animations depend on the lyric source. A source with only line timings
cannot provide the same detail as one with word or syllable timings.

## Make it yours

Click the **music-note icon in the macOS menu bar** to open the control panel.

<p align="center">
  <img src="docs/assets/lyrico-controls.png" width="320" alt="Lyrico's native menu bar panel with playback controls, Lyrics and Drag switches, and Layout, Text, Karaoke, Outline, Glow and Shadow tabs" />
  <br />
  <sub>Actual Lyrico panel, shown with demo track metadata.</sub>
</p>

| Tab | Controls |
| --- | --- |
| **Layout** | Nine screen positions, automatic left/center/right alignment and a two-line limit. |
| **Text** | Font family, weight, size, opacity, color, letter spacing and motion. |
| **Karaoke** | Fade on/off, upcoming opacity, restore the original 35% fade, and current source timing status. |
| **Outline** | On/off, color, opacity, 0.5–6px width and a Classic subtitle preset. |
| **Glow** | On/off, color, opacity, radius and duration. Duration controls how quickly word glow fades. |
| **Shadow** | On/off, color, opacity, blur, horizontal offset and vertical offset. |

**Outline, Glow and Shadow are exclusive:** turning one on turns the other two off.
Their saved colors and slider values are retained. Karaoke and text settings remain independent.

Changes apply immediately and save automatically. Local appearance settings take priority over
the corresponding browser theme settings. **Reset style** restores the overlay defaults.

Under **Karaoke**, lower **Upcoming** to dim lyrics before they are sung. The original value is
**35%**; text and outline brighten together. **Word timing available** means words can brighten
individually. **Line timing only** means the source supplies timestamps for whole lines; choose
a word-synced source in YouTube Music when available to get word-by-word highlighting.

The **Lyrics** and **Drag** cards have small switches and explicit **On / Off** states. Turn
**Drag** on to move the compact outline, then off for click-through. The invisible animation
space does not limit how close the lyrics can move to the screen edges.

Choose any of the nine positions under **Layout** to place the lyrics with one click. Left and
right presets align the text to that edge; center presets center it. The selected position stays
anchored as lyrics change. Dragging switches to **Custom** while keeping the text alignment.

The overlay shows main lyrics in at most two rows, automatically reducing the size of long
lines. Overlapping vocals get one row each. Translations and romanization remain available
in YouTube Music; the desktop overlay uses its space for the original lyrics.

## Download and install

**[Download the macOS beta installer](https://github.com/habibmustaqim/better-lyrics/releases/tag/lyrico-v3.1.0.1-beta.1)**

Requires **macOS 13 or later** and **Google Chrome**. The disk image includes Apple silicon and
Intel binaries; Apple silicon is the tested platform. No Node.js, Xcode or administrator password
is needed to install this build.

1. Download the `.dmg`, open it, then open **Install Lyrico.app**.
2. Click **Install Lyrico**. The installer copies the app and extension into your user account.
3. Follow its buttons to open Chrome Extensions. Enable **Developer mode**, disable older
   Lyrico or Better Lyrics extensions, then click **Load unpacked**.
4. Use **Copy folder path** in the installer. In Chrome's folder picker, press **⌘⇧G**, paste
   the path, and choose **Open**. The extension ID is paired automatically.
5. Assign **Option + Shift + Y** to **Toggle Lyrico desktop lyrics**, refresh YouTube Music,
   play a song, and press the shortcut while Chrome is focused.

> [!IMPORTANT]
> This beta is locally signed, **not Developer ID signed or notarized by Apple**. macOS may
> block it. If you trust this build, use the per-app **Open Anyway** option in System Settings
> → Privacy & Security after attempting to open it. Do not disable Gatekeeper globally.
> A notarized release is still needed for regular distribution.

You can eject the disk image after setup. The installer includes `START HERE.txt`, and the release
includes a SHA-256 checksum. Chrome's **Load unpacked** step remains manual.

## Manual installation

Prefer to build it yourself? Follow these steps on your Mac.

### 1. Build the extension

On your Mac, install **Google Chrome**, **Node.js 22.12+**, and **Xcode Command Line Tools**.
If the command line tools are missing, run `xcode-select --install` first.

```sh
git clone --branch feat/macos-overlay https://github.com/habibmustaqim/better-lyrics.git lyrico
cd lyrico
npm ci
npm run build
```

Keep this checkout in a permanent location: Chrome loads the extension from its `dist/chrome` folder.

### 2. Load Lyrico in Chrome

1. Open `chrome://extensions` and enable **Developer mode**.
2. Disable the original **Better Lyrics** extension if it is installed.
3. Click **Load unpacked** and select `lyrico/dist/chrome` from the checkout above.
4. Copy the **32-character extension ID** shown on Lyrico's card.

### 3. Install the native app

From the same checkout, replace `YOUR_EXTENSION_ID` with the ID you copied:

```sh
node native/macos/install.mjs YOUR_EXTENSION_ID
```

The installer builds `~/Applications/Lyrico.app` and registers its native messaging host with
Chrome. If the extension ID changes, run the installer again with the new ID.

### 4. Set your shortcut and play

1. Open `chrome://extensions/shortcuts`.
2. Find **Lyrico → Toggle Lyrico desktop lyrics** and assign **Option + Shift + Y**.
3. Open or refresh [YouTube Music](https://music.youtube.com), then play a song with synced lyrics.
4. With Chrome focused, press **Option + Shift + Y**. The lyrics and menu bar icon should appear.

> [!TIP]
> The manifest suggests **Option + Shift + L**, which can conflict with Loom. Assigning
> **Option + Shift + Y** avoids that conflict. Choose **Toggle Lyrico desktop lyrics**;
> **Activate the extension** is a different command.

Chrome starts the native app through the extension. Use the shortcut to launch it rather than
opening `Lyrico.app` directly. You can keep listening after switching to another app.

## Updating

**Installed from a download:** quit Lyrico, run the new installer, reload Lyrico at
`chrome://extensions`, refresh YouTube Music, and start the overlay with your shortcut.
The installer keeps the extension path and ID stable and preserves appearance preferences.

**Built from source:** quit Lyrico from its menu bar panel, then run these commands in your checkout:

```sh
git pull --ff-only
npm ci
npm run build
node native/macos/prepare.mjs
node native/macos/install.mjs YOUR_EXTENSION_ID
```

For an update to **both components**, click **Reload** on Lyrico at `chrome://extensions`,
refresh YouTube Music, then start the overlay with your shortcut.

For a **native-only update**, reinstall and restart the app. Chrome does not need an extension
reload. Your saved appearance settings remain in place.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| **The shortcut opens Loom** | Assign Option + Shift + Y to **Toggle Lyrico desktop lyrics** at `chrome://extensions/shortcuts`. |
| **No menu bar icon** | Focus Chrome and use the assigned shortcut. Check that the native installer used the current Lyrico extension ID. |
| **The panel opens, but there are no lyrics** | Refresh YouTube Music, play a song with synced lyrics, turn **Lyrics** on and choose **Layout → Bottom center**. |
| **Only whole lines animate** | Choose a lyrics source with word or syllable timings. Line-only sources have less timing detail. |
| **A font is missing** | The picker excludes unavailable fonts and fonts without basic Latin glyph coverage. Other scripts may still need fallback fonts. |
| **Glow looks inactive** | Enable **Word glow** and adjust it while music plays; it follows the word's timing. |
| **Two lyric interfaces appear** | Disable the original Better Lyrics extension and leave Lyrico enabled. |

Use one playing YouTube Music tab at a time. Ads, missing or unsynced lyrics, and instrumental
gaps can leave the overlay blank. If playback updates stop, stale lyrics clear after eight seconds.

For diagnostics, display behavior, cleanup and renderer details, see the
[native macOS guide](native/macos/README.md).

## Development

| Area | Location |
| --- | --- |
| Chrome ↔ native bridge | [`src/modules/nativeOverlay/`](src/modules/nativeOverlay/) |
| macOS window and menu bar UI | [`native/macos/`](native/macos/) |
| Overlay host page | [`native/macos/web/`](native/macos/web/) |
| Browser theme reference | [`STYLING-SKILL.md`](STYLING-SKILL.md) and [`STYLING.md`](STYLING.md) |

The lyrics renderer comes from the exact-pinned `@braccato/core` package. Its renderer source
lives in [braccato](https://github.com/better-lyrics/braccato); this fork supplies the native host
and bridge. See [CONTRIBUTING.md](CONTRIBUTING.md) and [AGENTS.md](AGENTS.md) before changing code.

```sh
npm run typecheck
npm run selfcheck
npm run lint
npm run knip
npm run build
```

### Build the downloadable installer

On a Mac with the source dependencies and Chrome build ready:

```sh
node native/macos/package.mjs
```

The script compiles both architectures, bundles the Chrome extension, verifies installation and
rollback in a temporary home directory, and writes the DMG, checksum and build metadata to
`dist/macos/`. It does not modify your installed Lyrico app. The **Build Lyrico macOS installer**
workflow produces the same artifacts when run on this branch.

The package uses its own committed public key to keep its unpacked Chrome extension ID stable.
This is separate from source builds and any future Chrome Web Store listing.

## Credits and license

Lyrico is based on **[Better Lyrics](https://github.com/better-lyrics/better-lyrics)** by
[boidushya](https://github.com/boidushya) and its contributors. The renderer is
**[braccato](https://github.com/better-lyrics/braccato)**. The menu bar layout takes inspiration
from **[LyricFever](https://github.com/aviwadhwa2003/LyricFever)**; Lyrico's implementation is independent.

This fork retains the [GNU GPLv3 license](LICENSE). The bundled renderer's license is preserved
in [BRACCATO-LICENSE.txt](native/macos/web/BRACCATO-LICENSE.txt). The overlay bridge is local;
the browser extension still uses its configured lyrics services. See the inherited
[privacy policy](PRIVACY.md) and [Better Lyrics documentation](README.upstream.md) for upstream details.

<details>
<summary>Original Better Lyrics contributors and version metadata</summary>

The credits and version badge below are retained from the upstream README. They are not a
separate Lyrico native app release number.

<img src="https://img.shields.io/badge/version-3.0.2 2-blue.svg" alt=""/>

<!-- ALL-CONTRIBUTORS-BADGE:START - Do not remove or modify this section -->
<img src="https://img.shields.io/badge/all_contributors-23-orange.svg" alt=""/>
<!-- ALL-CONTRIBUTORS-BADGE:END -->

<!-- ALL-CONTRIBUTORS-LIST:START - Do not remove or modify this section -->
<!-- prettier-ignore-start -->
<!-- markdownlint-disable -->
<table>
  <tbody>
    <tr>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/ZeDarkAdam"><img src="https://avatars.githubusercontent.com/u/80891624?v=4?s=100" width="100px;" alt="Oleh"/><br /><sub><b>Oleh</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=ZeDarkAdam" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://vinay-portfolioo.netlify.app/"><img src="https://avatars.githubusercontent.com/u/92705023?v=4?s=100" width="100px;" alt="VINAY CHAURASIYA"/><br /><sub><b>VINAY CHAURASIYA</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=VinayChaurasiyaA" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/Myse1f"><img src="https://avatars.githubusercontent.com/u/28757057?v=4?s=100" width="100px;" alt="Yvon"/><br /><sub><b>Yvon</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=Myse1f" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/nitinmano"><img src="https://avatars.githubusercontent.com/u/55648552?v=4?s=100" width="100px;" alt="NMPro"/><br /><sub><b>NMPro</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=nitinmano" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/adaliea"><img src="https://avatars.githubusercontent.com/u/59785640?v=4?s=100" width="100px;" alt="Adalie Ahuja"/><br /><sub><b>Adalie Ahuja</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=adaliea" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/Kiroolos"><img src="https://avatars.githubusercontent.com/u/43939903?v=4?s=100" width="100px;" alt="Kirolos ☃️"/><br /><sub><b>Kirolos ☃️</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=Kiroolos" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/cschot"><img src="https://avatars.githubusercontent.com/u/40297097?v=4?s=100" width="100px;" alt="cschot"/><br /><sub><b>cschot</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=cschot" title="Code">💻</a></td>
    </tr>
    <tr>
      <td align="center" valign="top" width="14.28%"><a href="https://gustavostz.com/"><img src="https://avatars.githubusercontent.com/u/48111506?v=4?s=100" width="100px;" alt="Gustavo Steinmetz"/><br /><sub><b>Gustavo Steinmetz</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=gustavostz" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://aircraft192.de/"><img src="https://avatars.githubusercontent.com/u/92523442?v=4?s=100" width="100px;" alt="Aircraft192"/><br /><sub><b>Aircraft192</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=Aircraft192" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/ramansg"><img src="https://avatars.githubusercontent.com/u/19746632?v=4?s=100" width="100px;" alt="ramansg"/><br /><sub><b>ramansg</b></sub></a><br /><a href="#plugin-ramansg" title="Plugin/utility libraries">🔌</a> <a href="https://github.com/better-lyrics/better-lyrics/commits?author=ramansg" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/The-Developer-Nate"><img src="https://avatars.githubusercontent.com/u/67196220?v=4?s=100" width="100px;" alt="TheDevNate"/><br /><sub><b>TheDevNate</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=The-Developer-Nate" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="http://github.com/mukeenanyafiq"><img src="https://avatars.githubusercontent.com/u/93072673?v=4?s=100" width="100px;" alt="Keenan Yafiq"/><br /><sub><b>Keenan Yafiq</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=mukeenanyafiq" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/SashaGonch228"><img src="https://avatars.githubusercontent.com/u/78559764?v=4?s=100" width="100px;" alt="SashaGonch228"/><br /><sub><b>SashaGonch228</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=SashaGonch228" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/chengggit"><img src="https://avatars.githubusercontent.com/u/118322222?v=4?s=100" width="100px;" alt="chengg"/><br /><sub><b>chengg</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=chengggit" title="Code">💻</a></td>
    </tr>
    <tr>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/ShuiGuiPoppy"><img src="https://avatars.githubusercontent.com/u/219837672?v=4?s=100" width="100px;" alt="ShuiGuiPoppy"/><br /><sub><b>ShuiGuiPoppy</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=ShuiGuiPoppy" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="http://ibratabian17.github.io"><img src="https://avatars.githubusercontent.com/u/71920907?v=4?s=100" width="100px;" alt="Ibra Al Tabian"/><br /><sub><b>Ibra Al Tabian</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=ibratabian17" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://binimum.org"><img src="https://avatars.githubusercontent.com/u/61615730?v=4?s=100" width="100px;" alt="binimum"/><br /><sub><b>binimum</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=binimum" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/noobpro45"><img src="https://avatars.githubusercontent.com/u/137317223?v=4?s=100" width="100px;" alt="Michael"/><br /><sub><b>Michael</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=noobpro45" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/MeDustyy"><img src="https://avatars.githubusercontent.com/u/58863601?v=4?s=100" width="100px;" alt="Oleksandr"/><br /><sub><b>Oleksandr</b></sub></a><br /><a href="#ideas-MeDustyy" title="Ideas, Planning, & Feedback">🤔</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/llc1123"><img src="https://avatars.githubusercontent.com/u/5478730?v=4?s=100" width="100px;" alt="粒粒橙"/><br /><sub><b>粒粒橙</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=llc1123" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://portfolio-website-liart-nu-45.vercel.app/"><img src="https://avatars.githubusercontent.com/u/152849669?v=4?s=100" width="100px;" alt="Aditya Sai prem"/><br /><sub><b>Aditya Sai prem</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=Adityuhh11" title="Code">💻</a></td>
    </tr>
    <tr>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/snowyukitty"><img src="https://avatars.githubusercontent.com/u/270071858?v=4?s=100" width="100px;" alt="snowyukitty"/><br /><sub><b>snowyukitty</b></sub></a><br /><a href="https://github.com/better-lyrics/better-lyrics/commits?author=snowyukitty" title="Code">💻</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/tommyorwhat"><img src="https://avatars.githubusercontent.com/u/111241986?v=4?s=100" width="100px;" alt="Tommy"/><br /><sub><b>Tommy</b></sub></a><br /><a href="#design-tommyorwhat" title="Design">🎨</a> <a href="https://github.com/better-lyrics/better-lyrics/commits?author=tommyorwhat" title="Code">💻</a></td>
    </tr>
  </tbody>
</table>

<!-- markdownlint-restore -->
<!-- prettier-ignore-end -->

<!-- ALL-CONTRIBUTORS-LIST:END -->

</details>
