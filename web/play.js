// Loads the web pack and starts the game in the page. The contract is docs/PROTOCOL.md, "In a browser".
{
  const $ = id => document.getElementById(id);
  const say = text => { $('note').textContent = text; };
  const store = { get: () => { try { return sessionStorage.getItem('ql-token'); } catch { return null; } },
    set: t => { try { sessionStorage.setItem('ql-token', t); } catch { /* A reload will ask for a new address. */ } } };
  let pack, live = false, demo = false, token = '';

  // Somebody lives behind the page only if the bridge itself serves it. A static host has no such file, or answers with a page.
  const askBridge = async () => {
    try {
      const r = await fetch('bridge.json', { cache: 'no-store' }), there = r.ok && await r.json();
      live = typeof there.bridge === 'string'; demo = live && there.demo === true;
    } catch { /* nobody */ }
  };

  // The address carried a key that works once. It leaves the address before anything else happens.
  const key = location.hash.slice(1);
  if (key) history.replaceState(null, '', location.pathname);

  // Every load of the page trades what it has, the key or the token of the load before, for a token of its own. Says why not, or nothing.
  const enterBridge = async () => {
    let no = 'This address was used already, or it is too old. Press Enter in the terminal where quarterlife runs, and open the new one.';
    const mine = key || store.get();
    if (!mine) return no;
    try {
      const r = await fetch('enter', { method: 'POST', body: mine, headers: { 'Content-Type': 'text/plain' } }), got = await r.json();
      if (r.ok) { token = got.token; store.set(token); return ''; }
      store.set(''); no = got.message || no;
    } catch { /* then the sentence above helps, too */ }
    return no;
  };

  // --- the microphone ---

  // Stands between the engine and the browser's microphone. The engine can only close one that it has, but the browser first asks the person, and
  // their yes may come long after the key is up. So the game says when it listens, and nothing is open without that.
  const Ear = window.Ear = { state: '', wanted: false, tracks: [],
    listen: on => { Ear.wanted = on; if (!on) { Ear.tracks.splice(0).forEach(t => t.stop()); if (Ear.state === 'on') Ear.state = ''; } } };
  {
    const media = navigator.mediaDevices, open = media?.getUserMedia?.bind(media);
    if (!open) Ear.state = 'none';
    else {
      let asked = null, last = 0;
      const ask = how => {
        Ear.state = 'opening';
        // Whether there is a question at all the browser says itself. One that does not say it gets a moment. The question takes the
        // keyboard from the page, and that may come first: before the game hears of it, it has to know why.
        const question = () => { if (Ear.state === 'opening') Ear.state = 'asking'; };
        const late = setTimeout(question, 700);
        const known = () => { clearTimeout(late); window.removeEventListener('blur', question, { capture: true }); };
        window.addEventListener('blur', question, { capture: true });
        navigator.permissions?.query({ name: 'microphone' }).then(p => { known(); if (p.state === 'prompt') question(); }, () => {});
        asked = open(how);
        const over = () => { asked = null; known(); };
        asked.then(over, over);
        return asked;
      };
      media.getUserMedia = how => {
        const mine = ++last;
        // Whoever nobody listens for any more gets no answer, and tries again with the next key.
        return new Promise((give, refuse) => (asked || ask(how)).then(stream => {
          if (mine !== last) return;
          Ear.state = 'on'; Ear.tracks = stream.getTracks();
          // Pulled out, or no longer allowed. What we stop ourselves does not say this.
          Ear.tracks.forEach(t => t.addEventListener('ended', () => { if (Ear.tracks.includes(t)) Ear.state = 'gone'; }));
          if (Ear.wanted) give(stream); else Ear.listen(false);
        }, e => {
          if (mine === last) Ear.state = { NotAllowedError: 'refused', NotFoundError: 'none' }[e.name] || 'broken';
          refuse(e);
        }));
      };
    }
  }

  // --- a held key ---

  // A key that repeats makes Chrome put pictures before everything else. On a slow computer nothing else would have its turn until the key is
  // up, not even the microphone that this key asks for. So the next picture is then asked for behind the work that waits already.
  {
    const ask = window.requestAnimationFrame?.bind(window), turn = new MessageChannel(), waiting = [];
    let repeated = -Infinity;
    window.addEventListener('keydown', e => { if (e.repeat) repeated = performance.now(); }, { capture: true });
    turn.port1.onmessage = () => waiting.splice(0).forEach(draw => ask(draw));
    window.requestAnimationFrame = draw => {
      if (performance.now() - repeated > 1000) return ask(draw);
      waiting.push(draw); turn.port2.postMessage(0);
      return 0;
    };
  }

  const missing = () => {
    const g = document.createElement('canvas').getContext('webgl2');
    if (!g) return 'This browser has no WebGL 2, or it is switched off. The castle needs it.';
    const s3tc = g.getExtension('WEBGL_compressed_texture_s3tc');
    g.getExtension('WEBGL_lose_context')?.loseContext();
    if (!s3tc || matchMedia('(hover: none) and (pointer: coarse)').matches) return 'The castle needs a computer with a keyboard and a mouse. Phones and tablets cannot show it.';
    if (typeof DecompressionStream === 'undefined') return 'This browser is too old for the castle. A current Chrome or Edge on a computer can show it.';
    return '';
  };

  // --- loading ---

  const total = () => pack.files.reduce((n, f) => n + f.parts.reduce((m, p) => m + p.bytes, 0), pack.programs?.bytes || 0);
  const mb = n => Math.round(n / 1e6);

  const loadPart = async (part, into, at, arrived) => {
    for (let tries = 1; ; tries++) {
      let mine = 0;
      try {
        const r = await fetch(part.path);
        if (!r.ok) throw new Error(`${part.path}: ${r.status}`);
        const count = new TransformStream({ transform(chunk, c) { mine += chunk.length; arrived(chunk.length); c.enqueue(chunk); } });
        const reader = r.body.pipeThrough(count).pipeThrough(new DecompressionStream('gzip')).getReader();
        for (let to = at; ;) {
          const { done, value } = await reader.read();
          if (done) return;
          into.set(value, to); to += value.length;
        }
      } catch (e) {
        arrived(-mine);
        if (tries === 4) throw e;
        await new Promise(done => setTimeout(done, 700 * tries));
      }
    }
  };

  // It only saves time, so nothing that goes wrong here may keep the castle shut.
  let programs = Promise.resolve(), until = Infinity;
  const MAKING = 60000;         // so long it may take when all has arrived. What is missing then the engine makes itself, one after the other
  const loadPrograms = async (part, arrived) => {
    try {
      const r = await fetch(part.path);
      if (!r.ok) throw new Error(`${part.path}: ${r.status}`);
      const from = await new Response(r.body.pipeThrough(new DecompressionStream('gzip'))).json();
      programs = Programs.make($('canvas'), from, { enough: () => lost || performance.now() > until,
        made: (n, all) => { if (until < Infinity) { $('doing').textContent = `Lighting the lamps: ${n} of ${all}`; $('bar').value = n / all; } } })
        .catch(e => console.warn('programs:', e));
    } catch (e) { console.warn('programs:', e); }
    arrived(part.bytes);
  };

  const loadAll = async () => {
    const whole = total(); let have = 0;
    const arrived = n => {
      have += n; $('bar').value = have / whole;
      $('doing').textContent = have < whole ? `Loading the castle: ${mb(have)} of ${mb(whole)} MB` : 'Opening the gate';
    };
    const files = {}, jobs = [];
    if (pack.programs && !lighter()) jobs.push(() => loadPrograms(pack.programs, arrived));
    for (const f of pack.files) {
      files[f.name] = new Uint8Array(f.bytes);
      f.parts.forEach((p, i) => jobs.push(() => loadPart(p, files[f.name], i * pack.piece, arrived)));
    }
    await Promise.all(Array.from({ length: 4 }, async () => { while (jobs.length) await jobs.shift()(); }));
    return files;
  };

  // The game shows the letters that are printed on the keys. Not every browser tells them.
  const layout = async () => {
    try { return [...await navigator.keyboard.getLayoutMap()].map(([k, v]) => `${k}=${v}`).join(' '); } catch { return ''; }
  };

  const start = async more => {
    $('doors').hidden = true; $('work').hidden = false;
    Programs.watch($('canvas'));
    try {
      const files = await loadAll();
      until = performance.now() + MAKING;
      await programs;
      $('doing').textContent = 'Opening the gate'; $('bar').value = 1;
      if (lost) return;
      if (lighter()) more = ['--quality=low', ...more];
      const args = ['--main-pack', 'index.pck', '--', ...(live ? [`--bridge=ws://${location.host}/ws`, `--token=${token}`] : pack.args), ...more];
      const keys = await layout();
      if (keys) args.push(`--keys=${keys}`);
      // The engine asks for its program by name, and gets what has arrived already.
      const ask = window.fetch;
      window.fetch = (what, ...rest) => String(what).endsWith('index.wasm')
        ? Promise.resolve(new Response(files['index.wasm'], { headers: { 'Content-Type': 'application/wasm' } })) : ask.call(window, what, ...rest);
      engine = new Engine({ canvas: $('canvas'), executable: 'index', canvasResizePolicy: 2, focusCanvas: true, fileSizes: {}, args, onExit: () => { if (!lost) left(); },
        onPrint: text => { console.log(text); if (text.startsWith('QUARTERLIFE OPEN')) Programs.open(); } });
      await engine.preloadFile(files['index.pck'].buffer, 'index.pck');
      files['index.pck'] = null;
      await engine.init('index');
      window.fetch = ask;
      await engine.start({});
      if (lost) { engine.requestQuit(); return; }      // the page says why
      $('gate').classList.add('gone');
      setTimeout(() => { $('gate').hidden = true; }, 900);
    } catch (e) {
      console.error(e);
      $('work').hidden = true;
      say(`The castle could not be loaded: ${e.message || e}. Reload the page to try again.`);
    }
  };

  // The engine starts only once in a page, so coming in again takes a new one. The mark has that open the gate by itself.
  const again = { come: () => { try { sessionStorage.setItem('again', 'yes'); } catch { /* then it takes one more click */ } location.reload(); },
    asked: () => { try { const yes = sessionStorage.getItem('again') === 'yes'; sessionStorage.removeItem('again'); return yes; } catch { return false; } } };

  const left = () => {
    Ear.listen(false);           // the engine leaves it open
    $('gate').hidden = false; $('gate').classList.remove('gone');
    $('work').hidden = true; $('doors').hidden = false; $('tour').hidden = true;
    $('enter').textContent = 'Come in again'; $('enter').onclick = again.come;
    say(demo ? 'The crew works on until you press Ctrl+C in the terminal.' : live ? 'Your agents stay. They work on in TUIOS.' : 'The evening begins again when you come back.');
  };

  // Once the graphics card has given up, the next visit in this tab asks less of it.
  let lost = false, engine = null;
  const lighter = () => { try { return sessionStorage.getItem('lighter') === 'yes'; } catch { return false; } };
  // The engine would only say so in a box of its own, and leave a black page behind it.
  $('canvas').addEventListener('webglcontextlost', e => {
    e.preventDefault(); e.stopImmediatePropagation();
    document.exitPointerLock?.();
    lost = true;
    try { sessionStorage.setItem('lighter', 'yes'); } catch { /* then the next visit is like this one */ }
    left();
    engine?.requestQuit();       // or one would go on hearing what cannot be seen
    say('Your graphics card has given up on the castle. Close other tabs that need it, then come in again: the castle will ask less of it.');
  });

  const main = async () => {
    const back = again.asked();
    await askBridge();
    $('home').hidden = $('write').hidden = live;   // who runs it has it
    $('talk').hidden = !live;                      // nobody in a recording hears
    const lack = missing();
    if (lack) { $('doors').hidden = $('keys').hidden = true; say(lack); return; }
    try { pack = await (await fetch('pack.json', { cache: 'no-cache' })).json(); } catch { $('doors').hidden = true; say('The castle is not here: pack.json is missing.'); return; }
    const no = live ? await enterBridge() : '';
    if (no) { $('doors').hidden = true; say(no); return; }
    say(demo ? 'The demo: a made-up crew in a TUIOS of its own. Nothing of yours is touched.' : live ? 'This is your own TUIOS, live.' : `A recorded evening with made-up sessions. The first visit loads ${mb(total())} MB.`);
    $('enter').onclick = () => start([]);
    $('tour').onclick = () => start(['--autoplay=tour']);
    if (back) start([]);
  };
  main();
}
