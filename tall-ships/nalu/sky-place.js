// Where and when the sky is seen: the sun and the stars for a place, a date and a clock.
// The astronomy follows the star compass of Polowat (github.com/kylemcdonald/polowat-star-compass).
const rad = Math.PI / 180
export const places = {
  basilaki: { name: 'Basilaki', where: 'Milne Bay, Papua New Guinea', latitude: -10.622, longitude: 151.015, zone: 10 },
  fulaga: { name: 'Fulaga', where: 'Lau, Fiji', latitude: -19.133, longitude: -178.567, zone: 12 },
  taumako: { name: 'Taumako', where: 'Duff Islands, Solomon Islands', latitude: -9.876, longitude: 167.18, zone: 11 },
  polowat: { name: 'Polowat', where: 'Chuuk, Micronesia', latitude: 7.355, longitude: 149.183, zone: 10 },
  auckland: { name: 'Auckland', where: 'Waitematā Harbour, New Zealand', latitude: -36.84, longitude: 174.77, zone: 12, timeZone: 'Pacific/Auckland' },
  sydney: { name: 'Sydney', where: 'Sydney Harbour, Australia', latitude: -33.85, longitude: 151.23, zone: 10, timeZone: 'Australia/Sydney' },
  cowes: { name: 'Southampton/Cowes', where: 'The Solent, England', latitude: 50.77, longitude: -1.3, zone: 0, timeZone: 'Europe/London' },
  stockholm: { name: 'Stockholm', where: 'Stockholm Archipelago, Sweden', latitude: 59.33, longitude: 18.13, zone: 1, timeZone: 'Europe/Stockholm' },
  sanFrancisco: { name: 'San Francisco', where: 'San Francisco Bay, California, USA', latitude: 37.81, longitude: -122.42, zone: -8, timeZone: 'America/Los_Angeles' },
  laRochelle: { name: 'La Rochelle', where: 'Charente-Maritime, France', latitude: 46.15, longitude: -1.16, zone: 1, timeZone: 'Europe/Paris' },
  kiel: { name: 'Kiel', where: 'Kiel Fjord, Germany', latitude: 54.33, longitude: 10.15, zone: 1, timeZone: 'Europe/Berlin' },
  annapolis: { name: 'Annapolis', where: 'Chesapeake Bay, Maryland, USA', latitude: 38.97, longitude: -76.48, zone: -5, timeZone: 'America/New_York' },
  palma: { name: 'Palma de Mallorca', where: 'Balearic Islands, Spain', latitude: 39.56, longitude: 2.64, zone: 1, timeZone: 'Europe/Madrid' },
  buenosAires: { name: 'Buenos Aires', where: 'Río de la Plata, Argentina', latitude: -34.6, longitude: -58.36, zone: -3, timeZone: 'America/Argentina/Buenos_Aires' },
}
const YEAR = new Date().getFullYear()
const wrap = (a) => ((((a + 180) % 360) + 360) % 360) - 180
// Find the UTC offset for the local clock reading. Cache by hour because
// the sky also asks for the same instant on every frame.
const offsets = new Map()
const clocks = new Map()
function zoneAt(p, hour) {
  const { timeZone, zone } = places[p.place]
  if (!timeZone) return zone
  const local = Date.UTC(YEAR, 0, Math.round(p.day), Math.floor(hour))
  const key = timeZone + local
  if (!offsets.has(key)) {
    if (!clocks.has(timeZone))
      clocks.set(timeZone, new Intl.DateTimeFormat('en-US', { timeZone, hour: 'numeric', hourCycle: 'h23' }))
    const clock = clocks.get(timeZone)
    let offset = zone
    for (let i = 0; i < 2; i++) {
      const actual = +clock.format(local - offset * 36e5)
      offset += (actual - Math.floor(hour) + 36) % 24 - 12
    }
    offsets.set(key, offset)
  }
  return offsets.get(key)
}
// Days since the start of 2000 (J2000.0) at this place's clock. Day 1 is the first of January.
const daysAt = (p, hour) => (Date.UTC(YEAR, 0, 1) + (Math.round(p.day) - 1) * 864e5 + (hour - zoneAt(p, hour)) * 36e5) / 864e5 + 2440587.5 - 2451545
export const dateOf = (day) => new Date(Date.UTC(YEAR, 0, Math.round(day))).toLocaleDateString('en-US', { month: 'short', day: 'numeric', timeZone: 'UTC' })
export const clockOf = (hour) => {
  const m = Math.round(hour * 60) % 1440
  return Math.floor(m / 60) + ':' + String(m % 60).padStart(2, '0')
}
// Local mean sidereal time, degrees.
const sidereal = (d, longitude) => 280.46061837 + 360.98564736629 * d + 0.000387933 * (d / 36525) ** 2 + longitude
// The sun's right ascension and declination, good to about 0.01 degrees.
function sunOn(d) {
  const g = (357.528 + 0.9856003 * d) * rad,
    long = (280.46 + 0.9856474 * d + 1.915 * Math.sin(g) + 0.02 * Math.sin(2 * g)) * rad,
    tilt = (23.439 - 4e-7 * d) * rad
  return [Math.atan2(Math.cos(tilt) * Math.sin(long), Math.cos(long)) / rad, Math.asin(Math.sin(tilt) * Math.sin(long)) / rad]
}
// Height and bearing (from north through east) of the sun, degrees.
export function sunAt(p, hour) {
  const d = daysAt(p, hour),
    [ra, dec] = sunOn(d),
    h = (sidereal(d, places[p.place].longitude) - ra) * rad,
    phi = places[p.place].latitude * rad,
    sd = Math.sin(dec * rad),
    cd = Math.cos(dec * rad)
  return {
    height: Math.asin(Math.sin(phi) * sd + Math.cos(phi) * cd * Math.cos(h)) / rad,
    bearing: Math.atan2(-cd * Math.sin(h), Math.cos(phi) * sd - Math.sin(phi) * cd * Math.cos(h)) / rad,
  }
}
// The clock at local solar noon.
export function noonOf(p) {
  const d = daysAt(p, 12),
    h = wrap(sidereal(d, places[p.place].longitude) - sunOn(d)[0])
  return 12 - h / 15.041
}
// When the sun stands at this height, before or after noon. The nearest it comes, where it never does.
function hourFor(p, height, morning) {
  const noon = noonOf(p)
  let up = 0, down = 12 // hours from noon
  for (let k = 0; k < 24; k++) {
    const mid = (up + down) / 2
    if (sunAt(p, noon + (morning ? -mid : mid)).height > height) up = mid
    else down = mid
  }
  return (noon + (morning ? -up : up) + 24) % 24
}
// A scene knows the sun it was filmed under, not where or when. Until someone sets the clock,
// it is the afternoon hour when the sun stands that high, and north lies where the sun says.
export const hourOf = (s) => s.hour ?? hourFor(s, s.sunElevation, false)
export const northOf = (s) => s.north ?? wrap(s.sunAzimuth - sunAt(s, hourOf(s)).bearing)
// Change the place, the date, the clock or the sun, and move everything else in the sky with it.
export function setSky(s, key, value) {
  if (key === 'place' && !Object.hasOwn(places, value)) throw new RangeError('Unknown location: ' + value)
  if (!['place', 'day', 'hour', 'sunElevation', 'sunAzimuth'].includes(key)) throw new RangeError('Unknown sky setting: ' + key)
  if (key !== 'place' && !Number.isFinite(value)) throw new TypeError('Expected a finite ' + key)
  const north = northOf(s),
    hour = hourOf(s)
  if (key === 'sunAzimuth') {
    // Turns the whole sky, stars and all.
    s.hour = hour
    s.north = wrap(north + value - s.sunAzimuth)
    s.sunAzimuth = value
    return
  }
  if (key === 'sunElevation') s.hour = hourFor(s, value, wrap(15 * (hour - noonOf(s))) < 0)
  else {
    s.hour = hour
    s[key] = value
  }
  s.north = north
  const sun = sunAt(s, s.hour)
  s.sunElevation = sun.height
  s.sunAzimuth = wrap(north + sun.bearing)
}
// J2000 equatorial to galactic coordinates, by rows.
const GALACTIC = [
  [-0.0548755604, -0.8734370902, -0.4838350155],
  [0.4941094279, -0.44482963, 0.7469822445],
  [-0.867666149, -0.1980763734, 0.4559837762],
]
const times = (a, b) => a.map((r) => [0, 1, 2].map((c) => r[0] * b[0][c] + r[1] * b[1][c] + r[2] * b[2][c]))
const flip = (m) => [0, 1, 2].map((c) => m.map((r) => r[c]))
const about = (axis, a) => {
  const c = Math.cos(a), s = Math.sin(a)
  return axis === 2 ? [[c, s, 0], [-s, c, 0], [0, 0, 1]] : [[c, 0, -s], [0, 1, 0], [s, 0, c]]
}
// Star catalogues give places for the year 2000. The Earth's axis has moved since (IAU 1976).
function precession(d) {
  const t = d / 36525, k = rad / 3600
  return times(about(2, -(2306.2181 * t + 1.09468 * t * t) * k), times(about(1, (2004.3109 * t - 0.42665 * t * t) * k), about(2, -(2306.2181 * t + 0.30188 * t * t) * k)))
}
// Rows: the sky's x, y (up) and z axes in the catalogue's equatorial coordinates.
// Bearings in the sky run from +z toward +x.
export function starFrame(s) {
  const d = daysAt(s, hourOf(s)),
    a = sidereal(d, places[s.place].longitude) * rad,
    phi = places[s.place].latitude * rad,
    n = northOf(s) * rad
  const cs = Math.cos(a), ss = Math.sin(a), cp = Math.cos(phi), sp = Math.sin(phi), cn = Math.cos(n), sn = Math.sin(n)
  const east = [-ss, cs, 0],
    up = [cp * cs, cp * ss, sp],
    north = [-sp * cs, -sp * ss, cp]
  return times([east.map((v, i) => v * cn + north[i] * sn), up, north.map((v, i) => v * cn - east[i] * sn)], precession(d))
}
export function heavens(s) {
  const rows = starFrame(s),
    columns = (m) => flip(m).flat()
  return { fromEquator: columns(rows), toGalaxy: columns(times(GALACTIC, flip(rows))) }
}
const WINDS = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW']
export const compass = (degrees) => {
  const a = ((Math.round(degrees) % 360) + 360) % 360
  return a + '° ' + WINDS[Math.round(a / 45) % 8]
}
