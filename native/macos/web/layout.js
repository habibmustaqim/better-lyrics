// The overlay reserves at most two text rows, shared by simultaneous singers.
export function rowBudgets(lyrics) {
  const budgets = lyrics.map(() => 2);
  for (let i = 1; i < lyrics.length; i++) {
    const previous = lyrics[i - 1];
    const current = lyrics[i];
    if (
      !previous.isInstrumental &&
      !current.isInstrumental &&
      previous.words.trim() &&
      current.words.trim() &&
      current.startTimeMs < previous.startTimeMs + previous.durationMs - 150
    ) {
      budgets[i - 1] = 1;
      budgets[i] = 1;
    }
  }
  return budgets;
}

export function mainLyrics(lyrics) {
  return lyrics.map(line => ({
    ...line,
    translation: undefined,
    translations: undefined,
    romanization: undefined,
    timedRomanization: undefined,
    parts: line.parts?.map(part => ({ ...part, isBackground: false, backgroundGroup: undefined })),
  }));
}

export function fitLyricLines(renderer, lyrics, size, spacing) {
  const budgets = rowBudgets(lyrics);
  for (const [index, line] of renderer.lines.entries()) {
    const element = line.lyricElement;
    if (!lyrics[index]?.words.trim() || lyrics[index].isInstrumental) continue;
    const fits = fontSize => {
      element.style.setProperty("font-size", `${fontSize}px`, "important");
      element.style.setProperty("--lyrico-spacing", `${(spacing * fontSize) / size}px`);
      const rect = element.getBoundingClientRect();
      const maxHeight = fontSize * (1.333 * budgets[index] + 0.2);
      return rect.height <= maxHeight + 0.5 && element.scrollWidth <= element.parentElement.clientWidth;
    };
    if (fits(size)) continue;
    let low = 1;
    let high = size;
    for (let step = 0; step < 10; step++) {
      const mid = (low + high) / 2;
      if (fits(mid)) low = mid;
      else high = mid;
    }
    fits(low);
  }
  renderer.relayout();
}
