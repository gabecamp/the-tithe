// The Tithe: gameplay sprites, drawn for a 960x540 world (iso tile top is 96x48).
// Palette read off the references: near-black teal world, small warm ember lights, cold cyan glow.
// The game's shader snaps everything to these same colours.
pal({
  k: "#0a0f14",                                               // ink
  n: "#0d2b33", t: "#123c45", T: "#1b5560", c: "#4fd0d0", C: "#a8f0e8",   // sea -> glow
  D: "#2a1c18", W: "#4a3026", w: "#6e4a34", p: "#96704a",     // wood, dark -> light
  e: "#c8502a", a: "#e89a3c", Y: "#f4d67a",                   // ember, amber, flame
  b: "#cfc8b0",                                               // bone
  S: "#3a4654", s: "#66788a",                                 // stone / iron
  P: "#5d3a6e", M: "#c84a7a",                                 // the wrong purple, and what it bleeds
  g: "#3f7a45",                                               // weed
})
ramps("kDWwpb", "kSsb", "kntTcC", "kDeaY")

// Everything is authored in "units" (the old 64x32-tile pixel) and drawn at K times that, so
// one unit is a pixel and a half. Fills are textured at the real resolution, lines stay 1px.
const K = 1.5
const S = (v) => Math.round(v * K)
const h2 = (i, j) => { const q = Math.sin(i * 12.9898 + j * 78.233) * 43758.5453; return q - Math.floor(q) }
// A canvas that takes units. Wide fills of wood and iron get grain, dents and rust per real pixel.
const up = (c) => ({
  raw: c,
  hline: (x, y, w, col) => {
    const x0 = S(x), x1 = Math.max(S(x) + 1, S(x + w))
    for (let yy = S(y); yy < Math.max(S(y) + 1, S(y + 1)); yy++) {
      c.hline(x0, yy, x1 - x0, col)
      if (x1 - x0 < 5) continue
      for (let xx = x0; xx < x1; xx++) {
        const r = h2(xx, yy), g = h2(xx >> 2, yy)
        if (col === "w") { if (g < 0.10) c.hline(xx, yy, 1, "W"); else if (r < 0.06) c.hline(xx, yy, 1, "p") }
        else if (col === "S") { if (r < 0.05) c.hline(xx, yy, 1, "s"); else if (r > 0.975) c.hline(xx, yy, 1, "e"); else if (h2(xx, yy >> 2) < 0.05) c.hline(xx, yy, 1, "k") }
        else if (col === "s") { if (r < 0.06) c.hline(xx, yy, 1, "S") }
      }
    }
  },
  vline: (x, y, h, col) => { for (let xx = S(x); xx < Math.max(S(x) + 1, S(x + 1)); xx++) c.vline(xx, S(y), Math.max(1, S(y + h) - S(y)), col) },
})
const raw = (c) => c.raw || c
const kk = (c) => (c.raw ? K : 1)
const R = (c, x, y, w, h, col) => { for (let i = 0; i < h; i++) c.hline(x, y + i, w, col) }
// single real pixels: rivets, embers, eyes
const P = (c, col, ...pts) => { const r = raw(c), k = kk(c); for (let i = 0; i < pts.length; i += 2) r.hline(Math.round(pts[i] * k), Math.round(pts[i + 1] * k), 1, col) }

// 2:1 diamond for the tile top: 96 wide, 48 tall, 15 of side.
const TW = 96, TH = 48, SD = 15
const diamond = (c, y, left, right = left) => {
  for (let r = 0; r < TH; r++) {
    const hw = 2 * (r < TH / 2 ? r + 1 : TH - r)
    c.hline(TW / 2 - hw, y + r, hw, left)
    c.hline(TW / 2, y + r, hw, right)
  }
}

// The fisher: amber sou'wester (the one warm thing that is yours), dark oilskin, grey beard.
sprite("player", { mx: true, outline: "k", pivot: "bottom" }, `
  ........aaaa
  .......aaaaa
  ......aaaaaa
  .....aaaaYYa
  .....aaaaYaa
  ....aaaaaaaa
  ....aaaaaaaa
  ...aaaaaaaaa
  .eaaaaaaaaaa
  eeaaaaaaaaaa
  .eeeeeeeeeee
  ...eeDDDDDDD
  .....Dbbbbbb
  .....bbbbbbb
  .....bbkkbbb
  .....bbbbbbp
  ......bsssss
  .....Sssssss
  .....SSsssss
  ....TTSSssss
  ...TTTTSSsss
  ..TTTTTTTSSs
  .TTTTTTTTTTS
  .TTTtTTTTTTT
  TTTTtTTTTTTT
  TTTTtTTTTTTa
  TTTttTTTTTTT
  TTTttTTTTTTT
  TTbttTTTTTTa
  TTbbtTTTTTTT
  TT.ttTTTTTTT
  ...tTTTTTTTa
  ...tTTTTTTTT
  ...TTtTTTTTT
  ...TTtTTTTTT
  ...tTTTTTTTT
  ...ttttttttt
  ....tttttttt
  .....SSSS...
  .....SSSS...
  .....SSSS...
  ....kkkkk...`)

sprite("lantern", { w: 18, h: 33, outline: "k", pivot: "bottom" }, (c0) => {
  const c = up(c0)
  R(c, 4, 0, 4, 1, "S"); R(c, 3, 1, 6, 1, "S"); R(c, 2, 2, 8, 1, "s")
  R(c, 2, 3, 8, 5, "S"); R(c, 3, 3, 6, 5, "a"); R(c, 4, 3, 4, 5, "Y"); P(c, "C", 5.4, 5, 6, 5, 5.4, 5.6, 6, 5.6)
  c0.vline(S(6), S(3), S(5), "S")                                   // the bar across the glass
  R(c, 2, 8, 8, 1, "s"); R(c, 3, 9, 6, 1, "S")
  R(c, 5, 10, 2, 9, "s"); c0.vline(S(6.4), S(10), S(9), "S"); P(c, "e", 5, 13, 5.6, 16)
  R(c, 3, 19, 6, 1, "s"); R(c, 2, 20, 8, 1, "S"); R(c, 1, 21, 10, 1, "S"); P(c, "b", 2, 21, 10, 21)
})

