package main

import (
	"archive/zip"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"testing"

	"quarterlife/internal/engine"
)

// While the page is busy, a sound that plays leaves one letter and not hundreds; afterwards the position is right to the sample.
const listen = `
let Made; const sent = [];
globalThis.AudioWorkletProcessor = class { constructor() { this.port = { postMessage: m => sent.push(m), onmessage: null }; } };
globalThis.registerProcessor = (_name, c) => { Made = c; };
require(process.argv[2]);
const p = new Made(), is = (what, a, b) => { if (a !== b) { console.log(what + ': ' + a + ' instead of ' + b); process.exit(1); } };
const play = (times, id, scale = 1) => { for (let i = 0; i < times; i++) p.process([[new Float32Array(128)]], [], { id: [id], scale: [scale] }); };
const total = id => sent.filter(m => m[0] === id).reduce((n, m) => n + m[1], 0);
play(4000, 7); is('letters while nobody listens', sent.length, 1);
p.port.onmessage({ data: 0 }); play(1, 7); is('position', total(7), 4001 * 128);
for (let i = 0; i < 40; i++) { play(1, 7); p.port.onmessage({ data: 0 }); }
is('letters while somebody listens', sent.length, 12);
play(3, 7); sent.length = 0;                              // the node goes to another sound before its last letter was heard
play(4, 9, 0.5); is('the next sound', total(9), 4 * 64); is('of the old one', total(7), 0);
for (let i = 0; i < 9; i++) p.process([[]], [], { id: [9], scale: [1] });
is('letters without a sound', sent.length, 1);
`

// A microphone that comes after the key went up, or twice, is closed at once.
const late = `
const js = require('fs').readFileSync(process.argv[2], 'utf8'), cut = (from, to) => { const a = js.indexOf(from); return js.slice(a, js.indexOf(to, a)); };
const waiting = [], open = new Set();
Object.defineProperty(globalThis, 'navigator', { value: { mediaDevices: { getUserMedia: () => new Promise(done => waiting.push(done)) } } });
const hand = async () => { const track = { stop: () => open.delete(track) }; open.add(track); waiting.shift()({ getTracks: () => [track] }); await null; await null; };
const GodotRuntime = { error: (...e) => { throw e; } };
const GodotAudio = { driver: { get_node: () => 0 }, ctx: { createMediaStreamSource: stream => ({ mediaStream: stream, connect() {}, disconnect() {} }) } };
eval('GodotAudio.create_input = ' + cut('function(callback){if(GodotAudio.input)', ',close_async:'));
const { start, stop } = eval('(() => {' + cut('function _godot_audio_input_start', 'function _godot_audio_is_available') + 'return { start: _godot_audio_input_start, stop: _godot_audio_input_stop }; })()');
const is = (what, n) => { if (open.size !== n) { console.log(what + ': ' + open.size + ' open'); process.exit(1); } };
(async () => {
  start(); await hand(); is('while the key is down', 1); stop(); is('afterwards', 0);
  start(); stop(); await hand(); is('too late', 0);
  start(); stop(); start(); await hand(); await hand(); is('two at once', 1); stop(); is('at the end', 0);
})();
`

func TestMends(t *testing.T) {
	cache, err := engine.CacheDir()
	if err != nil {
		t.Fatal(err)
	}
	z, err := zip.OpenReader(filepath.Join(cache, "godot", engine.GodotVersion, template))
	if err != nil {
		t.Skip("the web template is not here: ", err)
	}
	defer z.Close()
	dir := t.TempDir()
	for to, from := range map[string]string{"engine.js": "godot.js", "index.audio.position.worklet.js": "godot.audio.position.worklet.js"} {
		f, err := z.Open(from)
		if err != nil {
			t.Fatal(err)
		}
		b, err := io.ReadAll(f)
		f.Close()
		if err != nil {
			t.Fatal(err)
		}
		if b, err = mend(to, b); err != nil {
			t.Fatal(err)
		}
		if _, err = mend(to, b); err == nil {
			t.Error(to, "was mended twice")
		}
		if err := os.WriteFile(filepath.Join(dir, to), b, 0o644); err != nil {
			t.Fatal(err)
		}
	}
	node, err := exec.LookPath("node")
	if err != nil {
		t.Skip("no node")
	}
	if out, err := exec.Command(node, "--check", filepath.Join(dir, "engine.js")).CombinedOutput(); err != nil {
		t.Errorf("%v\n%s", err, out)
	}
	for name, one := range map[string][2]string{"listen.js": {listen, "index.audio.position.worklet.js"}, "late.js": {late, "engine.js"}} {
		test := filepath.Join(dir, name)
		if err := os.WriteFile(test, []byte(one[0]), 0o644); err != nil {
			t.Fatal(err)
		}
		if out, err := exec.Command(node, test, filepath.Join(dir, one[1])).CombinedOutput(); err != nil {
			t.Errorf("%s: %v\n%s", name, err, out)
		}
	}
}
