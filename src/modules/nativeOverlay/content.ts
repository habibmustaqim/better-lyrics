import { PLAYER_TIME_EVENT } from "@constants";
import { AppState, type PlayerDetails } from "@core/appState";
import { logError } from "@core/logger";
import { isAdPlaying } from "@modules/ui/dom";
import { currentViewLyrics } from "@modules/lyrics/viewLyrics";

export let nativeOverlayEnabled = false;

export function startNativeOverlay(): () => void {
  let disposed = false;
  let lastSent = 0;
  let generation = 0;
  const onStorage = (changes: Record<string, chrome.storage.StorageChange>, area: string): void => {
    if (area === "local" && changes.nativeOverlayEnabled) {
      generation++;
      nativeOverlayEnabled = changes.nativeOverlayEnabled.newValue === true;
    }
  };
  chrome.storage.onChanged.addListener(onStorage);
  const initialGeneration = generation;
  void chrome.storage.local.get("nativeOverlayEnabled").then(result => {
    if (!disposed && generation === initialGeneration) nativeOverlayEnabled = result.nativeOverlayEnabled === true;
  });
  const onTime = (event: Event): void => {
    if (!nativeOverlayEnabled || Date.now() - lastSent < 100) return;
    const detail = (event as CustomEvent<PlayerDetails>).detail;
    if (!detail || !Number.isFinite(detail.currentTime)) return;
    if (detail.currentTime === 0 && Date.now() < AppState.suppressZeroTime) return;
    const view = currentViewLyrics();
    const sync = AppState.lyricData?.syncType;
    const available =
      !isAdPlaying() &&
      !view.noLyrics &&
      sync !== "none" &&
      !AppState.lyricData?.isProvisional &&
      detail.videoId === AppState.lastLoadedVideoId;
    const lines = available ? (view.lyrics ?? []) : [];
    const trim = sync === "richsync" ? AppState.richsyncOffsetTrim : AppState.lineOffsetTrim;
    const time = (detail.currentTime - AppState.globalLyricOffset - AppState.lyricOffset - trim) * 1000;
    let index = -1;
    for (let i = 0; i < lines.length; i++) {
      if (lines[i].startTimeMs <= time) index = i;
    }
    const active = lines[index];
    const current =
      active && !active.isInstrumental && time < active.startTimeMs + active.durationMs ? active.words : "";
    const next = lines[index + 1];
    lastSent = Date.now();
    void chrome.runtime
      .sendMessage({
        action: "lyrico-frame",
        current: current.slice(0, 2000),
        next: next && !next.isInstrumental ? next.words.slice(0, 2000) : "",
        playing: detail.playing === true,
      })
      .catch(error => logError("Lyrico overlay bridge failed:", error));
  };
  document.addEventListener(PLAYER_TIME_EVENT, onTime);
  return () => {
    disposed = true;
    nativeOverlayEnabled = false;
    chrome.storage.onChanged.removeListener(onStorage);
    document.removeEventListener(PLAYER_TIME_EVENT, onTime);
  };
}