// Rain catcher: a tin funnel on a banded barrel, water standing in the funnel.
sprite("catcher", { w: 42, h: 45, outline: "k", pivot: "bottom" }, (c0) => {
  const c = up(c0)
  R(c, 6, 12, 16, 18, "w")
  for (const x of [6, 7, 11, 15]) c.vline(x, 12, 18, "W")
  c.vline(19, 12, 18, "p"); c.vline(20, 12, 18, "p"); c.vline(21, 12, 18, "W")
  for (const y of [15, 24]) { c.hline(6, y, 16, "s"); c.hline(6, y + 1, 16, "S") }
  P(c, "b", 9, 15, 17, 24)                                    // rivets
  c.hline(0, 0, 28, "s"); c.hline(0, 1, 28, "S")
  c.hline(2, 1, 24, "c"); c.hline(3, 2, 22, "c"); c.hline(4, 3, 20, "T"); c.hline(6, 4, 16, "T")
  P(c, "C", 5, 1, 6, 1, 7, 1, 9, 2, 18, 1)                    // light on the water
  for (let i = 0; i < 7; i++) c.hline(2 + i * 2, 2 + i, 24 - i * 4, i < 3 ? "." : "S")
  for (let i = 3; i < 7; i++) { c.hline(2 + i * 2, 2 + i, 2, "s") }
  R(c, 12, 9, 4, 3, "S"); c.vline(12, 9, 3, "s")
  P(c, "g", 6, 29, 7, 29, 21, 28)
})

// Grill: an iron brazier, embers under a real flame.
sprite("grill", { w: 36, h: 33, outline: "k", pivot: "bottom" }, (c0) => {
  const c = up(c0)
  P(c, "Y", 11, 0, 11, 1, 12, 1, 10, 2, 11, 2, 12, 2, 11, 3, 12, 3, 13, 3, 14, 4)
  P(c, "a", 9, 2, 13, 1, 9, 3, 10, 3, 14, 2, 8, 4, 15, 5)
  c.hline(7, 4, 7, "a"); c.hline(9, 4, 4, "Y")
  c.hline(5, 5, 14, "a"); c.hline(8, 5, 5, "Y")
  c.hline(4, 6, 16, "e"); P(c, "a", 6, 6, 10, 6, 15, 6, 18, 6); P(c, "D", 8, 6, 13, 6)
  R(c, 2, 7, 20, 6, "S"); c.hline(2, 7, 20, "s"); c.vline(2, 7, 6, "s"); c.vline(21, 8, 5, "k")
  for (const x of [6, 10, 14, 18]) c.vline(x, 9, 3, "k")       // vents, lit from inside
  P(c, "e", 6, 10, 10, 10, 14, 10, 18, 10)
  c.hline(4, 13, 16, "S"); c.hline(6, 14, 12, "S")
  for (const x of [4, 5, 18, 19]) c.vline(x, 14, 8, x % 2 ? "S" : "s")
  c.hline(5, 18, 14, "S")
})

// Altar: a slab with a skull, finger bones, and something scratched into the face.
sprite("altar", { w: 42, h: 33, outline: "k", pivot: "bottom" }, (c0) => {
  const c = up(c0)
  R(c, 10, 0, 8, 5, "b"); c.hline(11, 5, 6, "b"); c.hline(12, 6, 4, "b")
  R(c, 11, 2, 2, 2, "k"); R(c, 15, 2, 2, 2, "k"); P(c, "k", 13, 4, 14, 4, 12, 6, 14, 6); P(c, "C", 12, 2)
  c.hline(3, 6, 5, "b"); P(c, "b", 2, 5, 8, 7, 20, 7, 21, 6, 22, 6, 23, 5, 24, 6)
  c.hline(0, 8, 28, "s"); c.hline(0, 9, 28, "S"); c.hline(1, 10, 26, "k")
  R(c, 2, 11, 24, 11, "S"); c.vline(2, 11, 11, "s"); c.vline(3, 11, 11, "s"); c.vline(25, 11, 11, "k")
  // the tally: four strokes and a strike, twice, then an unfinished row
  for (const x of [7, 9, 11, 13]) c.vline(x, 13, 4, "e")
  for (let k = 0; k < 8; k++) P(c, "a", 6 + k, 16 - Math.floor(k / 2))
  for (const x of [17, 19, 21]) c.vline(x, 13, 4, "e")
  P(c, "g", 2, 21, 3, 21, 4, 20, 24, 21)
})

// Ward: a carved post that looks back. The eye is the only cyan on the raft.
sprite("ward", { w: 24, h: 51, outline: "k", pivot: "bottom" }, (c0) => {
  const c = up(c0)
  R(c, 5, 0, 6, 30, "P"); R(c, 3, 5, 10, 16, "P"); R(c, 4, 2, 8, 3, "P")
  c.vline(3, 5, 16, "S"); c.vline(4, 2, 28, "S"); c.vline(5, 0, 2, "S"); c.vline(12, 6, 14, "k")
  R(c, 5, 8, 6, 6, "k"); R(c, 6, 9, 4, 4, "c"); R(c, 7, 10, 2, 2, "k"); P(c, "C", 6, 9, 7, 9)
  for (const [x, y] of [[6, 17], [9, 19], [7, 22], [9, 25], [6, 27]]) P(c, "c", x, y)   // runes
  P(c, "T", 7, 17, 8, 19, 8, 22, 8, 25, 7, 27)
  c.hline(4, 4, 8, "S"); c.hline(3, 21, 10, "S")
  R(c, 1, 30, 14, 4, "S"); c.hline(1, 30, 14, "s"); c.hline(0, 33, 16, "k")
})

// Drift salvage: small, low in the water, each with a wet dark underside.
sprite("wood", { outline: "k" }, `
  ........pppppppppp..
  ......pppppwwwwwpppp
  ....pppwwwwwwWwwwwww
  ..pppwwwwWwwwwwwwwWW
  ppwwwwwwwwwwWwwwWW..
  wwwWwwwwwwwwwwWW....
  WWWWWWWWWWWWWW......
  .DDDDDDDDDDD........`)
