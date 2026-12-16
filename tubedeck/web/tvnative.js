'use strict';
// ============ TV 모드: 영상 칸 안에서 안드로이드 기본 영상 재생기(ExoPlayer)로 재생 ============
// 영상은 앱 화면(WebView) "뒤"에 있는 안드로이드 재생기가 그리고, 앱 화면은 영상 칸만 투명하게 비워 둠.
// 재생기의 조작 막대·자막·메뉴는 지금처럼 앱 화면이 그 위에 그림.
// <video> 요소는 그대로 두고 그 속성(currentTime·paused·play() 등)만 안드로이드 재생기에 이어 붙임
// → TubeDeck 재생 화면 코드는 바꾸지 않고 그대로 동작.
(function () {
  const A = window.TDAndroid;
  const TVNV = window.TVNV = { can: () => false, mode: () => 'off' };
  if (!A || typeof A.nvLoad !== 'function') return;
  // 안드로이드(TV·폰·태블릿 모두): 유튜브 앱처럼 안드로이드 재생기로. 설정으로 끌 수 있음
  const on = () => true;
  // 안드로이드 재생기 사용: all(영상 보기 화면 전체, 기본) · fs(전체 화면만) · off(안 씀)
  TVNV.mode = () => { if (!on()) return 'off'; try { return localStorage.getItem('tvPlayer') || 'all'; } catch (e) { return 'all'; } };
  TVNV.can = (opt) => on() && TVNV.mode() !== 'off' && !!(opt && opt.tvn) && !opt.quick && !opt.tile && !opt.lowest;

  const st = { t: 0, d: NaN, playing: false, pwr: false, state: 1, w: 0, h: 0, buf: 0, rate: 1, vol: 1, muted: false, ended: false };
  let v = null, hole = null, raf = 0, lastRect = '', chain = [], lastParent = null, metaSent = false, seeking = false, lastT = -1;

  let gainMul = 1; // 음량 평준화 (줄이는 쪽만: 재생기 소리는 1보다 크게 못 함)
  const outVol = () => (st.muted ? 0 : Math.min(1, st.vol * gainMul));
  TVNV.setGain = (db) => { gainMul = Math.min(1, Math.pow(10, (db || 0) / 20)); try { A.nvVolume(outVol()); } catch (e) { } };
  const fire = (n) => { if (v) try { v.dispatchEvent(new Event(n)); } catch (e) { } };
  const ranges = () => ({ length: st.d > 0 || st.buf > 0 ? 1 : 0, start: () => 0, end: () => Math.max(st.t, st.buf) });
  const defs = {
    currentTime: { get: () => st.t, set: (x) => { x = +x; if (!(x >= 0)) return; st.t = x; seeking = true; fire('seeking'); A.nvSeek(x); } },
    duration: { get: () => (st.d > 0 ? st.d : (st.d === Infinity ? Infinity : NaN)) },
    paused: { get: () => !st.pwr },
    ended: { get: () => st.ended },
    seeking: { get: () => seeking },
    readyState: { get: () => (st.state >= 3 ? 4 : st.state === 2 ? (metaSent ? 2 : 1) : 0) },
    networkState: { get: () => 2 },
    videoWidth: { get: () => st.w },
    videoHeight: { get: () => st.h },
    buffered: { get: ranges },
    seekable: { get: () => ({ length: st.d > 0 ? 1 : 0, start: () => 0, end: () => st.d }) },
    error: { get: () => null },
    volume: { get: () => st.vol, set: (x) => { st.vol = Math.max(0, Math.min(1, +x)); A.nvVolume(outVol()); fire('volumechange'); } },
    muted: { get: () => st.muted, set: (x) => { st.muted = !!x; A.nvVolume(outVol()); fire('volumechange'); } },
    playbackRate: { get: () => st.rate, set: (x) => { st.rate = +x || 1; A.nvRate(st.rate); fire('ratechange'); } },
    play: { value: () => { st.pwr = true; st.ended = false; A.nvPlay(); fire('play'); return Promise.resolve(); } },
    pause: { value: () => { if (!st.pwr) return; st.pwr = false; A.nvPause(); fire('pause'); } },
    load: { value: () => { } },
    requestPictureInPicture: { value: () => Promise.reject(new Error('TV')) },
  };

  // 영상 칸만 투명하게: 칸 둘레를 바탕색으로 칠하는 판 + 영상 칸 조상들의 바탕을 투명하게
  function css() {
    if (document.getElementById('tvnCss')) return;
    const s = document.createElement('style'); s.id = 'tvnCss';
    s.textContent = `html.tvn,html.tvn body{background:transparent !important}
      #tvnHole{position:fixed;z-index:-1;pointer-events:none;box-shadow:0 0 0 300vmax var(--bg,#0b0b10);border-radius:0}
      html.tvn .pl.tvn{background:transparent !important}
      html.tvn .pl.tvn video{opacity:0 !important}
      .pl .tvnCap{position:absolute;left:50%;bottom:12%;transform:translateX(-50%);max-width:86%;padding:4px 12px;border-radius:6px;background:rgba(8,8,8,.75);color:#fff;font-size:clamp(14px,3.2cqh,30px);line-height:1.4;text-align:center;white-space:pre-line;pointer-events:none;z-index:3}
      .pl.ui .tvnCap{bottom:20%}`;
    document.head.appendChild(s);
  }
  function clearChain() { chain.forEach(([el, bg]) => { el.style.background = bg; }); chain = []; }
  function makeChain(pl) {
    clearChain();
    for (let p = pl.parentElement; p && p !== document.body; p = p.parentElement) {
      const bg = getComputedStyle(p).backgroundColor;
      if (bg && bg !== 'transparent' && !/rgba\(.*,\s*0\)$/.test(bg)) { chain.push([p, p.style.background]); p.style.background = 'transparent'; }
    }
  }
  // 영상 칸 위치를 안드로이드 재생기에 알려 줌 (화면이 굴러가거나 전체 화면·작은 창으로 바뀔 때마다)
  function track() {
    raf = requestAnimationFrame(track);
    if (!v) return;
    const pl = v.closest('.pl') || v;
    if (pl.parentElement !== lastParent) { lastParent = pl.parentElement; makeChain(pl); }
    const r = pl.getBoundingClientRect();
    const cs = getComputedStyle(pl);
    const vis = !document.hidden && pl.isConnected && cs.display !== 'none' && r.width > 4 && r.height > 4 && r.bottom > 0 && r.top < innerHeight && r.right > 0 && r.left < innerWidth && cs.visibility !== 'hidden';
    const k = vis ? [r.left, r.top, r.width, r.height, innerWidth].map(n => Math.round(n * 10) / 10).join(',') : 'hide';
    if (k === lastRect) return;
    lastRect = k;
    if (hole) { hole.style.display = vis ? '' : 'none'; if (vis) Object.assign(hole.style, { left: r.left + 'px', top: r.top + 'px', width: r.width + 'px', height: r.height + 'px', borderRadius: cs.borderRadius }); }
    A.nvRect(JSON.stringify(vis ? { x: r.left, y: r.top, w: r.width, h: r.height, vw: innerWidth, vis: true } : { vis: false }));
  }

  // ---- 자막: 영상 요소에 붙은 <track>(WebVTT)을 읽어 영상 칸 위에 직접 그림 (안드로이드 재생기 영상에는 웹 자막이 안 그려져서) ----
  let mo = null, capSrc = '', cues = [], capEl = null, capTxt = '';
  const tsec = (x) => { const p = x.trim().split(':').map(Number); return p.length === 3 ? p[0] * 3600 + p[1] * 60 + p[2] : p[0] * 60 + p[1]; };
  function parseVTT(txt) {
    const out = [];
    for (const blk of txt.replace(/\r/g, '').split(/\n\n+/)) {
      const lines = blk.split('\n'); const i = lines.findIndex(l => l.includes('-->')); if (i < 0) continue;
      const m = /([\d:.]+)\s*-->\s*([\d:.]+)/.exec(lines[i]); if (!m) continue;
      const text = lines.slice(i + 1).join('\n').replace(/<[^>]*>/g, '').replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&nbsp;/g, ' ').trim();
      if (text) out.push({ s: tsec(m[1]), e: tsec(m[2]), text });
    }
    return out;
  }
  function capScan() {
    if (!v) return;
    const tr = [...v.querySelectorAll('track')].pop(), src = tr ? tr.src : '';
    if (src === capSrc) return;
    capSrc = src; cues = []; capDraw(true);
    if (!src) return;
    fetch(src).then(r => r.text()).then(t => { if (capSrc === src) { cues = parseVTT(t); capDraw(true); } }).catch(() => { });
  }
  function capDraw(force) {
    if (!v) return;
    const pl = v.closest('.pl'); if (!pl) return;
    if (!capEl || !pl.contains(capEl)) { capEl = document.createElement('div'); capEl.className = 'tvnCap'; pl.appendChild(capEl); }
    const t = st.t, now = cues.filter(c => c.s <= t && c.e > t).map(c => c.text);
    const txt = [...new Set(now)].join('\n');
    if (!force && txt === capTxt) return;
    capTxt = txt; capEl.textContent = txt; capEl.style.display = txt ? '' : 'none';
  }
  TVNV.attach = (video) => {
    if (v === video) return;
    if (v) TVNV.detach();
    clearTimeout(stopT);
    v = video; css();
    Object.assign(st, { t: 0, d: NaN, playing: false, pwr: false, state: 1, w: 0, h: 0, buf: 0, ended: false });
    st.vol = video.volume; st.muted = video.muted; st.rate = video.playbackRate || 1;
    metaSent = false; seeking = false; lastT = -1; lastRect = ''; lastParent = null;
    for (const k in defs) Object.defineProperty(video, k, Object.assign({ configurable: true }, defs[k]));
    document.documentElement.classList.add('tvn');
    const pl = video.closest('.pl'); if (pl) pl.classList.add('tvn');
    hole = document.createElement('div'); hole.id = 'tvnHole'; document.body.appendChild(hole);
    capSrc = ''; cues = []; mo = new MutationObserver(capScan); mo.observe(video, { childList: true }); capScan();
    cancelAnimationFrame(raf); track();
  };
  let stopT = null;
  TVNV.detach = () => {
    if (!v) return;
    const video = v; v = null;
    cancelAnimationFrame(raf);
    // 다음 영상으로 바로 넘어가면 재생기 화면을 그대로 씀 (깜빡임 없이), 아니면 잠시 뒤 닫음
    clearTimeout(stopT); stopT = setTimeout(() => { if (!v) try { A.nvStop(); } catch (e) { } }, 400);
    try { A.nvRect(JSON.stringify({ vis: false })); } catch (e) { }
    for (const k in defs) delete video[k];
    document.documentElement.classList.remove('tvn');
    const pl = video.closest('.pl'); if (pl) pl.classList.remove('tvn');
    if (hole) hole.remove(); hole = null;
    if (mo) mo.disconnect(); mo = null; if (capEl) capEl.remove(); capEl = null; capSrc = ''; cues = []; capTxt = '';
    clearChain(); lastParent = null;
  };
  TVNV.active = (video) => v && v === video;
  // url: HLS 재생목록, start: 시작 위치(초), live: 실시간
  TVNV.load = (url, start, live, play) => {
    metaSent = false; st.state = 2; st.ended = false;
    url = new URL(url, location.href).href; // 안드로이드 재생기는 전체 주소가 필요
    A.nvLoad(JSON.stringify({ url, start: start > 0 ? start : 0, live: !!live, play: play !== false, vol: outVol(), rate: st.rate }));
  };

  // 안드로이드 재생기 → 화면: 상태 (0.25초마다, 그리고 바뀔 때)
  // {t, d(초, -1 모름, -2 실시간), playing, pwr, state(1 없음 2 받는 중 3 준비 4 끝), w, h, buf, err}
  // 소리 없음 감지: 마지막으로 읽은 뒤 가장 큰 소리 (0~1, 모르면 -1)
  TVNV.peak = () => { if (TVNV.pk === undefined) return -1; const m = TVNV.pk; TVNV.pk = 0; return m; };
  // 장면 저장: 재생기 화면을 그대로 복사 → JPEG base64 (실패하면 '')
  let snapRes = null;
  TVNV.snap = () => new Promise((res) => { snapRes = res; try { A.nvSnap(); } catch (e) { res(''); } setTimeout(() => { if (snapRes === res) { snapRes = null; res(''); } }, 5000); });
  TVNV.onSnap = (b64) => { const r = snapRes; snapRes = null; if (r) r(b64 || ''); };
  TVNV.onState = (s) => {
    if (!v || !s) return;
    if (s.err) { fire('error'); TVNV.lastErr = s.err; return; }
    const was = { ...st };
    st.t = s.t; st.buf = s.buf || 0; st.state = s.state;
    if (s.pk !== undefined) TVNV.pk = Math.max(TVNV.pk || 0, s.pk); // 소리 크기 (소리 없음 감지)
    st.d = s.d === -2 ? Infinity : s.d > 0 ? s.d : NaN;
    if (s.w && s.h && (s.w !== st.w || s.h !== st.h)) { st.w = s.w; st.h = s.h; if (metaSent) fire('resize'); }
    if (!metaSent && (s.state >= 3 || st.d > 0)) { metaSent = true; fire('loadedmetadata'); fire('durationchange'); fire('loadeddata'); fire('canplay'); }
    else if (was.d !== st.d && !(isNaN(was.d) && isNaN(st.d))) fire('durationchange');
    if (st.pwr !== s.pwr) { st.pwr = s.pwr; fire(s.pwr ? 'play' : 'pause'); }
    if (s.state === 2 && was.state !== 2) fire('waiting');
    if (s.playing && (!was.playing || was.state === 2)) fire('playing');
    st.playing = s.playing;
    if (seeking && s.state >= 3) { seeking = false; fire('seeked'); }
    if (Math.abs(st.t - lastT) > 0.05) { lastT = st.t; fire('timeupdate'); if (cues.length) capDraw(); }
    if (s.state === 4 && !st.ended) { st.ended = true; st.pwr = false; fire('pause'); fire('ended'); }
    fire('progress');
  };
})();
