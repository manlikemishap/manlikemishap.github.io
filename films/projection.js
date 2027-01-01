const films = Array.from(document.querySelectorAll('.films .film'), link => link.closest('li'));
const screenPanel = document.querySelector('#screen');
const video = document.querySelector('#movie');
const start = document.querySelector('#start');
const more = document.querySelector('#more');
const mix = typeof birdMixer==='function' ? birdMixer(video, document.querySelector('.bird-mix')) : ()=>{};
let program = films;
let current = 0;
let continuous = false;
const projection = video.parentElement;
const birdday = window.createBirddayPlayer?.(projection, advance);
function advance() {
  if (continuous && current + 1 < program.length) project(current + 1);
  else continuous = false;
}

function play() {
  start.hidden = true;
  video.controls = true;
  if (video.ended) video.currentTime = 0;
  video.play().catch(() => { /* Native controls remain available if autoplay is blocked. */ });
}

function project(index, { autoplay = true } = {}) {
  current = (index + program.length) % program.length;
  const film = program[current];
  const link = film.querySelector('.film');
  const title = film.querySelector('h3').textContent;
  const source = link.getAttribute('href');
  document.querySelector('#title').textContent = title;
  document.querySelector('#duration').textContent = film.querySelector('.time').textContent;
  for (const entry of films) entry.querySelector('.film').removeAttribute('aria-current');
  link.setAttribute('aria-current', 'true');
  more.replaceChildren();
  const extra = film.querySelector('.extra');
  if (extra) more.append(extra.cloneNode(true));

  video.pause();
  birdday?.hide();
  const isParty = film.hasAttribute('data-birdday') && !!birdday;
  video.hidden = isParty;
  start.hidden = isParty || autoplay;
  projection.style.aspectRatio = film.dataset.aspect || '';
  if (isParty) {
    mix();
    birdday.show(autoplay);
    const info = document.createElement('a');
    info.className = 'extra';
    info.href = '#birdday-credits';
    info.textContent = 'Field recordings and credits';
    info.onclick = () => { document.querySelector('#credits').open = true; };
    more.append(info);
    return;
  }
  video.setAttribute('aria-label', title);
  video.replaceChildren();
  video.poster = film.hasAttribute('data-birdday') ? 'birdday.svg' : source.replace('.mp4', '.jpg');
  video.src = source;
  mix(film.dataset.score);
  if (film.hasAttribute('data-captions')) {
    const track = document.createElement('track');
    track.kind = 'captions';
    track.srclang = 'en';
    track.label = 'English';
    track.src = source.replace('.mp4', '.vtt');
    video.append(track);
  }
  start.setAttribute('aria-label', 'Play ' + title);
  if (autoplay) play();
}

function showPlayer() {
  const rect = projection.getBoundingClientRect();
  if (rect.top < 0 || rect.bottom > innerHeight) screenPanel.scrollIntoView({block: 'start'});
}

function openFilm(event) {
  if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  event.preventDefault();
  continuous = false;
  program = films;
  const link = event.currentTarget;
  project(program.indexOf(link.closest('li')));
  showPlayer();
}

if (video.canPlayType('video/mp4')) {
  for (const button of document.querySelectorAll('.run')) {
    const section = button.closest('section');
    const items = section ? films.filter(film => section.contains(film)) : films;
    if (section) button.setAttribute('aria-label', 'Play series: ' + section.querySelector('h2').textContent);
    button.hidden = false;
    button.onclick = () => {
      program = items;
      continuous = true;
      project(0);
      showPlayer();
    };
  }
  for (const link of document.querySelectorAll('.film')) link.onclick = openFilm;
  document.querySelector('#prev').onclick = () => project(current - 1);
  document.querySelector('#next').onclick = () => project(current + 1);
  start.onclick = () => {
    play();
    video.focus({preventScroll: true});
  };
  video.onended = () => { if (!video.hidden) advance(); };
  video.onerror = () => {
    if (video.hidden) return;
    const direct = document.createElement('a');
    direct.href = video.src;
    direct.className = 'extra';
    direct.textContent = 'Open video directly';
    more.replaceChildren(direct);
  };

  // Keep existing bookmarks working after the title changes.
  const aliases = { 'birdday': 'the-birdday-party', 'birdday-party': 'the-birdday-party', 'after-you': 'cut-gems', 'annie-hall': 'bannie-hall' };
  const id = location.hash.slice(1);
  const target = document.getElementById(aliases[id] || id);
  const initial = films.findIndex(film => target?.contains(film));
  project(Math.max(0, initial), {autoplay: false});
  screenPanel.hidden = false;
  if (films.includes(target)) {
    // On phones, the browser jumps to the listing below the cued player.
    window.addEventListener('load', () => requestAnimationFrame(showPlayer), {once: true});
  }
}
