// A boat is a set of parametric patches in metres, with a shared vertex
// layout for the shadow, reflection and colour passes.
export function boatMesh() {
  const verts = [],
    indices = [],
    radii = [] // of the tubes, to keep them from falling between pixels; 0 for all else
  const { cos, sin, PI } = Math
  const plus = (a, b) => a.map((v, i) => v + b[i])
  const sub = (a, b) => a.map((v, i) => v - b[i])
  const mul = (a, s) => a.map((v) => v * s)
  const lerp = (a, b, s) => plus(a, mul(sub(b, a), s))
  const cross = ([x, y, z], [a, b, c]) => [y * c - z * b, z * a - x * c, x * b - y * a]
  const norm = (a) => mul(a, 1 / (Math.hypot(...a) || 1))
  function surface(n, m, sample, color, radius = 0) {
    const base = verts.length / 10
    for (let j = 0; j <= m; j++)
      for (let i = 0; i <= n; i++) {
        const u = i / n,
          v = j / m,
          p = sample(u, v)
        const a = sub(sample(Math.min(1, u + 0.001), v), sample(Math.max(0, u - 0.001), v))
        const b = sub(sample(u, Math.min(1, v + 0.001)), sample(u, Math.max(0, v - 0.001)))
        verts.push(...p, ...norm(cross(a, b)), ...(typeof color === 'function' ? color(u, v) : color))
        radii.push(radius)
        if (i * j) {
          const k = base + i + j * (n + 1)
          indices.push(k - n - 2, k - n - 1, k, k - n - 2, k, k - 1)
        }
      }
  }
  const quad = (a, b, c, d, color) => surface(1, 1, (s, t) => lerp(lerp(a, b, s), lerp(d, c, s), t), color)
  function box([x, y, z], [w, h, l], color) {
    const p = Array.from({ length: 8 }, (_, i) => [
      x + (i & 1 ? 0.5 : -0.5) * w,
      y + (i & 2 ? 0.5 : -0.5) * h,
      z + (i & 4 ? 0.5 : -0.5) * l,
    ])
    for (const [a, b, c, d] of [
      [0, 1, 3, 2],
      [4, 5, 7, 6],
      [0, 2, 6, 4],
      [1, 3, 7, 5],
      [0, 1, 5, 4],
      [2, 3, 7, 6],
    ])
      quad(p[a], p[b], p[c], p[d], color)
  }
  function tube(a, b, r, color, n = 6) {
    const d = norm(sub(b, a)),
      x = norm(cross(d, Math.abs(d[1]) < 0.95 ? [0, 1, 0] : [1, 0, 0])),
      y = cross(d, x)
    surface(
      n,
      1,
      (s, t) => plus(lerp(a, b, t), plus(mul(x, r * sin(2 * PI * s)), mul(y, r * cos(2 * PI * s)))),
      color,
      r,
    )
  }
  function globe([x, y, z], [w, h, d], color) {
    surface(
      12,
      7,
      (u, v) => {
        const a = u * 2 * PI,
          b = v * PI
        return [x + w * cos(a) * sin(b), y + h * cos(b), z + d * sin(a) * sin(b)]
      },
      color,
    )
  }
  return { verts, indices, radii, plus, lerp, surface, quad, box, tube, globe }
}

export function uploadBoat(gl, gpu, { verts, indices, radii }) {
  // Thin tubes are drawn partly transparent, so everything else has to come first.
  const order = [[], []]
  for (let i = 0; i < indices.length; i += 3)
    order[radii[indices[i]] > 0 ? 1 : 0].push(indices[i], indices[i + 1], indices[i + 2])
  const vao = gpu.create('VertexArray')
  gl.bindVertexArray(vao)
  gl.bindBuffer(gl.ARRAY_BUFFER, gpu.create('Buffer'))
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(verts), gl.STATIC_DRAW)
  for (const [i, n, offset] of [
    [0, 3, 0],
    [1, 3, 12],
    [2, 4, 24],
  ]) {
    gl.enableVertexAttribArray(i)
    gl.vertexAttribPointer(i, n, gl.FLOAT, false, 40, offset)
  }
  gl.bindBuffer(gl.ARRAY_BUFFER, gpu.create('Buffer'))
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(radii), gl.STATIC_DRAW)
  gl.enableVertexAttribArray(3)
  gl.vertexAttribPointer(3, 1, gl.FLOAT, false, 0, 0)
  gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, gpu.create('Buffer'))
  gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint32Array(order.flat()), gl.STATIC_DRAW)
  gl.bindVertexArray(null)
  return { vao, count: indices.length, type: gl.UNSIGNED_INT, offset: 0 }
}
