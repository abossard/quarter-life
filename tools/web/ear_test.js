// Does the microphone stay closed when nobody listens, and does it get its turn while a key is held? ear_test.js lets web/play.js ask a
// browser that is only pretended.
const fs = require('fs'), path = require('path'), vm = require('vm');
const text = fs.readFileSync(path.join(__dirname, '../../web/play.js'), 'utf8');
const wait = ms => new Promise(done => setTimeout(done, ms));

// A page with nothing but a microphone. answer(yes) is what the person clicks; permission what the browser says of itself, '' for nothing.
const page = permission => {
  const questions = [], tracks = [];
  const thing = () => new Proxy(function () {}, { get: (_, k) => k === 'then' ? undefined : k === Symbol.toPrimitive ? () => '' : thing(), apply: () => thing(), set: () => true });
  const navigator = { mediaDevices: { getUserMedia: () => new Promise((yes, no) => questions.push([yes, no])) },
    permissions: { query: () => permission ? Promise.resolve({ state: permission }) : Promise.reject(new TypeError('unknown')) } };
  const pictures = [];
  const window = Object.assign(new EventTarget(), { navigator, requestAnimationFrame: draw => pictures.push(draw) });
  vm.runInNewContext(text, { window, navigator, document: thing(), location: { hash: '', pathname: '/' }, history: thing(), sessionStorage: thing(), matchMedia: thing(), Programs: thing(),
    fetch: () => Promise.reject(new Error('no server')), setTimeout, clearTimeout, console, Promise, performance, MessageChannel });
  const got = [];
  return { ear: window.Ear, got, questions, window, pictures, tracks, open: () => tracks.filter(t => t.on).length,
    engine: () => navigator.mediaDevices.getUserMedia({ audio: true }).then(s => got.push(s), e => got.push(e.name)),
    answer: async what => {
      const [yes, no] = questions.shift();
      if (what !== true) no(Object.assign(new Error(what), { name: what }));
      else { const track = Object.assign(new EventTarget(), { on: true, stop() { this.on = false; } }); tracks.push(track); yes({ getTracks: () => [track] }); }
      await wait(5);
    } };
};

(async () => {
  const faults = [], same = (what, a, b) => { if (a !== b) faults.push(`${what}: ${a} and not ${b}`); };
  let p = page('granted');
  p.ear.listen(true); p.engine(); await wait(5); same('allowed long ago, but asking', p.ear.state, 'opening');
  await p.answer(true); same('while the key is down', p.open(), 1); same('for the engine', p.got.length, 1); same('state', p.ear.state, 'on');
  p.ear.listen(false); same('after the key', p.open(), 0); same('state after the key', p.ear.state, '');

  p.ear.listen(true); p.engine(); await p.answer(true); p.tracks[0].dispatchEvent(new Event('ended')); same('the end of an old one', p.ear.state, 'on');
  p.tracks[1].dispatchEvent(new Event('ended')); same('pulled out', p.ear.state, 'gone');
  p.ear.listen(true); p.engine(); await p.answer(true); same('after it was pulled out', p.ear.state, 'on');

  p = page('prompt');
  p.ear.listen(true); p.engine(); await wait(5); same('the question', p.ear.state, 'asking');
  p.ear.listen(false); await p.answer(true); same('a late yes', p.open(), 0); same('a late yes for the engine', p.got.length, 0); same('state after a late yes', p.ear.state, '');
  p.ear.listen(true); p.engine(); await p.answer(true); same('the next key', p.open(), 1); same('the next key for the engine', p.got.length, 1);

  p = page('prompt');
  p.ear.listen(true); p.engine(); p.ear.listen(false); p.ear.listen(true); p.engine(); same('questions for two keys', p.questions.length, 1);
  await p.answer(true); same('open after two keys', p.open(), 1); same('answers after two keys', p.got.length, 1);

  for (const [name, state] of [['NotAllowedError', 'refused'], ['NotFoundError', 'none'], ['NotReadableError', 'broken']]) {
    p = page('prompt'); p.ear.listen(true); p.engine(); await p.answer(name); same(name, p.ear.state, state); same(`${name} for the engine`, p.got[0], name);
  }
  for (const [permission, state] of [['prompt', 'asking'], ['', 'asking'], ['granted', 'opening']]) {
    p = page(permission); p.ear.listen(true); p.engine(); if (permission !== 'prompt') await wait(5);
    let told; p.window.addEventListener('blur', () => told = p.ear.state);
    p.window.dispatchEvent(new Event('blur')); same(`the window goes, permission '${permission}'`, told, state);
  }
  p = page(''); p.ear.listen(true); p.engine(); await wait(5); same('a browser that says nothing, at once', p.ear.state, 'opening');
  await wait(800); same('a browser that says nothing, later', p.ear.state, 'asking');

  p = page('granted'); p.window.requestAnimationFrame(() => {}); same('pictures asked for at once', p.pictures.length, 1);
  p.window.dispatchEvent(Object.assign(new Event('keydown'), { repeat: true })); p.window.requestAnimationFrame(() => {});
  same('pictures before the other work, with a held key', p.pictures.length, 1);
  await wait(20); same('pictures after it', p.pictures.length, 2);
  console.log(faults.length ? `FAIL\n${faults.join('\n')}` : 'ok');
  process.exit(faults.length ? 1 : 0);
})();
