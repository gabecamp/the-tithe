// The health vial, high resolution: 48 x 96 px, drawn at 2x in the dock. A brass finial on a flared glass
// tube, two brass clamps round the glass, and a gear base. The inside of the glass (x 16..31, rows 14..82)
// is left clear, so the game draws the liquid behind it, and the glass sits over the liquid.
pal({
  k: "#0a0f14",                                 // ink
  b: "#c9a24a", B: "#7a5a22", H: "#f4d67a", D: "#4a3414",   // brass, shade, highlight, deep shade
  g: "#a8f0e8", G: "#5fb8b0", w: "#eafff8",     // glass, its shade, its glint
})

const VW = 48, VH = 96
const cx = 23.5
const vial = (x, y) => {
  const dx = x + 0.5 - cx

  // the brass finial: a little ball on top
  if (y <= 6) {
    const r = Math.hypot(dx, y + 0.5 - 4.5)
    if (r > 4.6) return null
    if (r > 3.9) return "k"
    if (x <= 22 && y <= 3 && r < 2.6) return "H"
    return r > 2.6 ? "B" : "b"
  }

  // the brass collar that holds the tube to the stopper
  if (y >= 7 && y <= 11 && x >= 12 && x <= 35) {
    if (x === 12 || x === 35 || y === 7 || y === 11) return "k"
    if (y === 8) return "H"
    if (y === 10) return "B"
    if ((x === 14 || x === 33) && y === 9) return "H"    // rivets
    return "b"
  }

  // the flared glass lip, rows 12..14
  if (y >= 12 && y <= 14) {
    const half = [12, 11, 9][y - 12]                      // half-width of the lip at each row
    const left = cx - half, right = cx + half
    if (x < left - 0.5 || x > right + 0.5) return null
    if (x <= left + 0.6 || x >= right - 0.6) return x <= left + 0.6 && x >= left - 0.5 ? "k" : "k"
    if (y === 12) return "w"
    return "g"
  }

  // the glass tube, rows 15..82: a wall each side, a clear middle
  if (y >= 15 && y <= 82) {
    if (x === 14 || x === 33) return "k"
    if (x === 15 || x === 32) return "G"
    if (x >= 16 && x <= 31) {
      if (x === 17 && y >= 18 && y <= 78) return "w"       // the long glint
      return null                                          // the liquid shows through
    }
  }

  // the clamps: brass rings round the glass at rows 30..33 and 60..63
  if ((y >= 30 && y <= 33) || (y >= 60 && y <= 63)) {
    if (x >= 11 && x <= 13 || x >= 34 && x <= 36) {
      if (x === 11 || x === 36) return "k"
      return y === 30 || y === 60 ? "H" : "b"
    }
  }

  // the glass foot, rounded, rows 83..85
  if (y >= 83 && y <= 85) {
    const half = [7, 9, 10][y - 83]
    if (Math.abs(dx) > half + 0.5) return null
    if (Math.abs(dx) > half - 0.5) return "k"
    return y === 83 ? "G" : "g"
  }

  // the brass base collar, rows 86..89
  if (y >= 86 && y <= 89 && x >= 9 && x <= 38) {
    if (x === 9 || x === 38 || y === 86) return "k"
    if (y === 87) return "H"
    if (y === 89) return "B"
    return "b"
  }

  // the gear base: an ellipse of brass with teeth round its rim and a boss in the centre
  if (y >= 90 && y <= 95) {
    const ex = (x + 0.5 - cx) / 21.5
    const ey = (y + 0.5 - 92.5) / 4.6
    const d = Math.hypot(ex, ey)
    // teeth: small bumps on the rim every 6 columns
    const tooth = Math.abs(((x - 2) % 6) - 3) <= 1 && d > 0.9 && d < 1.12
    if (d > 1.12) return null
    if (tooth) return "B"
    if (d > 0.94) return "k"
    if (Math.abs(x - cx) <= 2.4 && Math.abs(y - 92.5) <= 1.4) return "H"    // boss
    if (Math.hypot((x + 0.5 - 15) / 3, (y + 0.5 - 92.5) / 1.8) < 1) return "D"   // a small inner gear
    return d > 0.6 ? "B" : "b"
  }
  return null
}

sprite("vial_hi", grid(VW, VH, vial))

function grid(w, h, f) {
  const rows = []
  for (let y = 0; y < h; y++) {
    let r = ""
    for (let x = 0; x < w; x++) r += f(x, y) || "."
    rows.push(r)
  }
  return rows.join("\n")
}
