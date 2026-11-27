const samples = ["mmmmWWWWiiii0123456789", "Hamburgefontsiv ABC xyz"];
const fallbacks = ["monospace", "serif", "sans-serif"];

// A missing family silently falls back; FontFaceSet.check() alone cannot detect that.
export async function supportedFamilies(families) {
  await document.fonts.load('700 48px "Satoshi"');
  const context = document.createElement("canvas").getContext("2d");
  if (!context) return ["Satoshi"];
  function widths(family, weight) {
    return fallbacks.flatMap(fallback => {
      context.font = `${weight} 48px ${family ? `${JSON.stringify(family)}, ` : ""}${fallback}`;
      return samples.map(sample => context.measureText(sample).width);
    });
  }
  const weights = [400, 700];
  const baselines = weights.map(weight => widths(null, weight));
  const result = [];
  for (const [index, family] of families.entries()) {
    if (typeof family !== "string" || family.length > 200) continue;
    const visible = weights.every((weight, i) =>
      widths(family, weight).some((width, j) => Math.abs(width - baselines[i][j]) > 0.01)
    );
    if (visible) result.push(family);
    if (index % 24 === 0) await new Promise(resolve => setTimeout(resolve, 0));
  }
  return [...new Set(result)];
}
