// A real-time sky. `createSky(gl)` owns every texture and pass and draws a view
// for any set of parameters. It also keeps `dome`, a blurred-by-level map of the
// whole upper hemisphere, and `sunlight()`: the two things water needs to mirror it.
import { skyDefaults } from './sky-presets.js'
import { NIGHT, boostAt } from './sky-night.js'
import { heavens } from './sky-place.js'

const rad = Math.PI / 180
const CELLS = 16 // as in sky-cloud.glsl
const LAMBDA = Array.from({ length: 8 }, (_, i) => 0.4 + (0.3 * i) / 7)

// --- optics of the air at each wavelength (see analysis/sky_sim.py) ---
const TABLE = Array.from({ length: 16 }, (_, i) => 0.4 + 0.02 * i)
const SUNLIGHT = [1.69, 1.75, 1.83, 2.05, 2.07, 1.93, 1.83, 1.87, 1.79, 1.83, 1.75, 1.68, 1.61, 1.54, 1.49, 1.42]
const OZONE = [0, 0, 0.13, 0.35, 0.72, 1.2, 1.8, 2.8, 3.8, 4.6, 5.0, 3.9, 2.8, 2.0, 1.35, 0.87]
const at = (table, l) => {
  const x = Math.max(0, Math.min(14.999, (l - 0.4) / 0.02)),
    i = Math.floor(x)
  return table[i] + (x - i) * (table[i + 1] - table[i])
}
const bell = (n, m, a, b) => Math.exp(-0.5 * ((n - m) / (n < m ? a : b)) ** 2)
function observer(l) {
  const n = l * 1000
  const x = 1.056 * bell(n, 599.8, 37.9, 31) + 0.362 * bell(n, 442, 16, 26.7) - 0.065 * bell(n, 501.1, 20.4, 26.2)
  const y = 0.821 * bell(n, 568.8, 46.9, 40.5) + 0.286 * bell(n, 530.9, 16.3, 31.1)
  const z = 1.217 * bell(n, 437, 11.8, 36) + 0.681 * bell(n, 459, 26, 13.8)
  return [
    3.2406 * x - 1.5372 * y - 0.4986 * z,
    -0.9689 * x + 1.8758 * y + 0.0415 * z,
    0.0557 * x - 0.204 * y + 1.057 * z,
  ]
}
// Each wavelength stands for its neighbourhood, so eight give nearly the colour of a full spectrum.
const toRGB = new Float32Array(24)
for (let l = 0.4; l <= 0.70001; l += 0.002) {
  const x = Math.min(6.9999, ((l - 0.4) / 0.3) * 7),
    i = Math.floor(x),
    c = observer(l)
  for (let k = 0; k < 3; k++) {
    const v = (c[k] * at(SUNLIGHT, l) * 683 * 2) / 1000
    toRGB[3 * i + k] += v * (1 - x + i)
    toRGB[3 * i + 3 + k] += v * (x - i)
  }
}
const rayleigh = LAMBDA.map((l) => (0.008569 * l ** -4 * (1 + 0.0113 * l ** -2 + 0.00013 * l ** -4)) / 8)
const ozone = LAMBDA.map((l) => (at(OZONE, l) * 1e-21 * 300 * 2.687e16) / 15)

const FILES = ['common', 'air', 'noise', 'ice', 'cloud', 'grow', 'view', 'scatter', 'march', 'scene', 'stars']
const FULL = `out vec2 uv;
void main(){uv=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(uv*2.-1.,0.,1.);}`

