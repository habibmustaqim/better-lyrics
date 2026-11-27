import type { Lyric, TickOptions } from "@braccato/core";

export interface OverlayFrame {
  version: 2;
  songKey: string;
  title: string;
  artist: string;
  duration: number;
  lyrics: Lyric[];
  currentTime: number;
  playing: boolean;
  capturedAt: number;
  options: TickOptions;
  variables: Record<string, string>;
}

export function isOverlayFrame(value: unknown): value is OverlayFrame {
  if (!value || typeof value !== "object") return false;
  const f = value as OverlayFrame;
  const text = (v: unknown) => typeof v === "string" && v.length <= 8000;
  const number = (v: unknown) => typeof v === "number" && Number.isFinite(v);
  return (
    f.version === 2 &&
    text(f.songKey) &&
    text(f.title) &&
    text(f.artist) &&
    number(f.duration) &&
    number(f.currentTime) &&
    f.currentTime >= 0 &&
    typeof f.playing === "boolean" &&
    number(f.capturedAt) &&
    !!f.options &&
    [
      f.options.globalLyricOffset,
      f.options.lyricOffset,
      f.options.richsyncOffsetTrim,
      f.options.lineOffsetTrim,
      f.options.playbackRate,
    ].every(number) &&
    Array.isArray(f.lyrics) &&
    f.lyrics.length <= 3000 &&
    f.lyrics.every(
      line =>
        line &&
        text(line.words) &&
        number(line.startTimeMs) &&
        number(line.durationMs) &&
        (!line.parts ||
          (Array.isArray(line.parts) &&
            line.parts.length <= 1000 &&
            line.parts.every(part => part && text(part.words) && number(part.startTimeMs) && number(part.durationMs))))
    ) &&
    !!f.variables &&
    typeof f.variables === "object" &&
    Object.entries(f.variables).length <= 600 &&
    Object.entries(f.variables).every(([key, val]) => /^--blyrics-[a-z0-9-]+$/.test(key) && text(val))
  );
}
