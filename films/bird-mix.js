// Times are on the film clock. Each part enters at a different notch.
// [seconds, recorded take, relative strength]. Leave room for the canary.
const lecture = [
  [[4.67,0],[8.34,4],[17.25,1,.62],[26.05,0,.62],[37.72,3],
   [43.04,2,.7],[49.83,4],[61.43,5],[70.97,0,.75],[79.28,2,.7],
   [88.1,1,.8],[95.77,0,.6],[106.96,2],[113.41,1,.53],[120.28,0,.6],
   [125.86,3],[132.78,0,.66],[138.04,2],[144.69,1,.72],[149.33,4],
   [156.02,0,.6],[164.05,1,.86],[170.5,2,.64],[178.33,5],[185.16,1],
   [193.02,2],[200.51,4],[206.76,0],[213.3,2,.64],[217.65,5,1.13],
   [224.27,1,.63],[227.74,3],[234.76,0,.73],[237.59,4],[241.55,2],
   [245.34,0,.7],[249.92,1],[252.63,2],[257.58,4],[262.1,5],[267.64,2],
   [274.06,4,1.4],[282.68,5,1.55],[289.47,0,1.4],[296.61,3,1.45],
   [303.08,1,1.45],[308.42,5,1.55]],
  [[2.96,5],[5.89,2],[7.37,1],[10.97,5],[13.47,3],[18.35,4],[22.39,6],
   [27.03,5],[32.12,2],[34.35,5],[38.88,1],[42.52,5],[46.65,4],
   [50.84,2],[54.39,5],[57.52,3],[62.39,4],[66.91,1],[70.39,5],
   [74.12,6],[77.04,5],[81.69,4],[85.11,1],[89.63,3],[92.59,5],
   [99.56,2],[101.32,5],[105.27,4],[109.91,1],[116.22,5],[122.79,2],
   [126.6,5],[130.18,1],[134.77,2],[139.76,5],[142.76,3],[148.81,4],
   [151.91,5],[158.77,1],[161.45,3],[166.46,5],[173.84,2],[177.11,5],
   [179.48,4],[182.84,5],[186.06,3],[190.92,1],[195.43,6],[198.28,5],
   [201.56,4],[203.24,5],[207.41,3],[210.62,1],[214.02,5],[219.89,2],
   [223.53,5],[228.88,4],[231.44,5],[235.67,1],[238.21,3],[240.45,5],
   [243.31,1],[247.51,2],[250.44,4],[253.48,5],[258.84,6],[265.79,2],
   [270.34,3],[275.95,0],[280.38,6],[285.16,1],[291.12,0],[299.16,6],
   [305.09,0],[309.63,4]],
  [[3.46,1],[6.44,2],[11.36,0],[19.42,1],[28.17,3],[35.88,0],[40.41,1],
   [48.16,3],[52.3,0],[60.97,1],[65.08,3],[70.86,2],[76.04,0],[84.18,1],
   [90.16,3],[97.72,0],[103.1,2],[112.05,3],[118.83,0],[125.49,2],
   [131.51,3],[136.63,1],[144.09,0],[149.85,2],[155.12,1],[162.87,3],
   [168.48,0],[176.31,1],[183.69,2],[188.53,3],[192.61,0],[197.05,2],
   [205.02,1],[209.08,0],[216.44,3],[222.47,1],[228.63,2],[235.09,0],
   [239.93,1],[245.15,3],[251.37,0],[256.66,2],[263.51,1],[269.04,3],
   [277.12,2],[283.44,1],[289.18,2],[295.09,3],[301.48,1],[306.89,0]],
  [[1.82,2],[8.2,1],[15.1,0],[22.87,3],[31.62,2],[38.23,0],[45.59,2],
   [50.44,3],[56.81,1],[63.16,2],[71.48,3],[79.73,0],[87.98,1],[94.16,2],
   [99.19,3],[106.52,1],[114.85,0],[121.77,2],[127.03,3],[133.45,0],
   [140.59,2],[146.01,1],[153.39,2],[159.74,0],[166.17,3],[172.03,1],
   [178.92,0],[185.57,2],[191.38,1],[200.16,3],[207.86,0],[214.77,2],
   [220.45,3],[226.91,1],[231.18,0],[237.02,2],[242.04,0],[248.38,3],
   [254.4,1],[260.72,0],[267.14,3],[274.39,2],[279.91,1],[287.76,0],
   [294.58,1],[300.41,2],[307.94,3]],
  [[2.4,4],[4.07,3],[7.14,2],[12.74,0],[16.85,3],[21.18,1],[25.16,4],
   [29.12,2],[33.18,3],[37.71,0],[42.28,1],[46.97,4],[51.74,2],[55.13,0],
   [59.45,3],[63.7,1],[68.54,4],[73.88,0],[78.76,3],[83.07,1],[87.77,4],
   [91.53,2],[95.91,3],[100.18,1],[105.82,0],[109.78,4],[113.92,2],
   [118.56,3],[122.34,0],[126.05,1],[130.66,4],[134.13,2],[139.11,0],
   [143.73,3],[149.24,2],[153.87,4],[158.17,1],[163.09,0],[167.44,3],
   [171.14,1],[175.28,4],[179.46,2],[183.39,3],[188.81,0],[193.57,1],
   [197.98,4],[201.7,3],[206.19,1],[211.09,4],[216.58,2],[221.73,0],
   [226.35,3],[229.26,1],[234.45,4],[239.15,2],[243.59,0],[247.49,3],
   [252.27,1],[257.17,4],[262.29,0],[267.1,2],[272.75,3],[277.72,0],
   [281.46,2],[286.97,4],[290.62,1],[296.94,3],[302.11,2],[307.31,0]]
];

