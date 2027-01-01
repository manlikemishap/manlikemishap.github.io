(() => {
  'use strict';
  const length = 113.25;
  const cues = [
    [1.49,2.55,"All right, here we go.","Long-eared Owl"],
    [2.9,3.4,"One.","Hermit Thrush"],
    [5.87,6.49,"Two.","Scopoli's Shearwater"],
    [8.71,9.38,"Three.","American Woodcock"],
    [11.19,11.8,"There you go.","Northern Cardinal"],
    [22.21,22.65,"Look!","European Robin"],
    [22.89,23.33,"Look!","European Robin"],
    [25.86,26.38,"Hey!","House Sparrow"],
    [26.66,27.96,"No touching allowed!","California Scrub Jay"],
    [29.48,29.91,"Oh!","Mute Swan"],
    [40.04,40.52,"[Shout]","Yellow-legged Gull"],
    [57.33,59.26,"Help me get the children into the house!","European Golden Plover"],
    [65.58,66.15,"[Shout]","Mute Swan"],
    [78.1,78.83,"[Shout]","Laughing Dove"],
    [96.02,96.53,"In you go.","Hooded Crow"],
    [101.68,102.29,"Oh, my.","Horned Screamer"],
    [102.53,103.82,"Have they gone, Mitch?","European Robin"],
    [104.24,104.98,"I think so.","European Robin"],
    [105.34,106.29,"Is anyone hurt?","European Robin"],
    [106.3,108.69,"Well, Jenny got a scratch down her cheek, but it’s nothing.","Great Horned Owl"],
    [109.09,110.41,"That makes three times.","Tawny Owl"]
  ];
  const movieId = 'inLS7BkW_xE';

  // Defer loading the third-party player until this title is actually selected.
  function loadAPI() {
    if (!window.YT?.Player && !document.querySelector('script[src="https://www.youtube.com/iframe_api"]')) {
      const script = document.createElement('script');
      script.src = 'https://www.youtube.com/iframe_api';
      document.head.append(script);
    }
  }

  window.createBirddayPlayer = (projection, onEnded) => {
    let active = null;
    function hide() {
      active?.close();
      active = null;
      projection.classList.remove('show-birdday');
    }

    function show(autoplay = false) {
      hide();
      projection.classList.add('show-birdday');
      const root = document.createElement('div');
      root.className = 'bd-player';
      root.innerHTML = `
        <div class="bd-frame"><p class="bd-notice">Loading the scene…</p><div hidden></div></div>
        <div class="bd-words" aria-live="off"></div>
        <div class="bd-tools">
          <button type="button" data-play>Play</button>
          <span>Audio</span>
          <button type="button" data-birds aria-pressed="true">Birds</button>
          <button type="button" data-humans aria-pressed="false">Humans</button>
          <button type="button" data-audio>Audio only</button>
          <audio hidden preload="auto" aria-label="The Birdday Party bird dub" src="birdday.mp3"></audio>
          <p hidden data-error role="status">Couldn’t load the bird dub. <a href="birdday.mp3">Open the recording</a></p>
        </div>`;
      const $ = selector => root.querySelector(selector);
      const frame = $('.bd-frame'), notice = $('.bd-notice'), words = $('.bd-words');
      const dub = $('audio'), playButton = $('[data-play]'), birds = $('[data-birds]');
      const humans = $('[data-humans]'), listen = $('[data-audio]');
      let player, timer, closed = false, offline = false, ready = false;
      let request = autoplay, playing = false, dubbed = true, ended = false, pending = false;
      const created = Date.now();
      projection.append(root);

      function captions(t) {
        const cue = cues.find(([start, end], i) =>
          t >= start - .055 && t < Math.min((cues[i + 1]?.[0] ?? length) - .055, Math.max(start + 1.3, end + .38)));
        const text = cue ? cue[dubbed ? 2 : 3] : '';
        if (words.textContent !== text) words.textContent = text;
      }
      function finish() {
        if (closed || ended) return;
        ended = true;
        request = playing = false;
        dub.pause();
        if (ready) player.pauseVideo();
        words.textContent = '';
        playButton.textContent = 'Replay';
        onEnded?.();
      }
      function audioOnly() {
        if (closed || offline) return;
        const t = ready ? player.getCurrentTime() : 0;
        const resume = playing || request;
        offline = true;
        ready = false;
        clearInterval(timer);
        player?.destroy();
        player = null;
        notice.textContent = 'The Birdday Party';
        frame.replaceChildren(notice);
        playButton.hidden = birds.hidden = humans.hidden = listen.hidden = $('.bd-tools span').hidden = true;
        dub.hidden = false;
        dub.controls = true;
        dub.muted = false;
        dubbed = true;
        dub.playbackRate = 1;
        dub.currentTime = t < length ? t : 0;
        dub.ontimeupdate = () => captions(dub.currentTime);
        dub.onplay = () => { ended = false; };
        dub.onended = finish;
        if (resume) dub.play().catch(() => {});
        else dub.pause();
      }
      function refused(err) {
        if (closed || offline || !ready || !dubbed || err.name === 'AbortError') return;
        player.pauseVideo();
        playing = request = false;
        playButton.textContent = 'Play with sound';
      }
      function playDub() {
        if (pending) return;
        pending = true;
        dub.play().catch(refused).finally(() => { pending = false; });
      }
      function sync() {
        if (!ready || closed || ended || offline) return;
        const t = player.getCurrentTime();
        if (t >= length - .025) { finish(); return; }
        captions(t);
        if (!playing || !dubbed) return;
        // The embedded video's clock leads, including after seeks and buffering.
        const rate = player.getPlaybackRate() || 1;
        if (dub.playbackRate !== rate) dub.playbackRate = rate;
        if (Math.abs(dub.currentTime - t) > .18) dub.currentTime = t;
        if (dub.paused) playDub();
      }
      function switchSound(useDub) {
        if (offline || closed) return;
        dubbed = useDub;
        birds.setAttribute('aria-pressed', String(dubbed));
        humans.setAttribute('aria-pressed', String(!dubbed));
        if (!ready) return;
        if (dubbed) player.mute();
        else { dub.pause(); player.unMute(); }
        sync();
      }
      function play() {
        if (closed) return;
        if (offline) { dub.play().catch(() => {}); return; }
        request = true;
        if (!ready) return;
        if (ended) {
          ended = false;
          player.seekTo(0, true);
          dub.currentTime = 0;
        }
        if (dubbed) {
          player.mute();
          // Unlock audio while the user's click is still active on mobile.
          if (!playing) { dub.play().catch(() => {}); dub.pause(); }
        } else player.unMute();
        player.playVideo();
      }
      function state({data}) {
        if (closed || offline || !ready) return;
        if (data === 0) { finish(); return; }
        playing = data === 1;
        if (!playing) dub.pause();
        if (playing || data === 2) request = false;
        playButton.textContent = ended ? 'Replay' : playing ? 'Pause' : 'Play';
        sync();
      }
      function poll() {
        if (closed || offline) return;
        if (ready) { sync(); return; }
        if (Date.now() - created > 9500) { audioOnly(); return; }
        if (player || !window.YT?.Player) return;
        const mount = document.createElement('div');
        frame.replaceChildren(mount);
        try {
          player = new YT.Player(mount, {
            videoId: movieId, width: '100%', height: '100%',
            playerVars: {playsinline: 1, origin: location.origin, rel: 0, end: Math.ceil(length)},
            events: {
              onReady() {
                if (closed || offline) return;
                ready = true;
                switchSound(dubbed);
                if (request) play();
              },
              onStateChange: state,
              onAutoplayBlocked() { request = false; playButton.textContent = 'Play'; },
              onError: audioOnly
            }
          });
        } catch { audioOnly(); }
      }
      function close() {
        closed = true;
        clearInterval(timer);
        dub.pause();
        player?.destroy();
        root.remove();
      }
      active = {play, close};
      playButton.onclick = () => {
        if (playing) { dub.pause(); player.pauseVideo(); }
        else play();
      };
      birds.onclick = () => switchSound(true);
      humans.onclick = () => switchSound(false);
      listen.onclick = audioOnly;
      dub.onerror = () => { $('[data-error]').hidden = false; };
      timer = setInterval(poll, 80);
      loadAPI();
      poll();
    }
    return {show, hide, play: () => active?.play()};
  };
})();
