// Package engine finds or fetches Godot, prepares the game and runs it.
package engine

import (
	"archive/zip"
	"context"
	"crypto/sha512"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"time"
)

const (
	// GodotVersion is the release that the game is made for.
	GodotVersion = "4.8-stable"
	godotPrefix  = "4.8." // what --version starts with
	releaseURL   = "https://github.com/godotengine/godot-builds/releases/download/" + GodotVersion + "/"
	maxArchive   = 512 << 20
	maxUnpacked  = 2 << 30
	fetchTries   = 3
)

// build is one file of the official release. Its sum comes from the release's SHA512-SUMS.txt.
type build struct {
	file   string
	sha512 string
	// program is where the executable lies after unpacking.
	program string
}

var builds = map[string]build{
	"linux/amd64": {"Godot_v4.8-stable_linux.x86_64.zip",
		"3b56f9fe8f0ea24c9af9ed820d6f7897664aef4aa0fba5fa8cfc2ed6022782bba1a7a1ca69b940e680b0e942b3e154c651db1609c9eb9c96f31f2fad8352193b", "godot"},
	"linux/arm64": {"Godot_v4.8-stable_linux.arm64.zip",
		"c137be7214ece88592209cb92d9b6e23c841941a2ddd919469232cff6acd284d9122cdec958bc791277da62b0520d828c370894601cbffc087054bcfa90a289c", "godot"},
	"darwin/arm64": {"Godot_v4.8-stable_macos.arm64.zip",
		"3df1db4f3b3ecfaf9d759166e3129881a3cf88e3c2ad9190cbd6d7831c42826aa13aa468e71d83c27368c6fabd0f5689b6902ce3ce350e60a04ac081ae8991b5", "Godot.app/Contents/MacOS/Godot"},
	"darwin/amd64": {"Godot_v4.8-stable_macos.x86_64.zip",
		"17bfb243272f764d2b29e3748f102ea9a4115b8f2dd40d88b951415b996d158b70dd79f9df3236bab06084ae06123e5374b098a4f84e6b070904f17c9e9eb5f8", "Godot.app/Contents/MacOS/Godot"},
	"windows/amd64": {"Godot_v4.8-stable_win64.exe.zip",
		"77434f7784af1cdec189904028a8ba1fe491c101d95eed480f9fe09d960eb33c06bd1115b03f5ad70a644315973b869296eb1cc9b8be45940b0acce4a0dd9b7a", "godot.exe"},
	"windows/arm64": {"Godot_v4.8-stable_windows_arm64.exe.zip",
		"70659cf711e03018328042e3f615d29d7b3bdac0077c482dac47c00057eec0d2e52a5c213f0b3e53edf79223b969ae0897ead6e2d4b35585ba2ec8c74bb88afc", "godot.exe"},
}

// Progress reports how far a long job is, from 0 to 1.
type Progress func(what string, fraction float64)

// CacheDir is where everything goes that can be fetched again.
func CacheDir() (string, error) {
	if dir := os.Getenv("XDG_CACHE_HOME"); filepath.IsAbs(dir) {
		return filepath.Join(dir, "quarterlife"), nil
	}
	if runtime.GOOS == "windows" {
		dir, err := os.UserCacheDir()
		return filepath.Join(dir, "quarterlife"), err
	}
	home, err := os.UserHomeDir()
	return filepath.Join(home, ".cache", "quarterlife"), err
}

// FindGodot returns an engine of the right version that is on this machine. explicit, or $GODOT, wins over all.
func FindGodot(ctx context.Context, explicit string) (string, error) {
	for _, from := range []struct{ what, path string }{{"--godot", explicit}, {"GODOT", os.Getenv("GODOT")}} {
		if from.path == "" {
			continue
		}
		path, err := exec.LookPath(from.path)
		if err != nil {
			return "", fmt.Errorf("%s names %s, which cannot be started: %w", from.what, from.path, err)
		}
		if err := checkVersion(ctx, path); err != nil {
			return "", fmt.Errorf("%s names %s: %w", from.what, path, err)
		}
		return path, nil
	}
	var candidates []string
	if own, err := ownGodot(); err == nil {
		candidates = append(candidates, own)
	}
	for _, name := range []string{"godot", "godot4"} {
		if path, err := exec.LookPath(name); err == nil {
			candidates = append(candidates, path)
		}
	}
	if runtime.GOOS == "darwin" {
		candidates = append(candidates, "/Applications/Godot.app/Contents/MacOS/Godot")
	}
	for _, path := range candidates {
		if st, err := os.Stat(path); err == nil && !st.IsDir() && checkVersion(ctx, path) == nil {
			return path, nil
		}
	}
	return "", ErrNoGodot
}

// ErrNoGodot means that Godot has to be fetched.
var ErrNoGodot = errors.New("Godot " + GodotVersion + " is not installed") //nolint:staticcheck // A name.

func checkVersion(ctx context.Context, path string) error {
	ctx, cancel := context.WithTimeout(ctx, 20*time.Second)
	defer cancel()
	out, err := exec.CommandContext(ctx, path, "--version").Output()
	if err != nil {
		return fmt.Errorf("it does not run: %w", err)
	}
	version := strings.TrimSpace(string(out))
	if !strings.HasPrefix(version, godotPrefix) {
		return fmt.Errorf("it is Godot %s, and the game needs %s", version, GodotVersion)
	}
	return nil
}

