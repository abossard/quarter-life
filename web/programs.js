// The graphics card runs small programs, and the castle has hundreds. The engine makes each one when it needs it and waits for it, one
// after the other. A browser can make many side by side, if nobody waits. So the pack brings the texts of those that a visit before this
// one needed (tools/web/visit.js writes them down). They are made while the castle still loads, and the engine finds them done. Those that
// were asked for only after the castle had opened come after that, one now and then, so that nobody waits for them at the gate.
// A text that is not among them, because the card wants another one, is made as ever. The contract is docs/PROTOCOL.md, "The web pack".
const Programs = (() => {
  // How many are made side by side. The engine waits behind all that have been asked for, and a browser takes a graphics card that does
  // not answer for a while for dead: with hundreds in the queue, a slow Mac lost the picture before the first one was drawn.
  const AT_ONCE = Math.min(Math.max(navigator.hardwareConcurrency || 4, 4), 12);
  const kept = new Map();       // what is made and not asked for yet, by the sums of its texts
  const known = new Set();      // the sum of every text among them. The texts themselves would be 100 MB
  const had = new Set();        // what the engine has asked for
  const count = { asked: 0, found: 0 };
  let written = null;           // what the engine asks for, when somebody wants to know

  const key = (vertex, fragment, sent) => `${vertex} ${fragment} ${sent || ''}`;
  // 53 bits, by the public domain function cyrb53. Nobody chooses these texts but we, so nobody tries to hit another one's sum.
  const sum = text => {
    let a = 0xdeadbeef, b = 0x41c6ce57;
    for (let i = 0; i < text.length; i++) { const c = text.charCodeAt(i); a = Math.imul(a ^ c, 2654435761); b = Math.imul(b ^ c, 1597334677); }
    a = Math.imul(a ^ (a >>> 16), 2246822507) ^ Math.imul(b ^ (b >>> 13), 3266489909); b = Math.imul(b ^ (b >>> 16), 2246822507) ^ Math.imul(a ^ (a >>> 13), 3266489909);
    return 4294967296 * (2097151 & b) + (a >>> 0);
  };

  // Puts itself between the engine and the graphics card, for all that has to do with making programs.
  const between = gl => {
    const real = Object.getPrototypeOf(gl);
    // For headsets, which the castle does not know. Where it is missing, as on a Mac, the engine writes one more line into every text, and
    // the list of another machine would be of no use. So nobody has it.
    gl.getSupportedExtensions = () => (real.getSupportedExtensions.call(gl) || []).filter(name => name !== 'OVR_multiview2');
    const make = shader => {
      if (!shader.waits) return;
      shader.waits = false;
      real.shaderSource.call(gl, shader, shader.text); real.compileShader.call(gl, shader);
    };
    gl.shaderSource = (shader, text) => { shader.text = text; shader.sum = sum(text); };
    gl.compileShader = shader => { shader.waits = true; if (!known.has(shader.sum)) make(shader); };
    gl.getShaderParameter = (shader, what) => shader.waits && what === gl.COMPILE_STATUS ? true : real.getShaderParameter.call(gl, shader, what);
    gl.getShaderInfoLog = shader => shader.waits ? '' : real.getShaderInfoLog.call(gl, shader);
    gl.attachShader = (program, shader) => { (program.parts ||= []).push(shader); real.attachShader.call(gl, program, shader); };
    gl.detachShader = (program, shader) => { if (!program.early) real.detachShader.call(gl, program, shader); };
    gl.transformFeedbackVaryings = (program, names, how) => { program.sent = [how, ...names].join(' '); real.transformFeedbackVaryings.call(gl, program, names, how); };
    // Gives back the program that is there already, for the engine to use from now on. engine.js is mended to take it (tools/webpack).
    gl.linkProgram = program => {
      const parts = program.parts || [], part = kind => parts.find(s => s.kind === kind);
      if (program.name === undefined) {
        // Not the engine's own: emscripten makes one that puts the finished picture on the page, and does not take another for it.
        for (const s of parts) make(s);
        real.linkProgram.call(gl, program);
        return undefined;
      }
      const vertex = part(gl.VERTEX_SHADER), fragment = part(gl.FRAGMENT_SHADER), name = key(vertex?.sum, fragment?.sum, program.sent), mine = kept.get(name);
      count.asked++; had.add(name);
      written?.programs.set(name, [vertex?.text, fragment?.text, program.sent]);
      if (mine) {
        kept.delete(name); count.found++;
        for (const s of parts) s.text = '';      // The engine keeps its shaders for ever, and never links one twice.
        for (const k of Object.keys(program)) if (!(k in mine)) mine[k] = program[k];
        real.deleteProgram.call(gl, program);
        return mine;
      }
      for (const s of parts) { make(s); s.text = ''; }
      real.linkProgram.call(gl, program);
      return undefined;
    };
    gl.createShader = kind => { const shader = real.createShader.call(gl, kind); if (shader) shader.kind = kind; return shader; };
    return real;
  };

  let real = null;
  // From now on every context of this canvas has it. Also without any texts, so that a visit can write them down.
  const watch = canvas => {
    const ask = canvas.getContext;
    canvas.getContext = (kind, how) => {
      const gl = ask.call(canvas, kind, how);
      if (gl && kind === 'webgl2' && !real) { real = between(gl); if (written) written.context = gl.getContextAttributes(); }
      return gl;
    };
  };

  let rest = null;              // makes what the opening does not need
  // The castle is open.
  const open = () => {
    if (written) written.first = written.programs.size;
    rest?.().catch(e => console.warn('programs:', e)); rest = null;
  };

  // from: { context, first, lines, texts: [[number of a line, ...], ...], programs: [[text, text, what it sends back], ...] }
  // It ends when the first ones are done, or when enough() says so. made(how many, of how many) hears how far it is.
  const make = async (canvas, from, { enough = () => false, made = () => {} } = {}) => {
    const gl = canvas.getContext('webgl2', from.context);
    if (!gl) return;
    // A text may only name what is switched on. The engine switches on the same later, all but these.
    for (const name of gl.getSupportedExtensions() || []) if (!/lose_context|debug/.test(name)) gl.getExtension(name);
    const beside = gl.getExtension('KHR_parallel_shader_compile');
    if (!beside) return;      // It would only be the same wait at another time.
    // With small blocks of data, as on a Mac, the engine reckons with fewer lights on flat pictures. The list comes from a machine with large ones.
    const small = gl.getParameter(gl.MAX_UNIFORM_BLOCK_SIZE) < 65536, lines = from.lines.map(l => small && l === '#define MAX_LIGHTS 256' ? '#define MAX_LIGHTS 64' : l);
    // Those in the making. One that the engine has taken meanwhile is its own affair.
    const making = new Map(), turn = ms => new Promise(done => setTimeout(done, ms));
    const fewer = async most => {
      for (;;) {
        for (const [name, p] of making) if (kept.get(name) !== p || real.getProgramParameter.call(gl, p, beside.COMPLETION_STATUS_KHR)) making.delete(name);
        if (making.size <= most || gl.isContextLost()) return;
        await turn(2);
      }
    };
    const shaders = new Map();
    const shader = (n, kind) => {
      const name = `${kind} ${n}`;
      if (!shaders.has(name)) {
        const s = real.createShader.call(gl, kind), text = from.texts[n].map(line => lines[line]).join('\n');
        real.shaderSource.call(gl, s, text); real.compileShader.call(gl, s);
        s.sum = sum(text); shaders.set(name, s);
      }
      return shaders.get(name);
    };
    const one = ([vertex, fragment, sent]) => {
      const first = shader(vertex, gl.VERTEX_SHADER), second = shader(fragment, gl.FRAGMENT_SHADER), name = key(first.sum, second.sum, sent);
      if (kept.has(name) || had.has(name)) return false;
      const program = real.createProgram.call(gl);
      program.early = true;
      real.attachShader.call(gl, program, first); real.attachShader.call(gl, program, second);
      if (sent) { const [how, ...names] = sent.split(' '); real.transformFeedbackVaryings.call(gl, program, names, Number(how)); }
      real.linkProgram.call(gl, program);      // Nobody asks how it went. Who asks has to wait.
      kept.set(name, program); known.add(first.sum).add(second.sum); making.set(name, program);
      return true;
    };
    const first = from.first ?? from.programs.length;
    let next = 0, since = performance.now();
    for (; next < first && !enough() && !gl.isContextLost(); next++) {
      one(from.programs[next]); made(next, first);
      if (making.size >= AT_ONCE) { await fewer(AT_ONCE - 1); since = performance.now(); }
      else if (performance.now() - since > 8) { await turn(0); since = performance.now(); }
    }
    rest = async () => {
      for (const p of from.programs.slice(next)) if (one(p)) { await turn(100); await fewer(0); }
      for (const s of shaders.values()) real.deleteShader.call(gl, s);
    };
    if (!enough()) await fewer(0);
  };

  // The texts are long and much the same, so every line is kept once.
  const write = () => {
    const lines = new Map(), texts = new Map(), number = (all, what, value) => { if (!all.has(what)) all.set(what, [all.size, value]); return all.get(what)[0]; };
    const text = t => number(texts, t, texts.has(t) ? null : t.split('\n').map(l => number(lines, l)));
    const list = [...written.programs.values()].map(([v, f, sent]) => sent ? [text(v), text(f), sent] : [text(v), text(f)]);
    return JSON.stringify({ context: written.context, first: written.first, lines: [...lines.keys()], texts: [...texts.values()].map(t => t[1]), programs: list });
  };

  return { watch, make, open, count, record: () => { written = { context: null, programs: new Map() }; }, write };
})();