sprite("weed", { outline: "k" }, `
  ....g.....g.....
  ...gg..g..gg..g.
  ..gTg.gg.gTg.gg.
  .ggTgggTgggTggg.
  gggTTggTTggTTggg
  ggTgTggTgTggTgTg
  .gTggTggTggTggT.
  ..TT..TT..TT....`)
sprite("scrap", { outline: "k" }, `
  ....sss.........
  ...sbbss..SS....
  ..ssbsssSSSSS...
  .sssssSSSSkSSSs.
  ssssSSSSSkkSSSss
  sSSSSSSkSSSSSSSs
  .SSSSkSSSSSeSSS.
  ..SSSSSSSeeSS...`)
sprite("bottle", { outline: "k" }, `
  ..ww..
  ..ww..
  ..TT..
  .TccT.
  .TcCT.
  TTccTT
  TbbbbT
  TbkkbT
  TbbbbT
  TTccTT
  TTTTTT
  .TTTT.`)
sprite("crate", { w: 42, h: 33, outline: "k" }, (c0) => {
  const c = up(c0)
  for (let i = 0; i < 4; i++) c.hline(4 - i, i, 24, i < 3 ? "p" : "w")
  R(c, 0, 4, 28, 18, "w")
  for (const y of [9, 14]) c.hline(0, y, 28, "W")
  c.vline(0, 4, 18, "W"); c.vline(27, 4, 18, "D"); c.hline(0, 21, 28, "D")
  for (const x of [7, 19]) { R(c, x, 4, 3, 18, "S"); c.vline(x, 4, 18, "s"); P(c, "b", x + 1, 7, x + 1, 18) }
  for (let k = 0; k < 6; k++) P(c, "D", 11 + k, 16 - k)       // stencilled mark, half worn off
  P(c, "g", 1, 20, 2, 20, 2, 19, 25, 20)
})

// The lighthouse that keeps reappearing: far off, so few tones, but the lamp is real.
sprite("lighthouse", { w: 36, h: 120, pivot: "bottom" }, (c0) => {
  const c = up(c0)
  R(c, 9, 0, 6, 2, "k"); R(c, 7, 2, 10, 3, "k")
  R(c, 6, 5, 12, 8, "Y"); R(c, 10, 6, 4, 6, "C"); c.vline(6, 5, 8, "S"); c.vline(11, 5, 8, "S"); c.vline(17, 5, 8, "S")
  R(c, 3, 13, 18, 2, "S"); c.hline(3, 13, 18, "s"); for (const x of [3, 7, 11, 15, 20]) c.vline(x, 10, 3, "S")
  const body = [[6, 12, 15, 24], [5, 14, 39, 22], [3, 18, 61, 19]]
  for (const [x, w, y, h] of body) { R(c, x, y, w, h, "s"); R(c, x, y, Math.floor(w / 3), h, "S"); c.vline(x + w - 1, y, h, "b") }
  for (const y of [22, 30, 46, 54, 66, 74]) c.hline(4, y, 16, "S")
  for (const [x, y] of [[13, 19], [12, 34], [14, 49], [12, 63]]) R(c, x, y, 2, 3, "k")
  P(c, "a", 13, 34, 14, 50)                                    // two windows are lit. Nobody lives there.
  R(c, 10, 73, 4, 7, "k")
})

