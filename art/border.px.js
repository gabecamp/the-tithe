// The dock's border: an eye that blinks, and a tentacle that writhes, for the Owed panel.
// Drawn pixel by pixel in code (a grid per sprite), so every pixel has a reason: the eye has a slit
// pupil, a bloodshot sclera and six hooked spines; the tentacle tapers, has suckers, and sways in four
// poses that the game cycles through.
pal({
  k: "#0a0f14",                                  // ink
  b: "#cfc8b0", B: "#8a8270", l: "#efe9d6",      // sclera, its shade, its wet glint
  M: "#c84a7a", m: "#7a2a46",                    // veins and the lid's wet edge
  e: "#e89a3c", a: "#b8702a", D: "#2a1c18",      // iris, its lower half, its edge
  q: "#8ab8a0", v: "#3f7a6a", u: "#1f4a4a",      // tentacle: pale, mid, deep
  P: "#5d3a6e", x: "#d8c8e8",                    // the purple tip, sucker rims
})

// A grid of cells from a function of (x, y); null is a clear pixel.
const grid = (w, h, f) => {
  const rows = []
  for (let y = 0; y < h; y++) {
    let r = ""
    for (let x = 0; x < w; x++) r += f(x, y) || "."
    rows.push(r)
  }
  return rows.join("\n")
}

// ---------- the eye (24 x 24) ----------
const EC = 11.5, ER = 10.5
const eyeOpen = (x, y) => {
  const dx = x - EC, dy = y - EC
  const d = Math.hypot(dx, dy), a = Math.atan2(dy, dx)
  if (d > ER + 0.6) return Math.abs(Math.sin(3 * a)) > 0.97 && d < ER + 2.4 ? "k" : null   // six spines
  if (d > ER - 0.5) return "k"
  if (Math.abs(dx) <= 0.9 && Math.abs(dy) <= 5.5 && d < 7) return "k"                       // the slit
  if (d < 6.6) return d > 5.5 ? "D" : dy > 0 ? "a" : "e"                                     // iris
  if (d > ER - 2.2) return "B"
  if (Math.hypot(x - 8, y - 7) <= 1.2) return "l"                                            // the wet glint
  if (d > 7 && Math.sin(x * 1.3 + y * 0.7) > 0.96) return "M"                                // veins
  return "b"
}

// Shut: a lens of lid with lashes hanging below it.
const eyeShut = (x, y) => {
  const dx = x - EC, dy = y - EC
  if (Math.abs(dx) > ER) return null
  const half = 1.6 * Math.sqrt(Math.max(0, 1 - (dx / ER) ** 2))
  const ad = Math.abs(dy)
  if (ad <= half - 0.5) return "m"
  if (ad <= half + 0.5) return "k"
  if (dy > 0 && dy < half + 4 && x % 4 === 1 && Math.abs(dx) < ER - 2) return "k"            // lashes
  return null
}

// ---------- the tentacle (14 x 64), base at the bottom ----------
const TW = 14, TH = 64
// one row's body: centre and radius, from the base (t = 0) to the tip (t = 1)
const tentacleAt = (phase, y) => {
  const t = (TH - 1 - y) / (TH - 1)
  const cx = 6.5 + 4.6 * Math.sin(t * 4.2 + phase) * t
  const r = 1.1 + 3.2 * (1 - t)
  return { t, cx, r }
}
const inBody = (x, y, phase) => {
  if (x < 0 || y < 0 || x >= TW || y >= TH) return false
  const { cx, r } = tentacleAt(phase, y)
  return Math.abs(x + 0.5 - cx) <= r
}
const tentacle = (phase) => (x, y) => {
  if (!inBody(x, y, phase)) {
    const touch = inBody(x - 1, y, phase) || inBody(x + 1, y, phase) || inBody(x, y - 1, phase) || inBody(x, y + 1, phase)
    return touch ? "k" : null
  }
  const { t, cx, r } = tentacleAt(phase, y)
  const o = (x + 0.5 - cx) / r
  if (t > 0.9) return "P"                                            // the tip goes purple
  if (o > -0.15 && o < 0.5 && y % 6 === 2 && Math.abs(o) < 0.7) return "x"   // suckers
  if (o < -0.35) return "q"
  if (o < 0.35) return "v"
  return "u"
}

sprite("border_eye", grid(24, 24, eyeOpen))
sprite("border_shut", grid(24, 24, eyeShut))
for (let f = 0; f < 4; f++) sprite("border_tent_" + f, grid(TW, TH, tentacle(f * Math.PI / 2)))
