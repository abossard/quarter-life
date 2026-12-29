package voice

import (
	"archive/tar"
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"maps"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

func hashOf(b []byte) string {
	s := sha256.Sum256(b)
	return hex.EncodeToString(s[:])
}

func pin(path string, body []byte, url string) file {
	return file{path: path, size: int64(len(body)), sha256: hashOf(body), url: url}
}

var big = bytes.Repeat([]byte("quarter life "), 60_000)

func serve(t *testing.T, h http.HandlerFunc) string {
	t.Helper()
	s := httptest.NewServer(h)
	t.Cleanup(s.Close)
	return s.URL
}

func content(b []byte) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		http.ServeContent(w, r, "", time.Time{}, bytes.NewReader(b))
	}
}

func quick() fetcher { return fetcher{backoff: time.Millisecond, stall: 5 * time.Second} }

func noParts(t *testing.T, root string) {
	t.Helper()
	filepath.WalkDir(root, func(p string, _ os.DirEntry, _ error) error {
		if strings.HasSuffix(p, ".part") || strings.Contains(p, ".unpack-") || strings.HasSuffix(p, ".bz2") {
			t.Errorf("%s was left behind", p)
		}
		return nil
	})
}

func TestEnsureDownloadsOnce(t *testing.T) {
	var hits atomic.Int32
	url := serve(t, func(w http.ResponseWriter, r *http.Request) { hits.Add(1); content(big)(w, r) })
	m := model{dir: "m", label: "test model", sources: []source{{files: []file{pin("a.bin", big, url+"/a"), pin("deep/b.bin", big, url+"/b")}}}}
	root := t.TempDir()
	f := quick()
	if _, err := f.ensure(t.Context(), root, m, false); !errors.Is(err, errMissing) {
		t.Fatalf("without downloads: %v", err)
	}
	var last float64
	f.report = func(p float64) {
		if p < last || p > 1 {
			t.Errorf("progress goes from %v to %v", last, p)
		}
		last = p
	}
	for range 2 {
		dir, err := f.ensure(t.Context(), root, m, true)
		if err != nil {
			t.Fatal(err)
		}
		if got, _ := os.ReadFile(filepath.Join(dir, "deep", "b.bin")); !bytes.Equal(got, big) {
			t.Fatal("wrong content")
		}
	}
	if hits.Load() != 2 || last != 1 {
		t.Errorf("%d requests, progress ended at %v", hits.Load(), last)
	}
	noParts(t, root)

	// A file that was damaged later is noticed and fetched again.
	f.report = nil
	name := filepath.Join(root, "m", "a.bin")
	bad := bytes.Clone(big)
	bad[7] ^= 1
	os.WriteFile(name, bad, 0o644)
	os.Chtimes(name, time.Now(), time.Now().Add(time.Hour))
	if _, err := f.ensure(t.Context(), root, m, true); err != nil {
		t.Fatal(err)
	}
	if got, _ := os.ReadFile(name); !bytes.Equal(got, big) || hits.Load() != 3 {
		t.Errorf("the damaged file was not repaired (%d requests)", hits.Load())
	}
}

func TestDownloadResumes(t *testing.T) {
	var ranges []string
	cuts := 3
	url := serve(t, func(w http.ResponseWriter, r *http.Request) {
		ranges = append(ranges, r.Header.Get("Range"))
		if cuts > 0 { // send a piece, then drop the connection
			cuts--
			start := 0
			fmt.Sscanf(r.Header.Get("Range"), "bytes=%d-", &start)
			w.Header().Set("Content-Length", fmt.Sprint(len(big)-start))
			if start > 0 {
				w.Header().Set("Content-Range", fmt.Sprintf("bytes %d-%d/%d", start, len(big)-1, len(big)))
				w.WriteHeader(http.StatusPartialContent)
			}
			w.Write(big[start : start+100_000])
			w.(http.Flusher).Flush()
			panic(http.ErrAbortHandler)
		}
		content(big)(w, r)
	})
	dst := filepath.Join(t.TempDir(), "a.bin")
	f := quick()
	if err := f.download(t.Context(), pin("a.bin", big, url), dst, func(int64) {}); err != nil {
		t.Fatal(err)
	}
	if got, _ := os.ReadFile(dst); !bytes.Equal(got, big) {
		t.Fatal("wrong content")
	}
	if len(ranges) != 4 || ranges[0] != "" || ranges[3] != "bytes=300000-" {
		t.Errorf("ranges: %q", ranges)
	}
}

