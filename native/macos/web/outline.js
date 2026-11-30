import { createLyricsRenderer } from "./vendor/js/renderer.js";

// A glow-free mask keeps the outline on the glyphs, independently of highlight glow.
export function createOutline(source) {
  const mount = document.getElementById("outline-lyrics");
  const filter = document.getElementById("lyrico-outline");
  const dilation = document.getElementById("outline-dilation");
  const flood = document.getElementById("outline-color");
  let renderer;
  let lyrics = [];
  let songKey;
  let playback;
  let enabled = false;

  function copyLayout() {
    if (!renderer) return;
    filter.setAttribute("width", String(mount.clientWidth + 16));
    filter.setAttribute("height", String(mount.clientHeight + 16));
    const original = source()?.lines ?? [];
    for (const [i, line] of renderer.lines.entries()) {
      const style = original[i]?.lyricElement.style;
      if (!style) continue;
      line.lyricElement.style.setProperty("font-size", style.fontSize, "important");
      line.lyricElement.style.setProperty("--lyrico-spacing", style.getPropertyValue("--lyrico-spacing"));
    }
    renderer.relayout();
  }
  function syncStyle(from) {
    mount.style.cssText = from.style.cssText;
    for (const name of ["text-color", "lyric-active-color", "lyric-inactive-color", "highlight-color"])
      mount.style.setProperty(`--blyrics-${name}`, "white");
    for (const name of ["animate-highlight-glow", "word-past-opacity"])
      mount.style.setProperty(`--blyrics-${name}`, name === "word-past-opacity" ? "1" : "0");
    for (const name of ["text-shadow", "active-text-shadow", "line-hover-text-shadow"])
      mount.style.setProperty(`--blyrics-${name}`, "none");
    copyLayout();
  }
  return {
    appearance(a, from) {
      enabled = a.outline && a.outlineWidth > 0 && a.outlineOpacity > 0;
      dilation.setAttribute("radius", String(a.outlineWidth));
      flood.setAttribute("flood-color", a.outlineColor);
      flood.setAttribute("flood-opacity", String(a.outlineOpacity));
      mount.hidden = !enabled;
      if (!enabled) {
        renderer?.destroy();
        renderer = undefined;
        return;
      }
      if (!renderer) {
        renderer = createLyricsRenderer({
          document,
          window,
          mount,
          layout: "stage",
          host: {
            getScrollElement: () => mount,
            isViewVisible: () => enabled,
            log: (...args) => window.webkit?.messageHandlers.lyrico.postMessage({ error: args.map(String).join(" ") }),
          },
        });
        syncStyle(from);
        if (lyrics.length) renderer.setLyrics(lyrics, { songKey });
        copyLayout();
        if (playback) renderer.tick(...playback);
      }
    },
    syncStyle,
    copyLayout,
    setLyrics(next, key) {
      lyrics = next;
      songKey = key;
      playback = undefined;
      if (renderer) {
        renderer.setLyrics(lyrics, { songKey });
        copyLayout();
      }
    },
    tick(time, options) {
      playback = [time, options];
      renderer?.tick(time, options);
    },
    clear() {
      lyrics = [];
      songKey = undefined;
      playback = undefined;
      renderer?.clear();
    },
  };
}
