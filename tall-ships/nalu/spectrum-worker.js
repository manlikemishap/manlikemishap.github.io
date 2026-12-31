import { spectrum, bandTiles } from './spectrum.js'
import { quadrature } from './bow.js'

self.onmessage = ({ data }) => {
  const modes = spectrum(data)
  const probes = data.capeDory || data.motorBoat ? quadrature(modes, bandTiles(data)) : null
  self.postMessage({ modes, probes }, probes ? [modes.buffer, probes.buffer] : [modes.buffer])
  self.close()
}
