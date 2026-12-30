// Loads the web pack and starts the game in the page. The contract is docs/PROTOCOL.md, "In a browser".
{
  const $ = id => document.getElementById(id);
  const say = text => { $('note').textContent = text; };
  const store = { get: () => { try { return sessionStorage.getItem('ql-token'); } catch { return null; } },
    set: t => { try { sessionStorage.setItem('ql-token', t); } catch { /* A reload will ask for a new address. */ } } };
  let pack, live = false, token = '';

  // Somebody lives behind the page only if the bridge itself serves it. A static host has no such file, or answers with a page.
  const askBridge = async () => {
    try { const r = await fetch('bridge.json', { cache: 'no-store' }); return r.ok && typeof (await r.json()).bridge === 'string'; } catch { return false; }
  };

  // The address carried a key that works once. It leaves the address before anything else happens.
  const key = location.hash.slice(1);
  if (key) history.replaceState(null, '', location.pathname);

  const enterBridge = async () => {
    if (key) {
      const r = await fetch('enter', { method: 'POST', body: key, headers: { 'Content-Type': 'text/plain' } });
      if (r.ok) { token = (await r.json()).token; store.set(token); return true; }
    }
    token = store.get() || '';
    return token !== '';
  };

  const missing = () => {
    const g = document.createElement('canvas').getContext('webgl2');
    if (!g) return 'This browser has no WebGL 2, or it is switched off. The castle needs it.';
    const s3tc = g.getExtension('WEBGL_compressed_texture_s3tc');
    g.getExtension('WEBGL_lose_context')?.loseContext();
    if (!s3tc || matchMedia('(hover: none) and (pointer: coarse)').matches) return 'The castle needs a computer with a keyboard and a mouse. Phones and tablets cannot show it.';
    if (typeof DecompressionStream === 'undefined') return 'This browser is too old for the castle. A current Chrome, Edge, Firefox or Safari can show it.';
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
  let programs = Promise.resolve();
  const loadPrograms = async (part, arrived) => {
    try {
      const r = await fetch(part.path);
      if (!r.ok) throw new Error(`${part.path}: ${r.status}`);
      const from = await new Response(r.body.pipeThrough(new DecompressionStream('gzip'))).json();
      programs = Programs.make($('canvas'), from).catch(e => console.warn('programs:', e));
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
    if (pack.programs) jobs.push(() => loadPrograms(pack.programs, arrived));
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
      await programs;
      const args = ['--main-pack', 'index.pck', '--', ...(live ? [`--bridge=ws://${location.host}/ws`, `--token=${token}`] : pack.args), ...more];
      const keys = await layout();
      if (keys) args.push(`--keys=${keys}`);
      // The engine asks for its program by name, and gets what has arrived already.
      const ask = window.fetch;
      window.fetch = (what, ...rest) => String(what).endsWith('index.wasm')
        ? Promise.resolve(new Response(files['index.wasm'], { headers: { 'Content-Type': 'application/wasm' } })) : ask.call(window, what, ...rest);
      const engine = new Engine({ canvas: $('canvas'), executable: 'index', canvasResizePolicy: 2, focusCanvas: true, fileSizes: {}, args, onExit: left,
        onPrint: text => { console.log(text); if (text.startsWith('QUARTERLIFE OPEN')) Programs.open(); } });
      await engine.preloadFile(files['index.pck'].buffer, 'index.pck');
      files['index.pck'] = null;
      await engine.init('index');
      window.fetch = ask;
      await engine.start({});
      $('gate').classList.add('gone');
      setTimeout(() => { $('gate').hidden = true; }, 900);
    } catch (e) {
      console.error(e);
      $('work').hidden = true;
      say(`The castle could not be loaded: ${e.message || e}. Reload the page to try again.`);
    }
  };

  const left = () => {
    $('gate').hidden = false; $('gate').classList.remove('gone');
    $('work').hidden = true; $('doors').hidden = false; $('tour').hidden = true;
    $('enter').textContent = 'Come in again'; $('enter').onclick = () => location.reload();
    say(live ? 'Your agents stay. They work on in TUIOS.' : 'The evening goes on without you.');
  };

  // The engine would only say so in a box of its own, and leave a black page behind it.
  $('canvas').addEventListener('webglcontextlost', e => {
    e.preventDefault(); e.stopImmediatePropagation();
    document.exitPointerLock?.();
    left();
    say('Your graphics card has given up on the castle. Mostly its memory is full: close other tabs, then come in again.');
  });

  const main = async () => {
    live = await askBridge();
    $('home').hidden = live;   // who runs it has it
    const lack = missing();
    if (lack) { $('doors').hidden = $('keys').hidden = true; say(lack); return; }
    try { pack = await (await fetch('pack.json', { cache: 'no-cache' })).json(); } catch { $('doors').hidden = true; say('The castle is not here: pack.json is missing.'); return; }
    if (live && !await enterBridge()) {
      $('doors').hidden = true;
      say('This address was used already, or it is too old. Press Enter in the terminal where quarterlife runs, and open the new one.');
      return;
    }
    say(live ? 'This is your own TUIOS, live.' : `A recorded evening with made-up sessions. The first visit loads ${mb(total())} MB.`);
    $('enter').onclick = () => start([]);
    $('tour').onclick = () => start(['--autoplay=tour']);
  };
  main();
}