func TestDownloadResumesAfterRestart(t *testing.T) {
	dst := filepath.Join(t.TempDir(), "a.bin")
	os.WriteFile(dst+".part", big[:500_000], 0o644) // from a process that was killed
	got := ""
	url := serve(t, func(w http.ResponseWriter, r *http.Request) { got = r.Header.Get("Range"); content(big)(w, r) })
	f := quick()
	if err := f.download(t.Context(), pin("a.bin", big, url), dst, func(int64) {}); err != nil {
		t.Fatal(err)
	}
	if got != "bytes=500000-" {
		t.Errorf("range %q", got)
	}

	// A server without ranges sends everything again.
	os.Remove(dst)
	os.WriteFile(dst+".part", big[:500_000], 0o644)
	url = serve(t, func(w http.ResponseWriter, r *http.Request) { w.Write(big) })
	if err := f.download(t.Context(), pin("a.bin", big, url), dst, func(int64) {}); err != nil {
		t.Fatal(err)
	}
}

func TestDownloadRefuses(t *testing.T) {
	evil := bytes.Clone(big)
	evil[1000] ^= 1
	var hits atomic.Int32
	for name, h := range map[string]http.HandlerFunc{
		"wrong content":  content(evil),
		"too long":       content(append(bytes.Clone(big), 'x')),
		"too short":      content(big[:1000]),
		"not found":      http.NotFound,
		"a login page":   func(w http.ResponseWriter, _ *http.Request) { fmt.Fprint(w, "<html>please sign in</html>") },
		"broken for now": func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusServiceUnavailable) },
	} {
		t.Run(name, func(t *testing.T) {
			hits.Store(0)
			url := serve(t, func(w http.ResponseWriter, r *http.Request) { hits.Add(1); h(w, r) })
			root := t.TempDir()
			f := quick()
			m := model{dir: "m", label: "test model", sources: []source{{files: []file{pin("a.bin", big, url)}}}}
			_, err := f.ensure(t.Context(), root, m, true)
			if err == nil {
				t.Fatal("it was accepted")
			}
			if _, serr := os.Stat(filepath.Join(root, "m", "a.bin")); serr == nil {
				t.Error("the bad file is in place")
			}
			if n := hits.Load(); n > 2*maxTries {
				t.Errorf("%d requests", n)
			}
			t.Log(err)
		})
	}
}

func TestDownloadStall(t *testing.T) {
	stop := make(chan struct{})
	t.Cleanup(func() { close(stop) })
	first := true
	url := serve(t, func(w http.ResponseWriter, r *http.Request) {
		if first {
			first = false
			w.Header().Set("Content-Length", fmt.Sprint(len(big)))
			w.Write(big[:1000])
			w.(http.Flusher).Flush()
			select {
			case <-r.Context().Done():
			case <-stop:
			}
			return
		}
		content(big)(w, r)
	})
	f := fetcher{backoff: time.Millisecond, stall: 100 * time.Millisecond}
	if err := f.download(t.Context(), pin("a.bin", big, url), filepath.Join(t.TempDir(), "a.bin"), func(int64) {}); err != nil {
		t.Fatal(err)
	}
}

func TestDownloadCancel(t *testing.T) {
	ctx, cancel := context.WithCancel(t.Context())
	url := serve(t, func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Length", fmt.Sprint(len(big)))
		w.Write(big[:1000])
		w.(http.Flusher).Flush()
		cancel()
		<-r.Context().Done()
	})
	f := quick()
	start := time.Now()
	err := f.download(ctx, pin("a.bin", big, url), filepath.Join(t.TempDir(), "a.bin"), func(int64) {})
	if !errors.Is(err, context.Canceled) || time.Since(start) > 2*time.Second {
		t.Errorf("%v after %v", err, time.Since(start))
	}
}

