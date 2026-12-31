import { duration, rate } from './bow.js'
import contours from './hulls.json' with { type: 'json' }
import { skiffSlices } from './yamaha.js'

// Reduce each half of the thin-ship source distribution to its centre of
// pressure. Weight the change in immersed breadth along each slice, not
// the breadth itself. A square transom includes a step down to zero.
export function pressureSources({ from, to, sides, draft }, propeller = 0) {
  const widths = sides.map(row => row.map(([lo, hi]) => (hi - lo) / 2))
  const beam = Math.max(...widths[0])
  const dz = (to - from) / (widths[0].length - 1)
  const ends = [0, 0], weights = [0, 0]
  widths.forEach((row, j) => {
    const depth = (j + 0.5) * draft / widths.length
    const attenuation = Math.exp(-depth / (0.45 * beam))
    for (let i = 0; i <= row.length; i++) {
      const flux = (row[i - 1] ?? 0) - (row[i] ?? 0)
      const end = flux > 0 ? 0 : 1
      const weight = Math.abs(flux) * attenuation
      ends[end] += weight * Math.max(from, Math.min(to, from + (i - 0.5) * dz))
      weights[end] += weight
    }
  })
  const [bow, stern] = ends.map((sum, i) => sum / weights[i])
  const at = z => widths[0][Math.round((z - from) / dz)]
  return {
    waterline: [beam, to - from, draft, propeller],
    pressure: [bow, stern, at(bow), at(stern)],
  }
}

export const doryWake = pressureSources(contours[0][0])
export const skiffWake = pressureSources(skiffSlices(), -3.83)

// The broad wake stays fixed in the water. Sample the new crests in a
// finer window moving continuously with the hull, centred 3 m aft.
const size = 1024, fineSize = 512
export const wakeGrid = [0, 0, 128]
// A boat that holds its heading would leave that square. Take it along then,
// most of it astern, in steps of whole metres: eight texels, so older waves
// fall on the same samples again, also in the first mip levels.
export function broadWakeGrid([x, z, heading], { course }) {
  if (!Number.isFinite(course)) return wakeGrid
  return [Math.round(x - 45 * Math.sin(heading)), Math.round(z - 45 * Math.cos(heading)), wakeGrid[2]]
}
export function fineWakeGrid([x, z, heading]) {
  return [x - 3 * Math.sin(heading), z - 3 * Math.cos(heading), 24]
}

export function hullWaves(gl, map, target, layers, program, draw) {
  const packets = program('rollers', 'packets')
  const contact = program('contact')
  const crossing = program('crossing')
  const pose = target(1, 1, [map(1, 1)])
  const patchAt = n => target(n, n, [map(n, n), map(n, n, gl.RG16F)])
  const patch = patchAt(size), fine = patchAt(fineSize)
  // Pack the two squares side by side to stay within the WebGL 2 sampler
  // limit. Both carry geometry and fresh air, then clean faces and film.
  const result = layers(size + fineSize, size, 2, gl.RGBA16F, true)
  // Each fixed tick contributes two pairs of divergent waves, two
  // transverse waves, two sheets of air and the wash down the middle.
  const emissions = { strips: duration * rate * 9, count: 4 }
  function accumulate(patch, wakeGrid, x) {
    const grid = { wakeGrid, wakeStep: wakeGrid[2] / patch.w }
    gl.bindFramebuffer(gl.FRAMEBUFFER, patch.fb)
    gl.clearBufferfv(gl.COLOR, 0, [0, 0, 0, 0])
    gl.clearBufferfv(gl.COLOR, 1, [0, 0, 0, 0])
    gl.enable(gl.BLEND)
    gl.blendFunc(gl.ONE, gl.ONE)
    draw(packets, patch, grid, emissions)
    gl.disable(gl.BLEND)
    const dest = { fb: result.fb, x, w: patch.w, h: patch.h }
    draw(contact, dest, { ...grid, wavePatch: patch.tex, facePatch: patch.maps[1] })
  }
  return (broadGrid, fineGrid) => {
    accumulate(patch, broadGrid, 0)
    draw(crossing, pose, { wavePatch: patch.tex })
    accumulate(fine, fineGrid, size)
    gl.bindTexture(gl.TEXTURE_2D_ARRAY, result.tex)
    gl.generateMipmap(gl.TEXTURE_2D_ARRAY)
    return { wakeMap: result.tex, hullPose: pose.tex }
  }
}
