package voice

import (
	"archive/tar"
	"compress/bzip2"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"net/http"
	"os"
	"path"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"time"
)

// file is one file that a model needs, pinned by size and hash.
type file struct {
	path   string // relative to the folder of the model, with slashes
	size   int64
	sha256 string
	url    string // where to get it, unless it comes from an archive
}

// source is one place to get a model from. The files of an archive carry no url.
type source struct {
	files   []file
	archive *file // a .tar.bz2 with one top folder; path is only its name
}

// model is a folder of files. Any one source is enough, and each pins its own hashes:
// two publishers can pack the same weights differently.
type model struct {
	dir     string
	label   string // for progress
	sources []source
}

// without is the model with one file less.
func (m model) without(path string) model {
	m.sources = slices.Clone(m.sources)
	for i := range m.sources {
		s := &m.sources[i]
		s.files = slices.DeleteFunc(slices.Clone(s.files), func(x file) bool { return x.path == path })
	}
	return m
}

// errMissing means that a model is not on disk and downloads are off.
var errMissing = errors.New("model is not installed")

// fetcher downloads models. The zero value works.
type fetcher struct {
	client  *http.Client
	stall   time.Duration // gives up on a connection that is silent for this long
	backoff time.Duration // the first pause between tries
	report  func(fraction float64)
}

const maxTries = 6

// ensure returns the folder of m under root. It downloads what is missing if download is set.
func (f *fetcher) ensure(ctx context.Context, root string, m model, download bool) (string, error) {
	dir := filepath.Join(root, m.dir)
	for _, s := range m.sources {
		if installed(dir, s.files) {
			return dir, nil
		}
	}
	if !download {
		return "", fmt.Errorf("%s: %w in %s", m.label, errMissing, dir)
	}
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return "", err
	}
	unlock, err := lockDir(ctx, dir)
	if err != nil {
		return "", err
	}
	defer unlock()
	var errs []error
	for _, s := range m.sources {
		if installed(dir, s.files) { // another process was faster
			return dir, nil
		}
		if s.archive != nil {
			err = f.fromArchive(ctx, root, dir, s)
		} else {
			err = f.loose(ctx, dir, s)
		}
		if err == nil {
			stamp(dir, s.files)
			return dir, nil
		}
		if ctx.Err() != nil {
			return "", ctx.Err()
		}
		errs = append(errs, err)
	}
	return "", fmt.Errorf("%s: %w", m.label, errors.Join(errs...))
}

func (f *fetcher) loose(ctx context.Context, dir string, s source) error {
	var total, done int64
	for _, x := range s.files {
		total += x.size
	}
	for _, x := range s.files {
		dst, err := inside(dir, x.path)
		if err != nil {
			return err
		}
		if verify(dst, x) != nil {
			if err := os.MkdirAll(filepath.Dir(dst), 0o755); err != nil {
				return err
			}
			if err := f.download(ctx, x, dst, func(n int64) { f.progress(done+n, total) }); err != nil {
				return err
			}
		}
		done += x.size
		f.progress(done, total)
	}
	return nil
}

func (f *fetcher) fromArchive(ctx context.Context, root, dir string, s source) error {
	packed := filepath.Join(root, filepath.Base(dir)+".tar.bz2")
	if verify(packed, *s.archive) != nil {
		if err := f.download(ctx, *s.archive, packed, func(n int64) { f.progress(n*9/10, s.archive.size) }); err != nil {
			return err
		}
	}
	defer os.Remove(packed)
	in, err := os.Open(packed)
	if err != nil {
		return err
	}
	defer in.Close()
	if err := unpack(&ctxReader{ctx, bzip2.NewReader(in)}, dir, s.files); err != nil {
		return fmt.Errorf("unpack %s: %w", s.archive.path, err)
	}
	f.progress(1, 1)
	return nil
}

func (f *fetcher) progress(done, total int64) {
	if f.report != nil && total > 0 {
		f.report(min(1, float64(done)/float64(total)))
	}
}