// ---------------------------------------------------------------- tile variants
// The top face is painted per real pixel in plank space: (u, v) run along the two iso axes, so a
// tile is described as "n planks of these materials" and no two cells need look the same.
const WOOD = { b: "w", d: "W", l: "p" }, DARK = { b: "W", d: "D", l: "w" }, TIN = { b: "S", d: "k", l: "s", metal: true }
const tileTop = (cfg) => (c) => {
  const { n, mats, swap = false, seed = 1, holes = [], patch = null, side = ["W", "D", "D", "k"] } = cfg
  for (let d = SD; d > 0; d--) diamond(c, d, d > SD - 4 ? side[2] : side[0], d > SD - 4 ? side[3] : side[1])
  for (let r = 0; r < TH; r++) {
    const hw = 2 * (r < TH / 2 ? r + 1 : TH - r)
    for (let x = TW / 2 - hw; x < TW / 2 + hw; x++) {
      const a = (x + 0.5 - TW / 2) / (TW / 2), b = (r + 0.5 - TH / 2) / (TH / 2)
      let u = (a + b) / 2 + 0.5, v = (b - a) / 2 + 0.5
      if (swap) [u, v] = [v, u]
      const i = Math.max(0, Math.min(n - 1, Math.floor(v * n))), f = v * n - i, m = mats[i % mats.length]
      const joint = 0.2 + 0.6 * h2(i, seed)
      const kd = Math.hypot((u - (0.12 + 0.76 * h2(i, seed + 31))) * n, f - 0.6)
      let col = m.b
      if (f < 0.09) col = m.d                                                          // seam
      else if (f < 0.18) col = m.l                                                     // its lit edge
      else if (Math.abs(u - joint) < 0.012) col = m.d                                  // butt joint
      else if (!m.metal && Math.abs(Math.abs(u - joint) - 0.035) < 0.012 && (Math.abs(f - 0.35) < 0.07 || Math.abs(f - 0.78) < 0.07)) col = "S"   // nails
      else if (!m.metal && kd < 0.13) col = "D"                                        // knot
      else if (!m.metal && kd < 0.22) col = m.d
      else if (h2(Math.floor(u * 24), i * 7 + seed) < 0.07) col = m.d                  // a split along the grain
      else if (!m.metal && h2(Math.floor(u * 40), Math.floor(f * 5) + i * 13 + seed) < 0.10) col = m.l   // paler fibres
      else if (m.metal && h2(Math.floor(u * 48), Math.floor(v * 48) + seed) < 0.05) col = "e"            // rust
      else if (m.metal && h2(Math.floor(u * 12), Math.floor(v * 12) + seed + 5) < 0.12) col = "s"        // dents catch light
      if (m.metal && f >= 0.18 && f < 0.28 && Math.floor(u * 24) % 4 === 1) col = "b"  // rivets
      if (patch && u > patch[0] && u < patch[2] && v > patch[1] && v < patch[3]) {
        const edge = u - patch[0] < 0.035 || v - patch[1] < 0.035, low = patch[2] - u < 0.035 || patch[3] - v < 0.035
        const corner = (u - patch[0] < 0.07 || patch[2] - u < 0.07) && (v - patch[1] < 0.07 || patch[3] - v < 0.07)
        col = corner ? "b" : edge ? "s" : low ? "k" : (h2(Math.floor(u * 30), Math.floor(v * 30)) < 0.1 ? "e" : "S")
      }
      for (const [u0, v0, u1, v1] of holes) if (u > u0 && u < u1 && v > v0 && v < v1) col = v - v0 < 0.035 ? "k" : (h2(x, r) < 0.12 ? "T" : "t")
      c.hline(x, r, 1, col)
    }
  }
  for (let k = 0; k < TH / 2; k++) { c.hline(2 * k, TH / 2 + k, 2, mats[0].l); c.hline(TW - 2 - 2 * k, TH / 2 + k, 2, mats[0].l) }
  for (let j = 0; j < 4; j++) {                                                         // rope lashings over the rim
    if (h2(j, seed + 3) < 0.75) { const x = 10 + j * 9; R(c, x, 27 + (x >> 1), 3, 4, "b"); c.hline(x, 31 + (x >> 1), 3, "D"); c.hline(x + 1, 28 + (x >> 1), 1, "p") }
    if (h2(j, seed + 9) < 0.75) { const x = 83 - j * 9; R(c, x, 27 + ((TW - x) >> 1), 3, 4, "b"); c.hline(x, 31 + ((TW - x) >> 1), 3, "D") }
  }
  for (const x of [12, 24, 36]) c.vline(x, 26 + x / 2, 11, side[2])
  for (const x of [60, 72, 84]) c.vline(x, 26 + (TW - x) / 2, 11, side[3])
  for (let j = 0; j < 10; j++) {                                                        // weed and wet on the waterline
    const x = 4 + Math.floor(h2(j, seed + 20) * 88), y = ((x < 48 ? 30 + x / 2 : 30 + (TW - x) / 2) + 5) | 0
    c.hline(x, y, 1, "g"); if (j % 2) c.hline(x, y + 1, 2, "g"); if (j % 3 === 0) c.hline(x + 2, y + 3, 1, "T")
  }
}
sprite("tile_plank_0", { w: 96, h: 63 }, tileTop({ n: 4, mats: [WOOD, WOOD, WOOD, DARK], seed: 13 }))
sprite("tile_plank_1", { w: 96, h: 63 }, tileTop({ n: 4, mats: [WOOD, WOOD, DARK, WOOD], swap: true, seed: 4, patch: [0.55, 0.1, 0.85, 0.4] }))
sprite("tile_plank_2", { w: 96, h: 63 }, tileTop({ n: 3, mats: [WOOD, DARK, WOOD], seed: 7 }))
sprite("tile_plank_3", { w: 96, h: 63 }, tileTop({ n: 5, mats: [DARK, WOOD, WOOD, DARK, WOOD], swap: true, seed: 11, holes: [[0.78, 0.62, 0.95, 0.8]] }))
// the pile you wake on: whatever floated
sprite("tile_junk_0", { w: 96, h: 63 }, tileTop({ n: 4, mats: [WOOD, TIN, DARK, WOOD], seed: 2, holes: [[0.1, 0.05, 0.22, 0.2]] }))
sprite("tile_junk_1", { w: 96, h: 63 }, tileTop({ n: 3, mats: [TIN, WOOD, DARK], swap: true, seed: 5, patch: [0.1, 0.5, 0.45, 0.9] }))
sprite("tile_junk_2", { w: 96, h: 63 }, tileTop({ n: 6, mats: [DARK, WOOD, DARK, TIN, WOOD, DARK], seed: 9, holes: [[0.4, 0.33, 0.9, 0.36], [0.1, 0.66, 0.7, 0.69]] }))
// plated hull: riveted tin over the planks, heavier and it floats more
sprite("tile_hull_0", { w: 96, h: 63 }, tileTop({ n: 2, mats: [TIN], seed: 3, side: ["s", "S", "S", "k"] }))
sprite("tile_hull_1", { w: 96, h: 63 }, tileTop({ n: 3, mats: [TIN], swap: true, seed: 8, side: ["s", "S", "S", "k"], patch: [0.3, 0.3, 0.6, 0.62] }))

// ---------------------------------------------------------------- deck clutter
sprite("clutter_0", { outline: "k" }, `
  ..bbbb..
  .bppppb.
  bp.bb.pb
  bp.bb.pb
  .bppppb.
  ..bbbb..`)                                                  // coiled rope
sprite("clutter_1", { outline: "k" }, `
  .s....s.
  sSSSSSSs
  .STTTTS.
  .SSSSSS.
  ..SSSS..`)                                                  // bucket, some water in it
sprite("clutter_2", { outline: "k" }, `
  b..b.b.b..
  .bbbbbbbbb
  b..b.b.b..`)                                                // what was left of a herring
sprite("clutter_3", { outline: "k" }, `
  ..b.b.b...
  .b.b.b.b..
  b.bgb.b.b.
  .b.b.bgb.b
  b.b.b.b.b.`)                                                // a heap of net
sprite("clutter_4", { outline: "k" }, `
  .T...
  .T.w.
  TcT.T
  TcTTc
  TTTTT`)                                                     // empties
sprite("clutter_5", { outline: "k" }, `
  ppppppp...
  .wwwwwwww.
  ...WWWWWWW`)                                                // loose planks
sprite("clutter_6", { outline: "k" }, `
  .ss.
  sSes
  sSSs
  sbbs
  .SS.`)                                                      // a tin with a label

