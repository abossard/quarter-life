package engine

import (
	"archive/zip"
	"bytes"
	"context"
	"crypto/sha512"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"strconv"
	"strings"
	"testing"
	"time"
)

func write(t *testing.T, path, text string, mode os.FileMode) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(text), mode); err != nil {
		t.Fatal(err)
	}
}

// script writes a program that stands in for Godot.
func script(t *testing.T, body string) string {
	t.Helper()
	if runtime.GOOS == "windows" {
		t.Skip("needs a shell")
	}
	path := filepath.Join(t.TempDir(), "godot")
	write(t, path, "#!/bin/sh\n"+body, 0o755)
	return path
}

func TestBuilds(t *testing.T) {
	seen := map[string]bool{}
	for on, b := range builds {
		if raw, err := hex.DecodeString(b.sha512); err != nil || len(raw) != sha512.Size || seen[b.sha512] {
			t.Errorf("%s has no sum of its own", on)
		}
		seen[b.sha512] = true
		if !strings.Contains(b.file, GodotVersion) || !strings.HasSuffix(b.file, ".zip") {
			t.Errorf("%s is %s", on, b.file)
		}
	}
}

func TestDownload(t *testing.T) {
	body := bytes.Repeat([]byte("godot"), 1000)
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/ok" {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Length", strconv.Itoa(len(body)))
		_, _ = w.Write(body)
	}))
	defer srv.Close()
	sum := sha512.Sum512(body)
	to := filepath.Join(t.TempDir(), "file")
	var last float64
	if err := download(context.Background(), srv.URL+"/ok", to, hex.EncodeToString(sum[:]), func(f float64) { last = f }); err != nil || last != 1 {
		t.Errorf("%v, progress %v", err, last)
	}
	if got, _ := os.ReadFile(to); !bytes.Equal(got, body) {
		t.Error("the file differs")
	}
	if err := download(context.Background(), srv.URL+"/ok", to, strings.Repeat("0", 128), func(float64) {}); !errors.Is(err, errWrongSum) {
		t.Errorf("a wrong sum: %v", err)
	}
	if err := download(context.Background(), srv.URL+"/no", to, "", func(float64) {}); err == nil {
		t.Error("a missing file is an error")
	}
}

func TestUnzip(t *testing.T) {
	pack := func(name string, mode os.FileMode) string {
		var b bytes.Buffer
		z := zip.NewWriter(&b)
		head := &zip.FileHeader{Name: name}
		head.SetMode(mode)
		w, err := z.CreateHeader(head)
		if err != nil {
			t.Fatal(err)
		}
		_, _ = w.Write([]byte("hi"))
		_ = z.Close()
		path := filepath.Join(t.TempDir(), "a.zip")
		write(t, path, b.String(), 0o600)
		return path
	}
	dir := filepath.Join(t.TempDir(), "out")
	if err := unzip(pack("App/run", 0o755), dir); err != nil {
		t.Fatal(err)
	}
	if st, err := os.Stat(filepath.Join(dir, "App", "run")); err != nil || runtime.GOOS != "windows" && st.Mode().Perm()&0o100 == 0 {
		t.Errorf("the program cannot be started: %v", err)
	}
	for name, mode := range map[string]os.FileMode{"../evil": 0o644, "/evil": 0o644, "link": os.ModeSymlink | 0o777} {
		if err := unzip(pack(name, mode), filepath.Join(t.TempDir(), "out")); err == nil {
			t.Errorf("%s with mode %s is unpacked", name, mode)
		}
	}
}

func TestFindGodot(t *testing.T) {
	ctx := context.Background()
	t.Setenv("XDG_CACHE_HOME", t.TempDir())
	t.Setenv("GODOT", "")
	right, old := script(t, "echo 4.8.stable.official.1234\n"), script(t, "echo 4.2.stable\n")
	t.Setenv("PATH", t.TempDir()+string(os.PathListSeparator)+"/bin")
	if _, err := FindGodot(ctx, ""); !errors.Is(err, ErrNoGodot) {
		t.Errorf("without one: %v", err)
	}
	if got, err := FindGodot(ctx, right); err != nil || got != right {
		t.Errorf("--godot: %q, %v", got, err)
	}
	if _, err := FindGodot(ctx, old); err == nil || !strings.Contains(err.Error(), "4.2") {
		t.Errorf("an old one: %v", err)
	}
	t.Setenv("GODOT", right)
	if got, err := FindGodot(ctx, ""); err != nil || got != right {
		t.Errorf("$GODOT: %q, %v", got, err)
	}
	t.Setenv("GODOT", "")
	t.Setenv("PATH", filepath.Dir(right)+":/bin")
	if got, err := FindGodot(ctx, ""); err != nil || got != right {
		t.Errorf("on PATH: %q, %v", got, err)
	}
}