// download gets x into dst. It resumes a partial file, and dst only ever appears complete and checked.
func (f *fetcher) download(ctx context.Context, x file, dst string, report func(int64)) error {
	part := dst + ".part"
	first := f.backoff
	if first == 0 {
		first = time.Second
	}
	pause := first
	var err error
	most := sizeOf(part)
	for try := 0; try < maxTries; try++ {
		if try > 0 {
			select {
			case <-ctx.Done():
				return ctx.Err()
			case <-time.After(pause):
			}
			pause *= 2
		}
		var final bool
		if final, err = f.attempt(ctx, x, part, report); err == nil {
			if err = verify(part, x); err == nil {
				return os.Rename(part, dst)
			}
			// All bytes are there and they are wrong. Start over, but do not hammer the server.
			os.Remove(part)
			try++
		}
		if ctx.Err() != nil {
			return ctx.Err()
		}
		if final {
			break
		}
		if n := sizeOf(part); n > most { // a line that drops now and then is not a broken one
			most, try, pause = n, 0, first
		}
	}
	return fmt.Errorf("download %s: %w", x.path, err)
}

// attempt makes one request. final means that another try cannot help.
func (f *fetcher) attempt(ctx context.Context, x file, part string, report func(int64)) (final bool, err error) {
	have := sizeOf(part)
	if have > x.size {
		os.Remove(part)
		have = 0
	}
	if have == x.size {
		return false, nil
	}
	stall := f.stall
	if stall == 0 {
		stall = 45 * time.Second
	}
	ctx, cancel := context.WithCancelCause(ctx)
	defer cancel(nil)
	watch := time.AfterFunc(stall, func() { cancel(errors.New("the server stopped sending")) })
	defer watch.Stop()

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, x.url, nil)
	if err != nil {
		return true, err
	}
	if have > 0 {
		req.Header.Set("Range", "bytes="+strconv.FormatInt(have, 10)+"-")
	}
	client := f.client
	if client == nil {
		client = http.DefaultClient
	}
	res, err := client.Do(req)
	if err != nil {
		return false, cause(ctx, err)
	}
	defer res.Body.Close()
	flags := os.O_CREATE | os.O_WRONLY
	switch {
	case res.StatusCode == http.StatusPartialContent && strings.HasPrefix(res.Header.Get("Content-Range"), fmt.Sprintf("bytes %d-", have)):
		flags |= os.O_APPEND
	case res.StatusCode == http.StatusOK:
		flags |= os.O_TRUNC
		have = 0
	case res.StatusCode == http.StatusRequestedRangeNotSatisfiable, res.StatusCode == http.StatusPartialContent:
		os.Remove(part)
		return false, fmt.Errorf("the server cannot resume: %s", res.Status)
	default:
		permanent := res.StatusCode >= 400 && res.StatusCode < 500 && res.StatusCode != http.StatusTooManyRequests && res.StatusCode != http.StatusRequestTimeout
		return permanent, fmt.Errorf("server says %s", res.Status)
	}
	out, err := os.OpenFile(part, flags, 0o644)
	if err != nil {
		return true, err
	}
	buf := make([]byte, 256<<10)
	for {
		n, rerr := res.Body.Read(buf)
		if n > 0 {
			watch.Reset(stall)
			if have += int64(n); have > x.size {
				out.Close()
				os.Remove(part)
				return true, fmt.Errorf("the file is larger than the %d bytes it should have", x.size)
			}
			if _, err := out.Write(buf[:n]); err != nil {
				out.Close()
				return true, err // a full disk does not get better
			}
			report(have)
		}
		if rerr != nil {
			err = rerr
			break
		}
	}
	if cerr := out.Close(); cerr != nil {
		return true, cerr
	}
	if err != io.EOF {
		return false, cause(ctx, err)
	}
	if have < x.size {
		return false, io.ErrUnexpectedEOF
	}
	return false, nil
}

// cause prefers the reason that a request was cancelled for over "context canceled".
func cause(ctx context.Context, err error) error {
	if c := context.Cause(ctx); c != nil {
		return c
	}
	return err
}

// unpack takes the wanted files, and nothing else, out of a tar stream. Each lands by its own name from
// the pinned list, never by a name from the archive, and only after its hash was checked.
func unpack(r io.Reader, dir string, want []file) error {
	left := map[string]file{}
	for _, x := range want {
		left[x.path] = x
	}
	t := tar.NewReader(r)
	for len(left) > 0 {
		h, err := t.Next()
		if err == io.EOF {
			break
		}
		if err != nil {
			return err
		}
		_, name, _ := strings.Cut(path.Clean(h.Name), "/") // drop the top folder
		x, ok := left[name]
		if !ok || h.Typeflag != tar.TypeReg {
			continue
		}
		if h.Size != x.size {
			return fmt.Errorf("%s has %d bytes, not %d", name, h.Size, x.size)
		}
		dst, err := inside(dir, x.path)
		if err != nil {
			return err
		}
		if err := writeChecked(dst, io.LimitReader(t, x.size), x); err != nil {
			return err
		}
		delete(left, name)
	}
	for name := range left {
		return fmt.Errorf("%s is not in the archive", name)
	}
	return nil
}

