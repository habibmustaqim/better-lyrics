# Lyrico native macOS overlay (prototype)

An unofficial Better Lyrics fork for Chrome plus a Swift/AppKit native messaging host.
The host displays the active lyric and the next line in a transparent, floating window.
There is no Electron, webview, local HTTP server, or additional lyrics service.

The Chrome extension builds and its checks can run on Linux. The Swift host still needs
compilation and end-to-end testing on a Mac; this is not a signed/notarized release installer.

## Install on a Mac

Requirements: Google Chrome, Node.js 22.12 or newer, and Xcode Command Line Tools
(`xcode-select --install`, if not already installed).

1. In this checkout, run `npm ci` then `npm run build`.
2. Disable the original Better Lyrics extension to avoid injecting two copies.
   Open `chrome://extensions`, enable Developer mode, choose **Load unpacked**,
   and select this checkout's `dist/chrome` folder.
3. Copy the new extension's 32-character ID from `chrome://extensions`, then run:

   ```sh
   node native/macos/install.mjs YOUR_EXTENSION_ID
   ```

   This builds `~/Applications/Lyrico.app` for this Mac and registers
   `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/org.lyrico.overlay.json`.
   Only the supplied extension ID is allowed to connect. If the unpacked extension's
   directory changes, its ID may change; rerun the installer with the new ID.
4. Open or refresh YouTube Music, play a song, then press **Option + Shift + L**.
   Chrome launches the native app automatically. Do not launch the app manually:
   its input pipe comes from Chrome. Change the shortcut at `chrome://extensions/shortcuts`
   if Chrome reports a conflict.

The menu bar's **♫** menu controls visibility, text size and position. Use **Unlock / Lock
Position** to drag the overlay, then lock it again for a fully transparent, click-through
window. Unlocked positioning mode adds a faint background to make its bounds visible.
Closing Chrome, disabling the shortcut, or quitting the native host closes the overlay.
Quitting the host also disables the extension setting; use the shortcut to start again.

## Scope and limits

- Line-level display, including for word/syllable-synced sources. No word highlighting yet.
- Uses Better Lyrics' loaded lyrics and playback updates; the lyrics panel need not stay selected.
- Applies the global, per-song and sync-type offset settings. Theme-specific CSS timing offsets
  are not applied to this native display.
- Unsynced/missing lyrics and ads produce a blank overlay. A connection with no frames for
  eight seconds clears stale lyrics. Instrumental gaps do not repeat the preceding line.
- Use one playing YouTube Music tab for now. Multiple playing tabs can compete for ownership.
- Background-tab timing, pause/seek, music-video remapping, displays, fullscreen Spaces,
  font clipping with long lines and Accessibility should be verified on the target Mac.
- The app uses Chrome Native Messaging (length-prefixed UTF-8 JSON over stdin), with a 64 KiB
  per-frame limit. It never evaluates messages or sends lyrics over a network.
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