function birdMixer(movie, strip) {
  const Audio = window.AudioContext || window.webkitAudioContext;
  if (!Audio || typeof birdCalls==='undefined') return () => {};
  const names = ['Common loon','Purple martin','Pelican chick','Laughing gull','Tern colony'];
  const range = strip.querySelector('input'), text = strip.querySelector('output');
  const lower = strip.querySelector('button:first-of-type'), raise = strip.querySelector('button:last-of-type');
  let context, buffer, master, loading, timer, score, playing = false;
  let level = Number(range.value), next = 0;
  const active = new Set();

  function silence(item) {
    const now = context.currentTime;
    item.gain.gain.setTargetAtTime(0, now, .009);
    item.source.stop(now+.045);
    active.delete(item);
  }
  function stop() {
    clearInterval(timer);
    for (const item of active) silence(item);
  }
  function volume() {
    if (master) master.gain.setTargetAtTime(movie.muted ? 0 : movie.volume, context.currentTime, .01);
  }
  function call(part, take, strength, delay) {
    const [start, duration] = birdCalls.clips[part][take];
    const source = context.createBufferSource(), gain = context.createGain();
    const item = {source, gain, part};
    source.buffer = buffer;
    source.playbackRate.value = movie.playbackRate;
    gain.gain.value = [.36,.28,.24,.26,.29][part] * strength;
    source.connect(gain).connect(master);
    source.onended = () => active.delete(item);
    active.add(item);
    source.start(context.currentTime + Math.max(0, delay) / movie.playbackRate, start, duration);
  }
  // The film is the clock. Queue only the next fraction of a second so
  // a seek, stall or level change never leaves an independent loop running.
  function queue() {
    const now = movie.currentTime;
    while (next < score.length && score[next][0] < now + .24*movie.playbackRate) {
      const [at, part, take, strength] = score[next++];
      if (part < level && at >= now-.1) call(part, take, strength, at-now);
    }
  }
  function follow() {
    if (!buffer || !score || !playing || movie.paused || movie.seeking || movie.playbackRate<=0) return;
    stop();
    next = 0;
    queue();
    timer = setInterval(queue, 75);
  }
  function unlock() {
    if (!score || !level) return;
    if (!context) {
      try { context = new Audio(); } catch { strip.hidden=true; return; }
      master = context.createGain();
      master.connect(context.destination);
      volume();
    }
    if (context.state !== 'running') context.resume().catch(()=>{});
    if (!loading) {
      const bytes = Uint8Array.from(atob(birdCalls.mp3), ch=>ch.charCodeAt(0));
      loading = context.decodeAudioData(bytes.buffer).then(data=>{
        buffer = data;
        follow();
      }).catch(()=>{strip.hidden=true;});
    }
  }
  function answer(part) {
    if (!playing || movie.paused || movie.seeking || !score || level<=part || !buffer) return;
    const soon = score.some(([at,p])=>p===part && at>=movie.currentTime && at<movie.currentTime+1.3);
    if (!soon) call(part,[0,5,1,2,3][part],1,0);
  }
  function update(value) {
    const previous = level;
    range.value = value;
    level = Number(range.value);
    text.value = level + ' / ' + names.length;
    lower.disabled = level===0;
    raise.disabled = level===names.length;
    range.setAttribute('aria-valuetext',level ? names.slice(0,level).join(', ') : 'Original soundtrack');
    strip.title = level ? names.slice(0,level).join(', ') : 'Original soundtrack';
    if (level===previous) return;
    for (const item of active) if (item.part>=level) silence(item);
    unlock();
    // Let a new voice answer immediately even in the space between cues.
    const part = level-1;
    if (level>previous && playing) loading?.then(()=>answer(part));
  }
  range.oninput = () => update(range.value);
  lower.onclick = () => update(level-1);
  raise.onclick = () => update(level+1);
  let delta = 0, lastWheel = 0;
  function scroll(event) {
    if (!score || event.ctrlKey || event.metaKey || Math.abs(event.deltaY)<=Math.abs(event.deltaX)) return;
    const dy = event.deltaY * (event.deltaMode===1 ? 24 : event.deltaMode===2 ? 80 : 1);
    if ((dy<0 && level===5) || (dy>0 && !level)) return;
    event.preventDefault();
    if (event.timeStamp-lastWheel>200 || dy*delta<0) delta=0;
    lastWheel=event.timeStamp;
    delta+=dy;
    if (Math.abs(delta)>=45) {
      update(level-Math.sign(delta));
      delta=0;
    }
  }
  strip.addEventListener('wheel', scroll, {passive:false});
  movie.addEventListener('wheel', e=>{if (!movie.paused) scroll(e);}, {passive:false});
  // Keep the native horizontal range and keyboard controls. A vertical swipe
  // measures steps from the value before the finger touched the track.
  let swipe;
  strip.addEventListener('touchstart', e=>{
    const finger=e.touches[0];
    swipe = e.touches.length===1 ? {x:finger.clientX,y:finger.clientY,level} : null;
  }, {passive:true});
  strip.addEventListener('touchmove', e=>{
    if (!swipe || e.touches.length!==1) return;
    const dx=e.touches[0].clientX-swipe.x, dy=swipe.y-e.touches[0].clientY;
    if (Math.abs(dx)>Math.abs(dy) && !swipe.vertical) { swipe=null; return; }
    if (Math.abs(dy)<8 && !swipe.vertical) return;
    swipe.vertical=true;
    e.preventDefault();
    update(swipe.level+Math.round(dy/32));
  }, {passive:false});
  for (const name of ['pointerdown','keydown','click']) {
    document.addEventListener(name, unlock, true);
  }
  for (const name of ['pause','seeking','waiting','ended','emptied','error']) {
    movie.addEventListener(name, ()=>{playing=false;stop();});
  }
  movie.addEventListener('playing', ()=>{playing=true;unlock();follow();});
  movie.addEventListener('ratechange', ()=>{stop();follow();});
  movie.addEventListener('volumechange', volume);
  update(level);
  return cut=>{
    stop();
    playing=false;
    strip.hidden = !cut;
    score = null;
    if (!cut) return;
    // The short title films use the flock at the end of the trailer.
    const offset = cut==='lecture' ? 0 : cut==='excerpt' ? 284.32 : 273.52;
    score = lecture.flatMap((part,p)=>part.map(([at,take,strength=1])=>[at-offset,p,take,strength]))
      .filter(([t])=>t>=0).sort((a,b)=>a[0]-b[0]);
    if (navigator.userActivation?.isActive) unlock();
  };
}
