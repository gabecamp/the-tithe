// The health vial: a brass-collared glass tube on a gear base, 24 x 48 px. The inside of the glass is left
// clear, so the game draws the liquid behind it (x 8..15, rows 6..36) at the level it needs, and the glass
// sits over the liquid. Nothing here moves.
pal({
  k: "#0a0f14",                       // ink outline
  b: "#c9a24a", B: "#7a5a22", H: "#f4d67a",   // brass, its shade, its highlight
  g: "#a8f0e8", w: "#eafff8",         // glass wall, glass glint
})

const VW = 24, VH = 48
const vial = (x, y) => {
  // the flared glass lip and the glass wall
  if (y >= 4 && y <= 5 && x >= 6 && x <= 17) return x === 6 || x === 17 ? "k" : "g"
  if (y >= 6 && y <= 36) {
    if (x === 6 || x === 17) return "k"
    if (x === 7 || x === 16) return "g"
    if (x === 8 && y >= 7 && y <= 34) return "w"          // the glint down the inside
    if (x >= 6 && x <= 17) return null                      // the liquid shows through the glass
  }
  // the glass foot
  if (y === 37 && x >= 7 && x <= 16) return "g"
  if (y === 38 && x >= 6 && x <= 17) return "k"
  // the brass collar that holds the glass to the base
  if (y >= 39 && y <= 41 && x >= 4 && x <= 19) {
    if (x === 4 || x === 19) return "k"
    if (y === 39) return "H"
    if (y === 41) return "B"
    return "b"
  }
  // the gear base: an ellipse of brass with a dark rim and a central boss
  if (y >= 42 && y <= 46) {
    const dx = (x + 0.5 - 12) / 10.5, dy = (y + 0.5 - 44.5) / 3.2
    const d = dx * dx + dy * dy
    if (d > 1.0) return null
    if (d > 0.72) return "k"
    if (Math.abs(x - 12) <= 1 && Math.abs(y - 44) <= 1) return "H"
    return d > 0.5 ? "B" : "b"
  }
  // two brass rings round the glass
  if ((y === 12 || y === 13 || y === 30 || y === 31) && (x === 4 || x === 19)) return "k"
  if ((y === 12 || y === 13 || y === 30 || y === 31) && (x === 5 || x === 18)) return y === 12 || y === 30 ? "H" : "b"
  if ((y === 12 || y === 13 || y === 30 || y === 31) && (x === 3 || x === 20)) return "k"
  if ((y === 12 || y === 13 || y === 30 || y === 31) && (x === 2 || x === 21)) return "B"
  return null
}

sprite("vial", grid(VW, VH, vial))

function grid(w, h, f) {
  const rows = []
  for (let y = 0; y < h; y++) {
    let r = ""
    for (let x = 0; x < w; x++) r += f(x, y) || "."
    rows.push(r)
  }
  return rows.join("\n")
}
