import { hullWaves, doryWake, skiffWake, wakeGrid, broadWakeGrid, fineWakeGrid } from './wake.js'
import { yamaha23, yamahaBadges, skiffSections } from './yamaha.js'
import { presets, boatAt } from './scenes.js'
import { bowHistory, quadrature } from './bow.js'
import { capeDory } from './dory.js'
import { uploadBoat } from './boat-mesh.js'
import { resources } from './resources.js'
import { linkSky, underSky } from './sky-link.js'
import { N, bandTiles, microTile, trainTile, epochOf, randomSequence, spectrum } from './spectrum.js'

const SPAN = 2 ** 20 // metres
const CLOSEST = 0.3 // metres
const full = `
out vec2 uv;
void main(){
  uv=vec2((gl_VertexID<<1)&2,gl_VertexID&2);
  gl_Position=vec4(uv*2.-1.,0.,1.);
}`
// The canvas belongs to this instance. No UI, clock or event listeners are installed.
export async function createOcean(canvas, { inspect = false, geometry = false, cumulus, waterEnvironment } = {}) {
  if (inspect && geometry) throw new TypeError('Choose either inspection or geometry output')
  const gl = canvas.getContext('webgl2', { alpha: false, antialias: false, preserveDrawingBuffer: false })
  if (!gl || !(gl.getExtension('EXT_color_buffer_float') || gl.getExtension('EXT_color_buffer_half_float')))
    throw Error(
      'This simulation needs WebGL 2 with floating-point render targets. Enable hardware acceleration and reload.',
    )
  const gpu = resources(gl)
  try {
    return await initialize(canvas, gl, gpu, inspect, geometry, cumulus, waterEnvironment)
  } catch (error) {
    gpu.dispose()
    throw error
  }
}

