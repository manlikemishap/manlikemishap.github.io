// Public ES module. Importing it does not touch the DOM or start a render loop.
export { createOcean } from './ocean.js'
export {
  createScene, sceneNames, skyNames, setWeather, boatAt, setBoatSpeed,
  boatAt as speedboatAt, setBoatSpeed as setMotorSpeed,
} from './scenes.js'
export { places, setSky, hourOf, northOf, sunAt, starFrame, compass, clockOf, dateOf } from './sky-place.js'
export { spectrum, bandTiles, angularFrequency, N, microTile, trainTile } from './spectrum.js'
