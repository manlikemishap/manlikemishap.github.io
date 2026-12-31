import { boatMesh } from './boat-mesh.js'

// Yamaha 23 ft open skiff. The stem is at +z and y=0 is the loaded waterline.
// Length is specified, the other dimensions are estimates from the photos.
const end = 23 * 0.3048 / 2, stations = 80
const white = [0.987, 0.984, 0.951, 15], orange = [1, 0.57, 0.049, 15],
  liner = [0.625, 0.672, 0.734, 13], rubber = [0.061, 0.057, 0.062, 4],
  alloy = [0.78, 0.79, 0.8, 7], pin = [0.52, 0.54, 0.56, 14], ply = [0.72, 0.556, 0.353, 1],
  graphite = [0.305, 0.337, 0.381, 5], black = [0.087, 0.098, 0.123, 5],
  drain = [0.087, 0.098, 0.123, 14]
const { sin, cos, PI, max, sqrt } = Math
const mix = (a, b, t) => a + (b - a) * t
const badge = (row) => (u, v) => [u, (row + v) / 4, 0, 12]

// The fine type only appears close up. Make a single mipmapped sheet so the
// lettering fades to the average colour of the plate from the air.
export function yamahaBadges() {
  const sheet = new OffscreenCanvas(1024, 512)
  const ctx = sheet.getContext('2d')
  function print(text, x, y, size, color, width) {
    ctx.fillStyle = color
    ctx.font = '900 ' + size + 'px sans-serif'
    ctx.save()
    ctx.translate(x, y)
    ctx.scale(width / ctx.measureText(text).width, 1)
    ctx.fillText(text, 0, 0)
    ctx.restore()
  }
  ctx.fillStyle = '#f7f7ef'
  ctx.fillRect(0, 0, 1024, 128)
  print('23', 42, 107, 116, '#be1424', 180)
  print('YAMAHA', 310, 107, 120, '#be1424', 664)
  print('YAMAHA', 164, 236, 118, 'white', 819)
  ctx.save()
  ctx.translate(92, 191)
  ctx.scale(1.18, 1)
  ctx.strokeStyle = 'white'
  ctx.lineWidth = 7
  ctx.beginPath()
  ctx.arc(0, 0, 48, 0, 2 * PI)
  ctx.stroke()
  for (let i = 0; i < 3; i++) {
    ctx.rotate(2 * PI / 3)
    ctx.beginPath()
    ctx.moveTo(-10, -36)
    ctx.lineTo(-10, -10)
    ctx.lineTo(0, 0)
    ctx.lineTo(10, -10)
    ctx.lineTo(10, -36)
    ctx.moveTo(0, 0)
    ctx.lineTo(0, 38)
    ctx.stroke()
  }
  ctx.restore()
  ctx.fillStyle = '#c71921'
  ctx.beginPath()
  ctx.moveTo(0, 342)
  ctx.lineTo(1024, 260)
  ctx.lineTo(1024, 380)
  ctx.lineTo(0, 380)
  ctx.fill()
  print('Enduro', 615, 360, 90, 'white', 356)
  print('40', 44, 498, 138, 'white', 208)
  return sheet
}

// A long nearly parallel run aft, a hard chine and finer V forward.
// Sample the rounded ends more densely with a cosine spacing.
function section(z) {
  const t = z / end, bow = max(0, t), aft = max(0, -t)
  const w = (0.894 - 0.065 * aft ** 2 - 0.45 * bow ** 2 - 0.22 * bow ** 5) *
    sqrt(max(0, 1 - bow ** 33)) - 0.099 * aft ** 55
  const rim = 0.484 + 0.056 * t + 0.115 * t * t + 0.15 * bow ** 3
  const chine = -0.067 + 0.046 * t * t + 0.51 * bow ** 4
  const keel = -0.225 + 0.036 * t * t + 0.666 * bow ** 7
  return { w, rim, chine, keel, floor: chine + 0.046 }
}
const along = u => -end * cos(u * PI)