func TestEnsureFallsBackToTheSecondSource(t *testing.T) {
	packed, _ := base64.StdEncoding.DecodeString(smallArchive)
	url := serve(t, func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/m.tar.bz2" {
			content(packed)(w, r)
			return
		}
		http.NotFound(w, r)
	})
	hello, deep := []byte("hello\n"), []byte("deep\n")
	archive := pin("m.tar.bz2", packed, url+"/m.tar.bz2")
	m := model{dir: "m", label: "test model", sources: []source{
		{files: []file{pin("other.txt", hello, url+"/gone")}},
		{archive: &archive, files: []file{pin("hello.txt", hello, ""), pin("sub/deep.txt", deep, "")}},
	}}
	root := t.TempDir()
	f := quick()
	dir, err := f.ensure(t.Context(), root, m, true)
	if err != nil {
		t.Fatal(err)
	}
	if got, _ := os.ReadFile(filepath.Join(dir, "sub", "deep.txt")); !bytes.Equal(got, deep) {
		t.Errorf("got %q", got)
	}
	if _, err := os.Stat(filepath.Join(dir, "extra.txt")); err == nil {
		t.Error("a file that nobody asked for was unpacked")
	}
	noParts(t, root)
}

// smallArchive is m/{hello.txt,extra.txt,sub/deep.txt} as tar.bz2, because Go cannot write bzip2.
const smallArchive = "QlpoOTFBWSZTWTVBAywAAQJ7hMmQIEBAAf+AEhF2Rt5AAACAiDAA2AYZGmmmRhMjBNAYMMjTTTIwmRgmgMCKQmp6mFGmTQw1DNJtTXQDAxfYmlHaQAxUFHhc8ODIvE3pkXFMEsJuSFAkry/e1BuTukknS7PvEBsbArz6GeeCvWEr6zkmaRRJk0jcm+EhOKcWzcmRSs4Odkmlbi19SL2pa9LUB9zkng89exoaFKREjwdqakTLxMxKmaYmSaJ6JibE1YTVJHlkaptcC9QP8XckU4UJA1QQMsA="

