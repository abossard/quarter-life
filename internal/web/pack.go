// Package web serves the game to the person's browser, as docs/PROTOCOL.md describes under "In a browser".
package web

import (
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path"
	"path/filepath"
	"runtime"
	"strings"
)

const (
	packList = "pack.json"
	page     = "index.html"
	// maxList is far more than a real list has.
	maxList = 4 << 20
)

// howToGet ends the errors about a pack that is not there.
const howToGet = "Make one with tools/web.sh in a checkout of Quarter-Life, or name the folder of a finished one with --pack."

// FindPack returns the folder of the web pack. It looks at explicit, $QUARTERLIFE_WEB, a folder "web" beside the program,
// and build/web of the checkout that the program or the current folder is in, if that belongs to the person.
func FindPack(explicit string) (string, error) {
	for _, from := range []struct{ what, dir string }{{"--pack", explicit}, {"QUARTERLIFE_WEB", os.Getenv("QUARTERLIFE_WEB")}} {
		if from.dir == "" {
			continue
		}
		if !isPack(from.dir) {
			return "", fmt.Errorf("%s names %s, and there is no web pack there (no %s with an %s).\n%s", from.what, from.dir, packList, page, howToGet)
		}
		return filepath.Abs(from.dir)
	}
	var places []string
	if exe, err := os.Executable(); err == nil {
		if real, err := filepath.EvalSymlinks(exe); err == nil {
			exe = real
		}
		bin := filepath.Dir(exe)
		places = append(places, filepath.Join(bin, "web"), filepath.Join(bin, "..", "share", "quarterlife", "web"))
		places = append(places, checkout(bin)...)
	}
	var theirs string
	if dir, err := os.Getwd(); err == nil {
		for _, dir := range checkout(dir) {
			// Everybody can put a checkout into a folder above the current one, such as /tmp.
			build := filepath.Dir(dir)
			if mine(filepath.Join(filepath.Dir(build), "go.mod")) && mine(build) && mine(dir) {
				places = append(places, dir)
			} else if isPack(dir) {
				theirs = "\nThe one in " + dir + " belongs to another user of this machine. Name it with --pack if you trust them."
			}
		}
	}
	for _, dir := range places {
		if isPack(dir) {
			return filepath.Abs(dir)
		}
	}
	return "", errors.New("the game for the browser, the web pack, was not found.\n" + howToGet + theirs)
}

func isPack(dir string) bool {
	for _, name := range []string{packList, page} {
		if st, err := os.Stat(filepath.Join(dir, name)); err != nil || !st.Mode().IsRegular() {
			return false
		}
	}
	return true
}

// checkout gives build/web of the checkout that dir is in. Only of ours: a page from any other folder would act as the person.
func checkout(dir string) []string {
	for {
		if b, err := os.ReadFile(filepath.Join(dir, "go.mod")); err == nil && strings.HasPrefix(string(b), "module quarterlife\n") {
			return []string{filepath.Join(dir, "build", "web")}
		}
		up := filepath.Dir(dir)
		if up == dir {
			return nil
		}
		dir = up
	}
}

// Pack is a folder with the game for a browser.
type Pack struct {
	Dir     string
	Version string
	root    *os.Root
}

// OpenPack checks that the pack in dir is complete.
func OpenPack(dir string) (*Pack, error) {
	real, err := filepath.EvalSymlinks(dir)
	if err != nil {
		return nil, err
	}
	root, err := os.OpenRoot(real)
	if err != nil {
		return nil, err
	}
	p := &Pack{Dir: dir, root: root}
	if err := errors.Join(p.private(), p.complete()); err != nil {
		_ = root.Close()
		return nil, fmt.Errorf("the web pack in %s cannot be used: %w", dir, err)
	}
	return p, nil
}

// private refuses files that other people could change. What the page does, it does as the person.
func (p *Pack) private() error {
	if runtime.GOOS == "windows" {
		return nil // The bits say nothing there.
	}
	return fs.WalkDir(p.root.FS(), ".", func(name string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		st, err := d.Info()
		if err != nil {
			return err
		}
		if d.Type()&fs.ModeSymlink == 0 && st.Mode().Perm()&0o002 != 0 {
			return fmt.Errorf("everybody on this machine can write to %s in it (chmod -R o-w takes that away)", name)
		}
		return nil
	})
}

func (p *Pack) complete() error {
	b, err := p.read(packList)
	if err != nil {
		return err
	}
	var list struct {
		Version string
		Files   []struct {
			Name  string
			Parts []struct {
				Path  string
				Bytes int64
			}
		}
	}
	if err := json.Unmarshal(b, &list); err != nil {
		return fmt.Errorf("%s: %w", packList, err)
	}
	for _, f := range list.Files {
		for _, part := range f.Parts {
			file, st, err := p.open(part.Path)
			if err != nil {
				return fmt.Errorf("it is not complete, %s is missing", part.Path)
			}
			_ = file.Close()
			if st.Size() != part.Bytes {
				return fmt.Errorf("it is not complete, %s has %d bytes and not %d", part.Path, st.Size(), part.Bytes)
			}
		}
	}
	p.Version = list.Version
	return nil
}

func (p *Pack) read(name string) ([]byte, error) {
	f, _, err := p.open(name)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	return io.ReadAll(io.LimitReader(f, maxList))
}

// withArgs gives the list of the pack with other arguments for a game without a bridge.
func (p *Pack) withArgs(args []string) ([]byte, error) {
	b, err := p.read(packList)
	if err != nil {
		return nil, err
	}
	var list map[string]json.RawMessage
	if err := json.Unmarshal(b, &list); err != nil {
		return nil, err
	}
	if list["args"], err = json.Marshal(args); err != nil {
		return nil, err
	}
	return json.Marshal(list)
}

// open opens a file by its path in the pack. The root keeps every link and every ".." from leading out of it.
func (p *Pack) open(name string) (*os.File, fs.FileInfo, error) {
	missing := &fs.PathError{Op: "open", Path: name, Err: fs.ErrNotExist}
	if !fs.ValidPath(name) || strings.HasPrefix(name, ".") || strings.Contains(name, "/.") || strings.ContainsAny(name, "\\:\x00") {
		return nil, nil, missing
	}
	// Opening a pipe would wait for its other end.
	if st, err := p.root.Stat(name); err != nil || !st.Mode().IsRegular() {
		return nil, nil, missing
	}
	f, err := p.root.Open(name)
	if err != nil {
		return nil, nil, missing
	}
	st, err := f.Stat()
	if err != nil || !st.Mode().IsRegular() {
		_ = f.Close()
		return nil, nil, missing
	}
	return f, st, nil
}

// types are the only ones that are served. The system's own table differs from machine to machine, and nothing is guessed.
var types = map[string]string{
	".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".css": "text/css; charset=utf-8",
	".json": "application/json", ".wasm": "application/wasm", ".txt": "text/plain; charset=utf-8",
	".webp": "image/webp", ".png": "image/png", ".jpg": "image/jpeg", ".svg": "image/svg+xml", ".ico": "image/x-icon",
	".ttf": "font/ttf", ".otf": "font/otf", ".woff2": "font/woff2", ".ogg": "audio/ogg", ".mp3": "audio/mpeg", ".wav": "audio/wav",
}

func typeOf(name string) string {
	if t, ok := types[strings.ToLower(path.Ext(name))]; ok {
		return t
	}
	return "application/octet-stream"
}
