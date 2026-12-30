// Does a program that was made ahead behave like one that the engine made? programs_test.js draws the same with and without web/programs.js.
// It needs Playwright and a browser that can make programs side by side; without either it says so and is content.
const fs = require('fs'), path = require('path');
let chromium;
try { ({ chromium } = require('playwright')); } catch { try { ({ chromium } = require('playwright-core')); } catch { console.log('SKIP no Playwright'); process.exit(0); } }

const lib = fs.readFileSync(path.join(__dirname, '../../web/programs.js'), 'utf8');
// What engine.js does, with the line that tools/webpack mends.
const engine = () => {
  const head = '#version 300 es\n', V = n => `${head}layout(location=0) in vec2 a;\nout vec2 u;\nuniform float size;\nvoid main(){u=a*float(${n});gl_Position=vec4(a*size,0.,1.);}`;
  const F = n => `${head}precision highp float;\nin vec2 u;\nout vec4 c;\nuniform vec4 paint;\nuniform Block { vec4 more; };\nvoid main(){c=paint+more+vec4(0.,0.,0.,float(${n}));}`;
  const P = `${head}layout(location=0) in vec2 a;\nout vec2 moved;\nvoid main(){moved=a;gl_Position=vec4(0.);}`, N = `${head}precision highp float;\nout vec4 c;\nvoid main(){c=vec4(1.);}`;
  window.run = extra => {
    const gl = document.getElementById('c').getContext('webgl2', { alpha: false, antialias: false }), programs = [], said = [];
    // Emscripten has one of its own, without a name, and goes on with what it made.
    const own = gl.createProgram();
    for (const [kind, text] of [[gl.VERTEX_SHADER, V(0)], [gl.FRAGMENT_SHADER, F(0)]]) { const s = gl.createShader(kind); gl.shaderSource(s, text); gl.compileShader(s); gl.attachShader(own, s); }
    gl.linkProgram(own); gl.useProgram(own);
    if (!gl.getUniformLocation(own, 'size')) said.push('the one without a name is gone');
    const build = (v, f, sent) => {
      const id = programs.length; programs[id] = gl.createProgram(); programs[id].name = id;
      const shaders = [[gl.VERTEX_SHADER, v], [gl.FRAGMENT_SHADER, f]].map(([kind, text]) => {
        const s = gl.createShader(kind); gl.shaderSource(s, text); gl.compileShader(s);
        if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) said.push('compile ' + gl.getShaderInfoLog(s));
        gl.attachShader(programs[id], s); return s;
      });
      if (sent) gl.transformFeedbackVaryings(programs[id], sent, gl.INTERLEAVED_ATTRIBS);
      const p = programs[id] = gl.linkProgram(programs[id]) || programs[id];
      if (!gl.getProgramParameter(p, gl.LINK_STATUS)) said.push('link ' + gl.getProgramInfoLog(p));
      shaders.forEach(s => { gl.detachShader(p, s); gl.deleteShader(s); });
      return p;
    };
    for (let i = 0; i < 6; i++) build(V(i % 3), F(i));
    build(V(0), F(0));               // the same once more
    build(P, N, ['moved']);
    if (window.lights) build(V(0), F(9).replace('out', `#define MAX_LIGHTS ${lights}\nout`));
    if (extra) { build(V(0), F(77)); build(V(99), F(1)); build(`${head}nonsense`, F(1)); }
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
    gl.bindBufferBase(gl.UNIFORM_BUFFER, 0, gl.createBuffer()); gl.bufferData(gl.UNIFORM_BUFFER, new Float32Array([0, 0.25, 0, 0]), gl.STATIC_DRAW);
    const drawn = programs.slice(0, 7).map(p => {
      gl.useProgram(p); gl.uniformBlockBinding(p, gl.getUniformBlockIndex(p, 'Block'), 0);
      gl.uniform1f(gl.getUniformLocation(p, 'size'), 1); gl.uniform4f(gl.getUniformLocation(p, 'paint'), 1, 0, 0.5, 1);
      gl.clear(gl.COLOR_BUFFER_BIT); gl.drawArrays(gl.TRIANGLES, 0, 3);
      const one = new Uint8Array(4); gl.readPixels(5, 5, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, one); return one.join(' ');
    });
    return { said, drawn, names: programs.map(p => p.name), error: gl.getError() };
  };
};