func writeChecked(dst string, r io.Reader, x file) error {
	if err := os.MkdirAll(filepath.Dir(dst), 0o755); err != nil {
		return err
	}
	tmp, err := os.CreateTemp(filepath.Dir(dst), ".unpack-*")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	sum := sha256.New()
	_, err = io.Copy(io.MultiWriter(tmp, sum), r)
	if cerr := tmp.Close(); err == nil {
		err = cerr
	}
	if err != nil {
		return err
	}
	if got := hex.EncodeToString(sum.Sum(nil)); got != x.sha256 {
		return fmt.Errorf("%s has the wrong hash %s", x.path, got)
	}
	return os.Rename(tmp.Name(), dst)
}

// inside joins a slash path to dir and refuses one that leaves it.
func inside(dir, name string) (string, error) {
	local := filepath.FromSlash(name)
	if !filepath.IsLocal(local) {
		return "", fmt.Errorf("unsafe path %q", name)
	}
	return filepath.Join(dir, local), nil
}

func sizeOf(name string) int64 {
	if st, err := os.Stat(name); err == nil {
		return st.Size()
	}
	return 0
}

func verify(name string, x file) error {
	st, err := os.Stat(name)
	if err != nil {
		return err
	}
	if st.Size() != x.size {
		return fmt.Errorf("%s has %d bytes, not %d", x.path, st.Size(), x.size)
	}
	in, err := os.Open(name)
	if err != nil {
		return err
	}
	defer in.Close()
	sum := sha256.New()
	if _, err := io.Copy(sum, in); err != nil {
		return err
	}
	if got := hex.EncodeToString(sum.Sum(nil)); got != x.sha256 {
		return fmt.Errorf("%s has the wrong hash %s", x.path, got)
	}
	return nil
}

// stampName marks a folder whose files were checked, so that a start does not hash 700 MB again.
const stampName = ".verified"

// stampOf changes when a pinned hash, a size or a date of modification does.
func stampOf(dir string, files []file) (string, bool) {
	sum := sha256.New()
	for _, x := range files {
		st, err := os.Stat(filepath.Join(dir, filepath.FromSlash(x.path)))
		if err != nil || st.Size() != x.size || !st.Mode().IsRegular() {
			return "", false
		}
		fmt.Fprintln(sum, x.path, x.sha256, st.Size(), st.ModTime().UnixNano())
	}
	return hex.EncodeToString(sum.Sum(nil)), true
}

func stamp(dir string, files []file) {
	if s, ok := stampOf(dir, files); ok {
		// Without a stamp the next start only takes longer.
		_ = os.WriteFile(filepath.Join(dir, stampName), []byte(s+"\n"), 0o644)
	}
}

// installed says whether dir holds exactly these files.
func installed(dir string, files []file) bool {
	want, ok := stampOf(dir, files)
	if !ok {
		return false
	}
	if got, err := os.ReadFile(filepath.Join(dir, stampName)); err == nil && strings.TrimSpace(string(got)) == want {
		return true
	}
	for _, x := range files {
		if verify(filepath.Join(dir, filepath.FromSlash(x.path)), x) != nil {
			return false
		}
	}
	stamp(dir, files)
	return true
}

// ctxReader stops a long unpack when its context ends.
type ctxReader struct {
	ctx context.Context
	r   io.Reader
}

func (c *ctxReader) Read(p []byte) (int, error) {
	if err := c.ctx.Err(); err != nil {
		return 0, err
	}
	return c.r.Read(p)
}

// lockDir keeps two processes from filling one folder at the same time.
func lockDir(ctx context.Context, dir string) (unlock func(), err error) {
	l, err := os.OpenFile(filepath.Join(dir, ".lock"), os.O_CREATE|os.O_RDWR, 0o644)
	if errors.Is(err, fs.ErrPermission) {
		return nil, fmt.Errorf("cannot write to %s: %w", dir, err)
	}
	if err != nil {
		return nil, err
	}
	for !tryLock(l) {
		select {
		case <-ctx.Done():
			l.Close()
			return nil, ctx.Err()
		case <-time.After(200 * time.Millisecond):
		}
	}
	return func() { l.Close() }, nil
}
