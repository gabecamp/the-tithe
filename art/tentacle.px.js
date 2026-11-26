// The dock's tentacle: a real-looking arm that climbs the left edge of the Owed panel and coils round the
// frame line. Its coils are irregular, its width swells and tapers like muscle, and the tip curls. Where
// the arm passes in front of the frame it is drawn over it; behind, the frame hides it. The suckers are
// round cups in an uneven row down the front, bigger near the root and smaller toward the tip. One 40 x 540
// strip per frame; the game draws it at 2x. Seeded noise keeps the pattern irregular but the same every build.
pal({
  k: "#0a0f14",                       // ink outline, and the frame line the arm passes behind
  h: "#f6c4d6", l: "#e8849f", m: "#b8416e",   // highlight, lit edge, body
  d: "#7e2448", D: "#4e1430",         // shade, deep shade
  p: "#f4c8d8", q: "#2a0c1c",         // sucker rim, sucker cup
})

const W = 40, H = 540
const CX = 20                         // the frame line runs down x = 20
const rnd = (i) => { const q = Math.sin(i * 127.1 + 311.7) * 43758.5453; return q - Math.floor(q) }

// the centre line, from the root (bottom, s = 0) to the tip (top, s = 1); z > 0 is in front of the frame
const centre = (s, phase) => {
  const ph = 2 * Math.PI * 3.6 * s + 0.9 * Math.sin(2 * Math.PI * 1.3 * s) + phase  // irregular turns
  const rh = 12 * (1 - 0.35 * s) * (0.82 + 0.28 * Math.sin(2 * Math.PI * 0.7 * s + 1.1))
  const c = Math.min(Math.max((s - 0.9) / 0.1, 0), 1)                               // 0..1 over the tip curl
  const ang = 12 * c
  let x = CX + rh * Math.sin(ph) + 1.2 * Math.sin(5 * ph) + 5 * c * Math.sin(ang)
  let y = (H - 10) - (H - 24) * s - 5 * c * (1 - Math.cos(ang))
  const z = Math.cos(ph)
  // muscle: the width swells and eases, and tapers to a fine tip
  let r = (9.5 - 6 * s) * (1 + 0.14 * Math.sin(2 * Math.PI * 3.4 * s + 0.5))
  r *= 1 - 0.55 * c
  return { x, y, z, r: Math.max(r, 1.8) }
}

const frameOf = (pts, i) => {
  const N = pts.length - 1
  const a = pts[Math.min(i + 1, N)], b = pts[Math.max(i - 1, 0)]
  const tx = a.x - b.x, ty = a.y - b.y, tl = Math.hypot(tx, ty) || 1
  return { nx: -ty / tl, ny: tx / tl }
}

// paint the samples on one side of the frame (front: z >= 0; back: z < 0)
const paint = (pts, front) => {
  const cell = new Array(W * H).fill(null)
  const sucker = []
  const N = pts.length - 1
  let acc = 0, nextAt = 0, n = 0
  for (let i = 0; i <= N; i++) {
    const p = pts[i]
    const { nx, ny } = frameOf(pts, i)
    if (i > 0) {
      const q = pts[i - 1]
      acc += Math.hypot(p.x - q.x, p.y - q.y)
      if (front && p.z > 0.15 && acc >= nextAt) {
        const k = n++
        // spacing and size follow the width here: close and small toward the tip, loose and big at the root
        nextAt = acc + Math.max(2.4, 1.9 * p.r) * (0.75 + 0.5 * rnd(k * 3 + 1))
        if (rnd(k * 7 + 2) >= 0.16) {                       // some are missing
          const side = nx >= 0 ? 1 : -1                     // the shaded side is +x
          const off = (0.25 + 0.35 * rnd(k * 5 + 4)) * p.r
          const cup = Math.max(0.9, 0.2 * p.r) * (0.8 + 0.4 * rnd(k * 11 + 6))
          sucker.push({ x: p.x + side * nx * off, y: p.y + side * ny * off, cup, rim: cup + 0.9 })
        }
      }
    }
    if ((p.z >= 0) !== front) continue
    const reach = Math.ceil(p.r) + 1
    for (let y = Math.floor(p.y) - reach; y <= Math.floor(p.y) + reach; y++) {
      for (let x = Math.floor(p.x) - reach; x <= Math.floor(p.x) + reach; x++) {
        if (x < 0 || y < 0 || x >= W || y >= H) continue
        const dx = x + 0.5 - p.x, dy = y + 0.5 - p.y
        if (Math.hypot(dx, dy) > p.r) continue
        cell[y * W + x] = { o: (dx * nx + dy * ny) / p.r }  // -1 lit edge, +1 shaded edge
      }
    }
  }
  return { cell, sucker }
}

const frame = (phase) => {
  const N = 4000
  const pts = []
  for (let i = 0; i <= N; i++) pts.push(centre(i / N, phase))
  const back = paint(pts, false)
  const front = paint(pts, true)
  const shade = (o) => (o < -0.62 ? "h" : o < -0.25 ? "l" : o < 0.15 ? "m" : o < 0.6 ? "d" : "D")
  const out = []
  for (let y = 0; y < H; y++) {
    let row = ""
    for (let x = 0; x < W; x++) {
      const i = y * W + x
      const f = front.cell[i]
      const b = back.cell[i]
      if (f) {
        let s = null
        for (const su of front.sucker) {
          if (Math.abs(su.y - (y + 0.5)) > su.rim + 0.5 || Math.abs(su.x - (x + 0.5)) > su.rim + 0.5) continue
          const d = Math.hypot(x + 0.5 - su.x, y + 0.5 - su.y)
          if (d <= su.cup) { s = "q"; break }
          if (d <= su.rim) { s = "p"; break }
        }
        row += s || shade(f.o)
      } else if (x === CX || x === CX - 1) {
        row += "k"                                    // the frame line
      } else if (b) {
        row += b.o < 0 ? "d" : "D"                     // behind the frame: in its shade
      } else {
        const touch = (x > 0 && (front.cell[i - 1] || back.cell[i - 1])) || (x < W - 1 && (front.cell[i + 1] || back.cell[i + 1])) ||
          (y > 0 && (front.cell[i - W] || back.cell[i - W])) || (y < H - 1 && (front.cell[i + W] || back.cell[i + W]))
        row += touch ? "k" : "."
      }
    }
    out.push(row)
  }
  return out.join("\n")
}

for (let f = 0; f < 3; f++) sprite("tent_strip_" + f, frame(f * (2 * Math.PI / 3)))
