// Everything the sky is made of. Heights and lengths are in km, winds in m/s,
// angles in degrees from the clip's first heading, clockwise.
export const skyDefaults = {
  air: true, ice: true, sheet: false, low: false,
  sunElevation: 40, sunAzimuth: -45,
  haze: 0.08, hazeColour: 1.1, hazeHeight: 1.2, hazeForward: 0.76, hazeWhite: 0.97, ozone: 1, seaAlbedo: 0.06,
  iceHeight: 9, iceDepth: 0.25, iceVeil: 0.03, iceCover: 0.6, icePatch: 0.5, iceHeading: 0, iceContrast: 1.3,
  iceForward: 0.9, iceHalo: 0, iceTile: 64, iceFine: 1, iceTrail: 9, iceBend: 0.8, iceShift: [0, 0], iceWind: 9, iceWindTo: 180,
  trails: [], contrails: 1, shafts: 1,
  sheetHeight: 3, sheetDepth: 12, sheetVary: 0.4, sheetSize: 6, sheetBreak: 0, sheetShift: [0, 0], sheetWind: 6, sheetWindTo: 180,
  lowBase: 0.9, lowThick: 0.6, lowCover: 0.4, lowPatch: 0.5, lowPatchSize: 12, lowCell: 1.4, lowSoft: 0.25, lowDense: 25,
  lowTower: 0.6, lowFray: 0.5, lowBillow: 1.6, lowWisp: 0.15, lowLife: 25, lowShift: [0, 0], lowWind: 6, lowWindTo: 180,
  lowReach: 999, edgeAt: 999, edgeBearing: 0, edgeWave: 2,
  night: true, stars: 1, milky: 1.6, place: 'fulaga', day: 283, // stars of October; `hour` and `north` follow from the sun until they are set
  glare: 0.00002, glareWidth: 0.02,
  exposure: -4, warmth: 0, tint: 0, blueHue: 0, colour: 1, falloff: 0.066, response: 4, soften: 0, follow: 1,
}
