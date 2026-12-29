// browser.js CONTROL PROFILE: the page of testdata/pack in a real Chromium, and the attacks of a foreign page in the same browser.
// CONTROL is a second web server of chromium_test.go. It gives out new addresses, and to the browser it is another site.
const { chromium } = require('playwright');
const [control, profile] = process.argv.slice(2);
const ask = async what => (await fetch(control + what)).text();
let bad = 0;
const check = (what, is, more = '') => { if (!is) bad++; console.log(`${is ? 'ok' : 'NOT OK'}  ${what}${is ? '' : `: ${typeof more === 'string' ? more : JSON.stringify(more)}`}`); };

(async () => {
  // A profile on disk, as a person has one. Only that one keeps large files.
  const context = await chromium.launchPersistentContext(profile, {
    args: ['--host-resolver-rules=MAP evil.test 127.0.0.1', '--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream'] });
  context.setDefaultTimeout(20000);
  const complaints = [];
  const tab = async url => { const p = await context.newPage(); p.on('console', m => complaints.push(m.text())); p.on('pageerror', e => complaints.push(e.message)); if (url) await p.goto(url); return p; };
  const state = p => p.textContent('#state'), note = p => p.textContent('#note');
  const until = async (p, want) => { try { await p.waitForFunction(w => document.getElementById('state').textContent === w, want); } catch { /* The check says what it was. */ } return [await state(p), await note(p)]; };

  // --- the person comes in ---
  const address = await ask('/address'), home = address.split('?')[0], key = address.split('#')[1];
  const one = await tab(address);
  check('the page comes in, and hello has its token', (await until(one, 'in')).join() === 'in,same token', [await state(one), await note(one)]);
  check('the key has left the address', one.url() === home && !(await one.evaluate(() => location.href + document.referrer)).includes(key), one.url());
  check('the page is alone in its process', await one.evaluate(() => crossOriginIsolated && isSecureContext));
  check('WebAssembly runs', await one.evaluate(() => window.wasm) === 'runs', await one.evaluate(() => window.wasm));
  check('the style is there', await one.evaluate(() => getComputedStyle(document.body).backgroundColor) === 'rgb(7, 11, 20)');
  check('nothing was refused to the page', complaints.length === 0, complaints);
  check('the microphone is allowed', await one.evaluate(() => navigator.mediaDevices.getUserMedia({ audio: true }).then(s => s.getTracks().length === 1, String)) === true);
  check('no camera', (await one.evaluate(() => navigator.mediaDevices.getUserMedia({ video: true }).then(() => 'open', e => e.name))) !== 'open');
  check('a picture of the pointer from memory', await one.evaluate(() => new Promise(done => { const i = new Image(); i.onload = () => done(true); i.onerror = () => done(false);
    const c = document.createElement('canvas'); c.width = c.height = 2; c.toBlob(b => { i.src = URL.createObjectURL(b); }); })));

  // --- what the page must not do, even if somebody got words into it ---
  const inside = await one.evaluate(async () => {
    const out = {};
    const script = (key, change) => new Promise(done => { const s = document.createElement('script'); change(s); s.onerror = s.onload = done; document.body.append(s); setTimeout(done, 300); });
    await script('inline', s => { s.textContent = 'window.inline = 1'; });
    await script('blob', s => { s.src = URL.createObjectURL(new Blob(['window.fromBlob = 1'])); });
    try { (0, eval)('window.evaluated = 1'); } catch { /* right */ }
    out.ran = [window.inline, window.fromBlob, window.evaluated].filter(Boolean).length;
    out.worker = await new Promise(done => { try { const w = new Worker(URL.createObjectURL(new Blob(['postMessage(1)']))); w.onmessage = () => done('runs'); w.onerror = () => done('no'); } catch { done('no'); } setTimeout(done, 1500, 'no'); });
    out.service = await navigator.serviceWorker.register('play.js').then(() => 'stays', () => 'no');
    out.away = await fetch('http://evil.test/', { mode: 'no-cors' }).then(() => 'gone', () => 'no');
    return out;
  });
  check('no script from words, no worker, no service worker, no way out', inside.ran === 0 && inside.worker === 'no' && inside.service === 'no' && inside.away === 'no', inside);

  // --- reload ---
  const large = p => p.evaluate(() => performance.getEntriesByType('resource').filter(e => e.name.endsWith('large.bin')).map(e => [e.transferSize, e.encodedBodySize]));
  const before = await large(one);
  await one.reload();
  check('a reload comes in again', (await until(one, 'in'))[0] === 'in', [await state(one), await note(one)]);
  const after = await large(one);
  check('and loads the large file once', before[0][0] >= before[0][1] && after[0][0] < 2000 && after[0][1] === before[0][1], [before, after]);

  // --- tabs ---
  const second = await ask('/address');
  const two = await tab(second);
  check('a new tab takes the seat', (await until(two, 'in'))[0] === 'in', [await state(two), await note(two)]);
  check('the old one hears why', (await until(one, 'closed 4001')).join().startsWith('closed 4001,The game goes on in another tab'), [await state(one), await note(one)]);
  await one.waitForTimeout(1200);
  check('and stops calling', await state(one) === 'closed 4001' && await state(two) === 'in', [await state(one), await state(two)]);
  await one.reload();
  check('the old one stays out after a reload', (await until(one, 'moved'))[0] === 'moved' && (await note(one)).includes('Press Enter'), [await state(one), await note(one)]);
  const [copy] = await Promise.all([context.waitForEvent('page'), two.evaluate(() => { window.open(location.href); })]);
  check('a copy of a tab takes the seat too', (await until(copy, 'in'))[0] === 'in', [await state(copy), await note(copy)]);
  check('from the tab that it was made of', (await until(two, 'closed 4001'))[0] === 'closed 4001', await state(two));
  const bare = await tab(home);
  check('a tab without a key does not come in', (await until(bare, 'no key'))[0] === 'no key', await state(bare));
  const local = await tab(await ask('/address'));
  check('the person is in once more', (await until(local, 'in'))[0] === 'in', [await state(local), await note(local)]);

  // The program of another user can answer to localhost on [::1]. A route plays it here. It read the key, and has the person's browser bring it.
  const cuckoo = await context.newPage(), nest = home.replace('127.0.0.1', 'localhost'), egg = (await ask('/address')).split('#')[1];
  check('localhost sends the person on', await cuckoo.goto(nest).then(r => r.text()).then(t => t.includes(home)), nest);
  await cuckoo.route(nest, r => r.fulfill({ contentType: 'text/html', body: 'Mine' }));
  await cuckoo.goto(nest);
  const laid = await cuckoo.evaluate(key => fetch('/enter', { method: 'POST', body: key }).then(r => r.text(), String), egg);
  check('a page at localhost gets nothing for a key', laid.includes('instead') && !laid.includes('token'), laid);

  // --- a page of somebody else ---
  const spare = await ask('/address'), spareKey = spare.split('#')[1];
  const token = await local.evaluate(() => sessionStorage.getItem('ql-token'));
  const tryAll = async (p, base) => p.evaluate(async ([base, key, token]) => {
    const got = {};
    const read = async (name, f) => { try { const r = await f(); got[name] = r.type === 'opaque' ? 'opaque' : `${r.status} ${(await r.text()).slice(0, 60)}`; } catch { got[name] = 'no'; } };
    await read('bridge.json', () => fetch(base + 'bridge.json'));
    await read('a file', () => fetch(base + 'play.js'));
    await read('a file, blind', () => fetch(base + 'play.js', { mode: 'no-cors' }));
    await read('the key', () => fetch(base + 'enter', { method: 'POST', body: key }));
    await read('the key, blind', () => fetch(base + 'enter', { method: 'POST', body: key, mode: 'no-cors' }));
    const line = u => new Promise(done => { const w = new WebSocket(u); w.onopen = () => done('open'); w.onclose = () => done('no'); });
    got['the line'] = await line(base.replace('http', 'ws') + 'ws?token=' + token);
    const load = (tag, attr) => new Promise(done => { const e = document.createElement(tag); e[attr] = base + 'play.js'; e.onload = () => done('loaded'); e.onerror = () => done('no'); document.body.append(e); setTimeout(done, 2000, 'nothing'); });
    got['as a script'] = await load('script', 'src');
    got['in a frame'] = await new Promise(done => { const f = document.createElement('iframe'); f.src = base; f.onload = () => { try { done(f.contentDocument ? 'empty' : 'closed'); } catch { done('closed'); } }; document.body.append(f); setTimeout(done, 2500, 'nothing'); });
    const w = window.open(base); await new Promise(done => setTimeout(done, 1500));
    got['through a window'] = !w || w.closed ? 'cut' : 'holds it';
    return got;
  }, [base, spareKey, token]);
  const fits = (got, wants) => Object.entries(wants).every(([k, v]) => v.test(got[k]));
  const foreign = { 'bridge.json': /^no$/, 'a file': /^no$/, 'a file, blind': /^no$/, 'the key': /^no$/, 'the key, blind': /^no$/, 'the line': /^no$/, 'as a script': /^no$/, 'through a window': /^cut$/ };
  const evil = await tab(control + '/evil');
  let got = await tryAll(evil, home);
  check('a page on another port gets nothing', fits(got, foreign), got);
  check('and cannot frame the page', !evil.frames().some(f => f !== evil.mainFrame() && f.url() === home), evil.frames().map(f => f.url()));
  const named = await tab(control.replace('127.0.0.1', 'evil.test') + '/evil');
  got = await tryAll(named, home);
  check('a page of another site gets nothing', fits(got, foreign), got);

  // A name of theirs that points here makes both one site for the browser.
  const pinned = home.replace('127.0.0.1', 'evil.test'), turned = await context.newPage();
  const answer = await turned.goto(pinned);
  check('a foreign name is refused', answer.status() === 403 && !(await turned.content()).includes('Stand-in'), answer.status());
  got = await turned.evaluate(async ([key, token]) => ({ file: (await fetch('/play.js')).status, bridge: (await fetch('/bridge.json')).status, key: (await fetch('/enter', { method: 'POST', body: key })).status,
    line: await new Promise(done => { try { const w = new WebSocket(`ws://${location.host}/ws?token=${token}`); w.onopen = () => done('open'); w.onclose = () => done('no'); } catch { done('no'); } }) }), [spareKey, token]);
  check('for everything', got.file === 403 && got.bridge === 403 && got.key === 403 && got.line === 'no', got);
  check('the person did not notice any of it', await state(local) === 'in', await state(local));
  const own = await tab(spare);
  check('and nobody used up the key', (await until(own, 'in'))[0] === 'in', [await state(own), await note(own)]);

  // --- a key that two had ---
  const thief = await tab(spare);
  check('a key works once', (await until(thief, 'used'))[0] === 'used' && (await note(thief)).includes('already'), [await state(thief), await note(thief)]);
  check('and then nobody stays in', (await until(own, 'closed 4003'))[0] === 'closed 4003', [await state(own), await note(own)]);
  // The person puts the new address into the tab that says so.
  const back = own;
  await back.goto(await ask('/address'));
  check('a new address helps, also in the same tab', (await until(back, 'in'))[0] === 'in', [await state(back), await note(back)]);

  // --- the bridge starts again, on the same port ---
  await ask('/restart');
  check('the page hears that the bridge ends', (await until(back, 'closed 1001'))[0] === 'closed 1001', [await state(back), await note(back)]);
  await back.reload();
  check('a page of an earlier start stays out', (await until(back, 'unknown'))[0] === 'unknown', [await state(back), await note(back)]);
  const anew = await tab(await ask('/address'));
  check('the new address opens at the same place', (await until(anew, 'in'))[0] === 'in' && anew.url() === home, [await state(anew), anew.url()]);
  await context.close();
  console.log(bad ? `${bad} checks failed` : 'all is well');
  process.exit(bad ? 1 : 0);
})().catch(e => { console.log('NOT OK  ' + (e.stack || e)); process.exit(1); });
