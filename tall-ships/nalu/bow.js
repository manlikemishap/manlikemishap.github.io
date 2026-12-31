// A sparse quadrature of the same spectrum as the ocean FFT. Retain
// energetic modes at hull scale and reject the shortest capillary waves.
// Each probe evaluates the past sea at its own position and time. This
// also reconstructs the wake before frame zero and after a seek.
import { N, epochOf } from './spectrum.js'
export const rate = 36, duration = 12
// Include the filter history for the oldest impact.
const count = 1536, samples = (duration + 2) * rate

// Anchor samples to simulation ticks. A moving difference of positions
// across a throttle change would give a different speed to a wave that
// already left the boat. Keep fractional time for the eye and wave ages.
export function sampleCourse(values, t, course) {
  const tick = Math.floor(t * rate) + 1
  for (let i = 0; i < values.length / 4; i++)
    values.set(course((tick - i) / rate), 4 * i)
  return { tick, phase: tick - t * rate }
}

export function quadrature(seed, tiles) {
  const entries = []
  for (const c of [0, 2]) {
    const step = (2 * Math.PI) / tiles[c]
    for (let j = 0; j < N; j++)
      for (let i = 0; i < N; i++) {
        const n = 4 * (i + N * (j + c * N))
        const omega = seed[n + 2]
        if (!omega) continue
        const x = (i >= N / 2 ? i - N : i) * step,
          z = (j >= N / 2 ? j - N : j) * step
        const k = Math.hypot(x, z)
        const weight = Math.hypot(seed[n], seed[n + 1]) * Math.exp(-0.5 * (0.19 * k) ** 2)
        if (weight < 0.000005) continue
        // Each probe samples the same local frame as the mesh.
        // Offset phases to account for FFT texel centres.
        const phase = Math.atan2(seed[n + 1], seed[n]) - ((x + z) * tiles[c]) / (2 * N)
        entries.push([x, z, omega, phase, weight, c === 2 ? 1 : 0, seed[n + 3]])
      }
  }
  entries.sort((a, b) => b[4] - a[4])
  const data = new Float32Array(8 * count)
  for (let i = 0; i < Math.min(count, entries.length); i++) {
    const [x, z, omega, phase, weight, swell, turn] = entries[i]
    data.set([x, z, omega, phase], 4 * i)
    data[4 * (i + count)] = weight
    data[4 * (i + count) + 1] = swell
    data[4 * (i + count) + 2] = turn
  }
  return data
}
export function bowHistory(gl, map, target, program, draw) {
  const path = map(samples, 1, gl.RGBA32F, false, false, false)
  const modes = map(count, 2, gl.RGBA32F, false, false, false)
  const groups = 32
  const partial = target(samples, 8 * groups, [map(samples, 8 * groups, gl.R32F, false, false, false)])
  const water = target(samples, 8, [map(samples, 8)])
  const response = target(samples, 4, [map(samples, 4)])
  const soundings = program('soundings'),
    reduce = program('soundings', '', ['REDUCE']),
    hull = program('hull')
  const values = new Float32Array(samples * 4)
  let lastSeed
  function upload(tex, w, h, v) {
    gl.bindTexture(gl.TEXTURE_2D, tex)
    gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, w, h, gl.RGBA, gl.FLOAT, v)
  }
  return (t, sea, course, waveEpoch) => {
    if (sea.modes !== lastSeed) {
      upload(modes, count, 2, sea.probes)
      lastSeed = sea.modes
    }
    const { tick, phase } = sampleCourse(values, t, course)
    upload(path, samples, 1, values)
    const { epoch, within } = epochOf(tick / rate + waveEpoch)
    draw(soundings, partial, { voyage: path, historyEpoch: epoch, historyTime: within, historyRate: rate, frequencies: modes, groupSize: count / groups })
    draw(reduce, water, { partial: partial.tex })
    draw(hull, response, { soundings: water.tex, voyage: path, historyRate: rate })
    return { bowState: response.tex, voyage: path, historyPhase: phase, historyRate: rate }
  }
}
