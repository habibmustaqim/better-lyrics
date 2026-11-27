import { load, createLyricsRenderer, canvasFor, snapshotCanvas } from "./vendor/js/renderer.js";
const mount = document.getElementById("lyrics");
const status = document.getElementById("status");
const report = message => window.webkit?.messageHandlers.lyrico.postMessage(message);
let renderer;
let songKey;
let styleKey;
let oldVariables = [];
let appearance = {
  family: "Satoshi",
  size: 32,
  weight: 700,
  color: "#FFFFFF",
  opacity: 1,
  spacing: 0,
  shadow: true,
  animated: true,
};
let lastFrame = 0;
let stale = false;
const localStyle = document.createElement("style");
document.head.append(localStyle);
window.lyricoStyle = style => {
  appearance = { ...appearance, ...style };
  applyAppearance();
};
function applyAppearance() {
  const a = appearance;
  const set = (key, value) => mount.style.setProperty(`--blyrics-${key}`, value);
  set("font-family", `${JSON.stringify(a.family)}, -apple-system, sans-serif`);
  set("font-size", `${a.size}px`);
  set("font-weight", String(a.weight));
  set("text-color", a.color);
  set("lyric-active-color", a.color);
  set("lyric-inactive-color", `color-mix(in srgb, ${a.color} 35%, transparent)`);
  set("highlight-color", `color-mix(in srgb, ${a.color} 50%, transparent)`);
  set("glow-color", a.color);
  for (const key of ["text-shadow", "active-text-shadow"]) set(key, a.shadow ? "0 2px 5px rgb(0 0 0 / 0.8)" : "none");
  for (const key of ["line-scale", "word-wobble", "highlight-glow", "highlight-fade", "scroll", "instrumental"]) {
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
  mount.style.opacity = String(a.opacity);
  localStyle.textContent = `.blyrics--line, .blyrics--romanized, .blyrics--translated { letter-spacing: ${Number(a.spacing)}px !important; }`;
  renderer?.relayout();
}
let mirroredVariables = {};
window.lyricoReceive = frame => {
  if (!renderer) return;
  lastFrame = performance.now();
  stale = false;
  if (frame.clear) {
    renderer.clear();
    songKey = undefined;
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
    applyAppearance();
  }
  if (songKey !== frame.songKey) {
    songKey = frame.songKey;
    report({ state: `Received ${frame.lyrics.length} lines, ${Object.keys(frame.variables).length} style variables` });
    if (frame.lyrics.length) {
      renderer.setLyrics(frame.lyrics, { songKey });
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
    } else renderer.clear();
  }
  if (frame.lyrics.length)
    renderer.tick(frame.currentTime, {
      ...frame.options,
      isPlaying: frame.playing,
      eventCreationTime: frame.capturedAt,
    });
};
setInterval(() => {
  if (!stale && performance.now() - lastFrame > 8000) {
    renderer?.clear();
    songKey = undefined;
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
