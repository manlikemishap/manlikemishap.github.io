// Independent traveling spectra. Angles are measured from +z toward +x.
export const N = 256
export const trainTile = 353
export const microTile = 1.173
export const microPeak = 0.036
export const angularFrequency = (k) => Math.sqrt(9.81 * k + 0.000074 * k * k * k)
// The clock is split into epochs, so that the shaders only ever see a short time. Each wave
// turns by the same part of a circle in one epoch, kept in whole parts of 2^24.
export const EPOCH = 64, TURN = 2 ** 24
export const turnPerEpoch = (omega) => Math.round(((Math.fround(omega) * EPOCH) / (2 * Math.PI)) % 1 * TURN) % TURN
export function epochOf(seconds) {
  const n = Math.floor(seconds / EPOCH)
  return { epoch: ((n % TURN) + TURN) % TURN, within: seconds - n * EPOCH }
}
export function randomSequence(seed) {
  return () => ((seed = (Math.imul(1664525, seed) + 1013904223) >>> 0) + 0.5) / 4294967296
}

// Keep 8 to 20 central wavelengths per tile. This gives long swells
// several directional bins and short swells at least 12 samples per cycle.
export function bandTiles(p) {
  const swell = Math.max(8 * p.wavelength, Math.min(p.tiles[2], 20 * p.wavelength))
  // Few long ripples fit in the usual tile, and the eye finds their repeats at once.
  const ripple = p.ripples > 0 ? Math.max(p.tiles[1], 14 * p.rippleLength) : p.tiles[1]
  return [p.tiles[0], ripple, swell]
}

const tau = 2 * Math.PI
// Angular density per Fourier bin. On a sparse ring, the entire lobe
// can fit inside one bin. Do not let a narrow peak grow without bound.
function lobe(d, sd, r) {
  d = Math.abs(d)
  if (d > Math.PI) d = tau - d
  if (sd === 0) return r * Math.max(0, 1 - d * r)
  return Math.min(r, 1 / (Math.sqrt(tau) * sd)) * Math.exp(-0.5 * (d / sd) ** 2)
}

