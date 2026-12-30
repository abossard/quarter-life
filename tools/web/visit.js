// Visits the castle in a browser and looks whether it opens: visit.js FOLDER OUT [MINUTES]
// FOLDER is a web pack (tools/web.sh). Pictures and what the browser says go to OUT. It fails when a script of the game does not load, when
// the page has a fault, and when nobody has come in after MINUTES (10). It needs Playwright; BROWSER names an installed one, like chrome.
// GAME_ARGS are more arguments for the game. PROGRAMS=FILE writes down what the graphics card had to make, for the next pack (tools/web.sh);
// --patience=900 among the arguments lets the castle look into every room for it before it opens.
// MBIT=100 lets the files come as over a line with so many million bits a second. LOOKS=0 ends the visit when the castle is open.
const fs = require('fs'), http = require('http'), path = require('path');
let chromium;
try { ({ chromium } = require('playwright')); } catch { ({ chromium } = require('playwright-core')); }

const { execSync } = require('child_process'), { Transform } = require('stream');
const [folder, out, minutes = '10'] = process.argv.slice(2);
const kinds = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.webp': 'image/webp', '.ttf': 'font/ttf' };
// Faults of the game or of the page. A lost context leaves a black page. That the mouse can only be caught after a click is none.
const isFault = text => /SCRIPT ERROR|Failed to load script|Can't open|could not be loaded|RuntimeError|same sampler location|CONTEXT_LOST|deleted object/.test(text);

const wait = ms => new Promise(done => setTimeout(done, ms));   // the page's own clock stops with the page

const mbit = Number(process.env.MBIT) || Infinity;
let free = 0;                   // when the line has done all that it was given
const line = () => new Transform({ transform(piece, _, done) {
  const now = Date.now(); free = Math.max(free, now) + piece.length / 125 / mbit; setTimeout(() => done(null, piece), free - now);
} });