func TestImport(t *testing.T) {
	game := t.TempDir()
	write(t, filepath.Join(game, projectFile), "x", 0o644)
	needs := func(want bool, when string) {
		t.Helper()
		if got, err := NeedsImport(game); err != nil || got != want {
			t.Errorf("%s: %t, %v", when, got, err)
		}
	}
	needs(true, "at first")

	defer func(d time.Duration) { importLook = d }(importLook)
	importLook = time.Millisecond
	// The names are Godot's own: the MD5 of res://a.ogg and so on.
	made := filepath.Join(game, ".godot", "imported")
	const quick, slow, old = "a.ogg-7db7c4c333e1f295d00ae19290888f2e.md5", "b.webp-8fc9dae7a1b71d9d15f791b8c6f7c995.md5", "c.ogg-8c4208551561324772893c6db3f43c14.md5"
	for name, how := range map[string]string{"a.ogg": "", "b.webp": "compress/mode=2\ncompress/high_quality=true\n", "c.ogg": ""} {
		write(t, filepath.Join(game, name), name, 0o644)
		write(t, filepath.Join(game, name+".import"), "[params]\n"+how, 0o644)
	}
	write(t, filepath.Join(game, "gone.png.import"), "", 0o644)
	write(t, filepath.Join(made, old), "", 0o644) // This one was made before.
	var log bytes.Buffer
	var steps []float64
	report := func(_ string, f float64) {
		if len(steps) == 0 || steps[len(steps)-1] != f {
			steps = append(steps, f)
			write(t, filepath.Join(game, ".godot", fmt.Sprint("seen", len(steps))), "", 0o644)
		}
	}
	// As the real one: it counts to 99% for the list, starts again, and the last file takes the longest.
	godot := script(t, `test -z "$TUIOS_PANE_ID" || exit 3
cd "$3/.godot" || exit 4
seen() { i=0; while [ ! -e "seen$1" ] && [ $i -lt 1000 ]; do sleep 0.01; i=$((i+1)); done; }
printf '[   0%% ] \033[90mreimport\033[39m | Preparing files to reimport...\n[  99%% ] reimport | Preparing files to reimport...\n'
seen 1
printf '[   0%% ] reimport | a.ogg\n'; echo made > "imported/`+quick+`"
seen 2
printf '[  50%% ] reimport | b.webp\n[ DONE ] reimport\n'; echo made > "imported/`+slow+`"`)
	t.Setenv("TUIOS_PANE_ID", "secret")
	if err := Import(context.Background(), godot, game, &log, report); err != nil {
		t.Fatal(err)
	}
	if !slices.Equal(steps, []float64{0, 1. / (1 + longChore), 1}) || !strings.Contains(log.String(), "a.ogg") {
		t.Errorf("steps %v, log %q", steps, log.String())
	}
	needs(false, "after the import")
	write(t, filepath.Join(game, "new.gd"), "extends Node", 0o644)
	needs(true, "after a file changed")

	if err := Import(context.Background(), script(t, "exit 1"), game, io.Discard, report); err == nil {
		t.Error("a failed import is an error")
	}
	needs(true, "after a failed import")

	ctx, cancel := context.WithTimeout(context.Background(), 100*time.Millisecond)
	defer cancel()
	if err := Import(ctx, script(t, "exec sleep 30"), game, io.Discard, report); !errors.Is(err, context.DeadlineExceeded) {
		t.Errorf("a stopped import: %v", err)
	}
}

func TestFindGame(t *testing.T) {
	root := t.TempDir()
	game := filepath.Join(root, "game")
	t.Setenv("QUARTERLIFE_GAME", "")
	if _, err := FindGame(root); err == nil {
		t.Error("a folder without a project is refused")
	}
	write(t, filepath.Join(game, projectFile), "", 0o644)
	below := filepath.Join(root, "a", "b")
	if err := os.MkdirAll(below, 0o755); err != nil {
		t.Fatal(err)
	}
	t.Chdir(below)
	got, err := FindGame("")
	if err != nil {
		t.Fatal(err)
	}
	a, _ := os.Stat(got)
	if b, _ := os.Stat(game); !os.SameFile(a, b) {
		t.Errorf("found %s", got)
	}
}

