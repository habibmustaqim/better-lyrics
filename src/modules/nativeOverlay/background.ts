import { isOverlayFrame } from "@modules/nativeOverlay/protocol";
import { warnBackground } from "@core/logger";

export function startNativeOverlayBackground(): void {
  let native: chrome.runtime.Port | null = null;
  let owner: number | undefined;
  let enabled = false;
  let generation = 0;
  function connect(): void {
    if (native) return;
    const port = chrome.runtime.connectNative("org.lyrico.overlay");
    native = port;
    port.onMessage.addListener(message => {
      if (
        native !== port ||
        owner === undefined ||
        message?.action !== "transport" ||
        !["previous", "play-pause", "next"].includes(message.command)
      )
        return;
      void chrome.tabs
        .sendMessage(owner, { action: "lyrico-transport", command: message.command }, { frameId: 0 })
        .catch(error => warnBackground("Lyrico transport failed:", error));
    });
    port.onDisconnect.addListener(() => {
      const error = chrome.runtime.lastError;
      if (native !== port) return;
      native = null;
      enabled = false;
      owner = undefined;
      void chrome.storage.local.set({ nativeOverlayEnabled: false });
      if (error) warnBackground("Lyrico: install the native host before enabling the overlay.", error.message);
    });
  }
  function apply(value: boolean): void {
    enabled = value;
    if (enabled) connect();
    else {
      const port = native;
      native = null;
      owner = undefined;
      port?.disconnect();
    }
  }
  chrome.storage.onChanged.addListener((changes, area) => {
    if (area === "local" && changes.nativeOverlayEnabled) {
      generation++;
      apply(changes.nativeOverlayEnabled.newValue === true);
    }
  });
  const initialGeneration = generation;
  void chrome.storage.local.get("nativeOverlayEnabled").then(result => {
    if (generation === initialGeneration) apply(result.nativeOverlayEnabled === true);
  });
  chrome.commands.onCommand.addListener(command => {
    if (command === "toggle-native-overlay") {
      void chrome.storage.local.set({ nativeOverlayEnabled: !enabled });
    }
  });
  chrome.runtime.onMessage.addListener((message, sender) => {
    if (
      !enabled ||
      !native ||
      sender.id !== chrome.runtime.id ||
      sender.frameId !== 0 ||
      sender.origin !== "https://music.youtube.com" ||
      sender.tab?.id === undefined ||
      message?.action !== "lyrico-frame" ||
      !isOverlayFrame(message.frame)
    )
      return;
    if (owner !== undefined && owner !== sender.tab.id && !message.frame.playing) return;
    if (JSON.stringify(message.frame).length > 500_000) return;
    owner = sender.tab.id;
    native.postMessage(message.frame);
  });
  chrome.tabs.onRemoved.addListener(tabId => {
    if (owner === tabId) {
      owner = undefined;
      native?.postMessage({ clear: true });
    }
  });
}
