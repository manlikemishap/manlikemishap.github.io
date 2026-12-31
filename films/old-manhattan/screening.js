const video = document.querySelector("video");
const start = document.querySelector("#start");
const all = document.querySelector("#all");
const direct = document.querySelector("#direct");
const scenes = [...document.querySelectorAll(".scene")];
const transport = document.querySelector(".transport");
let current;
let continuous = false;

function play() {
  start.hidden = true;
  video.controls = true;
  video.play().catch(() => {
    // A browser may require another tap between scenes. Keep native controls.
  });
}

function select(index, autoplay = true) {
  current = (index + scenes.length) % scenes.length;
  const scene = scenes[current];
  const title = scene.querySelector("b").textContent;
  document.querySelector("#title").textContent = title;
  document.querySelector("#length").textContent = scene.querySelector("small").textContent;
  for (const link of scenes) link.removeAttribute("aria-current");
  scene.setAttribute("aria-current", "true");
  direct.hidden = true;
  direct.href = scene.href;
  start.setAttribute("aria-label", "Play " + title);
  start.hidden = autoplay;
  video.controls = autoplay;
  video.poster = scene.querySelector("img").src;
  video.src = scene.href;
  if (autoplay) {
    play();
    history.replaceState(null, "", "#" + scene.dataset.scene);
    const rect = video.getBoundingClientRect();
    if (rect.top < 0 || rect.bottom > innerHeight) {
      document.querySelector("#player").scrollIntoView();
    }
  }
}

function cueFromLink() {
  continuous = false;
  const index = scenes.findIndex(scene => "#" + scene.dataset.scene === location.hash);
  select(index < 0 ? 1 : index, false);
}

if (video.canPlayType("video/mp4")) {
  transport.hidden = all.hidden = false;
  start.onclick = () => {
    play();
    video.focus({preventScroll: true});
  };
  scenes.forEach((scene, index) => {
    scene.onclick = event => {
      if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      continuous = false;
      select(index);
    };
  });
  transport.firstElementChild.onclick = () => select(current - 1);
  transport.lastElementChild.onclick = () => select(current + 1);
  all.onclick = () => {
    continuous = true;
    select(0);
  };
  video.onended = () => {
    if (continuous && current + 1 < scenes.length) select(current + 1);
    else continuous = false;
  };
  video.onerror = () => {
    direct.hidden = false;
    start.hidden = true;
  };
  window.addEventListener("hashchange", cueFromLink);
  cueFromLink();
}