func TestLaunchHidesTheToken(t *testing.T) {
	t.Setenv("QUARTERLIFE_TOKEN", "old")
	t.Setenv("TUIOS_SOCKET", "/pane")
	l := Launch{Godot: "godot", Game: "/g", URL: "ws://x", Token: "s3cret", Windowed: true, Quality: "low"}
	cmd := l.command(context.Background(), io.Discard)
	if want := []string{"godot", "--path", "/g", "--windowed", "--", "--token-on-stdin", "--quality=low"}; !slices.Equal(cmd.Args, want) {
		t.Errorf("args %q", cmd.Args)
	}
	if !slices.Contains(cmd.Env, "QUARTERLIFE_URL=ws://x") || slices.Contains(cmd.Env, "TUIOS_SOCKET=/pane") {
		t.Error("the environment is wrong")
	}
	for _, kv := range cmd.Env {
		if strings.HasPrefix(kv, "QUARTERLIFE_TOKEN") || strings.Contains(kv, l.Token) {
			t.Errorf("the environment has %s", kv)
		}
	}
}

func TestOnlyTheGameGetsTheToken(t *testing.T) {
	// The thief comes first, as any program of the same user can on Linux.
	godot := script(t, `test ! -d /proc/self/fd || sh -c "cat < /proc/$$/fd/0" 2>/dev/null | sed 's/^/thief /'; read -r a; echo "game $a"; read -r b || echo end`)
	var said bytes.Buffer
	if err := (Launch{Godot: godot, Game: "/g", URL: "ws://x", Token: "s3cret", Log: &said}).Run(t.Context()); err != nil {
		t.Fatal(err)
	}
	if said.String() != "game s3cret\nend\n" {
		t.Errorf("the game said %q", said.String())
	}
	said.Reset()
	if err := (Launch{Godot: godot, Game: "/g", Fixture: "res://a.json", Log: &said}).Run(t.Context()); err != nil || said.String() != "game \nend\n" {
		t.Errorf("without a bridge: %q, %v", said.String(), err)
	}
}

// Quitting is no crash, whatever it takes. Everything else is one.
func TestAGameThatLeaves(t *testing.T) {
	defer func(d time.Duration) { leaveGrace = d }(leaveGrace)
	leaveGrace = 3 * time.Second // a machine that keeps what a crash leaves behind takes a while to end it
	for body, good := range map[string]bool{
		"echo " + leaving + "; exit 0":                              true,
		"echo " + leaving + "; kill -9 $$":                          true,
		"echo " + leaving + " >&2; exec sleep 60":                   true,
		"printf 'QUARTER'; sleep 0.1; echo LIFE LEAVES; kill -9 $$": true,
		"echo " + leaving + "; kill -ABRT $$":                       false,
		"echo " + leaving + "; exit 1":                              false,
		"kill -9 $$":                                                false,
		"kill -INT $$":                                              true, // Ctrl+C
		"echo He said " + leaving + "; kill -9 $$":                  false,
		"echo " + leaving + " now; kill -9 $$":                      false,
	} {
		start := time.Now()
		if err := (Launch{Godot: script(t, body), Game: "/g", Log: io.Discard}).Run(t.Context()); (err == nil) != good {
			t.Errorf("%s: %v", body, err)
		}
		if took := time.Since(start); took > 30*time.Second {
			t.Errorf("%s: took %s", body, took)
		}
	}
}

func TestTail(t *testing.T) {
	var tail Tail
	for range 3000 {
		_, _ = io.WriteString(&tail, "all is well\n")
	}
	_, _ = io.WriteString(&tail, "\x1b[31mSCRIPT ERROR: one\x1b[0m\nfine\nERROR: two\n")
	if got := tail.Errors(1); !slices.Equal(got, []string{"ERROR: two"}) {
		t.Errorf("%q", got)
	}
	if got := tail.Errors(5); len(got) != 2 || len(tail.keep) > tailSize {
		t.Errorf("%q", got)
	}
}