const lengths0 = (p) => bandTiles(p)[0]
export function spectrum(p) {
  const rand = randomSequence(9601)
  const count = p.trainSlope ? 5 : p.capillaryStrength ? 4 : 3
  const data = new Float32Array(N * N * count * 4)
  const lengths = [...bandTiles(p), microTile, trainTile]
  const strengths = [p.waves, p.ripples, p.swell, p.capillaryStrength, p.trainSlope]
  const peaks = [p.peak, p.rippleLength, p.wavelength, microPeak, p.trainLength]
  const widths = [p.waveWidth ?? 0.68, 0.78, p.swellWidth ?? 0.34, 0.55, p.trainWidth]
  const direction = (p.direction * Math.PI) / 180
  const crossing = p.crossing ?? 0
  const swellSpread = p.swellSpread ?? 0.21
  // At 180° and above the ripples keep equal energy in every bearing.
  const rippleSpread = p.rippleSpread ?? Math.PI
  // Short-wave tail. Wind seas keep a nearly constant slope variance per
  // octave from the dominant waves down to centimetres, rather than two
  // separate lumps with a gap between them. p.tail is the RMS slope per
  // e-fold of wavelength at 0.3 m, p.tailTilt the power of wavelength it
  // follows, and p.tailCut the wavelength where it ends. The wind-wave
  // tile carries the part it resolves and the ripple tile the rest, so
  // the two join without a gap or an overlap. p.tailBands masks the two parts.
  const tail = p.tail ?? 0
  const handover = lengths0(p) / 64
  const tailPower = (wavelength, c) => {
    if (!tail || c > 1) return 0
    const long = 1 / (1 + (wavelength / (0.6 * p.peak)) ** 4)
    const short = 1 / (1 + ((p.tailCut ?? 0.03) / wavelength) ** 4)
    const x = Math.min(1, Math.max(0, 0.5 + Math.log(wavelength / handover) / Math.log(1.7)))
    const share = x * x * (3 - 2 * x)
    return tail * tail * (wavelength / 0.3) ** (p.tailTilt ?? 0) * long * short * (c ? 1 - share : share)
  }
  for (let c = 0; c < count; c++) {
    const L = lengths[c]
    const start = 4 * N * N * c
    let power = 0
    const extra = tail && c < 2 && (p.tailBands ?? 3) & (1 << c) ? new Float32Array(2 * N * N) : null
    for (let j = 0; j < N; j++)
      for (let i = 0; i < N; i++) {
        // Keep each band's phases identical when another band is disabled.
        const phase = tau * rand()
        const g = Math.sqrt(-2 * Math.log(rand()))
        const x = i >= N / 2 ? i - N : i
        const z = j >= N / 2 ? j - N : j
        const r = Math.sqrt(x * x + z * z)
        if ((!strengths[c] && !extra) || !r || r > 115) continue
        const wavelength = L / r
        const k = tau / wavelength
        const logRatio = Math.log(wavelength / peaks[c])
        // By default both ripple spectra have equal expected energy in every bearing.
        let density = 1 / tau
        if (c === 2 || c === 4) {
          const width = c === 2 ? swellSpread : p.trainSpread
          // Align the grid to the requested heading when sampling it. At
          // zero spread all modes lie exactly on the positive local z axis.
          if (!width && (x !== 0 || z <= 0)) continue
          density = lobe(Math.atan2(x, z), width, r)
        } else if (c === 0) {
          const theta = Math.atan2(x, z) - 0.274 - direction
          const d = Math.atan2(Math.sin(theta), Math.cos(theta))
          const lobes = 0.5 * (lobe(d - crossing, p.spread, r) + lobe(d + crossing, p.spread, r))
          // Long wind waves carry the heading. Shorter, steeper waves
          // approach an isotropic distribution as they merge into ripples.
          const scatter = Math.min(0.93, p.spread * (0.24 + 0.62 * Math.max(0, -logRatio)))
          density = lobes * (1 - scatter) + scatter / tau
          if (extra) {
            // The tail follows the wind and spreads as the waves shorten.
            const loose = Math.min(0.93, p.spread * (0.24 + 0.62 * Math.max(0, -logRatio)))
            const h = (g * Math.sqrt((lobes * (1 - loose) + loose / tau) * tailPower(wavelength, 0))) / (k * r)
            extra[2 * (i + N * j)] = h * Math.cos(phase)
            extra[2 * (i + N * j) + 1] = h * Math.sin(phase)
          }
        } else if (c === 1 && extra) {
          const theta = Math.atan2(x, z) + 0.49 - 0.274 - direction
          const d = Math.atan2(Math.sin(theta), Math.cos(theta))
          const lobes = 0.5 * (lobe(d - crossing, p.spread, r) + lobe(d + crossing, p.spread, r))
          const loose = Math.min(0.93, p.spread * (0.24 + 0.62 * Math.max(0, Math.log(p.peak / wavelength))))
          const h = (g * Math.sqrt((lobes * (1 - loose) + loose / tau) * tailPower(wavelength, 1))) / (k * r)
          extra[2 * (i + N * j)] = h * Math.cos(phase)
          extra[2 * (i + N * j) + 1] = h * Math.sin(phase)
        } else if (c === 1 && rippleSpread < 3.1) {
          // Short gravity waves follow the wind too. Their grid is turned
          // 0.49 rad from the wind-wave grid in the shaders.
          const theta = Math.atan2(x, z) + 0.49 - 0.274 - direction
          const d = Math.atan2(Math.sin(theta), Math.cos(theta))
          const scatter = Math.min(0.93, rippleSpread * (0.24 + 0.62 * Math.max(0, -logRatio)))
          density = lobe(d, rippleSpread, r) * (1 - scatter) + scatter / tau
        }
        // d(log k) dθ = 1/r². Set the actual discrete RMS slope below,
        // so reducing directional spread never changes the band strength.
        let amplitude = Math.sqrt(density) * Math.exp(-0.25 * (logRatio / widths[c]) ** 2)
        if (c === 4 && p.returnPower && p.trainSpread > 0) {
          // The 32-100 m part of the crossing sea has a weaker, nearly
          // opposing lobe relative to the primary swell. Add powers before
          // taking the square root so the entire system keeps its RMS slope.
          const angle = Math.atan2(x, z) - 1.4
          const energy = lobe(angle, 0.32, r) * Math.exp(-0.5 * (Math.log(wavelength / 57) / 0.51) ** 2)
          amplitude = Math.sqrt(
            amplitude * amplitude + p.returnPower * Math.min(1, p.trainSpread / 0.3) ** 2 * energy,
          )
        }
        const h = strengths[c] ? (g * amplitude) / (k * r) : 0
        const n = start + 4 * (i + N * j)
        data[n] = h * Math.cos(phase)
        data[n + 1] = h * Math.sin(phase)
        data[n + 2] = angularFrequency(k)
        data[n + 3] = turnPerEpoch(data[n + 2])
        power += 0.5 * k * k * h * h
      }
    if (power > 0) {
      const scale = strengths[c] / Math.sqrt(power)
      for (let n = start; n < start + 4 * N * N; n += 4) {
        data[n] *= scale
        data[n + 1] *= scale
      }
    }
    if (extra)
      for (let m = 0; m < N * N; m++) {
        // Lump and tail are independent parts of one sea: their powers add.
        const n = start + 4 * m
        const own = data[n] * data[n] + data[n + 1] * data[n + 1]
        const more = extra[2 * m] * extra[2 * m] + extra[2 * m + 1] * extra[2 * m + 1]
        if (!more) continue
        if (own > 0) {
          const f = Math.sqrt(1 + more / own)
          data[n] *= f
          data[n + 1] *= f
        } else {
          data[n] = extra[2 * m]
          data[n + 1] = extra[2 * m + 1]
        }
      }
  }
  return data
}
