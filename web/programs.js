// The graphics card runs small programs, and the castle has hundreds. The engine makes each one when it needs it and waits for it, one
// after the other. A browser can make many side by side, if nobody waits. So the pack brings the texts of those that a visit before this
// one needed (tools/web/visit.js writes them down). They are made while the castle still loads, and the engine finds them done.
// A text that is not among them, because the card wants another one, is made as ever. The contract is docs/PROTOCOL.md, "The web pack".
const Programs = (() => {
  const kept = new Map();       // what is made and not asked for yet, by its texts
  const known = new Set();      // every text among them
  const count = { asked: 0, found: 0 };
  let written = null;           // what the engine asks for, when somebody wants to know

  const key = (vertex, fragment, sent) => `${vertex}\0${fragment}\0${sent || ''}`;

  // Puts itself between the engine and the graphics card, for all that has to do with making programs.
  const between = gl => {
    const real = Object.getPrototypeOf(gl);
    const make = shader => {
      if (!shader.waits) return;
      shader.waits = false;
      real.shaderSource.call(gl, shader, shader.text); real.compileShader.call(gl, shader);
    };
    gl.shaderSource = (shader, text) => { shader.text = text; };
    gl.compileShader = shader => { shader.waits = true; if (!known.has(shader.text)) make(shader); };
    gl.getShaderParameter = (shader, what) => shader.waits && what === gl.COMPILE_STATUS ? true : real.getShaderParameter.call(gl, shader, what);
    gl.getShaderInfoLog = shader => shader.waits ? '' : real.getShaderInfoLog.call(gl, shader);
    gl.attachShader = (program, shader) => { (program.parts ||= []).push(shader); real.attachShader.call(gl, program, shader); };
    gl.detachShader = (program, shader) => { if (!program.early) real.detachShader.call(gl, program, shader); };
    gl.transformFeedbackVaryings = (program, names, how) => { program.sent = [how, ...names].join(' '); real.transformFeedbackVaryings.call(gl, program, names, how); };
    // Gives back the program that is there already, for the engine to use from now on. engine.js is mended to take it (tools/webpack).
    gl.linkProgram = program => {
      const parts = program.parts || [], text = kind => parts.find(s => s.kind === kind)?.text || '';
      const texts = [text(gl.VERTEX_SHADER), text(gl.FRAGMENT_SHADER), program.sent || ''], mine = kept.get(key(...texts));
      count.asked++;
      written?.programs.push(texts);
      if (mine) {
        kept.delete(key(...texts)); count.found++;
        for (const k of Object.keys(program)) if (!(k in mine)) mine[k] = program[k];
        real.deleteProgram.call(gl, program);
        return mine;
      }
      parts.forEach(make);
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

  // from: { context, lines, texts: [[number of a line, ...], ...], programs: [[text, text, what it sends back], ...] }
  const make = async (canvas, from) => {
    const gl = canvas.getContext('webgl2', from.context);
    if (!gl) return;
    // A text may only name what is switched on. The engine switches on the same later, all but these.
    for (const name of gl.getSupportedExtensions() || []) if (!/lose_context|debug/.test(name)) gl.getExtension(name);
    if (!gl.getExtension('KHR_parallel_shader_compile')) return;    // It would only be the same wait at another time.
    const texts = from.texts.map(t => t.map(n => from.lines[n]).join('\n')), shaders = new Map();
    const shader = (n, kind) => {
      const name = `${kind} ${n}`;
      if (!shaders.has(name)) {
        const s = real.createShader.call(gl, kind);
        real.shaderSource.call(gl, s, texts[n]); real.compileShader.call(gl, s);
        shaders.set(name, s);
      }
      return shaders.get(name);
    };
    let since = performance.now();
    for (const [vertex, fragment, sent] of from.programs) {
      const name = key(texts[vertex], texts[fragment], sent);
      if (kept.has(name)) continue;
      const program = real.createProgram.call(gl);
      program.early = true;
      real.attachShader.call(gl, program, shader(vertex, gl.VERTEX_SHADER));
      real.attachShader.call(gl, program, shader(fragment, gl.FRAGMENT_SHADER));
      if (sent) { const [how, ...names] = sent.split(' '); real.transformFeedbackVaryings.call(gl, program, names, Number(how)); }
      real.linkProgram.call(gl, program);      // Nobody asks how it went. Who asks has to wait.
      kept.set(name, program); known.add(texts[vertex]).add(texts[fragment]);
      if (performance.now() - since > 8) { await new Promise(done => setTimeout(done)); since = performance.now(); }
    }
    for (const s of shaders.values()) real.deleteShader.call(gl, s);
  };

  // The texts are long and much the same, so every line is kept once.
  const write = () => {
    const lines = new Map(), texts = new Map(), number = (all, what, value) => { if (!all.has(what)) all.set(what, [all.size, value]); return all.get(what)[0]; };
    const text = t => number(texts, t, texts.has(t) ? null : t.split('\n').map(l => number(lines, l)));
    const programs = new Map(written.programs.map(p => [key(...p), p]));
    const list = [...programs.values()].map(([v, f, sent]) => sent ? [text(v), text(f), sent] : [text(v), text(f)]);
    return JSON.stringify({ context: written.context, lines: [...lines.keys()], texts: [...texts.values()].map(t => t[1]), programs: list });
  };

  return { watch, make, count, record: () => { written = { context: null, programs: [] }; }, write };
})();