// ---------------------------------------------------------------- the junk kit
// Every machine is assembled from these, so they all look built from the same tide line.
const ring = (c, cx, cy, r, col) => { const q = raw(c), k = kk(c); for (let a = 0; a < 120; a++) { const t = a / 120 * Math.PI * 2; q.hline(Math.round(cx * k + Math.cos(t) * r * k), Math.round(cy * k + Math.sin(t) * r * k), 1, col) } }
const disc = (c, cx, cy, r, col) => { const q = raw(c), k = kk(c), rr = r * k + 0.4; for (let y = -Math.ceil(rr); y <= Math.ceil(rr); y++) { if (y * y > rr * rr) continue; const w = Math.round(Math.sqrt(rr * rr - y * y)); q.hline(Math.round(cx * k) - w, Math.round(cy * k) + y, 2 * w + 1, col) } }
const line = (c, x0, y0, x1, y1, col) => { const q = raw(c), k = kk(c); x0 *= k; y0 *= k; x1 *= k; y1 *= k; const n = Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0)) || 1; for (let i = 0; i <= n; i++) q.hline(Math.round(x0 + (x1 - x0) * i / n), Math.round(y0 + (y1 - y0) * i / n), 1, col) }
const crate = (c, x, y, w, h) => {
  R(c, x, y, w, h, "w"); c.hline(x, y, w, "p"); c.vline(x, y, h, "W"); c.vline(x + w - 1, y, h, "D"); c.hline(x, y + h - 1, w, "D")
  for (let yy = y + 4; yy < y + h - 1; yy += 5) c.hline(x, yy, w, "W")
  R(c, x + 2, y, 2, h, "S"); R(c, x + w - 4, y, 2, h, "S"); P(c, "b", x + 2, y + 2, x + w - 4, y + h - 3)
}
const drum = (c, x, y, w, h, body = "S", hi = "s") => {
  R(c, x, y, w, h, body); c.vline(x, y, h, hi); c.vline(x + 1, y, h, hi); c.vline(x + w - 1, y, h, "k"); c.hline(x, y, w, hi)
  for (const yy of [y + Math.floor(h / 3), y + Math.floor(2 * h / 3)]) { c.hline(x, yy, w, "k"); c.hline(x, yy + 1, w, hi) }
}
const legs = (c, x, y, w, h) => { c.vline(x, y, h, "S"); c.vline(x + 1, y, h, "s"); c.vline(x + w - 1, y, h, "S"); c.vline(x + w - 2, y, h, "k"); c.hline(x, y + Math.floor(h / 2), w, "S") }
const stack = (c, x, y, h, smoke = true) => {
  R(c, x, y, 3, h, "S"); c.vline(x, y, h, "s"); R(c, x - 1, y, 5, 2, "k"); c.hline(x - 1, y, 5, "s")
  if (smoke) P(c, "s", x + 1, y - 2, x + 2, y - 3, x + 3, y - 5, x + 2, y - 6)
}
const patch = (c, x, y, w = 5, h = 4) => { R(c, x, y, w, h, "S"); c.hline(x, y, w, "s"); P(c, "b", x, y, x + w - 1, y, x, y + h - 1, x + w - 1, y + h - 1) }
const wrap = (c, x, y, w) => { c.hline(x, y, w, "b"); c.hline(x, y + 1, w, "p") }
const gauge = (c, x, y) => { disc(c, x, y, 2, "b"); ring(c, x, y, 3, "S"); P(c, "e", x, y, x + 1, y - 1) }
const fire = (c, x, y, w, h) => { R(c, x, y, w, h, "k"); c.hline(x + 1, y + h - 1, w - 2, "e"); c.hline(x + 1, y + h - 2, w - 2, "a"); P(c, "Y", x + Math.floor(w / 2), y + h - 3, x + Math.floor(w / 2), y + h - 2) }
const antenna = (c, x, y, h) => { c.vline(x, y, h, "S"); c.hline(x - 3, y + 3, 7, "s"); c.hline(x - 2, y + 7, 5, "s"); P(c, "e", x, y - 1) }
const cable = (c, x0, y0, x1, y1, col = "a") => { const q = raw(c), k = kk(c); x0 *= k; y0 *= k; x1 *= k; y1 *= k; const n = Math.abs(x1 - x0) || 1; for (let i = 0; i <= n; i++) { const t = i / n; q.hline(Math.round(x0 + (x1 - x0) * t), Math.round(y0 + (y1 - y0) * t + Math.sin(t * Math.PI) * 6), 1, col) } }
// mesh for nets, knotted at the real resolution
const mesh = (c, x0, y0, x1, y1, sag, colA, colB) => { const q = raw(c); for (let y = S(y0); y < S(y1); y++) for (let x = S(x0); x < S(x1); x++) if ((x + y) % 6 === 0 || (x - y + 600) % 6 === 0) q.hline(x, y + Math.round(Math.sin((x - S(x0)) / (S(x1) - S(x0)) * Math.PI) * sag), 1, (x + y) % 6 === 0 && (x - y + 600) % 6 === 0 ? colB : colA) }
const M = (id, fn) => sprite(id, { w: 48, h: 66, outline: "k", pivot: "bottom" }, (c) => fn(up(c)))

// ---- refining
M("bench", (c) => {
  legs(c, 4, 33, 24, 11); R(c, 2, 29, 28, 4, "w"); c.hline(2, 29, 28, "p"); c.hline(2, 32, 28, "D")
  R(c, 5, 24, 5, 5, "S"); c.hline(5, 24, 5, "s"); R(c, 6, 21, 3, 3, "s")           // vise
  line(c, 14, 28, 22, 22, "p"); R(c, 21, 20, 4, 3, "S")                              // hammer
  line(c, 12, 27, 26, 27, "s"); P(c, "b", 13, 28, 16, 28, 19, 28, 22, 28)            // saw
  wrap(c, 4, 37, 2); patch(c, 20, 35, 5, 4); P(c, "e", 7, 26, 22, 37)
})
M("smelter", (c) => {
  drum(c, 7, 18, 18, 26); fire(c, 11, 32, 10, 9); stack(c, 19, 5, 13)
  patch(c, 9, 21, 6, 5); gauge(c, 20, 24); R(c, 3, 36, 4, 3, "S"); c.hline(3, 36, 4, "s")
  P(c, "e", 8, 30, 23, 34, 9, 41, 24, 20, 12, 19); wrap(c, 7, 29, 18); P(c, "a", 14, 31, 17, 31)
})
M("vat", (c) => {
  R(c, 5, 24, 22, 20, "w"); for (const x of [5, 10, 15, 20, 26]) c.vline(x, 24, 20, "W"); c.vline(6, 24, 20, "p")
  for (const y of [28, 38]) { c.hline(5, y, 22, "s"); c.hline(5, y + 1, 22, "S") }
  c.hline(4, 23, 24, "p"); c.hline(6, 24, 20, "g"); P(c, "b", 9, 24, 14, 24, 21, 24); P(c, "Y", 11, 23, 18, 22)   // it bubbles
  line(c, 22, 10, 17, 25, "p"); R(c, 21, 8, 3, 3, "S")                               // ladle
  P(c, "b", 2, 27, 2, 28, 2, 29, 1, 30, 3, 30, 29, 30, 29, 31, 28, 32, 30, 32)       // bones on hooks
  P(c, "e", 7, 33, 23, 41); patch(c, 17, 31, 5, 4)
})

