// Visits the castle in a browser and looks whether it opens: visit.js FOLDER OUT [MINUTES]
// FOLDER is a web pack (tools/web.sh). Pictures and what the browser says go to OUT. It fails when a script of the game does not load, when
// the page has a fault, and when nobody has come in after MINUTES (10). It needs Playwright; BROWSER names an installed one, like chrome.
const fs = require('fs'), http = require('http'), path = require('path');
let chromium;
try { ({ chromium } = require('playwright')); } catch { ({ chromium } = require('playwright-core')); }

const [folder, out, minutes = '10'] = process.argv.slice(2);
const kinds = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.webp': 'image/webp', '.ttf': 'font/ttf' };
// Faults of the game or of the page. That the mouse can only be caught after a click is none.
const isFault = text => /SCRIPT ERROR|Failed to load script|Can't open|could not be loaded|RuntimeError/.test(text);

const wait = ms => new Promise(done => setTimeout(done, ms));   // the page's own clock stops with the page

const server = http.createServer((ask, answer) => {
  const name = path.normalize(decodeURIComponent(new URL(ask.url, 'http://x').pathname)).replace(/^\/castle\//, '/');
  const file = path.join(folder, name.endsWith('/') ? name + 'index.html' : name);
  fs.stat(file, (err, s) => {
    if (err || !s.isFile()) { answer.writeHead(404).end(); return; }
    answer.writeHead(200, { 'Content-Type': kinds[path.extname(file)] || 'application/octet-stream', 'Content-Length': s.size });
    fs.createReadStream(file).pipe(answer);
  });
});

server.listen(0, '127.0.0.1', async () => {
  fs.mkdirSync(out, { recursive: true });
  const log = fs.createWriteStream(path.join(out, 'browser.txt')), from = Date.now(), faults = [];
  let open = false;
  const say = text => { log.write(`${((Date.now() - from) / 1000).toFixed(1)} ${text}\n`); };
  const browser = await chromium.launch({ headless: false, channel: process.env.BROWSER || undefined,
    args: ['--use-gl=angle', '--use-angle=gl', '--ignore-gpu-blocklist'] });
  const page = await browser.newPage({ viewport: { width: 960, height: 540 } });
  page.on('console', m => {
    const text = m.text(); say(`${m.type()} ${text}`);
    if (text.includes('QUARTERLIFE OPEN')) open = true;
    if (isFault(text)) faults.push(text);
  });
  page.on('pageerror', e => { say(`page ${e.message}`); if (!/Pointer Lock/i.test(e.message)) faults.push(e.message); });
  page.on('crash', () => { say('the page crashed'); faults.push('the page crashed'); });
  // In a folder, as on a project's page: every path has to be a relative one.
  await page.goto(`http://127.0.0.1:${server.address().port}/castle/`);
  await page.locator('#enter').waitFor({ state: 'visible' });
  await page.screenshot({ path: path.join(out, 'gate.png') });
  await page.click('#enter');
  for (const end = from + minutes * 60000; !open && !faults.length && Date.now() < end;) await wait(500);
  if (!open && !faults.length) faults.push(`nobody came in after ${minutes} minutes`);
  if (open) {
    say('open');
    await wait(20000);
    await page.screenshot({ path: path.join(out, 'inside.png'), timeout: 120000 }).catch(e => say(`no picture: ${e.message}`));
  }
  console.log(faults.length ? `FAIL\n${faults.slice(0, 12).join('\n').slice(0, 3000)}` : `The castle opened after ${Math.round((Date.now() - from) / 1000) - 20} s.`);
  log.end();
  await Promise.race([browser.close(), wait(10000)]);
  process.exit(faults.length ? 1 : 0);
});