export async function createSky(gl, gpu, { volume = 128, cumulus } = {}) {
  if (!(gl.getExtension('EXT_color_buffer_float') || gl.getExtension('EXT_color_buffer_half_float')))
    throw Error('The sky needs WebGL 2 with floating-point render targets.')
  const src = Object.fromEntries(
    await Promise.all(
      FILES.map(async (n) => {
        const r = await fetch(new URL(`sky-${n}.glsl`, import.meta.url))
        if (!r.ok) throw Error(`sky-${n}.glsl: ${r.status}`)
        return [n, await r.text()]
      }),
    ),
  )
  const { common, cloud, view } = src
  const shade = '#define USE_SHADOW\n' + cloud
  // The same density function supplies the camera, reflection dome,
  // overhead projection and sunlight map. Keep the resolve independent.
  const rays = cumulus ? '#define CUSTOM_CUMULUS\n' + cumulus.glsl + '\n' + src.march : src.march
  const code = {
    pass: ['PASS', common + src.air],
    sunTable: ['SUNLIGHT', common + src.air],
    multi: ['MULTI', common + src.air],
    clear: ['VIEW', common + src.air],
    depth: ['DEPTH', common + src.air],
    reached: ['REACHED', common + src.air],
    ambient: ['AMBIENT', common + src.air],
    volume: ['VOLUME', `const float SIZE=${volume}.;\n` + common + src.noise],
    weather: ['WEATHER', common + src.noise],
    dry: ['DRY', common + src.noise],
    flow: ['FLOW', common + src.ice],
    seed: ['SEED', common + src.ice],
    grow: ['GROW', common + src.ice],
    model: ['MODEL', common + cloud + src.noise + src.grow.replace('in vec2 uv;', '')],
    occupied: ['OCCUPIED', common + cloud + src.grow],
    spread: ['SPREAD', common + cloud + src.grow],
    glow: ['GLOW', common + cloud + src.grow],
    shadow: ['SHADOW', common + cloud + view + rays],
    transmission: ['TRANSMISSION', common + cloud + view + rays],
    penumbra: ['PENUMBRA', common + cloud + src.march],
    deck: ['DECK', common + cloud + rays],
    march: ['MARCH', common + shade + view + (cumulus ? '' : src.scatter) + rays],
    resolve: ['RESOLVE', common + cloud + view + src.march],
    scene: ['SCENE', common + shade + view + src.scene],
    light: ['LIGHT', common + shade + view + src.scene],
    stars: ['STARS', common + src.stars],
  }
  if (cumulus) for (const name of ['volume', 'model', 'occupied', 'spread', 'glow']) delete code[name]
  // Compile everything first, then collect, so the driver can work in parallel.
  const head = '#version 300 es\nprecision highp float;\nprecision highp int;\nprecision highp sampler2D;\nprecision highp sampler3D;\n'
  const compile = (type, text) => {
    const s = gpu.create('Shader', type)
    gl.shaderSource(s, text)
    gl.compileShader(s)
    return s
  }
  const vertex = compile(gl.VERTEX_SHADER, head + FULL)
  const starVertex = compile(gl.VERTEX_SHADER, head + '#define STARS_VERTEX\n' + common + cloud + view + src.stars)
  const passes = {}
  for (const [name, [flag, text]] of Object.entries(code)) {
    const p = gpu.create('Program'),
      f = compile(gl.FRAGMENT_SHADER, head + `#define ${flag}\n` + text)
    gl.attachShader(p, name === 'stars' ? starVertex : vertex)
    gl.attachShader(p, f)
    gl.linkProgram(p)
    passes[name] = { p, f }
  }
  const parallel = gl.getExtension('KHR_parallel_shader_compile')
  for (const [name, s] of Object.entries(passes)) {
    while (parallel && !gl.getProgramParameter(s.p, parallel.COMPLETION_STATUS_KHR))
      await new Promise((r) => setTimeout(r, 8))
    if (!gl.getProgramParameter(s.p, gl.LINK_STATUS))
      throw Error(`sky ${name}: ${gl.getShaderInfoLog(s.f) || gl.getProgramInfoLog(s.p)}`)
    s.uniforms = []
    for (let i = 0; i < gl.getProgramParameter(s.p, gl.ACTIVE_UNIFORMS); i++) {
      const { type, name: n } = gl.getActiveUniform(s.p, i)
      s.uniforms.push([type, n.replace('[0]', ''), gl.getUniformLocation(s.p, n)])
    }
  }

  function texture(w, h, { depth = 0, format = gl.RGBA16F, mip = false, wrap = gl.CLAMP_TO_EDGE, wrapT = wrap, wrapR = wrap } = {}) {
    const t = gpu.create('Texture'),
      kind = depth ? gl.TEXTURE_3D : gl.TEXTURE_2D
    gl.bindTexture(kind, t)
    gl.texParameteri(kind, gl.TEXTURE_WRAP_S, wrap)
    gl.texParameteri(kind, gl.TEXTURE_WRAP_T, wrapT)
    if (depth) gl.texParameteri(kind, gl.TEXTURE_WRAP_R, wrapR)
    gl.texParameteri(kind, gl.TEXTURE_MAG_FILTER, gl.LINEAR)
    gl.texParameteri(kind, gl.TEXTURE_MIN_FILTER, mip ? gl.LINEAR_MIPMAP_LINEAR : gl.LINEAR)
    const levels = mip ? 1 + Math.floor(Math.log2(Math.max(w, h, depth))) : 1
    if (depth) gl.texStorage3D(kind, levels, format, w, h, depth)
    else gl.texStorage2D(kind, levels, format, w, h)
    return { t, w, h, depth, kind, fb: null }
  }
  // Draw buffers hold one or two textures of one size; `layer` picks a slice of a volume.
  const buffers = new Map()
  let ids = 0
  function buffer(textures, layer) {
    for (const x of textures) x.id ??= ids++
    const key = textures.map((x) => x.id).join() + (textures[0].depth ? '/' : '')
    let fb = buffers.get(key)
    if (!fb) buffers.set(key, (fb = gpu.create('Framebuffer')))
    gl.bindFramebuffer(gl.FRAMEBUFFER, fb)
    if (!fb.ready || textures[0].depth) {
      textures.forEach((x, i) =>
        x.depth
          ? gl.framebufferTextureLayer(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0 + i, x.t, 0, layer)
          : gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0 + i, gl.TEXTURE_2D, x.t, 0),
      )
      gl.drawBuffers(textures.map((_, i) => gl.COLOR_ATTACHMENT0 + i))
      if (!fb.ready && gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE)
        throw Error('Unsupported framebuffer')
      fb.ready = true
    }
  }
  function free(...textures) {
    for (const x of textures) {
      if (!x) continue
      for (const [key, fb] of buffers)
        if (key.replace('/', '').split(',').includes(String(x.id))) {
          gpu.release(fb)
          buffers.delete(key)
        }
      gpu.release(x.t)
    }
  }
  const mipmap = (x) => {
    gl.activeTexture(gl.TEXTURE0)
    gl.bindTexture(x.kind, x.t)
    gl.generateMipmap(x.kind)
  }
  let shared = {}
  // dest: null for the canvas, or textures. scissor: [x, y, w, h].
  function draw(name, dest, extra = {}, { layer = 0, size, scissor, points } = {}) {
    const s = passes[name]
    if (dest) buffer(dest, layer)
    else gl.bindFramebuffer(gl.FRAMEBUFFER, null)
    const [w, h] = size ?? (dest ? [dest[0].w, dest[0].h] : [gl.drawingBufferWidth, gl.drawingBufferHeight])
    gl.viewport(0, 0, w, h)
    gl.useProgram(s.p)
    let unit = 0
    for (const [type, n, loc] of s.uniforms) {
      const v = extra[n] ?? shared[n]
      if (v === undefined) throw Error(`sky ${name}: ${n} is not set`)
      if (type === gl.FLOAT) Array.isArray(v) || v.length ? gl.uniform1fv(loc, v) : gl.uniform1f(loc, v)
      else if (type === gl.FLOAT_VEC2) gl.uniform2fv(loc, v)
      else if (type === gl.FLOAT_VEC3) gl.uniform3fv(loc, v)
      else if (type === gl.FLOAT_VEC4) gl.uniform4fv(loc, v)
      else if (type === gl.FLOAT_MAT3) gl.uniformMatrix3fv(loc, false, v)
      else if (type === gl.INT_VEC3) gl.uniform3iv(loc, v)
      else if (type === gl.SAMPLER_2D || type === gl.SAMPLER_3D) {
        gl.activeTexture(gl.TEXTURE0 + unit)
        gl.bindTexture(type === gl.SAMPLER_3D ? gl.TEXTURE_3D : gl.TEXTURE_2D, v.t)
        gl.uniform1i(loc, unit++)
      } else gl.uniform1i(loc, v)
    }
    if (scissor) {
      gl.enable(gl.SCISSOR_TEST)
      gl.scissor(...scissor)
    }
    if (points) {
      gl.bindVertexArray(starField)
      gl.enable(gl.BLEND)
      gl.blendFunc(gl.ONE, gl.ONE)
      gl.drawArrays(gl.POINTS, 0, points)
      gl.disable(gl.BLEND)
      gl.bindVertexArray(vao)
    } else gl.drawArrays(gl.TRIANGLES, 0, 3)
    if (scissor) gl.disable(gl.SCISSOR_TEST)
  }

  // The night sky is fetched when it is first needed; until then the milky way is black.
  let starField = null,
    starCount = 0,
    nightAsked = false,
    nightHere = false
  async function bringNight() {
    nightAsked = true
    const [photo, list] = await Promise.all([
      fetch(new URL('milky-way.jpg', import.meta.url)).then((r) => r.blob()).then((b) => createImageBitmap(b, { colorSpaceConversion: 'none' })),
      fetch(new URL('stars.bin', import.meta.url)).then((r) => r.arrayBuffer()),
    ])
    if (gpu.disposed) { photo.close(); return }
    const map = texture(photo.width, photo.height, { mip: true, wrap: gl.REPEAT, format: gl.R8 })
    gl.bindTexture(gl.TEXTURE_2D, map.t)
    const flip = gl.getParameter(gl.UNPACK_FLIP_Y_WEBGL)
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false)
    gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, gl.RED, gl.UNSIGNED_BYTE, photo)
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, flip)
    mipmap(map)
    photo.close()
    const bound = gl.getParameter(gl.VERTEX_ARRAY_BINDING)
    starField = gpu.create('VertexArray')
    gl.bindVertexArray(starField)
    gl.bindBuffer(gl.ARRAY_BUFFER, gpu.create('Buffer'))
    gl.bufferData(gl.ARRAY_BUFFER, list, gl.STATIC_DRAW)
    gl.enableVertexAttribArray(0)
    gl.vertexAttribPointer(0, 3, gl.SHORT, true, 8, 0)
    gl.enableVertexAttribArray(1)
    gl.vertexAttribPointer(1, 2, gl.UNSIGNED_BYTE, true, 8, 6)
    gl.bindVertexArray(bound)
    gl.bindBuffer(gl.ARRAY_BUFFER, null)
    starCount = list.byteLength / 8
    shared.milkyWay = maps.milkyWay = map
    sceneKey = undefined // the dome has to see it
  }
  let loadingNight
  function prepareNight() {
    return loadingNight ??= bringNight().catch((e) => console.warn('No stars', e)).finally(() => (nightHere = true))
  }
  const vao = gpu.create('VertexArray')
  gl.bindVertexArray(vao)
  gl.disable(gl.DEPTH_TEST)
  gl.disable(gl.BLEND)
  const pair = (w, h, o) => [texture(w, h, o), texture(w, h, o)]
  // The air as it looks from one height.
  const outlook = () => ({ clear: pair(128, 160), depth: pair(48, 96, { depth: 32 }), reach: texture(64, 96), ambient: texture(2, 1) })
  const seenFrom = (o) => ({
    airMap: o.clear[0], hazeMap: o.clear[1], airDepth: o.depth[0], hazeDepth: o.depth[1], reachMap: o.reach, ambientMap: o.ambient,
  })
  const tables = {
    pass: pair(256, 64),
    sun: texture(256, 64),
    multi: pair(48, 32),
    ...outlook(),
  }
  // The sea mirrors the sky that stands over it, not the one around a camera high in the air.
  // This is how high, in km, the dome for it is drawn, and the air from there once needed.
  const SEA = 0.004
  let below, belowKey, level = tables
  const weather = texture(1024, 1024, { mip: true, wrap: gl.REPEAT })
  const dryMap = texture(1024, 1024, { wrap: gl.REPEAT, format: gl.RG16F })
  const billows = !cumulus && texture(volume, volume, { depth: volume, format: gl.RGBA8, mip: true, wrap: gl.REPEAT })
  // One tile of low clouds: the model, the distance to it, and light through it.
  const tile = { depth: 32, wrap: gl.REPEAT, wrapR: gl.CLAMP_TO_EDGE }
  // There are two: one in the sky, and one that the next is built in. They trade places
  // once the next is finished, so nothing half built is ever seen.
  const model = () => texture(512, 512, { ...tile, depth: 64, format: gl.RG8, mip: true })
  const near = () => texture(128, 128, { ...tile, format: gl.R16F })
  const glows = () => texture(128, 128, tile)
  const field = () => ({ modelMap: model(), sdfMap: near(), glowMap: glows() })
  let built = cumulus ? {} : field(), next = !cumulus && field()
  const scratch = !cumulus && near()
  const seedMap = texture(2048, 2048, { format: gl.RGBA8, mip: true, wrap: gl.REPEAT })
  const flowMap = texture(512, 512, { wrap: gl.REPEAT })
  const iceMap = texture(2048, 2048, { mip: true, wrap: gl.REPEAT })
  const shadowMap = texture(768, 768, { mip: true, format: gl.RG16F })
  const surfaceSpan = 40
  let directMap, filtered, transmission
  let deck, projection, deckKey, lastMoisture, deckTime
  const light = texture(12, 1)
  const maps = { milkyWay: texture(1, 1, { format: gl.R8 }) }
  const dome = texture(1024, 256, { mip: true, wrap: gl.REPEAT, wrapT: gl.CLAMP_TO_EDGE })
  const domeLow = [texture(512, 128, { wrap: gl.REPEAT, wrapT: gl.CLAMP_TO_EDGE }), texture(512, 128)]
  shared = {
    ...cumulus?.uniforms,
    'rayleigh': rayleigh,
    ozone,
    sunTable: tables.sun,
    ...seenFrom(tables),
    passA: tables.pass[0],
    passB: tables.pass[1],
    multiA: tables.multi[0],
    multiB: tables.multi[1],
    weather,
    dryMap,
    billows,
    iceMap,
    shadowMap,
    domeMap: dome,
    seedMap,
    flowMap,
    dome: 0,
    rods: 0,
    shadowDrift: [0, 0],
    nudge: [0, 0],
    milkyWay: maps.milkyWay,
  }
  if (billows) {
    for (let k = 0; k < volume; k++) draw('volume', [billows], { slice: k }, { layer: k })
    mipmap(billows)
  }
  draw('weather', [weather])
  draw('dry', [dryMap])
  mipmap(weather)
  draw('seed', [seedMap])
  mipmap(seedMap)
  draw('flow', [flowMap])

  // --- parameters to uniforms ---
  const UNIT = [1, 0, 0, 0, 1, 0, 0, 0, 1]
  let boost = 1
  const turnTo = (x, z, deg) => [x * Math.sin(deg * rad), z * Math.cos(deg * rad)]
  function uniforms(p, t, camera) {
    const e = p.sunElevation * rad,
      a = p.sunAzimuth * rad
    const haze = LAMBDA.map((l) => (p.haze * (l / 0.55) ** -p.hazeColour) / p.hazeHeight)
    const wind = (speed, from) => turnTo(speed / 1000, speed / 1000, from)
    // How far each layer has moved. A shader could not hold a long time finely enough.
    const drift = (speed, from) => wind(speed, from).map((v) => v * t)
    const x = (camera.x ?? 0) / 1000,
      z = (camera.z ?? 0) / 1000,
      from = ([a, b]) => [a - x, b - z] // everything is placed relative to the eye
    return {
      sun: [Math.sin(a) * Math.cos(e), Math.sin(e), Math.cos(a) * Math.cos(e)],
      eye: Math.max(0.0005, camera.height / 1000),
      zenith: camera.zenith ?? [0, 1, 0],
      lowStreets: p.lowStreets ?? 0,
      volumeEnd: p.volumeEnd ?? 200,
      toRGB: toRGB.map((v) => v * boost),
      boost,
      dark: p.night && boost > 1 ? 1 : 0,
      milky: p.milky,
      stars: p.stars,
      nightMean: p.night && boost > 1 ? [0.93, 1, 1.1].map((v) => v * NIGHT * boost) : [0, 0, 0],
      ...(boost > 1 ? heavens(p) : { toGalaxy: UNIT, fromEquator: UNIT }),
      hazeHeight: p.hazeHeight,
      hazeForward: p.hazeForward,
      hazeOut: haze,
      hazeSca: haze.map((x) => x * p.hazeWhite),
      ozone: ozone.map((x) => x * p.ozone),
      albedo: p.seaAlbedo,
      clock: t,
      iceHeight: p.iceHeight,
      iceDepth: p.ice ? p.iceDepth : 0,
      iceVeil: p.ice ? p.iceVeil : 0,
      iceCover: p.iceCover,
      icePatch: p.icePatch,
      iceHeading: p.iceHeading * rad,
      iceContrast: p.iceContrast,
      iceForward: p.iceForward,
      iceHalo: p.iceHalo,
      iceTile: p.iceTile,
      iceShift: from(p.iceShift),
      iceDrift: drift(p.iceWind, p.iceWindTo),
      iceBend: p.iceBend,
      iceTrail: p.iceTrail / p.iceTile,
      iceFine: p.iceFine,
      trailLine: Array.from({ length: 4 }, (_, i) => (p.trails[i] ? [...from(p.trails[i]), ...from(p.trails[i].slice(2))] : [0, 0, 1, 1])).flat(),
      trailShape: Array.from({ length: 4 }, (_, i) => (p.ice && p.contrails && p.trails[i]?.slice(4, 7)) || [1, 0, 0])
        .map(([w, d, r]) => [w, d * p.contrails, r])
        .flat(),
      sheetHeight: p.sheetHeight,
      sheetDepth: p.sheet ? p.sheetDepth : 0,
      sheetVary: p.sheetVary,
      sheetSize: p.sheetSize,
      sheetBreak: p.sheetBreak,
      sheetShift: from(p.sheetShift),
      sheetDrift: drift(p.sheetWind, p.sheetWindTo),
      lowBase: p.lowBase,
      lowThick: p.lowThick,
      lowCover: p.low ? p.lowCover : 0,
      lowPatch: p.lowPatch,
      lowPatchSize: p.lowPatchSize,
      lowCell: p.lowCell,
      lowSoft: p.lowSoft,
      lowDense: p.lowDense,
      lowTower: p.lowTower,
      lowFray: p.lowFray,
      lowBillow: p.lowBillow,
      lowShift: from(p.lowShift),
      lowHome: p.lowShift.map((v) => -v / (CELLS * p.lowCell)),
      lowWind: wind(p.lowWind, p.lowWindTo),
      lowDrift: drift(p.lowWind, p.lowWindTo),
      edgeAt: p.edgeAt - x * Math.sin(p.edgeBearing * rad) - z * Math.cos(p.edgeBearing * rad),
      lowLife: p.lowLife * 60,
      lowWisp: p.lowWisp,
      lowReach: p.lowReach,
      edgeBearing: p.edgeBearing * rad,
      edgeWave: p.edgeWave,
      show: [+!!p.air, +!!p.ice, +!!p.sheet, +!!p.low],
      shafts: p.shafts,
      glare: p.glare,
      glareWidth: p.glareWidth,
      disc: 1,
      aspect: [(0.5 * 540 * camera.aspect) / camera.focal, 270 / camera.focal],
      pose: [camera.pitch, camera.roll, camera.spin, (camera.level - 270) / camera.focal],
    }
  }
  const AIR = ['sunElevation', 'haze', 'hazeColour', 'hazeHeight', 'hazeForward', 'hazeWhite', 'ozone', 'seaAlbedo']
  const ICE = ['iceBend', 'iceTrail', 'iceTile']
  let airKey, eyeKey, iceKey, sceneKey, shadowAt
  function look(o, from) {
    draw('clear', o.clear, from)
    for (let k = 0; k < 32; k++) draw('depth', o.depth, { ...from, slice: k }, { layer: k })
    draw('reached', [o.reach], from)
    draw('ambient', [o.ambient], from)
  }
  function prepare(p, u, stage) {
    const key = AIR.map((k) => p[k]).join(),
      eyes = key + '/' + Math.round(200 * Math.log(u.eye))
    if (key !== airKey) {
      stage?.('Atmosphere and ice')
      draw('pass', tables.pass)
      // Keep the transmission table in daylight units. At night the exposure
      // boost would saturate half floats and clip extinction into a hard band.
      draw('sunTable', [tables.sun], { toRGB })
      draw('multi', tables.multi)
      airKey = key
    }
    if (eyes !== eyeKey) {
      stage?.('Atmosphere and ice')
      look(tables, {})
      eyeKey = eyes
    }
    if (u.eye > SEA && belowKey !== airKey) {
      stage?.('Atmosphere and ice')
      below ??= outlook()
      look(below, { eye: SEA, ...seenFrom(below) })
      belowKey = airKey
    }
    level = u.eye > SEA ? below : tables
    const ice = ICE.map((k) => p[k]).join()
    if (ice !== iceKey) {
      stage?.('Atmosphere and ice')
      draw('grow', [iceMap])
      mipmap(iceMap)
      iceKey = ice
    }
  }

  // Model the low clouds, then measure distance and light in them. The work is cut into
  // parts of a few milliseconds, so a slider or a passing hour never holds up a frame.
  const SHAPE = ['cloudEpoch', 'lowCover', 'lowThick', 'lowCell', 'lowTower', 'lowSoft', 'lowPatch', 'lowLife'],
    LIGHT = ['lowFray', 'lowDense', 'sunElevation', 'sunAzimuth']
  let shapeKey, lightKey, bornAt = 0, growing = null
  function* grow(p, u, shape) {
    if (shape) {
      for (let k = 0; k < 64; k++) {
        draw('model', [next.modelMap], { ...u, slice: k, bornAt: u.clock }, { layer: k })
        if (k % 8 === 7) yield
      }
      mipmap(next.modelMap)
      const a = next.sdfMap,
        b = scratch
      const steps = [
        ['occupied', b, null],
        ['spread', a, b, [1, 0, 0], CELLS / 128, 0],
        ['spread', b, a, [0, 1, 0], CELLS / 128, 0],
        // The last axis writes the finished distances.
        ['spread', a, b, [0, 0, 1], p.lowThick / p.lowCell / 32, Math.hypot(CELLS / 128, CELLS / 128, p.lowThick / p.lowCell / 32)],
      ]
      for (const [name, dest, nearMap, axis, gap, margin] of steps) {
        for (let k = 0; k < 32; k++) draw(name, [dest], { ...u, slice: k, nearMap, axis, gap, margin, modelMap: next.modelMap }, { layer: k })
        yield
      }
    }
    for (let k = 0; k < 32; k++) {
      draw('glow', [next.glowMap], { ...u, slice: k, modelMap: shape ? next.modelMap : built.modelMap }, { layer: k })
      if (k % 8 === 7) yield
    }
    if (shape) {
      [built, next] = [next, built]
      deckKey = undefined
    } else [built.glowMap, next.glowMap] = [next.glowMap, built.glowMap]
  }
  // Returns true when new clouds have just taken their place in the sky.
  function tend(p, u, now, stage) {
    // A seekable flight can lock the large cloud shapes to a fixed epoch.
    // The wind, small billows and shadows still use the actual time.
    if (p.cloudEpoch != null) u = { ...u, clock: p.cloudEpoch, lowDrift: u.lowWind.map((v) => v * p.cloudEpoch) }
    const shape = SHAPE.map((k) => p[k]).join(),
      lit = LIGHT.map((k) => p[k]).join()
    const older = Math.abs(u.clock - bornAt) > 0.6 * p.lowLife
    if (now && growing && shape !== shapeKey) growing = null
    if (!growing && (shape !== shapeKey || lit !== lightKey || older)) {
      const first = shapeKey === undefined
      growing = grow(p, u, shape !== shapeKey || older)
      if (shape !== shapeKey || older) bornAt = u.clock
      shapeKey = shape
      lightKey = lit
      now ||= first
    }
    if (!growing) return false
    stage?.('Cloud volume')
    let done
    do done = growing.next().done
    while (now && !done)
    if (done) growing = null
    return done
  }

  let frames = null,
    count = 0,
    pastTime = 0,
    pastView = null,
    turnOf = 0,
    pastSpot = [0, 0, 0],
    shadowSpot = [0, 0],
    shadowOrigin = [0, 0],
    moving = false
  function resize(w, h, lw, lh) {
    if (frames) free(frames.scene, ...frames.fresh, ...frames.low)
    frames = { w, h, lw, lh, scene: texture(w, h), fresh: pair(lw, lh), low: pair(w, h) }
    count = 0
  }
  // camera: height in metres, focal and level for a frame 540 lines high, pitch, roll and spin in radians.
  // options: size, scale of the cloud pass, steps along each ray, settle for a still picture.
  function render(p, t, camera, options = {}) {
    p = { ...skyDefaults, ...p }
    const { width: w = gl.drawingBufferWidth, height: h = gl.drawingBufferHeight, scale = 0.5, steps = 96, settle = 1 } = options
    const lw = Math.max(8, Math.round(w * scale)),
      lh = Math.max(8, Math.round(h * scale))
    if (!frames || frames.w !== w || frames.h !== h || frames.lw !== lw) resize(w, h, lw, lh)
    gl.bindVertexArray(vao)
    const wasBoost = boost
    boost = boostAt(p.sunElevation)
    if (boost > 1 && p.night && !nightAsked) prepareNight()
    const u = uniforms(p, t, { aspect: w / h, pitch: 0, roll: 0, spin: 0, level: 270, ...camera })
    u.separate = +!!options.separate
    const { texture: moisture, span = 0, revision = 0 } = options.moisture ?? {}
    const mapTime = p.cloudEpoch ?? t
    u.moistureMap = moisture ? { t: moisture } : dryMap
    u.moistureFrame = [moisture ? span : 0, t - mapTime]
    const base = shared
    shared = { ...base, ...u, ...built }
    const stage = options.stage
    prepare(p, u, stage)
    const key = JSON.stringify([p, u.separate, span, revision]),
      changed = key !== sceneKey || moisture !== lastMoisture,
      jump = Math.abs(t - pastTime) > 120 || t < pastTime - 0.5,
      fresh = changed || jump
    // A new setting keeps some history, so a slider can be dragged without grain.
    if (jump || settle > 1 || boost !== wasBoost) count = 0
    else if (fresh) count = Math.min(count, 5)
    sceneKey = key
    const cloudy = u.lowCover > 0
    const spot = [(camera.x ?? 0) / 1000, (camera.z ?? 0) / 1000, (camera.lift ?? camera.height) / 1000]
    const travel = Math.hypot(...spot.map((v, i) => v - pastSpot[i]))
    let renewed = false
    if (cloudy && !cumulus && tend(p, u, settle > 1, stage)) {
      Object.assign(shared, built)
      count = Math.min(count, 8)
      shadowAt = undefined
      renewed = true
    }
    // Bake only when the volume changes. The far shader adds the same wind
    // offset as patchesAt(), so it doesn't need a new map on every frame.
    if (u.separate && cloudy && p.deckSpan > 0) {
      // Moving the sun or adjusting exposure changes the lighting only.
      const densityKey = JSON.stringify([span, revision, p.deckSpan, p.cloudEpoch,
        p.lowStreets, p.lowCover, p.lowPatch, p.lowPatchSize, p.lowCell, p.lowSoft,
        p.lowThick, p.lowDense, p.lowFray, p.lowBillow, p.lowShift, p.lowWind,
        p.lowWindTo, p.lowReach, p.lowWisp, p.edgeAt, p.edgeBearing, p.edgeWave])
      if (densityKey !== deckKey || moisture !== lastMoisture) {
        deck ??= texture(2048, 2048, { mip: true, format: gl.RGBA8 })
        projection ??= texture(2048, 2048, { mip: true, format: gl.RG8 })
        deckTime = mapTime
        draw('deck', [deck, projection], {
          ...uniforms(p, mapTime, { ...camera, x: 0, z: 0 }), deckSpan: p.deckSpan,
          moistureFrame: [u.moistureFrame[0], 0],
        })
        mipmap(deck)
        mipmap(projection)
        deckKey = densityKey
      }
    } else deckKey = undefined
    lastMoisture = moisture
    // A fixed custom field can translate its sun map exactly like the deck.
    // Recentring on the eye every few frames resamples fine shadows against
    // a different grid. Snap to 10 km, 48 air texels and 512 sea texels.
    const fixed = cumulus && u.separate && p.cloudEpoch != null
    const centre = fixed ? u.lowWind.map((v, i) => 10 * Math.round((spot[i] - v * (t - mapTime)) / 10)) : spot.slice(0, 2)
    const moved = Math.hypot(centre[0] - shadowSpot[0], centre[1] - shadowSpot[1]) > 1
    if (cloudy && (changed || moved || shadowAt === undefined || (!fixed && (settle > 1 || Math.abs(t - shadowAt) > 0.4)))) {
      stage?.('Cloud volume')
      const field = fixed ? {
        ...uniforms(p, mapTime, { ...camera, x: centre[0] * 1000, z: centre[1] * 1000 }),
        moistureFrame: [u.moistureFrame[0], 0],
      } : {}
      draw('shadow', [shadowMap], field)
      mipmap(shadowMap)
      if (u.separate) {
        const size = fixed ? 2048 : 1024
        if (directMap?.w !== size) {
          free(directMap, filtered)
          directMap = texture(size, size, { format: gl.R8 })
          filtered = texture(size, size, { format: gl.R8, mip: true })
        }
        draw('transmission', [directMap], { ...field, surfaceCentre: centre, surfaceSpan })
        draw('penumbra', [filtered], { directMap, surfaceSpan })
        mipmap(filtered)
      }
      shadowAt = fixed ? mapTime : t
      shadowSpot = centre
    }
    if (cloudy) shared.shadowDrift = u.lowWind.map((v, i) => v * (t - shadowAt) - spot[i] + shadowSpot[i])
    if (cloudy) shadowOrigin = shared.shadowDrift.map((d, i) => d + spot[i])
    transmission = cloudy && u.separate ? filtered : null
    // The dome: all of it after a change, otherwise a sixteenth per frame.
    stage?.('Sky dome')
    const away = Math.hypot(spot[0] - pastSpot[0], spot[1] - pastSpot[1])
    const whole = fresh || renewed || settle > 1 || (u.separate && away > .15),
      parts = whole ? [0] : [turnOf++ % 16],
      split = whole ? 1 : 16
    const atSea = level === below ? { eye: SEA, ...seenFrom(below) } : {}
    const domeSet = { ...atSea, dome: 1, pixel: Math.PI / 512, aspect: [1, 1], pose: [0, 0, 0, 0] }
    for (const k of parts) {
      const cut = (x) => [(k * x.w) / split, 0, x.w / split, x.h]
      draw('march', domeLow, { ...domeSet, jitter: 0.5, steps: 56, frameSize: [512, 128], pixel: (2 * Math.PI) / 512 }, { scissor: cut(domeLow[0]) })
      draw('scene', [dome], { ...domeSet, lowMapped: domeLow[0], pixel: (2 * Math.PI) / 1024, disc: 0 }, { scissor: cut(dome) })
    }
    mipmap(dome)
    const layered = cloudy || u.sheetDepth > 0
    moving = layered && !u.separate
    const pixel = 540 / h / camera.focal
    if (!layered && u.separate) {
      // Explicitly clear transmittance when switching to a clear sky.
      buffer([frames.low[0]])
      gl.clearBufferfv(gl.COLOR, 0, [0, 0, 0, 1])
    }
    if (layered) stage?.('Cloud rays')
    if (layered)
      for (let k = 0; k < (u.separate ? 1 : settle); k++) {
        const [now, past] = frames.low
        const seq = (count * 0.61803399) % 1
        // A sequence that fills the pixel evenly (R2, Roberts 2018).
        // During inspection the next pointer event may be seconds away.
        // Take a centred sample now, without depending on idle frames.
        const nudge = u.separate ? [0, 0] : [((0.5 + count * 0.7548777) % 1) - 0.5, ((0.5 + count * 0.5698403) % 1) - 0.5]
        draw('march', frames.fresh, { jitter: seq, steps, pixel, frameSize: [lw, lh], nudge })
        const view = [...u.pose, ...u.aspect, 0, 0],
          still = t === pastTime && spot.every((v, i) => v === pastSpot[i]) && (k > 0 || String(view) === String(pastView))
        draw('resolve', [past], {
          fresh: frames.fresh[0],
          freshInfo: frames.fresh[1],
          past: now,
          blend: u.separate
            ? (!count || pastTime === t || travel > .12 ? 1 : .36 + travel * 5)
            : Math.max(1 / (0.5 * count + 1), still ? 1 / 48 : 0.09),
          drift: u.lowWind.map((v, i) => v * (t - pastTime) - spot[i] + pastSpot[i]),
          lift: spot[2] - pastSpot[2],
          keepAll: still && count > 12 ? 1 : 0,
          pastView: k ? view : (pastView ?? view),
          frameSize: [lw, lh],
          nudge,
        })
        frames.low.reverse()
        pastTime = t
        pastSpot = spot
        count++
      }
    pastTime = t
    pastSpot = spot
    pastView = [...u.pose, ...u.aspect, 0, 0]
    stage?.('Sky and stars')
    draw('light', [light], atSea, { scissor: [0, 0, 3, 1] })
    draw('light', [light], {}, { scissor: [3, 0, 9, 1] })
    draw('scene', [frames.scene], { lowMapped: frames.low[0], pixel })
    if (starCount && u.dark && p.stars > 0)
      draw('stars', [frames.scene], { clock: t % 1024, lowMapped: frames.low[0], pixel, lines: h, clouded: layered ? 1 : 0, nowView: [...u.pose, ...u.aspect, 0, 0] }, { points: starCount })
    shared = base
    return frames.scene
  }
  // The light of the clear sky as p describes it, seen from the sea: the mean of the sky, and all
  // that falls on level ground, the sun's too, as an even sky that gives as much. The exposure
  // follows it. If the sky holds other air than p, its tables are worked out aside.
  let gaugeKey, gauged, aside
  function gauge(p) {
    const key = AIR.map((k) => p[k]).join()
    if (key === gaugeKey) return gauged
    gl.bindVertexArray(vao)
    const u = { ...uniforms({ ...skyDefaults, ...p }, 0, { height: 1000 * SEA, aspect: 1, focal: 1, pitch: 0, roll: 0, spin: 0, level: 270 }), dome: 0 }
    aside ??= { pass: pair(256, 64), sun: texture(256, 64), multi: pair(48, 32), clear: pair(128, 160), ambient: texture(2, 1) }
    if (key === airKey) Object.assign(u, seenFrom(level))
    else {
      Object.assign(u, {
        passA: aside.pass[0], passB: aside.pass[1], multiA: aside.multi[0], multiB: aside.multi[1],
        sunTable: aside.sun, airMap: aside.clear[0], hazeMap: aside.clear[1],
      })
      draw('pass', aside.pass, u)
      draw('sunTable', [aside.sun], { ...u, toRGB })
      draw('multi', aside.multi, u)
      draw('clear', aside.clear, u)
    }
    draw('ambient', [aside.ambient], { ...u, albedo: 1 })
    const v = read(aside.ambient),
      light = (i) => (0.2126 * v[i] + 0.7152 * v[i + 1] + 0.0722 * v[i + 2]) / boost + NIGHT
    gaugeKey = key
    return (gauged = { sky: light(0), all: light(4) })
  }
  function read(tex, x = 0, y = 0, w = tex.w, h = tex.h, layer = 0) {
    buffer([tex], layer)
    const out = new Float32Array(4 * w * h)
    gl.readPixels(x, y, w, h, gl.RGBA, gl.FLOAT, out)
    gl.bindFramebuffer(gl.FRAMEBUFFER, null)
    return out
  }
  return {
    gl, render, read, gauge, prepareNight, dome, billows, get modelMap() { return built.modelMap }, get glowMap() { return built.glowMap }, get sdfMap() { return built.sdfMap }, get boost() { return boost }, tables, iceMap, shadowMap, weather, dryMap, texture, free, uniforms, light,
    get low() { return frames?.low[0] },
    get deck() { return deckKey && deck },
    get deckTime() { return deckKey && deckTime },
    get projection() { return deckKey && projection },
    get shadowOrigin() { return shadowOrigin },
    get transmission() { return transmission },
    surfaceSpan,
    // A still picture improves for a moment after a change.
    get settling() { return growing !== null || (nightAsked && !nightHere) || (moving && count < 24) },
  }
}