// ---- steam
M("boiler", (c) => {
  R(c, 3, 19, 26, 16, "S"); c.hline(3, 19, 26, "s"); c.hline(3, 20, 26, "s"); c.hline(3, 34, 26, "k")
  for (const x of [3, 11, 19, 28]) { c.vline(x, 19, 16, "k"); P(c, "b", x + 1, 22, x + 1, 27, x + 1, 32) }
  legs(c, 5, 35, 22, 9); fire(c, 5, 26, 7, 8); gauge(c, 23, 26); stack(c, 22, 3, 16)
  R(c, 13, 14, 4, 5, "S"); c.hline(12, 13, 6, "s"); P(c, "e", 14, 12)                 // relief valve
  wrap(c, 12, 19, 7); patch(c, 14, 28, 6, 5); P(c, "e", 6, 21, 26, 33, 16, 24, 20, 22)
  c.hline(0, 30, 3, "s"); c.hline(29, 24, 3, "s")
})
M("winch", (c) => {
  legs(c, 5, 22, 22, 22); line(c, 6, 23, 16, 14, "S"); line(c, 26, 23, 16, 14, "S")
  disc(c, 16, 28, 7, "w"); ring(c, 16, 28, 7, "W"); ring(c, 16, 28, 3, "S"); for (const y of [24, 26, 28, 30, 32]) c.hline(11, y, 11, "b")
  line(c, 16, 14, 16, 21, "b"); P(c, "s", 16, 13, 15, 12, 17, 12)                    // the line goes up over a pulley
  R(c, 25, 26, 5, 5, "S"); c.hline(25, 26, 5, "s"); line(c, 28, 26, 30, 20, "s"); P(c, "e", 30, 19)   // piston, lever
  c.hline(0, 34, 6, "s"); P(c, "e", 7, 40, 24, 31)
})
M("still", (c) => {
  drum(c, 4, 26, 12, 14); fire(c, 6, 40, 8, 4); R(c, 8, 21, 4, 5, "S"); c.hline(7, 20, 6, "s")
  let x = 12, y = 18; for (let i = 0; i < 6; i++) { c.hline(x, y, 6, "a"); P(c, "a", x + (i % 2 ? 0 : 5), y + 1); y += 2; x += i % 2 ? -1 : 2 }
  R(c, 20, 30, 7, 12, "T"); R(c, 22, 26, 3, 4, "T"); c.hline(21, 34, 5, "c"); c.hline(21, 35, 5, "c"); P(c, "C", 21, 31, 21, 32)
  line(c, 18, 28, 23, 26, "a"); P(c, "e", 5, 33, 14, 37); wrap(c, 4, 30, 12)
})

// ---- electricity
M("paddle", (c) => {
  legs(c, 3, 26, 10, 18); R(c, 2, 22, 12, 6, "S"); c.hline(2, 22, 12, "s"); for (const x of [4, 6, 8, 10]) c.vline(x, 23, 4, x % 4 ? "a" : "e")
  ring(c, 20, 30, 11, "W"); ring(c, 20, 30, 10, "w"); for (let a = 0; a < 8; a++) { const t = a / 8 * Math.PI * 2; line(c, 20, 30, Math.round(20 + Math.cos(t) * 10), Math.round(30 + Math.sin(t) * 10), "W"); R(c, Math.round(20 + Math.cos(t) * 11) - 1, Math.round(30 + Math.sin(t) * 11) - 1, 3, 3, "p") }
  disc(c, 20, 30, 2, "S"); cable(c, 6, 20, 14, 14); P(c, "g", 24, 41, 18, 42, 27, 39)
})
M("solar", (c) => {
  legs(c, 9, 28, 14, 16); line(c, 10, 28, 22, 40, "S")
  for (let i = 0; i < 14; i++) { const x = 2 + Math.floor(i / 2); c.hline(x, 13 + i, 22, i % 5 === 4 ? "k" : "T"); for (let j = 5; j < 22; j += 6) c.hline(x + j, 13 + i, 1, "k") }
  c.hline(2, 13, 22, "c"); P(c, "C", 5, 15, 6, 16, 12, 15, 19, 22); R(c, 14, 19, 4, 3, "S"); P(c, "b", 14, 19, 17, 21)     // one cell replaced with tin
  cable(c, 24, 26, 30, 38); wrap(c, 9, 34, 3); P(c, "e", 22, 37)
})
M("dynamo", (c) => {
  legs(c, 6, 36, 20, 8); R(c, 6, 24, 18, 12, "S"); c.hline(6, 24, 18, "s"); c.hline(6, 35, 18, "k")
  for (let x = 9; x < 21; x++) c.vline(x, 25, 10, x % 2 ? "a" : "e"); c.hline(9, 25, 12, "Y")
  ring(c, 26, 30, 5, "s"); ring(c, 26, 30, 4, "S"); disc(c, 26, 30, 1, "b"); line(c, 26, 30, 29, 27, "s")
  c.hline(0, 29, 6, "s"); c.hline(0, 30, 6, "S"); gauge(c, 10, 20); cable(c, 18, 22, 28, 16); P(c, "e", 7, 33, 22, 26)
})
M("battery", (c) => {
  R(c, 2, 38, 28, 6, "w"); c.hline(2, 38, 28, "p"); c.hline(2, 43, 28, "D"); R(c, 5, 38, 2, 6, "S"); R(c, 25, 38, 2, 6, "S")
  for (let i = 0; i < 3; i++) { const x = 4 + i * 9; R(c, x, 24, 7, 14, "T"); c.vline(x, 24, 14, "c"); R(c, x + 1, 29 + i, 5, 9 - i, "c"); c.vline(x + 3, 26, 11, "S"); R(c, x + 2, 21, 3, 3, "S"); P(c, "b", x + 3, 20) }
  cable(c, 7, 20, 16, 20); cable(c, 16, 20, 25, 20); cable(c, 25, 20, 31, 30); P(c, "e", 6, 40); wrap(c, 12, 36, 9)
})