async function initialize(canvas, gl, gpu, inspect, geometry, cumulus, waterEnvironment) {
  const names = [
    'common',
    'evolve',
    'fft',
    'normal',
    'crest',
    'heave',
    'mesh',
    'sea',
    'skiff',
    'light',
    'ground',
    'water',
    'air',
    'lens',
    'bloom',
    'range',
    'coc',
    'wake',
    'froth',
    'emission',
    'spray',
    'drops',
    'packets',
    'rollers',
    'crossing',
    'contact',
    'sailing',
    'soundings',
    'hull',
    'paint',
  ]
  if (inspect) names.push('inspect')
  const src = Object.fromEntries(
    await Promise.all(
      names.map(async (n) => {
        const response = await fetch(new URL(n + '.glsl', import.meta.url))
        if (!response.ok) throw Error(n + '.glsl: ' + response.status)
        return [n, await response.text()]
      }),
    ),
  )
  if (inspect) {
    src.common = '#define WATER_GUIDE\n' + src.common
    src.water = src.inspect + '\n' + src.water
  }
  // The geometry of the visible water, written beside its colour (analysis/surface_render.js).
  if (geometry) src.common = '#define GEOMETRY\n' + src.common
  src.copyWater =
    'in vec2 uv; uniform sampler2D source; out vec4 frag; void main(){frag=texture(source,uv);}'
  src.far = full.replace('0.,1.);', '1.,1.);')
  src.common += '\n' + src.wake
  src.water = src.froth + src.water
  // Optional scene geometry replaces hull lighting on the open sea. Its
  // lookups can use the sampler slots otherwise occupied by the boat.
  if (waterEnvironment) src.water = '#define WATER_ENVIRONMENT\n' + waterEnvironment + '\n' + src.water
  src.packets = src.emission + src.packets
  src.spray = src.emission + src.spray
  src.sea = src.skiff + src.sea
  src.mesh = src.skiff + src.heave + src.mesh
  src.ground = src.heave + src.ground
  function program(frag, vert = '', flags = []) {
    const p = gpu.create('Program')
    for (const type of [gl.VERTEX_SHADER, gl.FRAGMENT_SHADER]) {
      const key = type === gl.VERTEX_SHADER ? vert : frag
      const own = type === gl.VERTEX_SHADER ? (vert === 'sea' ? '#define SEA_VERTEX\n' : '') : vert === 'light' ? '#define FRAME_LIGHT\n' : ''
      const code =
        '#version 300 es\nprecision highp float;\nprecision highp int;\nprecision highp sampler2D;\nprecision highp sampler2DArray;\nconst int N=' +
        N +
        ';\n' +
        flags.map((f) => '#define ' + f + '\n').join('') +
        (key ? own + src.common + src[key] : full)
      const s = gpu.create('Shader', type)
      gl.shaderSource(s, code)
      gl.compileShader(s)
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw Error(key + ' ' + gl.getShaderInfoLog(s))
      gl.attachShader(p, s)
      gpu.release(s)
    }
    gl.linkProgram(p)
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw Error(frag + ' ' + gl.getProgramInfoLog(p))
    const uniforms = []
    for (let i = 0; i < gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS); i++) {
      const { type, name } = gl.getActiveUniform(p, i)
      uniforms.push([type, name, gl.getUniformLocation(p, name)])
    }
    return { p, uniforms }
  }
  const [evolve, fft, normal, lens, crest, bloomPass] =
    ['evolve', 'fft', 'normal', 'lens', 'crest', 'bloom'].map((n) => program(n))
  // Where the flat attribute of a triangle comes from. Metal and Direct3D take the first
  // vertex; ask for that where we can, or the driver rewrites every strip.
  const leading = gl.getExtension('WEBGL_provoking_vertex')
  leading?.provokingVertexWEBGL(leading.FIRST_VERTEX_CONVENTION_WEBGL)
  const corner = program('mesh')
  // The blur decodes some forty samples per pixel. One program for each camera curve, built
  // when a scene first blurs, spares it from choosing the curve for every sample.
  const blurs = new Map()
  const blurFor = (r) => {
    if (![0, 1, 2, 3, 4].includes(r)) return lens
    if (!blurs.has(r)) blurs.set(r, program('lens', '', ['RESPONSE ' + r + '.']))
    return blurs.get(r)
  }
  const provoking = 'LEADING ' + (leading ? 0 : 2)
  const sea = program('sea', 'sea', [provoking])
  const water = program('water', 'light')
  const air = program('air', 'far')
  const skyLink = await linkSky(gl, gpu, cumulus)
  const range = program('range')
  const ground = program('ground')
  const coc = program('coc')
  const copyWater = program('copyWater')
  const lut = await fetch(new URL('display-hlg.png', import.meta.url))
  if (!lut.ok) throw Error('display-hlg.png: ' + lut.status)
  const image = await createImageBitmap(await lut.blob(), { colorSpaceConversion: 'none' })
  const displayLut = map(image.width, image.height, gl.RGBA8, true)
  gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, gl.RGBA, gl.UNSIGNED_BYTE, image)
  mipmap(displayLut)
  image.close()
  function map(w, h, format = gl.RGBA16F, mip = false, repeat = false, linear = true, values = null) {
    const tex = gpu.create('Texture'),
      t = gl.TEXTURE_2D
    gl.bindTexture(t, tex)
    const wrap = repeat ? gl.REPEAT : gl.CLAMP_TO_EDGE
    gl.texParameteri(t, gl.TEXTURE_WRAP_S, wrap)
    gl.texParameteri(t, gl.TEXTURE_WRAP_T, wrap)
    gl.texParameteri(t, gl.TEXTURE_MAG_FILTER, linear ? gl.LINEAR : gl.NEAREST)
    gl.texParameteri(
      t,
      gl.TEXTURE_MIN_FILTER,
      mip ? gl.LINEAR_MIPMAP_LINEAR : linear ? gl.LINEAR : gl.NEAREST,
    )
    gl.texStorage2D(t, mip ? 1 + Math.floor(Math.log2(Math.max(w, h))) : 1, format, w, h)
    if (values) gl.texSubImage2D(t, 0, 0, 0, w, h, gl.RED, gl.UNSIGNED_BYTE, values)
    return tex
  }
  function target(w, h, maps, depth = false) {
    const fb = gpu.create('Framebuffer')
    gl.bindFramebuffer(gl.FRAMEBUFFER, fb)
    gl.drawBuffers(
      maps.map((tex, i) => {
        const a = gl.COLOR_ATTACHMENT0 + i
        gl.framebufferTexture2D(gl.FRAMEBUFFER, a, gl.TEXTURE_2D, tex, 0)
        return a
      }),
    )
    if (!maps.length) gl.readBuffer(gl.NONE)
    let z
    if (depth instanceof WebGLTexture) {
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, depth, 0)
    } else if (depth === 'texture') {
      z = map(w, h, gl.DEPTH_COMPONENT24, false, false, false)
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, z, 0)
    } else if (depth) {
      z = gpu.create('Renderbuffer')
      gl.bindRenderbuffer(gl.RENDERBUFFER, z)
      gl.renderbufferStorage(gl.RENDERBUFFER, gl.DEPTH_COMPONENT24, w, h)
      gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, z)
    }
    if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE)
      throw Error('Unsupported framebuffer')
    return {
      fb,
      w,
      h,
      tex: maps[0],
      maps,
      depth: z,
      dispose() {
        maps.forEach((t) => gpu.release(t))
        gpu.release(fb)
        if (depth === 'texture') gpu.release(z)
        else if (z) gpu.release(z)
      },
    }
  }
  // One array texture, every layer drawn at once.
  function layers(w, h, n, format, mip = false) {
    const tex = gpu.create('Texture'), t = gl.TEXTURE_2D_ARRAY
    gl.bindTexture(t, tex)
    gl.texParameteri(t, gl.TEXTURE_MAG_FILTER, mip ? gl.LINEAR : gl.NEAREST)
    gl.texParameteri(t, gl.TEXTURE_MIN_FILTER, mip ? gl.LINEAR_MIPMAP_LINEAR : gl.NEAREST)
    gl.texParameteri(t, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
    gl.texParameteri(t, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
    gl.texStorage3D(t, mip ? 1 + Math.floor(Math.log2(Math.max(w, h))) : 1, format, w, h, n)
    const fb = gpu.create('Framebuffer')
    gl.bindFramebuffer(gl.FRAMEBUFFER, fb)
    const attached = Array.from({ length: n }, (_, i) => gl.COLOR_ATTACHMENT0 + i)
    attached.forEach((a, i) => gl.framebufferTextureLayer(gl.FRAMEBUFFER, a, tex, 0, i))
    gl.drawBuffers(attached)
    if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE)
      throw Error('Unsupported framebuffer')
    return { fb, w, h, tex, dispose() { gpu.release(tex); gpu.release(fb) } }
  }
  function mipmap(tex) {
    gl.bindTexture(gl.TEXTURE_2D, tex)
    gl.generateMipmap(gl.TEXTURE_2D)
  }
  let params = {},
    crestScale
  function draw(shader, dest, props = {}, mesh = false) {
    gl.bindFramebuffer(gl.FRAMEBUFFER, dest?.fb || null)
    gl.viewport(dest?.x ?? 0, 0, dest?.w || canvas.width, dest?.h || canvas.height)
    gl.useProgram(shader.p)
    let unit = 0
    for (const [type, name, loc] of shader.uniforms) {
      const v = props[name] ?? params[name]
      switch (type) {
        case gl.FLOAT:
          gl.uniform1f(loc, v)
          break
        case gl.FLOAT_VEC4:
          gl.uniform4fv(loc, v)
          break
        case gl.FLOAT_VEC3:
          gl.uniform3fv(loc, v)
          break
        case gl.FLOAT_VEC2:
          gl.uniform2fv(loc, v)
          break
        case gl.INT_VEC2:
          gl.uniform2iv(loc, v)
          break
        case gl.SAMPLER_2D_ARRAY:
          gl.activeTexture(gl.TEXTURE0 + unit)
          gl.bindTexture(gl.TEXTURE_2D_ARRAY, v)
          gl.uniform1i(loc, unit++)
          break
        case gl.SAMPLER_2D_SHADOW:
        case gl.SAMPLER_2D:
        case gl.UNSIGNED_INT_SAMPLER_2D:
          gl.activeTexture(gl.TEXTURE0 + unit)
          gl.bindTexture(gl.TEXTURE_2D, v)
          gl.uniform1i(loc, unit++)
          break
        default:
          gl.uniform1i(loc, v)
      }
    }
    if (mesh?.strips) {
      gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, mesh.count, mesh.strips)
    } else if (mesh) {
      gl.bindVertexArray(mesh.vao)
      gl.drawElements(mesh.mode ?? gl.TRIANGLES, mesh.count, mesh.type, mesh.offset)
      gl.bindVertexArray(null)
    } else gl.drawArrays(gl.TRIANGLES, 0, 3)
  }
  const rand = randomSequence(754)
  const noiseMap = map(
    256,
    256,
    gl.R8,
    false,
    true,
    true,
    Uint8Array.from({ length: 65536 }, () => rand() * 256),
  )
  const primary = { key: '', tex: map(N, 5 * N, gl.RGBA32F, false, false, false) }
  const swap = [0, 1].map(() => target(N, 5 * N, [map(N, 5 * N)]))
  const maps = [0, 1, 2, 3].map(() => map(N, N, gl.RGBA16F, true, true))
  const field = target(N, N, maps)
  const shortFFT = swap.map((t) => ({ ...t, h: 3 * N }))
  const standardFFT = swap.map((t) => ({ ...t, h: 4 * N }))
  const trainMap = map(N, N, gl.RGBA16F, true, true)
  const longMaps = [0, 1, 2, 3].map(() => map(N, N, gl.RGBA16F, true, true))
  const longField = target(N, N, longMaps)
  const emptyWake = layers(1, 1, 2, gl.RGBA8).tex
  // Water-only users never allocate hull meshes, shadow maps, soundings or wake buffers.
  let vessel
  function boatResources(motor) {
    vessel ??= {
      history: bowHistory(gl, map, target, program, draw),
      waves: hullWaves(gl, map, target, layers, program, draw),
      spray: program('drops', 'spray'),
      shadeMap: target(1024, 1024, [], 'texture'),
      mirror: target(896, 512, [map(896, 512, gl.RGBA8, true)], true),
      sailing: program('paint', 'sailing'),
    }
    if (motor) {
      if (!vessel.yamaha) {
        vessel.openSea = program('sea', 'sea', [provoking, 'OPEN_HULL'])
        vessel.yamaha = uploadBoat(gl, gpu, yamaha23())
        const sections = skiffSections()
        vessel.skiffShape = map(sections.length / 4, 1, gl.RGBA32F, false, false, false)
        gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, sections.length / 4, 1, gl.RGBA, gl.FLOAT, sections)
        const badges = yamahaBadges()
        vessel.decals = map(badges.width, badges.height, gl.RGBA8, true)
        gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, gl.RGBA, gl.UNSIGNED_BYTE, badges)
        mipmap(vessel.decals)
      }
    } else {
      vessel.dory ??= uploadBoat(gl, gpu, capeDory())
    }
    return vessel
  }
  let scene, temp, prior, grid, corners, triangles, radius, bloomDown, bloomUp
  function resize(w, h) {
    for (const t of [scene, temp, prior, radius, corners, triangles, ...(bloomDown ?? []), ...(bloomUp ?? [])]) t?.dispose()
    radius = null
    {
      const half = (k) => target(Math.max(2, w >> k), Math.max(2, h >> k), [map(Math.max(2, w >> k), Math.max(2, h >> k), gl.R16F)])
      bloomDown = [1, 2, 3, 4, 5, 6, 7].map(half)
      bloomUp = [1, 2, 3, 4, 5, 6].map(half)
    }
    scene = target(w, h, inspect || geometry ? [map(w, h), map(w, h)] : [map(w, h)], 'texture')
    temp = prior = null
    const cols = Math.max(1, Math.min(600, Math.round(w * 0.43))),
      rows = Math.min(900, Math.round(h * 1.5))
    grid = [cols, rows]
    corners = layers(cols + 1, rows + 1, 2, gl.RGBA32F)
    // Shares its depth with the scene, where the boat is drawn against it.
    triangles = target(w, h, [map(w, h, gl.R32UI, false, false, false)], scene.depth)
  }
  // The water under a free camera, read back a frame or two late so that nothing waits for it.
  const sounding = target(1, 1, [map(1, 1, gl.RGBA32F, false, false, false)])
  const sounded = new Float32Array(4),
    packed = gpu.create('Buffer')
  let under = null,
    ticket = null
  gl.bindBuffer(gl.PIXEL_PACK_BUFFER, packed)
  gl.bufferData(gl.PIXEL_PACK_BUFFER, 16, gl.STREAM_READ)
  gl.bindBuffer(gl.PIXEL_PACK_BUFFER, null)
  function sound() {
    if (ticket && gl.clientWaitSync(ticket, 0, 0) !== gl.TIMEOUT_EXPIRED) {
      gl.deleteSync(ticket)
      ticket = null
      gl.bindBuffer(gl.PIXEL_PACK_BUFFER, packed)
      gl.getBufferSubData(gl.PIXEL_PACK_BUFFER, 0, sounded)
      gl.bindBuffer(gl.PIXEL_PACK_BUFFER, null)
      under = sounded[0]
    }
    if (ticket) return
    draw(ground, sounding)
    if (under === null) {
      gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.FLOAT, sounded)
      under = sounded[0]
      return
    }
    gl.bindBuffer(gl.PIXEL_PACK_BUFFER, packed)
    gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.FLOAT, 0)
    gl.bindBuffer(gl.PIXEL_PACK_BUFFER, null)
    ticket = gl.fenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE, 0)
    gl.flush()
  }
  const rad = Math.PI / 180
  // Swell heading rotates the sampling frame, so dragging it can reuse the FFT seeds.
  function spectrumKey(p) {
    return [
      p.swell,
      p.waves,
      p.ripples,
      p.direction,
      p.spread,
      p.crossing,
      p.rippleSpread,
      p.tail,
      p.tailTilt,
      p.tailCut,
      p.tailBands,
      p.wavelength,
      p.tiles,
      p.peak,
      p.rippleLength,
      p.waveWidth,
      p.swellSpread,
      p.swellWidth,
      p.trainSlope,
      p.trainSpread,
      p.trainWidth,
      p.trainLength,
      p.returnPower,
      p.capillaryStrength,
    ].join()
  }
  // Precompute one sea at a time. A superseded preparation settles immediately.
  // render() still works synchronously if the worker cannot run.
  let job, prepared
  function prepareSea(p) {
    const next = waterState(p)
    const key = spectrumKey(next)
    const ship = p.capeDory || p.motorBoat
    if (job?.key === key && job.ship === ship) return job.promise
    job?.cancel()
    if (typeof Worker === 'undefined' || (prepared?.key === key && (!ship || prepared.probes))) return
    let task
    try {
      task = new Worker(new URL('spectrum-worker.js', import.meta.url), { type: 'module' })
    } catch {
      return
    }
    let finish
    const promise = new Promise((resolve) => { finish = resolve })
    function cancel() {
      if (job?.promise !== promise) return
      task.terminate()
      job = null
      finish()
    }
    job = { key, promise, cancel, ship }
    task.onmessage = ({ data }) => {
      if (job?.promise === promise) prepared = { key, ...data }
      cancel()
    }
    task.onerror = task.onmessageerror = cancel
    try {
      // A host-owned WebGL texture cannot cross a worker boundary. The
      // wave spectrum only needs water parameters, never the cloud guide.
      const { cloudMoisture, ...water } = next
      task.postMessage(water)
    } catch {
      cancel()
    }
    return promise
  }
  function waterState(p) {
    if (p.swellOnly)
      p = { ...p, waves: 0, ripples: 0, tail: 0, capillaryStrength: 0, drift: 0, swellDrift: 0, trainSlope: 0 }
    p = { ...p, ...underSky(p) }
    // Close over the water the eye makes out ripples of a few centimetres, which from further
    // away are only roughness. Simulate them, and take their share out of the roughness.
    // The guide measures its waves exactly as set, so not there.
    const near = !inspect && p.camera.height < 14
    if (near && (p.tail > 0 || p.ripples > 0) && !p.capillaryStrength && p.baseRoughness2 > 0)
      p = { ...p, capillaryStrength: Math.sqrt(0.8 * p.baseRoughness2), baseRoughness2: 0.2 * p.baseRoughness2 }
    return p
  }
  function resolve(t, id, p) {
    const camera = p.camera
    const voyage = (time) => boatAt(time, p)
    const yacht = p.capeDory || p.motorBoat ? voyage(t) : [0, 0, 0, 0]
    const pos = p.followBoat ? camera.pos.map((x, i) => x + yacht[i]) : camera.pos
    // A shader cannot tell centimetres apart a thousand kilometres out. Count positions from the
    // nearest corner of a very large grid. The host's own geometry and clouds keep their frame.
    const origin = pos.map((x) => (waterEnvironment || p.separateClouds ? 0 : SPAN * Math.round(x / SPAN)))
    // Boats stay near the first corner, far out of sight of all others.
    const boatEnabled = (p.capeDory || p.motorBoat) && !origin.some(Boolean)
    const params = {
      grazingSlope: 0,
      mirrorBoat: 0,
      hullMirror: noiseMap,
      yachtDepth: noiseMap,
      bowState: noiseMap,
      hullPose: noiseMap,
      skiffShape: noiseMap,
      wakeMap: emptyWake,
      wakeGrid: boatEnabled ? broadWakeGrid(yacht, p) : wakeGrid,
      fineGrid: boatEnabled ? fineWakeGrid(yacht) : wakeGrid,
      ...(p.motorBoat ? skiffWake : doryWake),
      yacht, boatEnabled, voyageAt: voyage,
      decals: noiseMap,
      displayLut,
      ...p,
      // Some fits put all short waves in the continuous tail. If the tail
      // is switched off, use its reference slope for the ripple control.
      baseRoughness2: p.tail > 0 ? p.baseRoughness2 :
        0.00002 + (p.baseRoughness2 - 0.00002) * (p.ripples / (presets[id].ripples || presets[id].tail || 1)) ** 2,
      dusk: Math.max(0, Math.min(1, p.dusk)),
      clock: t % 32768, // for foam and spray, in steps a shader can still tell apart
      tiles: bandTiles(p),
      swellAngle: p.swellHeading * rad,
      grid,
      level: 270,
      roll: 0,
      spin: camera.yaw,
      pitch: camera.pitch,
      height: camera.height,
      origin,
      boat: pos.map((x, i) => x - origin[i]),
      loosen: 0.42,
      paintStop: boatEnabled ? 2 ** 1.1 : 1,
      sunX: p.sunX * rad,
      sunH: p.sim.sunElevation * rad,
      sceneDepth: scene.depth,
      size: [scene.w, scene.h],
      noiseMap,
      dispMap0: maps[0],
      dispMap1: maps[1],
      slopeMap0: maps[2],
      slopeMap1: maps[3],
      dispLong: longMaps[0],
      slopeLong: longMaps[1],
      dispMicro: longMaps[2],
      slopeMicro: longMaps[3],
      microTile,
      trainMap,
      trainTile,
      trainAngle: (p.trainHeading ?? 0) * rad,
      hasTrain: !!p.trainSlope,
    }
    // Keep the 50 mm reference blur at its calibrated distance. Defocus
    // controls pupil diameter, zoom changes the projected size on film.
    params.focusInv = params.focus > 0 ? 1 / params.focus : 0
    params.pupil = (39.312 * p.aperture * params.focal) / presets[id].focal
    return params
  }
  function loadSeed(slot, p) {
    const key = spectrumKey(p)
    const ship = p.capeDory || p.motorBoat
    if (slot.key === key) {
      if (ship) slot.probes ??= quadrature(slot.modes, bandTiles(p))
      return
    }
    const data = prepared?.key === key ? prepared.modes : spectrum(p)
    const rms = (first) => {
      let energy = 0
      for (let k = first; k < first + 4 * N * N; k += 4) energy += data[k] ** 2 + data[k + 1] ** 2
      return Math.max(0.00001, Math.sqrt(0.5 * energy))
    }
    slot.crest = [rms(0), rms(4 * N * N), rms(8 * N * N)]
    slot.modes = data
    slot.probes = prepared?.key === key ? prepared.probes : null
    // Adding the yacht to an existing sea also needs wave samples for the hull.
    if (ship) slot.probes ??= quadrature(data, bandTiles(p))
    gl.bindTexture(gl.TEXTURE_2D, slot.tex)
    gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, N, data.length / (4 * N), gl.RGBA, gl.FLOAT, data)
    slot.key = key
  }
  function frame(t, id, p, dest, blur, stage, environment) {
    stage?.('Preparation')
    params = resolve(t, id, p)
    loadSeed(primary, p)
    const { epoch, within } = epochOf(t + params.waveEpoch)
    Object.assign(params, { seed: primary.tex, epoch, seedTime: within })
    crestScale = primary.crest
    Object.assign(params, skyLink.render(id, p, presets[id], t, params, scene.w, scene.h, stage))
    const surface = p.capillaryStrength ? standardFFT : shortFFT
    const transform = p.trainSlope ? (p.capillaryStrength ? swap : standardFFT) : surface
    stage?.('Wave evolution')
    draw(evolve, transform[0])
    stage?.('Inverse FFT')
    let index = 0
    for (let vertical = 0; vertical <= 1; vertical++)
      for (let stride = 2; stride <= N; stride *= 2) {
        draw(fft, transform[1 - index], { stride, vertical, inputMap: swap[index].tex })
        index = 1 - index
      }
    stage?.('Wave maps')
    if (p.trainSlope) {
      // The independent cross sea packs elevation, compression and two
      // analytic slopes in the last block of the inverse transform.
      gl.bindTexture(gl.TEXTURE_2D, trainMap)
      gl.copyTexSubImage2D(gl.TEXTURE_2D, 0, 0, 0, 0, transform[index].h - N, N, N)
      mipmap(trainMap)
    }
    if (
      (p.waves > 0 && p.crestFocus > 0) ||
      ((p.ripples > 0 || p.tail > 0) && p.rippleFocus > 0) ||
      (p.swell > 0 && p.swellSharp > 0)
    ) {
      draw(crest, surface[1 - index], { inputMap: swap[index].tex, crestScale })
      index = 1 - index
    }
    draw(normal, field, { inputMap: swap[index].tex, longOnly: 0 })
    draw(normal, longField, { inputMap: swap[index].tex, longOnly: 1 })
    if (p.capillaryStrength) longMaps.forEach(mipmap)
    else {
      mipmap(longMaps[0])
      mipmap(longMaps[1])
    }
    maps.forEach(mipmap)
    const view = scene
    let hull
    if (params.boatEnabled) {
      const { history, waves, mirror } = boatResources(p.motorBoat)
      hull = p.motorBoat ? vessel.yamaha : vessel.dory
      if (p.motorBoat) {
        params.decals = vessel.decals
        params.skiffShape = vessel.skiffShape
      }
      params.hullMirror = mirror.tex
      stage?.('Hull motion')
      Object.assign(params, history(t, primary, params.voyageAt, params.waveEpoch))
      stage?.('Hull waves')
      Object.assign(params, waves(params.wakeGrid, params.fineGrid))
    }
    // Waves reach no higher than this, so from further up it does not matter where they stand.
    const low = !inspect && params.height < 14
    if (low) {
      stage?.('Surface height')
      sound()
    }
    else under = null
    params.clearance = Math.max(CLOSEST, params.height - (low ? under : 0))
    params.skim = low ? Math.min(1, Math.max(0, (9 - params.clearance) / 4)) : 0
    params.lowest = 3 * Math.hypot(...primary.crest)
    // Never under water, nor so close that the near plane cuts into it, whatever the caller asked for.
    if (low) params.height = Math.max(params.height, under + CLOSEST)
    if (hull) {
      const { sailing, shadeMap, mirror } = vessel
      gl.enable(gl.DEPTH_TEST)
      stage?.('Boat shadows')
      gl.bindFramebuffer(gl.FRAMEBUFFER, shadeMap.fb)
      gl.clear(gl.DEPTH_BUFFER_BIT)
      draw(sailing, shadeMap, { mirrorBoat: 2 }, hull)
      params.yachtDepth = shadeMap.depth
      stage?.('Boat reflections')
      gl.bindFramebuffer(gl.FRAMEBUFFER, mirror.fb)
      gl.clearColor(0, 0, 0, 0)
      gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT)
      gl.enable(gl.DEPTH_TEST)
      draw(sailing, mirror, { mirrorBoat: 1 }, hull)
      gl.disable(gl.DEPTH_TEST)
      mipmap(mirror.tex)
    }
    if (inspect) {
      // The fixed study view lies entirely below the horizon.
      gl.bindFramebuffer(gl.FRAMEBUFFER, view.fb)
      gl.clear(gl.COLOR_BUFFER_BIT)
    }
    stage?.('Water surface')
    draw(corner, corners)
    gl.bindFramebuffer(gl.FRAMEBUFFER, triangles.fb)
    gl.clearBufferuiv(gl.COLOR, 0, [0, 0, 0, 0])
    gl.clear(gl.DEPTH_BUFFER_BIT)
    gl.enable(gl.DEPTH_TEST)
    const surfaceShader = p.motorBoat && !params.debugView ? vessel.openSea : sea
    draw(surfaceShader, triangles, { corners: corners.tex }, { strips: grid[1], count: 2 * (grid[0] + 1) })
    if (!inspect) {
      // Only where no wave hides the sky.
      stage?.('Sky background')
      gl.depthMask(false)
      gl.depthFunc(gl.LEQUAL)
      draw(air, view)
      gl.depthFunc(gl.LESS)
      gl.depthMask(true)
      stage?.('Water surface')
    }
    gl.disable(gl.DEPTH_TEST)
    // Only one of these layers is used in the water shader at a time.
    // Reuse the texture unit to stay within WebGL 2's 16-sampler limit.
    draw(water, view, {
      ...environment,
      triangles: triangles.tex, corners: corners.tex,
      waterLayer: params.transmission ?? params.simLow ?? params.simLight,
    })
    if (inspect && !p.throughLens) {
      // Display the water shader's own RGB, before the photographic lens pass.
      draw(copyWater, null, { source: scene.tex })
      return
    }
    const debug = params.debugView > 0
    if (debug) draw(copyWater, dest, { source: scene.tex })
    else if (hull) {
      stage?.('Boat geometry')
      gl.enable(gl.DEPTH_TEST)
      gl.enable(gl.BLEND)
      gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ZERO, gl.ONE_MINUS_SRC_ALPHA)
      draw(vessel.sailing, scene, {}, hull)
      gl.disable(gl.BLEND)
      if (p.foam > 0 && p.breaking > 0) {
        stage?.('Spray')
        gl.depthMask(false)
        gl.enable(gl.BLEND)
        gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ZERO, gl.ONE)
        draw(vessel.spray, scene, {}, { strips: 6500, count: 4 })
        gl.disable(gl.BLEND)
        gl.depthMask(true)
      }
      gl.disable(gl.DEPTH_TEST)
    }
    // Glints and the sun itself, spread through the lens.
    params.bloom = 0
    params.bloomMap = noiseMap
    if (p.glow > 0 && !debug) {
      stage?.('Bloom')
      bloomDown.forEach((to, k) => draw(bloomPass, to, { source: k ? bloomDown[k - 1].tex : scene.tex, wider: noiseMap, step_: k ? 1 : 0 }))
      for (let k = bloomUp.length - 1; k >= 0; k--)
        draw(bloomPass, bloomUp[k], { source: bloomDown[k].tex, wider: (bloomUp[k + 1] ?? bloomDown[k + 1]).tex, step_: 2 })
      params.bloom = 0.07 * p.glow
      params.bloomMap = bloomUp[0].tex
    }
    params.useFocus = p.aperture > 0
    stage?.('Lens and output')
    if (params.useFocus) {
      radius ??= target(scene.w, scene.h, [map(scene.w, scene.h, gl.R16F)])
      draw(coc, radius)
    }
    params.radiusMap = radius?.tex ?? scene.depth
    // At zero softness and aperture there is nothing to convolve.
    const sharp = !params.useFocus && p.lensBlur === 0
    const pass = sharp ? lens : blurFor(p.response)
    if (!debug && !sharp) {
      temp ??= target(scene.w, scene.h, [map(scene.w, scene.h)])
      draw(pass, temp, { source: scene.tex, prior: scene.tex, horizontal: 1, blur: 0 })
    }
    if (!debug) draw(pass, dest, {
      source: sharp ? scene.tex : temp.tex,
      prior: blur > 0 ? prior.tex : scene.tex,
      horizontal: 0,
      blur,
    })
    return {
      focus: params.focus,
      level: params.level,
      focal: params.focal,
      roll: params.roll,
      spin: params.spin,
      pitch: params.pitch,
      pos: params.boat.map((x, i) => x + params.origin[i]),
      yacht: p.capeDory || p.motorBoat ? params.yacht : null,
      height: params.height,
      water: low ? under : 0,
      north: p.north,
      settling: skyLink.settling,
      ...(p.separateClouds && {
        clouds: params.simLow, shadow: params.simShadow, shadowOrigin: params.shadowOrigin,
        transmission: params.transmission, surfaceSpan: params.surfaceSpan,
        air: params.simScene, deck: params.simDeck, projection: params.simProjection, deckTime: params.deckTime,
        ice: params.simIce,
        response: [params.simR, params.simG, params.simB],
      }),
    }
  }
  function render(t, p, { width = canvas.width, height = canvas.height, stage, target: output = null, environment } = {}) {
    if (gpu.disposed) throw Error('Ocean disposed')
    if (!Number.isFinite(t)) throw new TypeError('Expected time in seconds')
    if (!Number.isInteger(width) || !Number.isInteger(height) || width < 1 || height < 1)
      throw new RangeError('Expected positive integer drawing dimensions')
    const id = p.name
    if (!Object.hasOwn(presets, id)) throw new TypeError('Expected a scene from createScene()')
    if (waterEnvironment && (p.capeDory || p.motorBoat))
      throw new TypeError('The custom water environment requires an open sea without a boat')
    const w = width, h = height
    p = waterState(p)
    if (p.debugView > 0) p = { ...p, blur: 0, aperture: 0 }
    if (output && (!output.fb || !gl.isFramebuffer(output.fb))) throw TypeError('Expected a framebuffer on this context')
    if (!output) {
      if (canvas.width !== w) canvas.width = w
      if (canvas.height !== h) canvas.height = h
    }
    if (!scene || scene.w !== w || scene.h !== h) resize(w, h)
    const dt = (p.blur ?? 0) / (p.capeDory || p.motorBoat ? 120 : 96)
    if (dt > 0) {
      prior ??= target(w, h, [map(w, h)])
      frame(t - dt, id, p, prior, 0, stage, environment)
    }
    return frame(t + dt, id, p, output && { fb: output.fb, w, h }, dt > 0 ? 0.5 : 0, stage, environment)
  }
  const meter = target(1, 1, [map(1, 1, gl.RGBA8)])
  function focusAt(x, y) {
    if (!scene) return 0
    draw(range, meter, { pickUV: [x, 1 - y], sceneDepth: scene.depth })
    const bytes = new Uint8Array(4)
    gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, bytes)
    gl.bindFramebuffer(gl.FRAMEBUFFER, null)
    const d = bytes[0] * 65536 + bytes[1] * 256 + bytes[2]
    const metres = (0.1 * 16777215) / d
    return metres >= 300 ? 0 : Math.max(0.1, Math.round(100 * metres) / 100)
  }
  function readSection(y, row, colorRow) {
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, scene.fb)
    gl.readBuffer(gl.COLOR_ATTACHMENT1)
    gl.readPixels(0, scene.h - 1 - y, scene.w, 1, gl.RGBA, gl.FLOAT, row)
    gl.readBuffer(gl.COLOR_ATTACHMENT0)
    if (colorRow) gl.readPixels(0, scene.h - 1 - y, scene.w, 1, gl.RGBA, gl.FLOAT, colorRow)
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, null)
  }
  // Bottom row first, half floats: height, slope x, slope z, water.
  function readSurface(out) {
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, scene.fb)
    gl.readBuffer(gl.COLOR_ATTACHMENT1)
    gl.readPixels(0, 0, scene.w, scene.h, gl.RGBA, gl.HALF_FLOAT, out)
    gl.readBuffer(gl.COLOR_ATTACHMENT0)
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, null)
  }
  function dispose() {
    if (gpu.disposed) return
    job?.cancel()
    if (ticket) gl.deleteSync(ticket)
    gl.useProgram(null)
    gpu.dispose()
  }
  async function prepare(p) {
    if (gpu.disposed) throw Error('Ocean disposed')
    const sea = prepareSea(p)
    if (p.motorBoat || p.capeDory) boatResources(p.motorBoat)
    await sea
  }
  return { gl, render, prepare, focusAt, dispose, ...(inspect && { readSection }), ...(geometry && { readSurface }) }
}