// Somebody who has the first voice model from a version that had only this one, and no connection.
func TestOldVoiceModelStillSpeaks(t *testing.T) {
	const nowhere = "http://127.0.0.1:1/"
	now := voiceModel
	defer func() { voiceModel = now }()
	voiceModel = model{dir: "m", label: "model", sources: []source{{files: []file{
		pin("big.onnx", []byte("weights"), nowhere), pin(britishVoice, []byte("a few bytes"), nowhere),
	}}}}
	e := newEngine(t.Context(), Options{Dir: t.TempDir()})
	put := func(name, text string) {
		t.Helper()
		name = filepath.Join(e.opt.Dir, "m", filepath.FromSlash(name))
		if err := os.MkdirAll(filepath.Dir(name), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(name, []byte(text), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	if _, _, err := e.getVoice(func() {}); !errors.Is(err, errMissing) {
		t.Errorf("a model that is not there: %v", err)
	}
	put("big.onnx", "weights")
	if dir, both, err := e.getVoice(func() {}); err != nil || both || dir != filepath.Join(e.opt.Dir, "m") {
		t.Errorf("an old model: %q, %v, %v", dir, both, err)
	}
	put(britishVoice, "a few bytes")
	if _, both, err := e.getVoice(func() {}); err != nil || !both {
		t.Errorf("a whole model: %v, %v", both, err)
	}
	put("big.onnx", "broken!")
	if _, _, err := e.getVoice(func() {}); err == nil {
		t.Error("a broken model was accepted")
	}
}

func TestUnpackIsSafe(t *testing.T) {
	body := []byte("payload")
	good := pin("ok.txt", body, "")
	pack := func(headers ...tar.Header) *bytes.Buffer {
		var b bytes.Buffer
		w := tar.NewWriter(&b)
		for _, h := range headers {
			h.Mode = 0o644
			if h.Typeflag == tar.TypeReg {
				h.Size = int64(len(body))
			}
			if err := w.WriteHeader(&h); err != nil {
				t.Fatal(err)
			}
			if h.Typeflag == tar.TypeReg {
				w.Write(body)
			}
		}
		w.Close()
		return &b
	}
	outside := t.TempDir()
	dir := filepath.Join(outside, "in")
	os.MkdirAll(dir, 0o755)

	// Names that climb out are not in the list, so they are skipped.
	err := unpack(pack(
		tar.Header{Name: "m/../../escape.txt", Typeflag: tar.TypeReg}, tar.Header{Name: "/etc/escape.txt", Typeflag: tar.TypeReg},
		tar.Header{Name: "m/ok.txt", Typeflag: tar.TypeSymlink, Linkname: "/etc/passwd"},
		tar.Header{Name: "m/ok.txt", Typeflag: tar.TypeReg},
	), dir, []file{good})
	if err != nil {
		t.Fatal(err)
	}
	if st, err := os.Lstat(filepath.Join(dir, "ok.txt")); err != nil || !st.Mode().IsRegular() {
		t.Errorf("ok.txt: %v %v", st, err)
	}
	if _, err := os.Stat(filepath.Join(outside, "escape.txt")); err == nil {
		t.Error("a file escaped")
	}

	// Even a list that is wrong itself cannot write outside.
	escape := pin("../escape.txt", body, "")
	if err := unpack(pack(tar.Header{Name: "m/x/../../../escape.txt", Typeflag: tar.TypeReg}, tar.Header{Name: "../../escape.txt", Typeflag: tar.TypeReg}), dir, []file{escape}); err == nil {
		t.Error("an unsafe path was accepted")
	}
	for _, p := range []string{"../a", "/a", "a/../../b", ""} {
		if got, err := inside(dir, p); err == nil {
			t.Errorf("inside(%q) = %q", p, got)
		}
	}
	bad := good
	bad.sha256 = hashOf([]byte("other"))
	if err := unpack(pack(tar.Header{Name: "m/ok.txt", Typeflag: tar.TypeReg}), t.TempDir(), []file{bad}); err == nil {
		t.Error("a wrong hash was accepted")
	}
	if err := unpack(pack(), t.TempDir(), []file{good}); err == nil {
		t.Error("a missing file was accepted")
	}
}

func TestEnsureTwoAtOnce(t *testing.T) {
	var hits atomic.Int32
	url := serve(t, func(w http.ResponseWriter, r *http.Request) {
		hits.Add(1)
		time.Sleep(50 * time.Millisecond)
		content(big)(w, r)
	})
	m := model{dir: "m", label: "test model", sources: []source{{files: []file{pin("a.bin", big, url)}}}}
	root := t.TempDir()
	var wg sync.WaitGroup
	for range 4 {
		wg.Go(func() {
			f := quick()
			if _, err := f.ensure(t.Context(), root, m, true); err != nil {
				t.Error(err)
			}
		})
	}
	wg.Wait()
	if hits.Load() != 1 {
		t.Errorf("%d downloads", hits.Load())
	}
}

// The pinned lists themselves: every file has a full hash, a safe path and, if it is loose, an address.
// The runtime reads the pronunciation data of the voice model that it opens first, and uses it for both. A part that
// is missing there would end the program when the other model speaks.
func TestVoiceModelsShareTheirData(t *testing.T) {
	data := func(m model, source int) map[string]string {
		out := map[string]string{}
		for _, f := range m.sources[source].files {
			if strings.Contains(f.path, "espeak-ng-data/") {
				out[f.path] = f.sha256
			}
		}
		return out
	}
	want := data(voiceModel, 0)
	if len(want) == 0 {
		t.Fatal("no data")
	}
	for _, m := range []model{voiceModel, accentModel} {
		for i := range m.sources {
			if got := data(m, i); !maps.Equal(got, want) {
				t.Errorf("%s, source %d has other data", m.dir, i)
			}
		}
	}
}

func TestModelLists(t *testing.T) {
	for _, m := range []model{voiceModel, accentModel, vadModel, earsModel, lightEarsModel} {
		if len(m.sources) == 0 || m.dir == "" || m.label == "" {
			t.Errorf("model %q is not complete", m.dir)
		}
		for i, s := range m.sources {
			all := s.files
			if s.archive != nil {
				all = append([]file{*s.archive}, all...)
			}
			for j, x := range all {
				if len(x.sha256) != 64 || x.size <= 0 {
					t.Errorf("%s: source %d: %s is not pinned", m.dir, i, x.path)
				}
				if _, err := inside("x", x.path); err != nil {
					t.Error(err)
				}
				if loose := s.archive == nil || j == 0; loose != strings.HasPrefix(x.url, "https://") {
					t.Errorf("%s: %s has the address %q", m.dir, x.path, x.url)
				}
			}
		}
	}
}
