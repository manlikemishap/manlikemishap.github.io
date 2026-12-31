// The sky after sunset: how bright it is, and how an eye adapts to the dark.
// Luminance of a clear moonless sky, the air's own glow and faint stars together, kcd/m2.
export const NIGHT = 1.9e-7
// Radiance falls by ten million from day to night, more than half floats hold.
// The sky is computed this much brighter once the sun is down, and undone at the camera.
export const boostAt = (elevation) => (elevation > -1 ? 1 : 2 ** Math.round(Math.min(20, 1.4 * (-1 - elevation))))
const smooth = (a, b, x) => {
  x = Math.max(0, Math.min(1, (x - a) / (b - a)))
  return x * x * (3 - 2 * x)
}
// The least light each camera response still shows as a dark grey, for the night sky.
export const DIM = [0.0021, 0.002, 0.012, 0.0025, 0.0042]
// How far the lens opens, from the light at the scene's own hour to the light now. By day it
// makes up for most of a change. Further down it falls behind, so that dusk looks like dusk,
// until at night the picture is as dark as a moonless sky is to an adapted eye. `rods` says
// how far colour has left that eye (from a few cd/m2 down to a hundredth). `borrowed` is the
// gain that matches another scene's sky to this scene.
export function adapt(start, now, s, borrowed = 1) {
  const down = Math.log10(start / now),
    all = Math.log10(start / NIGHT),
    lost = Math.log10((start * borrowed * 2 ** s.exposure) / DIM[s.response])
  let dim = (1 - s.follow) * down
  if (down > 0 && s.follow > 0) {
    dim += (Math.max(0, lost - (1 - s.follow) * all) * down * down) / (all * all)
    if (s.follow > 0.25) dim = Math.min(dim, lost)
  }
  return { gain: 10 ** (down - dim), rods: smooth(-3.9, -6.3, Math.log10(now)) }
}
