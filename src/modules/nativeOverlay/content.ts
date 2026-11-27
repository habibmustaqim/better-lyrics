import { sendTransport } from "@modules/ui/playerControls/playerBarControls";
import { PLAYER_TIME_EVENT } from "@constants";
import { AppState, type PlayerDetails } from "@core/appState";
import { logError } from "@core/logger";
import { isAdPlaying } from "@modules/ui/dom";
import { mainView } from "@modules/ui/mainLyricsView";
import type { OverlayFrame } from "@modules/nativeOverlay/protocol";
import { currentViewLyrics } from "@modules/lyrics/viewLyrics";

export let nativeOverlayEnabled = false;

export function startNativeOverlay(): () => void {
  let disposed = false;
  let lastSent = 0;
  let generation = 0;
  let lastStyles = 0;
  let variables: Record<string, string> = {};
  let previousLyrics: unknown;
  let revision = 0;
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
    if (!nativeOverlayEnabled || Date.now() - lastSent < 200) return;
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
    if (view.lyrics !== previousLyrics) {
      previousLyrics = view.lyrics;
      revision++;
    }
    if (Date.now() - lastStyles > 1000) {
      lastStyles = Date.now();
      const style = getComputedStyle(mainView.container ?? document.documentElement);
      variables = {};
      for (const name of style) {
        if (/^--blyrics-[a-z0-9-]+$/.test(name)) variables[name] = style.getPropertyValue(name).trim();
      }
    }
    lastSent = Date.now();
    const frame: OverlayFrame = {
      version: 2,
      title: detail.song ?? "",
      artist: detail.artist ?? "",
      duration: Number(detail.duration) || 0,
      songKey: `${detail.videoId}/${AppState.currentProviderKey}/${revision}/${available}`,
      lyrics: lines,
      currentTime: detail.currentTime,
      capturedAt: Number.isFinite(detail.browserTime) ? detail.browserTime : Date.now(),
      playing: detail.playing === true,
      options: {
        isPlaying: detail.playing === true,
        playbackRate: detail.playbackRate ?? 1,
        globalLyricOffset: AppState.globalLyricOffset,
        lyricOffset: AppState.lyricOffset,
        richsyncOffsetTrim: AppState.richsyncOffsetTrim,
        lineOffsetTrim: AppState.lineOffsetTrim,
        smoothScroll: true,
      },
      variables,
    };
    void chrome.runtime
      .sendMessage({ action: "lyrico-frame", frame })
      .catch(error => logError("Lyrico overlay bridge failed:", error));
  };
  const onCommand = (message: { action?: string; command?: string }, sender: chrome.runtime.MessageSender): void => {
    if (sender.id !== chrome.runtime.id || message.action !== "lyrico-transport") return;
    if (message.command === "previous" || message.command === "play-pause" || message.command === "next") {
      sendTransport(document, message.command);
    }
  };
  chrome.runtime.onMessage.addListener(onCommand);
  document.addEventListener(PLAYER_TIME_EVENT, onTime);
  return () => {
    chrome.runtime.onMessage.removeListener(onCommand);
    disposed = true;
    nativeOverlayEnabled = false;
    chrome.storage.onChanged.removeListener(onStorage);
    document.removeEventListener(PLAYER_TIME_EVENT, onTime);
  };
}
