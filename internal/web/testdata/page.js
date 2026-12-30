// page.js RECORDED OWN DEMO: what a person reads and presses on the page in front, for each of these three addresses.
const { chromium } = require('playwright');
const worlds = {
  recorded: { says: /^A recorded evening with made-up sessions/, runs: 'evening.json', after: /begins again when you come back/ },
  own: { says: /^This is your own TUIOS, live/, runs: '--bridge=ws://', after: /Your agents stay/ },
  demo: { says: /made-up crew.*Nothing of yours is touched/, runs: '--bridge=ws://', after: /The crew works on/ },
};
let bad = 0;
const check = (what, is, more) => { if (!is) bad++; console.log(is ? `ok  ${what}` : `NOT OK  ${what}: ${more}`); };

(async () => {
  const browser = await chromium.launch();
  for (const [i, [name, want]] of Object.entries(worlds).entries()) {
    const page = await browser.newPage(), note = () => page.textContent('#note');
    page.setDefaultTimeout(15000);
    const comesIn = what => page.waitForFunction(runs => document.title.startsWith('in ') && document.title.includes(runs), want.runs)
      .then(() => check(`${name}: ${what}`, true), async () => check(`${name}: ${what}`, false, `${await page.title()}, ${await note()}`));
    await page.goto(process.argv[2 + i]);
    await page.waitForFunction(() => document.getElementById('note').textContent !== '');
    check(`${name}: whose keep it is`, want.says.test(await note()), await note());
    await page.click('#enter');
    await comesIn('one click opens the gate');
    await page.evaluate(() => game.requestQuit());
    check(`${name}: the goodbye`, want.after.test(await note()), await note());
    await page.click('text=Come in again');
    await comesIn('one more click after leaving, and the gate is open again');
    await page.reload();
    await page.waitForFunction(() => document.getElementById('note').textContent !== '');
    check(`${name}: a reload of the person waits at the gate`, await page.isVisible('#enter') && await page.title() === 'Quarter-Life', await page.title());
    if (name === 'own') {
      await page.click('#enter');
      await comesIn('and comes in with the token that it kept');
      await page.evaluate(() => sessionStorage.setItem('ql-token', 'of an earlier start'));
      await page.evaluate(() => game.requestQuit());
      await page.click('text=Come in again');
      await page.waitForFunction(() => document.getElementById('note').textContent !== '' && document.getElementById('work').hidden);
      check(`${name}: a page of an earlier start stays outside and hears why`, /earlier start/.test(await note()) && !await page.isVisible('#enter'), `${await page.title()}, ${await note()}`);
    }
    await page.close();
  }
  await browser.close();
  process.exit(bad ? 1 : 0);
})().catch(e => { console.log(`NOT OK  ${e.stack || e}`); process.exit(1); });