func ownGodot() (string, error) {
	b, ok := builds[runtime.GOOS+"/"+runtime.GOARCH]
	if !ok {
		return "", fmt.Errorf("there is no official Godot build for %s/%s; build it yourself and name it with --godot", runtime.GOOS, runtime.GOARCH)
	}
	cache, err := CacheDir()
	if err != nil {
		return "", err
	}
	return filepath.Join(cache, "godot", GodotVersion, filepath.FromSlash(b.program)), nil
}

// FetchGodot downloads the official build, checks it and unpacks it into the cache.
func FetchGodot(ctx context.Context, progress Progress) (string, error) {
	path, err := ownGodot()
	if err != nil {
		return "", err
	}
	b := builds[runtime.GOOS+"/"+runtime.GOARCH]
	cache, err := CacheDir()
	if err != nil {
		return "", err
	}
	parent := filepath.Join(cache, "godot")
	if err := os.MkdirAll(parent, 0o755); err != nil {
		return "", err
	}
	// Everything happens in a folder of its own, so a second start at the same time does no harm.
	work, err := os.MkdirTemp(parent, "fetch-*")
	if err != nil {
		return "", err
	}
	defer os.RemoveAll(work)
	archive := filepath.Join(work, b.file)
	for try := 1; ; try++ {
		err = download(ctx, releaseURL+b.file, archive, b.sha512, func(f float64) { progress("Downloading Godot "+GodotVersion, f) })
		if err == nil {
			break
		}
		if try == fetchTries || ctx.Err() != nil || errors.Is(err, errWrongSum) {
			return "", fmt.Errorf("Godot could not be downloaded from %s: %w", releaseURL+b.file, err) //nolint:staticcheck // A name.
		}
		time.Sleep(time.Duration(try) * time.Second)
	}
	unpacked := filepath.Join(work, "unpacked")
	if err := unzip(archive, unpacked); err != nil {
		return "", fmt.Errorf("unpacking %s: %w", b.file, err)
	}
	if !strings.Contains(b.program, "/") {
		// The archive holds one program with the version in its name.
		plain := strings.TrimSuffix(b.file, ".zip")
		if err := os.Rename(filepath.Join(unpacked, plain), filepath.Join(unpacked, b.program)); err != nil {
			return "", err
		}
	}
	if err := os.Chmod(filepath.Join(unpacked, filepath.FromSlash(b.program)), 0o755); err != nil {
		return "", err
	}
	final := filepath.Join(parent, GodotVersion)
	if err := os.Rename(unpacked, final); err != nil {
		if checkVersion(ctx, path) == nil {
			return path, nil // Someone else was faster.
		}
		// What is there does not work.
		if err := os.RemoveAll(final); err != nil {
			return "", err
		}
		if err := os.Rename(unpacked, final); err != nil {
			return "", err
		}
	}
	if err := checkVersion(ctx, path); err != nil {
		return "", fmt.Errorf("the downloaded Godot at %s cannot be used: %w", path, err)
	}
	return path, nil
}

var errWrongSum = errors.New("the file is not the one that Godot released (its SHA-512 is wrong)")

func download(ctx context.Context, url, to, sum string, progress func(float64)) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return err
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("the server answered %s", resp.Status)
	}
	f, err := os.Create(to)
	if err != nil {
		return err
	}
	defer f.Close()
	h := sha512.New()
	m := &meter{total: resp.ContentLength, report: progress}
	n, err := io.Copy(io.MultiWriter(f, h, m), io.LimitReader(resp.Body, maxArchive+1))
	if err != nil {
		return err
	}
	if n > maxArchive {
		return errors.New("the file is far too large")
	}
	if hex.EncodeToString(h.Sum(nil)) != sum {
		return errWrongSum
	}
	return f.Close()
}

type meter struct {
	done, total int64
	shown       time.Time
	report      func(float64)
}

func (m *meter) Write(b []byte) (int, error) {
	m.done += int64(len(b))
	if m.total > 0 && (m.done >= m.total || time.Since(m.shown) > 100*time.Millisecond) {
		m.shown = time.Now()
		m.report(float64(m.done) / float64(m.total))
	}
	return len(b), nil
}

func unzip(archive, dir string) error {
	z, err := zip.OpenReader(archive)
	if err != nil {
		return err
	}
	defer z.Close()
	left := int64(maxUnpacked)
	for _, f := range z.File {
		if !filepath.IsLocal(filepath.FromSlash(f.Name)) {
			return fmt.Errorf("%q leaves the folder", f.Name)
		}
		to := filepath.Join(dir, filepath.FromSlash(f.Name))
		switch mode := f.Mode(); {
		case mode.IsDir():
			if err := os.MkdirAll(to, 0o755); err != nil {
				return err
			}
			continue
		case !mode.IsRegular():
			return fmt.Errorf("%q is not a file", f.Name)
		}
		if err := os.MkdirAll(filepath.Dir(to), 0o755); err != nil {
			return err
		}
		n, err := unzipFile(f, to, left)
		if err != nil {
			return err
		}
		left -= n
	}
	return nil
}

func unzipFile(f *zip.File, to string, limit int64) (int64, error) {
	r, err := f.Open()
	if err != nil {
		return 0, err
	}
	defer r.Close()
	mode := fs.FileMode(0o644)
	if f.Mode()&0o111 != 0 {
		mode = 0o755
	}
	w, err := os.OpenFile(to, os.O_CREATE|os.O_EXCL|os.O_WRONLY, mode)
	if err != nil {
		return 0, err
	}
	defer w.Close()
	n, err := io.Copy(w, io.LimitReader(r, limit+1))
	if err != nil {
		return n, err
	}
	if n > limit {
		return n, errors.New("the archive is far too large")
	}
	return n, w.Close()
}
