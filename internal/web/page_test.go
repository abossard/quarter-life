package web

import (
	"bytes"
	"compress/gzip"
	"context"
	"encoding/json"
	"os"
	"os/exec"
	"path/filepath"
	"testing"
	"time"
)

// TestThePageInFront opens the page of the folder web in a real Chromium, with testdata/engine.js in the place of the castle: with a
// recorded evening, with the person's own TUIOS and with the demo. It needs node and Playwright.
func TestThePageInFront(t *testing.T) {
	if testing.Short() {
		t.Skip("takes a while")
	}
	if err := exec.Command("node", "-e", "require('fs').accessSync(require('playwright').chromium.executablePath())").Run(); err != nil {
		t.Skip("there is no Playwright here")
	}
	dir := filepath.Join(t.TempDir(), "web")
	write := func(name string, b []byte) {
		t.Helper()
		if err := os.WriteFile(filepath.Join(dir, filepath.FromSlash(name)), b, 0o644); err != nil {
			t.Fatal(err)
		}
	}
	if err := os.CopyFS(dir, os.DirFS("../../web")); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(filepath.Join(dir, "p"), 0o755); err != nil {
		t.Fatal(err)
	}
	engine, err := os.ReadFile("testdata/engine.js")
	if err != nil {
		t.Fatal(err)
	}
	write("engine.js", engine)
	files := []map[string]any{}
	for _, name := range []string{"index.wasm", "index.pck"} {
		var b bytes.Buffer
		z := gzip.NewWriter(&b)
		_, _ = z.Write([]byte(name))
		_ = z.Close()
		write("p/"+name, b.Bytes())
		files = append(files, map[string]any{"name": name, "bytes": len(name), "parts": []map[string]any{{"path": "p/" + name, "bytes": b.Len()}}})
	}
	list, err := json.Marshal(map[string]any{"version": "stand-in", "piece": 1 << 20, "args": []string{"--fixture=res://dev/fixtures/evening.json"}, "files": files})
	if err != nil {
		t.Fatal(err)
	}
	write(packList, list)
	pack, err := OpenPack(dir)
	if err != nil {
		t.Fatal(err)
	}
	recorded := newRig(t, func(o *Options) { o.Pack, o.Hub = pack, nil })
	own := newRig(t, func(o *Options) { o.Pack = pack })
	demo := newRig(t, func(o *Options) { o.Pack, o.Hub.Demo = pack, true })

	ctx, cancel := context.WithTimeout(t.Context(), 2*time.Minute)
	defer cancel()
	cmd := exec.CommandContext(ctx, "node", "testdata/page.js", recorded.server.Address(), own.server.Address(), demo.server.Address())
	cmd.WaitDelay = 10 * time.Second
	out, err := cmd.CombinedOutput()
	t.Logf("\n%s", out)
	if err != nil {
		t.Error(err)
	}
}
