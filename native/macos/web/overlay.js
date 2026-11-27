import { load, createLyricsRenderer } from "./vendor/js/renderer.js";
const mount = document.getElementById("lyrics");
const status = document.getElementById("status");
const report = message => window.webkit?.messageHandlers.lyrico.postMessage(message);
let renderer;
let songKey;
let styleKey;
let oldVariables = [];
let fontSize = 32;
let lastFrame = 0;
let stale = false;
window.lyricoResize = size => {
  fontSize = size;
  mount.style.setProperty("--blyrics-font-size", `${size}px`);
  renderer?.relayout();
};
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
    window.lyricoResize(fontSize);
  }
  if (songKey !== frame.songKey) {
    songKey = frame.songKey;
    if (frame.lyrics.length) renderer.setLyrics(frame.lyrics, { songKey });
    else renderer.clear();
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
  report({ ready: true });
} catch (error) {
  status.textContent = "Lyrico renderer could not start.";
  report({ error: String(error) });
}
window.addEventListener("error", e => report({ error: e.message }));
window.addEventListener("unhandledrejection", e => report({ error: String(e.reason) }));