const server = http.createServer((ask, answer) => {
  const name = path.posix.normalize(decodeURIComponent(new URL(ask.url, 'http://x').pathname)).replace(/^\/castle\//, '/');
  const file = path.join(folder, name.endsWith('/') ? name + 'index.html' : name);
  if (name === '/pack.json' && process.env.GAME_ARGS) {
    const pack = JSON.parse(fs.readFileSync(file)); pack.args.push(...process.env.GAME_ARGS.split(' '));
    answer.writeHead(200, { 'Content-Type': 'application/json' }).end(JSON.stringify(pack)); return;
  }
  fs.stat(file, (err, s) => {
    if (err || !s.isFile()) { answer.writeHead(404).end(); return; }
    answer.writeHead(200, { 'Content-Type': kinds[path.extname(file)] || 'application/octet-stream', 'Content-Length': s.size });
    fs.createReadStream(file).pipe(line()).pipe(answer);
  });
});

server.listen(0, '127.0.0.1', async () => {
  fs.mkdirSync(out, { recursive: true });
  const log = fs.createWriteStream(path.join(out, 'browser.txt')), from = Date.now(), faults = [];
  let open = false;
  const say = text => { if (!log.writableEnded) log.write(`${((Date.now() - from) / 1000).toFixed(1)} ${text}\n`); };
  const browser = await chromium.launch({ headless: false, channel: process.env.BROWSER || undefined,
    args: ['--ignore-gpu-blocklist', '--use-gl=angle', `--use-angle=${{ darwin: 'metal', win32: 'd3d11' }[process.platform] || 'gl'}`] });
  const page = await browser.newPage({ viewport: { width: 960, height: 540 } });
  if (process.env.PROGRAMS) await page.addInitScript(() => { addEventListener('DOMContentLoaded', () => Programs.record()); });
  page.on('console', m => {
    const text = m.text(); say(`${m.type()} ${text}`);
    if (text.includes('QUARTERLIFE OPEN')) open = true;
    if (isFault(text)) faults.push(text);
  });
  page.on('pageerror', e => { say(`page ${e.message}`); if (!/Pointer Lock/i.test(e.message)) faults.push(e.message); });
  page.on('crash', () => { say('the page crashed'); faults.push('the page crashed'); });
  await page.addInitScript(() => {
    window.drawn = 0; const next = window.requestAnimationFrame;
    window.requestAnimationFrame = f => next.call(window, t => { window.drawn++; f(t); });
    // A graphics card gives a material 16 places for pictures. A machine that draws with its processor gives 32 and hides what is too much.
    const gl = WebGL2RenderingContext.prototype, ask = gl.getParameter;
    gl.getParameter = function (what) { const n = ask.call(this, what); return what === gl.MAX_TEXTURE_IMAGE_UNITS ? Math.min(n, 16) : n; };
    // What the page waits for: calls that need an answer from the graphics card, in milliseconds.
    window.waits = {};
    for (const name of ['getShaderParameter', 'getProgramParameter', 'getUniformLocation', 'getUniformBlockIndex', 'readPixels', 'getError', 'finish', 'clientWaitSync', 'getBufferSubData', 'texImage2D', 'compressedTexImage2D', 'bufferData', 'drawElements', 'drawElementsInstanced']) {
      const call = gl[name];
      gl[name] = function (...a) { const t = performance.now(), r = call.apply(this, a); window.waits[name] = (window.waits[name] || 0) + performance.now() - t; return r; };
    }
  });
  // The memory of the page's own process, in MB.
  const memory = () => {
    try { return Math.max(...execSync('ps -Ao rss,args', { stdio: 'pipe' }).toString().split('\n').filter(l => l.includes('--type=renderer')).map(l => parseInt(l, 10))) >> 10; } catch { return 0; }
  };
  // In a folder, as on a project's page: every path has to be a relative one.
  await page.goto(`http://127.0.0.1:${server.address().port}/castle/`);
  say('graphics: ' + await page.evaluate(() => {
    const g = document.createElement('canvas').getContext('webgl2'), i = g?.getExtension('WEBGL_debug_renderer_info');
    return g ? `${g.getParameter(i ? i.UNMASKED_RENDERER_WEBGL : g.RENDERER)}, ${g.getSupportedExtensions().join(' ')}` : 'none';
  }));
  say('arguments: ' + await page.evaluate(async () => (await (await fetch('pack.json')).json()).args.join(' ')));
  await page.locator('#enter').waitFor({ state: 'visible' });
  await page.screenshot({ path: path.join(out, 'gate.png') });
  await page.click('#tour');   // it walks through the castle by itself
  // A busy page answers late or never, and nothing here may wait for it for good.
  // A picture of nearly one colour has a few thousand bytes, one of the castle some hundred thousand.
  let empty = 0;
  const picture = name => Promise.race([page.screenshot({ path: path.join(out, name), timeout: 50000 })
    .then(b => { if (b.length < 30000) { empty++; say(`${name} shows nothing`); } }).catch(e => say(`no picture: ${e.message}`)), wait(60000)]);
  const drawn = () => Promise.race([page.evaluate(() => window.drawn).catch(() => NaN), wait(60000).then(() => NaN)]);
  const programs = () => Promise.race([page.evaluate(() => `${Programs.count.asked} programs, ${Programs.count.found} of them made ahead`).catch(() => '?'), wait(60000).then(() => '?')]);
  const writeDown = async () => {
    if (!process.env.PROGRAMS) return;
    const text = await Promise.race([page.evaluate(() => Programs.write()).catch(e => say(`programs: ${e.message}`)), wait(120000)]);
    if (text) { fs.writeFileSync(process.env.PROGRAMS, text); say(`${JSON.parse(text).programs.length} programs written down, ${text.length >> 10} KB`); }
  };
  const waits = async () => say(await programs() + ', waited for: ' + await Promise.race([page.evaluate(() => Object.entries(window.waits).filter(w => w[1] > 50)
    .sort((a, b) => b[1] - a[1]).map(w => `${w[0]} ${(w[1] / 1000).toFixed(1)} s`).join(', ')).catch(() => '?'), wait(60000).then(() => '?')]));
  let minute = 0;
  for (const end = from + minutes * 60000; !open && !faults.length && Date.now() < end;) {
    await wait(5000); say(`memory ${memory()} MB`);
    if (Date.now() - from > (minute + 1) * 60000) {
      minute = Math.floor((Date.now() - from) / 60000);
      say(`${await drawn()} pictures drawn`); await waits(); await picture(`minute${String(minute).padStart(2, '0')}.png`);
    }
  }
  let result = '';
  if (!open && !faults.length) faults.push(`nobody came in after ${minutes} minutes`);
  if (open && !faults.length) {
    result = `The castle opened after ${Math.round((Date.now() - from) / 1000)} s.`;
    await waits(); await writeDown();
    // A slow machine has made only some of the list when the castle begins, but the engine must have use for those.
    const [asked, found, list] = await Promise.race([page.evaluate(async () => [Programs.count.asked, Programs.count.found, !!(await (await fetch('pack.json')).json()).programs]).catch(() => [0, 0, false]), wait(60000).then(() => [0, 0, false])]);
    if (list && asked > 50 && found < asked / 20) faults.push(`the list of programs does not fit this machine: ${found} of ${asked} were in it`);
    // The first people come after a minute and a half. With GAME_ARGS=--from=people the tour begins with them.
    const until = Date.now() + 6 * 60000; empty = 0;
    for (let i = 0; i < Number(process.env.LOOKS ?? 12) && !faults.length && Date.now() < until; i++) {
      const before = await drawn(), then = Date.now(); await wait(15000);
      result += `\n${((await drawn() - before) / (Date.now() - then) * 1000).toFixed(1)} pictures a second, ${memory()} MB`;
      await picture(`inside${String(i).padStart(2, '0')}.png`);
    }
    await waits(); await writeDown();
    if (empty > 2) faults.push(`${empty} pictures of the castle show nothing`);      // one can be the dark between two scenes
  }
  console.log(faults.length ? `FAIL\n${faults.slice(0, 12).join('\n').slice(0, 3000)}` : result);
  say(result);
  log.end();
  await Promise.race([browser.close(), wait(10000)]);
  process.exit(faults.length ? 1 : 0);
});
