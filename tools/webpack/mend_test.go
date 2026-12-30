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
	test := filepath.Join(dir, "listen.js")
	if err := os.WriteFile(test, []byte(listen), 0o644); err != nil {
		t.Fatal(err)
	}
	if out, err := exec.Command(node, test, filepath.Join(dir, "index.audio.position.worklet.js")).CombinedOutput(); err != nil {
		t.Errorf("%v\n%s", err, out)
	}
}
