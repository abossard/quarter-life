// A page without a game that comes in as docs/PROTOCOL.md says, "In a browser". browser.js looks at it from outside.
{
  const show = (state, note = '') => { document.getElementById('state').textContent = state; document.getElementById('note').textContent = note; };
  const key = location.hash.slice(1);
  if (key) history.replaceState(null, '', location.pathname);

  // Which codes end the line for good. After any other one the game calls again.
  const last = [1001, 4001, 4003];
  const call = token => {
    const line = new WebSocket(`ws://${location.host}/ws?token=${encodeURIComponent(token)}`);
    line.onmessage = m => {
      const said = JSON.parse(m.data);
      if (said.type !== 'hello') return;
      line.send(JSON.stringify({ type: 'hello', v: 1, client: 'stand-in' }));
      show('in', said.token === token ? 'same token' : 'another token');
    };
    line.onclose = e => {
      show(`closed ${e.code}`, e.reason);
      if (!last.includes(e.code)) setTimeout(call, 300, token);
    };
    window.line = line;
  };

  (async () => {
    const pack = await (await fetch('pack.json')).json();
    window.pack = pack;
    let bytes = 0;
    for (const f of pack.files) for (const p of f.parts) bytes += (await (await fetch(p.path)).arrayBuffer()).byteLength;
    window.loaded = bytes;
    // Eight bytes that are an empty program: the policy has to let WebAssembly run.
    window.wasm = await WebAssembly.compile(new Uint8Array([0, 97, 115, 109, 1, 0, 0, 0])).then(() => 'runs', e => String(e));
    const bridge = await fetch('bridge.json').then(r => r.ok, () => false);
    if (!bridge) { show('demo', pack.args.join(' ')); return; }
    const mine = key || sessionStorage.getItem('ql-token');
    if (!mine) { show('no key'); return; }
    const answer = await (await fetch('enter', { method: 'POST', body: mine })).json();
    if (!answer.token) { sessionStorage.removeItem('ql-token'); show(answer.error, answer.message); return; }
    sessionStorage.setItem('ql-token', answer.token);
    call(answer.token);
  })();
}