(async () => {
  const browser = await chromium.launch({ headless: false, channel: process.env.BROWSER || undefined, args: ['--ignore-gpu-blocklist', '--use-gl=angle', process.platform === 'darwin' ? '--use-angle=metal' : '--use-angle=gl'] });
  const visit = async (what, arg) => {
    const page = await browser.newPage(); await page.setContent('<canvas id=c></canvas>');
    await page.addScriptTag({ content: lib }); await page.evaluate(engine); const answer = await page.evaluate(what, arg); await page.close(); return answer;
  };
  const faults = [], same = (what, a, b) => { if (JSON.stringify(a) !== JSON.stringify(b)) faults.push(`${what}: ${JSON.stringify(a)} and not ${JSON.stringify(b)}`); };
  const plain = await visit(() => run(true));
  same('headsets', await visit(() => { Programs.watch(c); return c.getContext('webgl2').getSupportedExtensions().includes('OVR_multiview2'); }), false);
  const written = await visit(() => { Programs.record(); Programs.watch(c); run(false); Programs.open(); return Programs.write(); });
  same('programs written down', JSON.parse(written).programs.length, 7);
  const ahead = await visit(async text => { Programs.watch(c); await Programs.make(c, JSON.parse(text)); return { ...run(true), count: Programs.count }; }, written);
  const many = await visit(() => !!c.getContext('webgl2').getExtension('KHR_parallel_shader_compile'));
  if (!many) console.log('SKIP this browser makes one program after the other');
  else same('programs that were there', ahead.count, { asked: 11, found: 7 });
  // A Mac has smaller blocks of data, and the engine writes another number there.
  const large = await visit(() => { window.lights = 256; Programs.record(); Programs.watch(c); run(false); return Programs.write(); });
  const small = await visit(async text => {
    const ask = WebGL2RenderingContext.prototype.getParameter;
    WebGL2RenderingContext.prototype.getParameter = function (what) { return what === this.MAX_UNIFORM_BLOCK_SIZE ? 16384 : ask.call(this, what); };
    window.lights = 64; Programs.watch(c); await Programs.make(c, JSON.parse(text)); run(false); return Programs.count;
  }, large);
  if (many) same('programs with small blocks', small, { asked: 9, found: 8 });
  // The castle opens after three of them. The rest comes then, but not what the engine has made itself meanwhile.
  const parts = await visit(async text => {
    const from = JSON.parse(text); from.first = 3;
    Programs.watch(c); await Programs.make(c, from);
    const before = run(false), found = Programs.count.found; Programs.open(); await new Promise(done => setTimeout(done, 1200));
    return { ...before, found, count: Programs.count };
  }, written);
  if (many) same('programs that were there at the opening', parts.found, 3);
  same('what is drawn at the opening', parts.drawn, plain.drawn);
  const later = await visit(async text => {
    const from = JSON.parse(text); from.first = 0;
    Programs.watch(c); await Programs.make(c, from); Programs.open(); await new Promise(done => setTimeout(done, 1500));
    return { ...run(true), count: Programs.count };
  }, written);
  if (many) same('programs that were there after it', later.count, { asked: 11, found: 7 });
  same('what is drawn after it', [later.drawn, later.error], [plain.drawn, plain.error]);
  for (const what of ['said', 'drawn', 'names', 'error']) same(what, ahead[what], plain[what]);
  same('faults that the engine hears of', plain.said.length, 2);
  // Somebody with a slow graphics card does not wait for all of them, and hears how far it is.
  const short = await visit(async text => {
    let turns = 0; const heard = [];
    Programs.watch(c); await Programs.make(c, JSON.parse(text), { enough: () => ++turns > 2, made: (n, all) => heard.push([n, all]) });
    return { ...run(true), heard, count: Programs.count };
  }, written);
  if (many) { same('programs when time is up', short.count.found, 2); same('what one hears', short.heard, [[0, 7], [1, 7]]); }
  same('what is drawn when time is up', [short.drawn, short.error], [plain.drawn, plain.error]);
  await browser.close();
  console.log(faults.length ? `FAIL\n${faults.join('\n')}` : `ok, ${ahead.count.found} of ${ahead.count.asked} were there`);
  process.exit(faults.length ? 1 : 0);
})();