// The sea cuts through the thickness of the moulding. Use the very same
// sections and longitudinal tessellation for the cut and the visible skin.
export function skiffSections() {
  const shape = new Float32Array(4 * (stations + 1))
  for (let i = 0; i <= stations; i++) {
    const z = along(i / stations), { w, chine, rim } = section(z)
    shape.set([z, w, chine, rim], 4 * i)
  }
  return shape
}

// Slice the bottom and the rising sides at the loaded waterline and
// below it for the same displacement calculation as the Cape Dory.
export function skiffSlices() {
  const draft = -section(0).keel
  const sides = Array.from({ length: 6 }, (_, j) => Array.from({ length: 97 }, (_, i) => {
    const { w, chine, keel, rim } = section(end * (i / 48 - 1))
    const y = -j * draft / 6
    const x = y <= keel ? 0 : y < chine
      ? 0.82 * w * (y - keel) / (chine - keel)
      : w * (0.85 + 0.133 * max(0, y - chine - 0.02) / (rim - chine - 0.222))
    return [-x, x]
  }))
  return { from: -end, to: end, draft, sides }
}

export function yamaha23() {
  const mesh = boatMesh()
  const { surface, box, globe, tube, lerp } = mesh
  for (const s of [-1, 1]) {
    // From keel to rubbing strip, over the lip, and back down the inner skin.
    // Separate patches preserve the sharp highlights on the moulded edges.
    const panels = [
      [(a) => [0, a.keel]],
      [a => [0.82 * a.w, a.chine], white],
      [a => [0.858 * a.w, a.chine], white],
      [a => [0.85 * a.w, a.chine + 0.02], white],
      [a => [0.983 * a.w, a.rim - 0.202], white],
      [a => [a.w, a.rim - 0.038], orange],
      [a => [a.w * 1.018, a.rim - 0.029], rubber],
      [a => [a.w * 1.018, a.rim + 0.007], rubber],
      [a => [a.w, a.rim + 0.019], rubber],
      [a => [a.w * 0.895, a.rim + 0.019], liner],
      [a => [a.w * 0.875, a.rim + 0.002], liner],
      [a => [a.w * 0.85, a.chine + 0.18], liner],
      [a => [a.w * 0.77, a.floor + 0.016], liner],
      [a => [a.w * 0.69, a.floor], liner],
      [a => [0, a.floor], liner],
    ]
    const point = (i, a, z) => {
      const [x, y] = panels[i][0](a)
      return [s * x, y, z]
    }
    for (let i = 1; i < panels.length; i++) {
      surface(stations, 1, (u, v) => {
        const z = along(u), a = section(z)
        return lerp(point(i - 1, a, z), point(i, a, z), v)
      }, panels[i][1])
    }
    // Two faces of the transom, following the contour of the chines.
    const stern = section(-end)
    for (let i = 1; i <= 8; i++) {
      surface(1, 1, (u, v) => {
        const p = lerp(point(i - 1, stern, -end), point(i, stern, -end), v)
        p[0] *= u
        return p
      }, panels[i][1])
    }
    for (let i = 0; i < 22; i++) {
      const z = -3.35 + i * 0.316
      const { w, rim } = section(z)
      globe([s * w * 1.019, rim - 0.011, z], [0.005, 0.007, 0.007], pin)
    }
    // Identification plate aft, little black inverted triangle amidships.
    surface(12, 1, (u, v) => {
      const z = -2.97 + s * (u - 0.5) * 0.58
      const { w, rim } = section(z)
      return [s * (1.006 - 0.012 * v) * w, rim - 0.065 - 0.11 * v, z]
    }, badge(0))
    surface(2, 2, (u, v) => {
      const z = -0.43 + (u - 0.5) * 0.225 * (1 - v)
      const { w, rim, chine } = section(z)
      const y = rim - 0.266 - v * 0.125
      return [s * (0.858 + 0.133 * (y - chine - 0.02) / (rim - 0.222 - chine)) * w, y, z]
    }, rubber)
  }
  const stern = section(-end)
  box([0, 0.26, -end + 0.056], [1.37, 2 * (stern.rim - 0.26) + 0.032, 0.109], liner)
  box([0, 0.326, -end - 0.013], [0.61, 0.48, 0.038], alloy)
  box([0, 0.482, -end + 0.123], [0.58, 0.2, 0.043], ply)
  for (const x of [-0.259, 0.259]) {
    for (const y of [0.167, 0.431, 0.521])
      globe([x, y, -end - 0.034], [0.014, 0.014, 0.006], pin)
  }
  // Five transverse frames with limber holes and three raised floor stiffeners.
  for (const z of [-2.33, -1.31, -0.29, 0.73, 1.75]) {
    const { w, floor } = section(z)
    const rib = (u, v) => {
      const t = u * 2 - 1
      return [(0.807 + 0.071 * v) * w * t, floor + v * (0.183 + 0.192 * t ** 6), z]
    }
    for (const s of [-1, 1]) {
      surface(24, 2, (u, v) => {
        const p = rib(u, v)
        p[2] += s * (0.061 - 0.023 * v)
        return p
      }, liner)
      for (const x of [-0.205, 0.205])
        globe([x, floor + 0.043, z + s * 0.056], [0.02, 0.02, 0.005], drain)
    }
    surface(24, 6, (u, v) => {
      const p = rib(u, 1)
      p[2] += 0.038 * cos(PI * v)
      p[1] += 0.012 * sin(PI * v)
      return p
    }, liner)
  }
  for (const track of [-0.495, 0, 0.495]) {
    surface(48, 8, (u, v) => {
      const z = -3.45 + 6.24 * u, a = section(z)
      return [track * a.w + 0.069 * cos(v * PI), a.floor + 0.027 * sin(v * PI) ** 0.55, z]
    }, liner)
  }
  // Raised forward locker with a recessed pull, and the towing eye below the stem.
  surface(32, 4, (u, v) => {
    const z = end - (end - 2.52) * (1 - u) ** 2
    return [(2 * v - 1) * section(z).w * 0.89, 0.41 + 0.15 * u, z]
  }, liner)
  surface(8, 2, (u, v) => [(2 * u - 1) * 0.545, mix(0.125, 0.41, v), 2.52], liner)
  globe([0, 0.32, 2.502], [0.053, 0.02, 0.006], rubber)
  surface(20, 8, (u, v) => {
    const r = 0.05 + 0.01 * cos(v * PI * 2)
    return [0.01 * sin(v * PI * 2), 0.54 + r * sin(u * PI * 2), end + r * cos(u * PI * 2)]
  }, alloy)
  for (const s of [-1, 1]) {
    box([s * 0.097, 0.414, -end - 0.1], [0.058, 0.28, 0.174], black)
    box([s * 0.097, 0.586, -end + 0.024], [0.06, 0.053, 0.231], graphite)
    tube([s * 0.097, 0.586, -end + 0.11], [s * 0.097, 0.459, -end + 0.154], 0.026, black)
    tube([s * 0.097, 0.466, -end + 0.126], [s * 0.097, 0.466, -end + 0.205], 0.012, alloy)
  }
  // The outboard swivels on the bracket. Mark its vertices in the finish
  // channel so the shadow, reflection and colour passes steer together.
  const start = mesh.verts.length
  enduro(mesh)
  for (let i = start + 9; i < mesh.verts.length; i += 10) mesh.verts[i] += 16
  return mesh
}

