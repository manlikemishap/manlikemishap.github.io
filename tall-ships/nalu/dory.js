import { boatMesh } from './boat-mesh.js'

// Cape Dory 27. Lofted in metres from the broadside and overhead
// passes in DJI_0299. +z is forward, +x starboard, y=0 the waterline.
export function capeDory() {
  const mesh = boatMesh()
  const { plus, lerp, surface, box, tube, globe } = mesh
  const { cos, sin, PI, sqrt } = Math
  // Finish index in the fourth channel. Pigment is the dry base colour.
  const gel = [0.95, 0.933, 0.875, 0],
    teak = [0.48, 0.331, 0.202, 1],
    ivory = [0.969, 0.956, 0.895, 2],
    buff = [0.64, 0.492, 0.345, 2],
    deck = [0.843, 0.814, 0.768, 3],
    dark = [0.108, 0.129, 0.147, 4],
    navy = [0.054, 0.125, 0.197, 5],
    red = [0.71, 0.138, 0.122, 6],
    metal = [0.82, 0.83, 0.84, 7],
    rope = [0.41, 0.397, 0.344, 8],
    canvas = [0.389, 0.591, 0.566, 9],
    glass = [0.073, 0.103, 0.113, 10],
    panel = [0.118, 0.155, 0.217, 11],
    piping = [0.55, 0.657, 0.608, 9]
  // Stations: longitudinal distance, half-beam, sheer and keel depth.
  const table = [
    [-4.115, 0.764, 0.935, 0.32],
    [-3.76, 0.89, 0.892, 0.055],
    [-3.32, 1.005, 0.852, -0.25],
    [-2.61, 1.139, 0.822, -0.59],
    [-1.76, 1.243, 0.802, -0.79],
    [-0.7, 1.295, 0.802, -0.905],
    [0.5, 1.253, 0.837, -0.93],
    [1.45, 1.089, 0.89, -0.746],
    [2.28, 0.84, 0.976, -0.47],
    [2.92, 0.606, 1.066, -0.21],
    [3.55, 0.31, 1.17, 0.23],
    [4.115, 0.014, 1.286, 1.2],
  ]
  function station(z) {
    let i = 0
    while (i < table.length - 2 && z > table[i + 1][0]) i++
    const a = table[i],
      b = table[i + 1]
    return lerp(a, b, (z - a[0]) / (b[0] - a[0]))
  }
  const hull = (z, v, s) => {
    const [, w, h, k] = station(z)
    return [s * w * sqrt(Math.max(0, 1 - v * v)) * (1 - 0.055 * v), h + (k - h) * v, z]
  }
  for (const s of [-1, 1]) {
    surface(64, 16, (u, v) => hull(u * 8.23 - 4.115, v, s), gel)
    surface(
      56,
      2,
      (u, v) => {
        const z = u * 8.23 - 4.115
        const [, w, h] = station(z)
        return [w * v * s, h + 0.05 * (1 - v * v), z]
      },
      deck,
    )
    surface(
      54,
      1,
      (u, v) => {
        const z = u * 6.7 - 3.32
        const [, , h, k] = station(z)
        const p = hull(z, Math.max(0.01, Math.min(0.99, (h - 0.272 - v * 0.054) / (h - k))), s)
        p[0] += 0.014 * s
        return p
      },
      navy,
    )
    let prev
    for (let j = 0; j <= 16; j++) {
      const z = (j * 8.23) / 16 - 4.115,
        [, w, h] = station(z),
        edge = [s * w, h, z]
      if (j % 2 === 0) tube(edge, plus(edge, [0, 0.56, 0]), 0.018, metal)
      if (j)
        for (const [up, r, c] of [
          [0, 0.048, teak],
          [0.32, 0.006, metal],
          [0.56, 0.01, metal],
        ])
          tube(plus(prev, [0, up, 0]), plus(edge, [0, up, 0]), r, c)
      prev = edge
    }
  }
  surface(16, 1, (v, u) => lerp(hull(-4.115, v, -1), hull(-4.115, v, 1), u), gel)
  tube([-0.76, 0.96, -4.115], [0.76, 0.96, -4.115], 0.044, teak)
  box([0, 0.984, 0.42], [1.736, 0.328, 3.5], gel)
  surface(16, 12, (u, v) => [(u - 0.5) * 1.85, 1.16 + 0.123 * sin(u * PI) + 0.049 * v, -1.38 + 3.63 * v], gel)
  for (const s of [-1, 1]) {
    for (const z of [-0.81, -0.17, 0.55, 1.23]) {
      globe([s * 0.874, 1.035, z], [0.05, 0.111, 0.218], teak)
      globe([s * 0.898, 1.038, z], [0.044, 0.081, 0.175], glass)
    }
    tube([s * 0.69, 1.31, -0.93], [s * 0.69, 1.33, 1.72], 0.031, teak)
    for (let j = 0; j < 4; j++)
      tube([s * 0.69, 1.2, -0.93 + 0.86 * j], [s * 0.69, 1.33, -0.93 + 0.86 * j], 0.024, teak)
    box([s * 0.706, 0.912, -2.52], [0.154, 0.21, 2.37], teak)
    for (const z of [-1.68, -2.26]) tube([s * 0.855, 0.96, z], [s * 0.855, 1.104, z], 0.092, metal, 10)
    // Aft quarter solar panels and stainless pushpit.
    const rack = (u, v) => [s * (0.794 + 0.627 * u), 1.432 - 0.103 * u, -4.061 + 0.698 * v]
    surface(2, 2, rack, panel)
    for (const e of [0, 1]) {
      tube(rack(0, e), rack(1, e), 0.019, metal)
      tube(rack(e, 0), rack(e, 1), 0.019, metal)
      tube([s * 0.846, 0.921, -4.032 + 0.655 * e], rack(0.82, e), 0.014, metal)
    }
    tube([s * 0.66, 0.964, -4.065], [s * 0.66, 1.53, -4.065], 0.018, metal)
  }
  box([0, 1.29, 1.58], [0.836, 0.117, 0.61], teak)
  box([0, 1.36, 1.58], [0.747, 0.03, 0.55], glass)
  box([0, 0.907, -2.545], [1.19, 0.051, 2.218], dark)
  box([0, 0.961, -3.44], [1.13, 0.14, 0.36], deck)
  box([0, 1.19, -1.32], [0.833, 0.5, 0.11], teak)
  box([0, 1.24, -1.39], [0.685, 0.401, 0.088], dark)
  // Curved faded canvas with open cockpit, hoop frames and edge bindings.
  const hood = (u, v) => {
    const a = PI * (0.05 + 0.9 * u)
    return [
      -0.998 * cos(a),
      1.069 + (1.105 - 0.032 * sin(2 * PI * v) ** 2) * sin(a) ** 0.62,
      -1.131 - 1.181 * v - 0.252 * sin(a),
    ]
  }
  {
    surface(44, 22, hood, canvas)
    // Bound seams and the clear, tinted viewing panel in the bimini.
    surface(18, 12, (u, v) => plus(hood(0.128 + 0.744 * u, 0.212 + 0.48 * v), [0, 0.009, 0]), glass)
    for (const e of [0, 1]) {
      for (let i = 0; i < 20; i++) {
        const edge = (u) => plus(hood(0.128 + 0.744 * u, 0.212 + 0.48 * e), [0, 0.014, 0])
        tube(edge(i / 20), edge((i + 1) / 20), 0.011, piping)
      }
      const s = 2 * e - 1
      surface(
        6,
        10,
        (u, v) => lerp(hood(e, v), [s * (1.041 + 0.061 * v), 0.967, -1.1 - 1.187 * v], u),
        canvas,
      )
      // Varnished handholds and the dark deck panels beside the mast.
      surface(5, 4, (u, v) => [s * (0.842 - 0.441 * u), 1.227 + 0.069 * u, 0.31 + 0.89 * v], panel)
      surface(6, 4, (u, v) => [s * (0.88 + 0.15 * u), 1.18 - 0.279 * u, 0.34 + 0.83 * v], panel)
      for (let k = 0; k < 3; k++)
        tube([s * 1.044, 0.896, 0.31 + 0.405 * k], [s * 0.81, 1.26, 0.31 + 0.405 * k], 0.012, rope)
    }
    for (const v of [0, 0.55, 1])
      for (let j = 0; j < 18; j++)
        tube(hood(j / 18, v), hood((j + 1) / 18, v), 0.019, v === 0.55 ? metal : piping)
    tube([0.35, 1, -2.81], [-0.35, 1.82, -3.06], 0.075, red)
    tube([0, 0.915, -3.07], [0, 1.46, -2.71], 0.055, teak)
    tube([0.59, 0.99, -4.03], [0.61, 4.37, -4.16], 0.015, metal)
    globe([0.447, 1.132, -3.94], [0.262, 0.253, 0.25], dark)
    // Masthead rig, spreaders, reefed main and full headsail.
    const head = [0, 11.4, 0.72],
      tack = [0, 1.39, 4.16]
    tube([0, 1.22, 0.72], head, 0.074, metal, 10)
    tube([0, 11.4, 0.72], [0, 11.975, 0.72], 0.009, dark)
    tube([-0.946, 6.46, 0.72], [0.946, 6.46, 0.72], 0.031, metal)
    tube(tack, head, 0.014, dark)
    tube(head, [0, 1.36, -4.053], 0.011, rope)
    for (const s of [-1, 1]) {
      tube(head, [s * 0.946, 6.46, 0.72], 0.009, rope)
      tube([s * 0.946, 6.46, 0.72], [s * 1.114, 0.895, 0.72], 0.012, rope)
      for (const z of [-0.28, 1.49]) tube([0, 6.46, 0.72], [s * 1.12, 0.88, z], 0.009, rope)
    }
    const clew = [-1.59, 2.165, 0.186]
    const jib = (u, v) => {
      const p = lerp(lerp(tack, clew, u), [0, 10.12, 0.959], v)
      p[0] -= 1.12 * sin(PI * u) * (1 - v) ** 0.66 + 1.304 * u * sin(PI * v)
      p[2] += 0.493 * sin(PI * u) * (1 - v) + 0.46 * u * sin(PI * v)
      return p
    }
    surface(24, 32, jib, ivory)
    surface(22, 4, (u, v) => plus(jib(u, 0.047 * v), [-0.008, 0, 0]), buff)
    surface(2, 26, (u, v) => plus(jib(0.965 + u * 0.035, v), [-0.008, 0, 0]), buff)
    tube(clew, [-1.05, 0.92, -1.68], 0.018, rope)
    const boom = [-0.49, 2.49, -2.42]
    tube([0, 2.411, 0.69], boom, 0.073, metal)
    const main = (u, v) => {
      const p = lerp(lerp([0, 2.512, 0.67], boom, u), [0, 8.764, 0.693], v)
      p[0] -= (0.444 * sin(u * PI) + 0.045 * sin(38 * v + 3 * u) * Math.exp(-7 * v)) * (1 - v)
      p[2] -= 0.289 * sin(v * PI) * u
      return p
    }
    surface(24, 42, main, [0.888, 0.909, 0.879, 2])
    for (let j = 0; j < 4; j++)
      tube([0, 2.49 + 0.045 * j, 0.656], plus(boom, [0.061 * sin(j * 2.57), 0.05 * j, 0.1]), 0.056, ivory)
    // Batten pockets, reefing patches, leech binding and telltales.
    for (const v of [0.23, 0.46, 0.685, 0.844]) {
      surface(
        14,
        1,
        (u, s) => plus(main(0.41 + 0.59 * u, v + 0.006 * s), [-0.007, 0, 0]),
        [0.778, 0.786, 0.75, 2],
      )
    }
    for (const fabric of [jib, main]) {
      for (let j = 0; j < 30; j++) tube(fabric(1, j / 30), fabric(1, (j + 1) / 30), 0.015, rope)
      for (const v of [0.32, 0.59]) {
        const start = fabric(0.22, v)
        tube(start, plus(start, [-0.035, -0.057, -0.18]), 0.011, red)
      }
    }
    for (const s of [-1, 1]) {
      tube([s * 0.084, 1.36, 0.66], [s * 0.084, 8.716, 0.71], 0.01, rope)
      tube([s * 0.91, 0.94, -2.65], [s * 0.86, 1.89, -2.42], 0.018, metal)
      tube([s * 0.79, 1.41, -3.75], [s * 0.66, 1.53, -4.065], 0.021, metal)
      tube([s * 0.75, 0.99, -3.76], [s * 0.79, 1.394, -3.7], 0.021, metal)
      tube([s * 0.45, 0.87, -3.52], [s * 0.49, 0.88, -1.5], 0.057, teak)
      box([s * 0.52, 0.892, -2.47], [0.275, 0.056, 1.88], deck)
    }
    // Slatted cockpit seats and a pushpit spanning the transom.
    for (let j = 0; j < 6; j++) box([0, 1.04, -3.58 + 0.056 * j], [1.04, 0.016, 0.046], teak)
    tube([-0.68, 1.53, -4.065], [0.68, 1.53, -4.065], 0.018, metal)
    tube(boom, head, 0.01, metal)
    // Bunched cloth along the reefed foot, and the tackle to the traveller.
    surface(
      28,
      12,
      (u, v) => {
        const r = 0.126 + 0.043 * sin(27 * u + 2 * v) + 0.024 * sin(18 * u - 7 * v)
        return plus(lerp([0, 2.486, 0.657], boom, u), [r * cos(v * 2 * PI), r * sin(v * 2 * PI), 0])
      },
      ivory,
    )
    for (const s of [-1, 1]) tube(boom, [s * 0.59, 1.06, -3.35], 0.014, rope)
    tube([-0.67, 1.056, -3.35], [0.67, 1.056, -3.35], 0.025, metal)
  }
  return mesh
}