// ---- automation
M("net", (c) => {
  for (const x of [3, 28]) { R(c, x, 12, 2, 32, "w"); c.vline(x, 12, 32, "p"); disc(c, x, 11, 2, "e") }
  mesh(c, 5, 16, 28, 38, 4, "s", "b")
  P(c, "g", 9, 33, 10, 34, 20, 30, 21, 31, 14, 37); R(c, 15, 29, 4, 2, "p"); P(c, "s", 22, 35, 23, 35)      // what it has caught
  wrap(c, 3, 22, 2); wrap(c, 28, 26, 2)
})
M("sorter", (c) => {
  crate(c, 5, 26, 20, 18); for (let i = 0; i < 9; i++) c.hline(4 + i, 16 + i, 22 - i * 2, i < 2 ? "s" : "S"); c.hline(4, 16, 22, "b")
  R(c, 25, 34, 6, 3, "p"); c.hline(25, 37, 7, "W"); ring(c, 20, 34, 3, "s"); disc(c, 20, 34, 1, "k")
  P(c, "c", 9, 30); P(c, "e", 9, 33); patch(c, 11, 36, 5, 4); P(c, "p", 10, 15, 14, 14, 17, 15); P(c, "g", 12, 14)
})

// ---- food and water
M("smoker", (c) => {
  crate(c, 8, 14, 16, 30); R(c, 11, 22, 10, 14, "D"); c.hline(11, 22, 10, "k")
  for (const x of [13, 16, 19]) { c.vline(x, 23, 2, "s"); R(c, x - 1, 25, 2, 6, "b"); P(c, "k", x - 1, 26); P(c, "p", x, 30) }   // fish on hooks
  c.hline(11, 40, 10, "e"); P(c, "a", 13, 39, 17, 39); stack(c, 19, 5, 9); wrap(c, 8, 18, 16); P(c, "e", 9, 42)
})
M("icebox", (c) => {
  R(c, 5, 22, 22, 22, "s"); c.hline(5, 22, 22, "b"); c.vline(5, 22, 22, "b"); c.vline(26, 22, 22, "S"); c.hline(5, 43, 22, "S")
  c.hline(5, 28, 22, "k"); c.hline(5, 29, 22, "b"); R(c, 14, 26, 4, 5, "S"); P(c, "b", 15, 27)
  P(c, "C", 7, 24, 8, 23, 23, 31, 24, 32, 9, 40, 20, 24, 22, 38); P(c, "c", 7, 25, 23, 32, 10, 41, 6, 36)
  cable(c, 26, 26, 31, 38); patch(c, 17, 34, 6, 5); P(c, "e", 8, 33, 24, 41)
})

// ---- fishing
M("crabpot", (c) => {
  R(c, 5, 28, 22, 16, "k"); for (let x = 5; x <= 26; x += 3) c.vline(x, 28, 16, "S"); for (let y = 28; y <= 43; y += 5) c.hline(5, y, 22, "s")
  R(c, 13, 34, 5, 4, "e"); P(c, "a", 12, 33, 18, 33, 11, 36, 19, 36, 14, 35, 16, 35)           // one already in there
  line(c, 16, 28, 14, 14, "b"); disc(c, 14, 11, 3, "e"); P(c, "a", 13, 10); P(c, "g", 6, 43, 25, 42, 9, 27)
})

// ---- defence
M("spikes", (c) => {
  R(c, 2, 38, 28, 6, "w"); c.hline(2, 38, 28, "p"); c.hline(2, 43, 28, "D")
  for (let i = 0; i < 6; i++) { const x = 4 + i * 5, top = 20 + (i * 7) % 9; line(c, x, 38, x + (i % 2 ? 2 : -1), top, i % 3 ? "s" : "b"); line(c, x + 1, 38, x + (i % 2 ? 2 : -1), top, "S"); P(c, "b", x + (i % 2 ? 2 : -1), top) }
  wrap(c, 2, 40, 28); P(c, "e", 6, 33, 16, 30, 26, 34)
})
M("shockhull", (c) => {
  R(c, 4, 40, 24, 4, "S"); c.hline(4, 40, 24, "s"); R(c, 14, 12, 4, 28, "S"); c.vline(14, 12, 28, "s")
  for (const y of [14, 20, 26, 32]) { R(c, 11, y, 10, 3, "b"); c.hline(11, y + 2, 10, "s") }
  for (let y = 15; y < 36; y += 2) P(c, "a", 13, y, 18, y + 1)
  disc(c, 16, 9, 3, "s"); P(c, "C", 16, 8, 11, 6, 21, 5, 9, 9, 23, 10); P(c, "c", 12, 5, 20, 7, 22, 12, 10, 11)
  cable(c, 18, 36, 28, 40); cable(c, 14, 36, 5, 40)
})
M("chute", (c) => {
  legs(c, 3, 18, 8, 26); for (let i = 0; i < 16; i++) { R(c, 4 + i, 16 + i, 10, 3, "w"); c.hline(4 + i, 16 + i, 10, "p"); P(c, "W", 4 + i, 18 + i, 13 + i, 18 + i) }
  P(c, "b", 9, 20, 13, 24, 18, 28); R(c, 21, 36, 9, 8, "S"); c.hline(21, 36, 9, "s"); P(c, "b", 23, 37, 25, 38, 27, 37, 24, 40); P(c, "e", 26, 41, 22, 42)
})

