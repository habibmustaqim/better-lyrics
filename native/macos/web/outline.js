// Outline the actual painted glyphs so their karaoke alpha and motion stay in sync.
export function createOutline(mount) {
  const filter = document.getElementById("lyrico-outline");
  const dilation = document.getElementById("outline-dilation");
  const flood = document.getElementById("outline-color");
  return {
    appearance(a) {
      const enabled = a.effect === "outline" && a.outlineWidth > 0 && a.outlineOpacity > 0;
      dilation.setAttribute("radius", String(a.outlineWidth));
      flood.setAttribute("flood-color", a.outlineColor);
      flood.setAttribute("flood-opacity", String(a.outlineOpacity));
      filter.setAttribute("width", String(mount.clientWidth + 16));
      filter.setAttribute("height", String(mount.clientHeight + 16));
      mount.style.filter = enabled ? 'url("#lyrico-outline")' : "none";
    },
  };
}
