package web

import (
	"context"
	"crypto/rand"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"quarterlife/internal/hub"
)

// TestInChromium plays testdata/browser.js. It needs node and Playwright with its Chromium.
func TestInChromium(t *testing.T) {
	if testing.Short() {
		t.Skip("takes a while")
	}
	if err := exec.Command("node", "-e", "require('fs').accessSync(require('playwright').chromium.executablePath())").Run(); err != nil {
		t.Skip("there is no Playwright here")
	}
	dir := copyPack(t)
	large := make([]byte, 20<<20)
	_, _ = rand.Read(large)
	if err := os.WriteFile(filepath.Join(dir, "p", "large.bin"), large, 0o644); err != nil {
		t.Fatal(err)
	}
	list, err := os.ReadFile(filepath.Join(dir, packList))
	if err != nil {
		t.Fatal(err)
	}
	more := strings.Replace(string(list), `"parts":[`, fmt.Sprintf(`"parts":[{"path":"p/large.bin","bytes":%d},`, len(large)), 1)
	if err := os.WriteFile(filepath.Join(dir, packList), []byte(more), 0o644); err != nil {
		t.Fatal(err)
	}
	pack, err := OpenPack(dir)
	if err != nil {
		t.Fatal(err)
	}

	// The bridge, which starts a second time on the same port.
	said := &notes{}
	ports := filepath.Join(t.TempDir(), "ports")
	begin := func() (*Server, func()) {
		l, leave, err := Listen(ports, func(text string) { t.Log(text) })
		if err != nil {
			t.Error(err)
			return nil, func() {}
		}
		s, err := New(Options{Pack: pack, Hub: hub.New(keep{}, mute{}), Say: func(text string) { fmt.Fprintln(said, text) }}, l)
		if err != nil {
			t.Error(err)
		}
		ctx, cancel := context.WithCancel(context.Background())
		done := make(chan error, 1)
		go func(l net.Listener) { done <- s.Serve(ctx, l) }(l)
		return s, func() {
			cancel()
			if err := <-done; err != nil {
				t.Error(err)
			}
			leave()
		}
	}
	server, end := begin()
	defer func() { end() }()

	mux := http.NewServeMux()
	mux.HandleFunc("/address", func(w http.ResponseWriter, _ *http.Request) { _, _ = io.WriteString(w, server.Address()) })
	mux.HandleFunc("/restart", func(http.ResponseWriter, *http.Request) { end(); server, end = begin() })
	mux.HandleFunc("/evil", func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "text/html")
		_, _ = io.WriteString(w, "<!DOCTYPE html><title>Evil</title><p>Free mice")
	})
	control := httptest.NewServer(mux)
	defer control.Close()

	ctx, cancel := context.WithTimeout(t.Context(), 5*time.Minute)
	defer cancel()
	cmd := exec.CommandContext(ctx, "node", "testdata/browser.js", control.URL, filepath.Join(t.TempDir(), "profile"))
	cmd.WaitDelay = 10 * time.Second
	out, err := cmd.CombinedOutput()
	t.Logf("\n%s", out)
	if err != nil || strings.Contains(string(out), "NOT OK") || !strings.Contains(string(out), "all is well") {
		t.Errorf("%v", err)
	}
	t.Logf("in the terminal:\n%s", said)
}