// ---- navigation and signals
M("sail", (c) => {
  R(c, 14, 1, 2, 43, "w"); c.vline(14, 1, 43, "p"); line(c, 4, 34, 28, 34, "W"); R(c, 11, 40, 8, 4, "S")
  for (let y = 5; y < 33; y++) { const w = Math.round((y - 4) * 0.42); c.hline(16, y, w, y % 7 === 0 ? "p" : "b") }
  for (let y = 12; y < 33; y++) { const w = Math.round((y - 11) * 0.45); c.hline(14 - w, y, w, "s") }
  patch(c, 18, 20, 6, 5); R(c, 7, 24, 5, 4, "S"); P(c, "W", 19, 12, 20, 14, 21, 16, 9, 27, 10, 29); line(c, 15, 2, 28, 34, "D"); line(c, 15, 10, 4, 34, "D")
})
M("sonar", (c) => {
  drum(c, 10, 28, 12, 16); R(c, 12, 32, 8, 6, "k"); ring(c, 16, 35, 2, "T"); P(c, "c", 16, 35, 18, 33)
  for (let y = 0; y < 8; y++) { const w = Math.round(Math.sqrt(81 - (8 - y) * (8 - y))); c.hline(16 - w, 14 + y, 2 * w + 1, y < 2 ? "s" : "S") }
  c.hline(7, 14, 19, "b"); line(c, 16, 14, 16, 8, "s"); P(c, "c", 16, 7); P(c, "C", 16, 6); R(c, 14, 22, 4, 6, "S")
  cable(c, 22, 30, 30, 40); P(c, "e", 11, 40, 20, 30)
})
M("radio", (c) => {
  crate(c, 6, 26, 20, 18); R(c, 9, 29, 8, 6, "k"); for (const y of [30, 32]) c.hline(10, y, 6, "S"); disc(c, 21, 32, 2, "b"); P(c, "e", 21, 31)
  P(c, "g", 10, 38); P(c, "a", 13, 38); R(c, 17, 37, 6, 2, "S"); antenna(c, 22, 4, 22); line(c, 22, 8, 8, 26, "D")
  cable(c, 6, 30, 0, 40); P(c, "b", 24, 41, 25, 41); wrap(c, 6, 41, 20)
})
M("screw", (c) => {
  R(c, 4, 20, 20, 12, "S"); c.hline(4, 20, 20, "s"); c.hline(4, 31, 20, "k"); for (const x of [4, 12, 20]) c.vline(x, 20, 12, "k"); legs(c, 5, 32, 18, 12)
  stack(c, 8, 8, 12); gauge(c, 17, 25); line(c, 24, 28, 30, 40, "s"); line(c, 24, 29, 30, 41, "S")
  for (const [dx, dy] of [[-3, -2], [3, 2], [-2, 3], [2, -3]]) line(c, 29, 40, 29 + dx, 40 + dy, "a"); P(c, "Y", 29, 40); P(c, "e", 6, 29, 22, 22); wrap(c, 4, 25, 8)
})

// ---- the fourth tier: these were not built so much as allowed
M("choir", (c) => {
  R(c, 4, 40, 24, 4, "S"); c.hline(4, 40, 24, "s")
  for (const r of [12, 10, 8]) for (let a = 0; a < 72; a++) { const t = a / 72 * Math.PI * 2; if (Math.abs(Math.cos(t)) > 0.45) c.hline(Math.round(16 + Math.cos(t) * r), Math.round(26 + Math.sin(t) * r * 1.1), 1, r === 10 ? "s" : "b") }
  R(c, 15, 10, 2, 30, "b"); disc(c, 16, 26, 5, "P"); disc(c, 16, 26, 3, "M"); disc(c, 16, 26, 1, "k"); P(c, "C", 15, 25)
  for (const [x, n] of [[9, 5], [13, 3], [20, 4], [24, 6]]) for (let i = 0; i < n; i++) P(c, i % 2 ? "P" : "M", x + (i % 2), 38 - i)
  P(c, "c", 6, 20, 26, 22, 8, 32, 25, 31)
})
M("tithenet", (c) => {
  for (const x of [3, 28]) { R(c, x, 10, 2, 34, "b"); c.vline(x, 10, 34, "s"); disc(c, x, 9, 2, "c"); P(c, "k", x, 9) }
  mesh(c, 5, 14, 28, 38, 6, "P", "M")
  disc(c, 16, 30, 2, "c"); P(c, "k", 16, 30); P(c, "c", 10, 24, 22, 34); P(c, "M", 15, 39, 16, 40, 17, 41)
})

scene("preview", { w: 600, h: 400, bg: "n" },
  layer("raft", {},
    stamp("tile_junk_0", 60, 6), stamp("tile_junk_1", 162, 6), stamp("tile_junk_2", 264, 6), stamp("tile_hull_0", 366, 6), stamp("tile_hull_1", 468, 6),
    stamp("tile_plank_0", 60, 72), stamp("tile_plank_1", 162, 72), stamp("tile_plank_2", 264, 72), stamp("tile_plank_3", 366, 72)),
  layer("things", {},
    ...["bench", "smelter", "vat", "boiler", "winch", "still", "paddle", "solar", "dynamo", "battery"].map((n, i) => stamp(n, 33 + i * 58, 222)),
    ...["net", "sorter", "smoker", "icebox", "crabpot", "spikes", "shockhull", "chute", "sail", "sonar"].map((n, i) => stamp(n, 33 + i * 58, 300)),
    ...["radio", "screw", "choir", "tithenet", "lantern", "catcher", "grill", "altar", "ward", "player"].map((n, i) => stamp(n, 33 + i * 58, 378)),
    stamp("crate", 520, 100), stamp("wood", 480, 80), stamp("lighthouse", 575, 390)))

// ---- steering: a ship's wheel on a post, lashed to a tiller that goes down through the deck
M("rudder", (c) => {
  R(c, 13, 20, 6, 22, "w"); c.vline(13, 20, 22, "p"); c.vline(18, 20, 22, "W"); R(c, 9, 40, 14, 4, "S"); c.hline(9, 40, 14, "s")
  ring(c, 16, 16, 11, "W"); ring(c, 16, 16, 10, "w"); ring(c, 16, 16, 9, "W")
  for (let a = 0; a < 8; a++) { const t = a / 8 * Math.PI * 2; line(c, 16, 16, 16 + Math.cos(t) * 13, 16 + Math.sin(t) * 13, a % 2 ? "w" : "p") }
  disc(c, 16, 16, 2, "a"); P(c, "Y", 16, 15.4)
  wrap(c, 13, 27, 6); wrap(c, 13, 34, 6); patch(c, 20, 30, 5, 4); P(c, "e", 11, 41, 21, 42); P(c, "g", 9, 43)
})