// Enduro 40. Loft rounded rectangular sections along the crankshaft, then
// fit the rubber seam, side graphics, clamps, tiller and submerged unit.
function enduro({ surface, box, globe, tube }) {
  const z0 = -end - 0.37
  function shell([y, w, d, shift], angle) {
    const x = cos(angle), z = sin(angle), k = (x ** 4 + z ** 4) ** -0.25
    return [w * x * k, y, z0 + shift + d * z * k]
  }
  const rows = [
    [-0.381, 0.044, 0.128, -0.038],
    [-0.129, 0.065, 0.208, -0.027],
    [-0.105, 0.08, 0.22, -0.025, black],
    [-0.091, 0.065, 0.19, -0.006],
    [-0.05, 0.069, 0.142, 0.031],
    [0.346, 0.105, 0.137, 0.055],
    [0.462, 0.138, 0.183, 0.021],
    [0.511, 0.18, 0.31, 0.003],
    [0.558, 0.199, 0.342, 0.006],
    [0.586, 0.215, 0.345, 0.006, rubber],
    [0.605, 0.21, 0.338, 0.006],
    [0.825, 0.202, 0.298, -0.022],
    [0.886, 0.184, 0.265, -0.048],
    [0.922, 0.155, 0.23, -0.06],
    [0.943, 0.098, 0.156, -0.061],
    [0.953, 0, 0, -0.061],
  ]
  const panel = (i, a, t) => shell(rows[i].slice(0, 4).map((v, j) => mix(v, rows[i + 1][j], t)), a)
  for (let i = 0; i < 11; i++)
    surface(48, 1, (u, v) => panel(i, u * PI * 2, v), rows[i + 1][4] ?? graphite)
  // The cowling rolls over into the flat top without a hard lighting seam.
  surface(48, 16, (u, v) => {
    const section = rows[11].map((a, i) => {
      const b = rows[12][i], c = rows[13][i], d = rows[14][i], e = rows[15][i]
      const t = 1 - v
      return a * t ** 4 + 4 * b * t ** 3 * v + 6 * c * t * t * v * v + 4 * d * t * v ** 3 + e * v ** 4
    })
    return shell(section, u * PI * 2)
  }, graphite)
  for (const s of [-1, 1]) {
    for (const row of [1, 2]) {
      surface(22, 1, (u, v) => {
        const a = (s === 1 ? 0 : PI) + (u - 0.5) * (row === 1 ? 0.915 : 1.56)
        const p = panel(10, a, (row === 1 ? 0.926 : 0.495) - 0.415 * v)
        p[0] += s * 0.0025
        return p
      }, badge(row))
    }
  }
  surface(10, 1, (u, v) => {
    const p = panel(10, PI * (1.5 + 0.25 * (u - 0.5)), 0.887 - 0.31 * v)
    p[2] -= 0.003
    return p
  }, (u, v) => badge(3)(u * 0.269, v))
  globe([0, 0.875, z0 - 0.309], [0.108, 0.037, 0.014], rubber)
  tube([-0.146, 0.509, -end - 0.18], [0.146, 0.509, -end - 0.18], 0.041, graphite, 12)
  tube([-0.133, 0.611, -end - 0.104], [-0.191, 0.66, -end + 0.375], 0.03, graphite, 10)
  tube([-0.191, 0.66, -end + 0.375], [-0.214, 0.679, -end + 0.56], 0.024, rubber, 12)
  globe([-0.214, 0.679, -end + 0.56], [0.024, 0.024, 0.024], rubber)
  box([0, -0.131, z0 - 0.09], [0.238, 0.016, 0.43], graphite)
  globe([0, -0.334, z0 - 0.067], [0.064, 0.074, 0.21], graphite)
  surface(1, 1, (u, v) => [0, -0.334 - v * 0.204, z0 - 0.16 + u * (0.22 - 0.175 * v)], graphite)
  tube([0, -0.334, z0 - 0.197], [0, -0.334, z0 - 0.319], 0.049, alloy, 16)
  for (let i = 0; i < 3; i++) {
    surface(12, 6, (u, v) => {
      const a = (i * 2 * PI) / 3 + u * 0.447 + (v - 0.5) * sin(PI * u) * 0.95
      const r = 0.04 + 0.123 * u
      return [r * cos(a), -0.334 + r * sin(a), z0 - 0.25 - 0.065 * v]
    }, alloy)
  }
}
