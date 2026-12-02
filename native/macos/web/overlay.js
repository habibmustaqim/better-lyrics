import { fitLyricLines, mainLyrics } from "./layout.js";
import { supportedFamilies } from "./fonts.js";
import { load, createLyricsRenderer, canvasFor, snapshotCanvas } from "./vendor/js/renderer.js";
const mount = document.getElementById("lyrics");
const status = document.getElementById("status");
const report = message => window.webkit?.messageHandlers.lyrico.postMessage(message);
let renderer;
const surface = document.getElementById("lyric-surface");
let lyrics = [];
let fitKey;
let fitQueued = false;
let measuredLines = new Map();
const lineObserver = new ResizeObserver(entries => {
  const changed = entries.some(({ target }) => {
    const previous = measuredLines.get(target);
    const rect = target.getBoundingClientRect();
    return previous && (Math.abs(previous.width - rect.width) > 0.1 || Math.abs(previous.height - rect.height) > 0.1);
  });
  if (!changed || fitQueued) return;
  fitQueued = true;
  requestAnimationFrame(() => {
    fitQueued = false;
    fitLines(true);
  });
});
let songKey;
let styleKey;
let rendererStyleKey;
let oldVariables = [];
let appearance = {
  alignment: "center",
  family: "Satoshi",
  size: 32,
  weight: 700,
  color: "#FFFFFF",
  opacity: 1,
  spacing: 0,
  karaoke: true,
  upcomingOpacity: 0.35,
  effect: "glow",
  outlineColor: "#000000",
  outlineOpacity: 1,
  outlineWidth: 2,
  animated: true,
  glowColor: "#FFFFFF",
  glowOpacity: 0.35,
  glowRadius: 12.8,
  glowDuration: 1,
  shadowColor: "#000000",
  shadowOpacity: 0.8,
  shadowBlur: 5,
  shadowX: 0,
  shadowY: 2,
};
let lastFrame = 0;
let stale = false;
const localStyle = document.createElement("style");
document.head.append(localStyle);
window.lyricoProbeFonts = async families => {
  const fonts = await supportedFamilies(families);
  report({ fonts });
  return fonts;
};
let styleFrame;
let styleWaiters = [];
window.lyricoStyle = style => {
  appearance = { ...appearance, ...style };
  // Sliders can outrun layout/rasterization on a full song. Paint only the latest style per frame.
  const done = new Promise((resolve, reject) => styleWaiters.push({ resolve, reject }));
  if (styleFrame === undefined) {
    styleFrame = requestAnimationFrame(() => {
      styleFrame = undefined;
      const waiters = styleWaiters;
      styleWaiters = [];
      try {
        applyAppearance();
        for (const waiter of waiters) waiter.resolve();
      } catch (error) {
        for (const waiter of waiters) waiter.reject(error);
      }
    });
  }
  return done;
};
function rgba(hex, alpha) {
  const value = Number.parseInt(/^#[0-9a-f]{6}$/i.test(hex) ? hex.slice(1) : "ffffff", 16);
  return `rgb(${(value >> 16) & 255} ${(value >> 8) & 255} ${value & 255} / ${Math.min(1, Math.max(0, alpha))})`;
}
// A shadow is baked into the line texture, so the compositor cannot drop it the way it drops
// SVG filters over the WebGL canvas. Zero-blur copies around the glyph read as a stroke.
function outlineShadows(a) {
  if (a.effect !== "outline" || a.outlineWidth <= 0 || a.outlineOpacity <= 0) return "none";
  const color = rgba(a.outlineColor, a.outlineOpacity);
  const count = Math.max(8, Math.ceil(a.outlineWidth * 2.5));
  return Array.from({ length: count }, (_, i) => {
    const angle = (i / count) * 2 * Math.PI;
    const x = (a.outlineWidth * Math.cos(angle)).toFixed(2);
    const y = (a.outlineWidth * Math.sin(angle)).toFixed(2);
    return `${x}px ${y}px 0 ${color}`;
  }).join(", ");
}
// The outline fills under each glyph, so a translucent upcoming word would show the outline
// colour through it. Dim it opaquely instead.
function inactiveColor(a) {
  if (!a.karaoke) return rgba(a.color, 1);
  if (outlineShadows(a) === "none") return rgba(a.color, a.upcomingOpacity);
  const value = Number.parseInt(/^#[0-9a-f]{6}$/i.test(a.color) ? a.color.slice(1) : "ffffff", 16);
  const dim = channel => Math.round(((value >> channel) & 255) * Math.min(1, Math.max(0, a.upcomingOpacity)));
  return `rgb(${dim(16)} ${dim(8)} ${dim(0)})`;
}
function applyAppearance(force = false) {
  const a = appearance;
  // Composite one shadow after the canvas; per-word shadows can exhaust the renderer's atlas.
  surface.style.filter =
    a.effect === "shadow" && a.shadowOpacity > 0
      ? `drop-shadow(${a.shadowX}px ${a.shadowY}px ${a.shadowBlur / 2}px ${rgba(a.shadowColor, a.shadowOpacity)})`
      : "none";
  surface.style.opacity = String(a.opacity);
  const nextRendererStyle = JSON.stringify([
    a.alignment,
    a.family,
    a.size,
    a.weight,
    a.color,
    a.karaoke,
    a.upcomingOpacity,
    a.spacing,
    a.animated,
    a.effect,
    a.glowColor,
    a.glowOpacity,
    a.glowRadius,
    a.glowDuration,
    a.outlineColor,
    a.outlineOpacity,
    a.outlineWidth,
  ]);
  if (!force && rendererStyleKey === nextRendererStyle) return;
  rendererStyleKey = nextRendererStyle;
  const set = (key, value) => mount.style.setProperty(`--blyrics-${key}`, value);
  set("font-family", `${JSON.stringify(a.family)}, -apple-system, sans-serif`);
  set("font-size", `${a.size}px`);
  set("font-weight", String(a.weight));
  set("text-color", a.color);
  set("lyric-active-color", a.color);
  set("lyric-inactive-color", inactiveColor(a));
  set("highlight-color", `color-mix(in srgb, ${a.color} 50%, transparent)`);
  set("glow-color", rgba(a.glowColor, a.glowOpacity));
  set("animate-highlight-glow", a.effect === "glow" ? "1" : "0");
  set("highlight-glow-radius-from", `${a.glowRadius}px`);
  set("highlight-glow-radius-to", "0");
  set("highlight-glow-duration-ratio", String(1.2 * a.glowDuration));
  set("highlight-glow-min-duration", `${1.2 * a.glowDuration}s`);
  const shadows = outlineShadows(a);
  for (const key of ["text-shadow", "active-text-shadow", "line-hover-text-shadow"]) set(key, shadows);
  for (const key of ["line-scale", "word-wobble", "highlight-fade", "scroll", "instrumental"]) {
    const name = `--blyrics-animate-${key}`;
    if (a.animated) {
      const value = mirroredVariables[name];
      if (value !== undefined) mount.style.setProperty(name, value);
      else mount.style.removeProperty(name);
    } else mount.style.setProperty(name, "0");
  }
  for (const [key, off] of Object.entries({
    "letter-wave-transform": "translateY(0)",
    "letter-wave-settle": "translateY(0)",
    "letter-wave-emphasis-scale": "1",
  })) {
    const name = `--blyrics-${key}`;
    if (!a.animated) mount.style.setProperty(name, off);
    else if (mirroredVariables[name] !== undefined) mount.style.setProperty(name, mirroredVariables[name]);
    else mount.style.removeProperty(name);
  }
  const alignment = ["left", "center", "right"].includes(a.alignment) ? a.alignment : "center";
  const margin = alignment === "left" ? "0 auto 0 0" : alignment === "right" ? "0 0 0 auto" : "0 auto";
  const layoutCSS = `
    #lyrics .blyrics-container[data-layout="stage"] > .blyrics--line {
      text-align: ${alignment} !important;
      margin: ${margin} !important;
      line-height: 1.333 !important;
      letter-spacing: var(--lyrico-spacing, ${Number(a.spacing)}px) !important;
    }
    #lyrics .blyrics--line * { letter-spacing: inherit !important; }
  `;
  if (localStyle.textContent !== layoutCSS) localStyle.textContent = layoutCSS;
  fitLines();
  renderer?.relayout();
}
function fitLines(force = false) {
  if (!renderer || !lyrics.length) return;
  const key = JSON.stringify([
    songKey,
    appearance.family,
    appearance.size,
    appearance.weight,
    appearance.spacing,
    mount.clientWidth,
  ]);
  if (!force && key === fitKey) return;
  fitKey = key;
  fitLyricLines(renderer, lyrics, appearance.size, appearance.spacing);
  lineObserver.disconnect();
  measuredLines = new Map(
    renderer.lines.map(({ lyricElement }) => [lyricElement, lyricElement.getBoundingClientRect()])
  );
  for (const element of measuredLines.keys()) lineObserver.observe(element);
}
document.fonts.addEventListener("loadingdone", () => fitLines(true));
new ResizeObserver(() => fitLines()).observe(mount);
let mirroredVariables = {};
window.lyricoReceive = frame => {
  if (!renderer) return;
  lastFrame = performance.now();
  stale = false;
  if (frame.clear) {
    clearLyrics();
    return;
  }
  if (frame.version !== 2) {
    status.textContent = "Reload the Lyrico extension, then refresh YouTube Music.";
    return;
  }
  status.textContent = "";
  const nextStyle = JSON.stringify(frame.variables);
  if (nextStyle !== styleKey) {
    styleKey = nextStyle;
    for (const name of oldVariables) mount.style.removeProperty(name);
    oldVariables = Object.keys(frame.variables);
    for (const [name, value] of Object.entries(frame.variables)) mount.style.setProperty(name, value);
    mirroredVariables = frame.variables;
    applyAppearance(true);
  }
  if (songKey !== frame.songKey) {
    songKey = frame.songKey;
    report({ state: `Received ${frame.lyrics.length} lines, ${Object.keys(frame.variables).length} style variables` });
    if (frame.lyrics.length) {
      lyrics = mainLyrics(frame.lyrics);
      renderer.setLyrics(lyrics, { songKey });
      report({ timing: renderer.syncType });
      fitLines(true);
      setTimeout(() => {
        const canvas = renderer.container && canvasFor(renderer.container);
        if (!canvas) return;
        const snapshot = snapshotCanvas(canvas);
        const pixels = snapshot?.getContext("2d")?.getImageData(0, 0, snapshot.width, snapshot.height).data;
        let painted = 0;
        if (pixels) for (let i = 3; i < pixels.length; i += 4) if (pixels[i]) painted++;
        report({
          state: `Canvas ${canvas.width}x${canvas.height}, painted pixels ${painted}, sync ${renderer.syncType}`,
        });
      }, 1500);
    } else {
      clearLyrics();
      songKey = frame.songKey;
    }
  }
  if (frame.lyrics.length) {
    const options = { ...frame.options, isPlaying: frame.playing, eventCreationTime: frame.capturedAt };
    renderer.tick(frame.currentTime, options);
  }
};
function clearLyrics() {
  lineObserver.disconnect();
  measuredLines.clear();
  lyrics = [];
  fitKey = undefined;
  songKey = undefined;
  renderer?.clear();
  report({ timing: "none" });
}
setInterval(() => {
  if (!stale && performance.now() - lastFrame > 8000) {
    clearLyrics();
    stale = true;
  }
}, 1000);
try {
  const wasm = await fetch("./vendor/pkg/braccato_core_rs_bg.wasm");
  await load(await wasm.arrayBuffer());
  renderer = createLyricsRenderer({
    document,
    window,
    mount,
    layout: "stage",
    host: {
      getScrollElement: () => mount,
      onStageLayout: box => {
        if (!box) return;
        const rect = mount.getBoundingClientRect();
        report({ bounds: { x: rect.x + box.x, y: rect.y + box.y, width: box.width, height: box.height } });
      },
      isViewVisible: () => true,
      log: (...args) => report({ error: args.map(String).join(" ") }),
    },
  });
  applyAppearance();
  report({ ready: true });
} catch (error) {
  status.textContent = "Lyrico renderer could not start.";
  report({ error: String(error) });
}
window.addEventListener("error", e => report({ error: e.message }));
window.addEventListener("unhandledrejection", e => report({ error: String(e.reason) }));
