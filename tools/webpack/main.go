// Command webpack makes the web pack: the game as a folder of files that any web server can hand to a browser.
// Start it with tools/web.sh. What the folder holds stands in docs/PROTOCOL.md, "In a browser".
package main

import (
	"archive/zip"
	"bytes"
	"compress/gzip"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"io/fs"
	"net/http"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"time"

	"quarterlife/internal/engine"
)

const (
	templates    = "https://github.com/godotengine/godot-builds/releases/download/" + engine.GodotVersion + "/Godot_v" + engine.GodotVersion + "_export_templates.tpz"
	template     = "web_nothreads_release.zip"
	templateSum  = "db4f4b1b66353f7e33e0f190dc2e608e50970a1995e8ad9628e8d2852e57105a"
	partSize     = 20 << 20 // of the packed stream
	budget       = 204 << 20
	exportPreset = `[preset.0]
name="Web"
platform="Web"
runnable=true
export_filter="all_resources"
include_filter="*.json, *.txt"
exclude_filter=""
script_export_mode=2
[preset.0.options]
custom_template/release=%q
variant/thread_support=false
variant/extensions_support=false
vram_texture_compression/for_desktop=true
vram_texture_compression/for_mobile=false
`
)

type part struct {
	Path  string `json:"path"`
	Bytes int    `json:"bytes"`
}

type file struct {
	Name  string `json:"name"`
	Type  string `json:"type"`
	Bytes int64  `json:"bytes"`
	Parts []part `json:"parts"`
}

type pack struct {
	Version string   `json:"version"`
	Piece   int      `json:"piece"`
	Args    []string `json:"args"`
	Files   []file   `json:"files"`
	// The programs of the graphics card, if a visit wrote them down.
	Programs *part `json:"programs,omitempty"`
}

func main() {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	defer stop()
	if err := run(ctx); err != nil {
		fmt.Fprintln(os.Stderr, "webpack:", err)
		os.Exit(1)
	}
}

func run(ctx context.Context) error {
	root := flag.String("root", ".", "the checkout")
	godot := flag.String("godot", "", "Godot 4.8; without it the one that quarterlife uses, which is fetched when there is none")
	version := flag.String("version", "dev", "what the pack is called")
	fixture := flag.String("fixture", "res://dev/fixtures/evening.json", "the evening that the demo plays")
	programs := flag.String("programs", "", "the programs of the graphics card that tools/web/visit.js wrote down, if there are any")
	flag.Parse()
	out := flag.Arg(0)
	// Godot works in the folder of the game, so what it gets must not depend on ours.
	at, err := filepath.Abs(*root)
	if err != nil {
		return err
	}
	*root = at
	if out == "" {
		return errors.New("say where the pack goes")
	}
	if entries, err := os.ReadDir(out); err == nil && len(entries) > 0 {
		if _, err := os.Stat(filepath.Join(out, "pack.json")); err != nil {
			return fmt.Errorf("%s has other things in it", out)
		}
	}
	// First the engine: its folder is made anew when it is fetched, and the template lies in there.
	program, err := engine.FindGodot(ctx, *godot)
	if errors.Is(err, engine.ErrNoGodot) {
		fmt.Println("Fetching Godot", engine.GodotVersion)
		program, err = engine.FetchGodot(ctx, func(string, float64) {})
	}
	if err != nil {
		return err
	}
	zipped, err := fetchTemplate(ctx)
	if err != nil {
		return err
	}
	work := filepath.Join(*root, "build", "web-src")
	fmt.Println("Copying the game with smaller pictures")
	if err := mirror(filepath.Join(*root, "game"), work); err != nil {
		return err
	}
	if err := os.WriteFile(filepath.Join(work, "export_presets.cfg"), fmt.Appendf(nil, exportPreset, zipped), 0o644); err != nil {
		return err
	}
	last := -1
	if err := engine.Import(ctx, program, work, io.Discard, func(_ string, f float64) {
		if p := int(f*10) * 10; p != last {
			last = p
			fmt.Printf("Preparing: %d%%\n", p)
		}
	}); err != nil {
		return err
	}
	raw, err := os.MkdirTemp(filepath.Join(*root, "build"), "export-")
	if err != nil {
		return err
	}
	defer os.RemoveAll(raw)
	fmt.Println("Exporting")
	if err := export(ctx, program, work, filepath.Join(raw, "index.html")); err != nil {
		return err
	}
	terms, err := licences(ctx, program, *root, raw)
	if err != nil {
		return err
	}
	if err := write(*root, raw, out, *version, *fixture, *programs); err != nil {
		return err
	}
	return os.WriteFile(filepath.Join(out, "licences.txt"), terms, 0o644)
}

// licences puts together what whoever passes the pack on has to pass on with it: our licence, whose the parts are, and Godot's.
func licences(ctx context.Context, godot, root, work string) ([]byte, error) {
	var out bytes.Buffer
	add := func(title, file string) error {
		b, err := os.ReadFile(file)
		if err != nil {
			return err
		}
		fmt.Fprintf(&out, "%[1]s\n%[2]s\n%[1]s\n\n%[3]s\n\n\n", strings.Repeat("=", 100), title, bytes.TrimSpace(b))
		return nil
	}
	if err := errors.Join(add("Quarter-Life", filepath.Join(root, "LICENSE")), add("Overview. The page contains what lies in the folder game, and Godot", filepath.Join(root, "NOTICE.md"))); err != nil {
		return nil, err
	}
	err := filepath.WalkDir(filepath.Join(root, "game"), func(p string, d fs.DirEntry, err error) error {
		switch {
		case err != nil:
			return err
		case d.Name() == ".godot":
			return fs.SkipDir
		case d.Name() != "CREDITS.txt" && !strings.HasSuffix(d.Name(), "-OFL.txt"):
			return nil
		}
		rel, _ := filepath.Rel(root, p)
		return add(filepath.ToSlash(rel), p)
	})
	if err != nil {
		return nil, err
	}
	ctx, cancel := context.WithTimeout(ctx, time.Minute)
	defer cancel()
	of := filepath.Join(work, "godot.txt")
	if said, err := exec.CommandContext(ctx, godot, "--headless", "--script", filepath.Join(root, "tools", "webpack", "licences.gd"), "--", of).CombinedOutput(); err != nil {
		return nil, fmt.Errorf("Godot does not tell its licences (%w):\n%s", err, said) //nolint:staticcheck // A name.
	}
	if err := add("Godot Engine "+engine.GodotVersion, of); err != nil {
		return nil, err
	}
	return out.Bytes(), nil
}

// --- Godot's template -------------------------------------------------------------------------------------------------------

// far reads a file on a web server where it is asked to. The archive of all templates has 1.4 GB, and we need 10 MB of it.
// The reader of the archive asks for a few kilobytes at a time, so every request brings a larger block that lasts for a while.
type far struct {
	ctx   context.Context
	url   string
	size  int64
	block []byte
	from  int64
}

const block = 4 << 20

func (f *far) ReadAt(p []byte, at int64) (int, error) {
	n := 0
	for n < len(p) {
		if at >= f.size {
			return n, io.EOF
		}
		if at < f.from || at >= f.from+int64(len(f.block)) {
			b := make([]byte, min(block, f.size-at))
			if _, err := f.fetch(b, at); err != nil {
				return n, err
			}
			f.block, f.from = b, at
		}
		c := copy(p[n:], f.block[at-f.from:])
		n, at = n+c, at+int64(c)
	}
	return n, nil
}

func (f *far) fetch(p []byte, at int64) (int, error) {
	end := at + int64(len(p))
	req, err := http.NewRequestWithContext(f.ctx, http.MethodGet, f.url, nil)
	if err != nil {
		return 0, err
	}
	req.Header.Set("Range", fmt.Sprintf("bytes=%d-%d", at, end-1))
	res, err := http.DefaultClient.Do(req)
	if err != nil {
		return 0, err
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusPartialContent {
		return 0, fmt.Errorf("%s: %s", f.url, res.Status)
	}
	return io.ReadFull(res.Body, p)
}

func fetchTemplate(ctx context.Context) (string, error) {
	cache, err := engine.CacheDir()
	if err != nil {
		return "", err
	}
	to := filepath.Join(cache, "godot", engine.GodotVersion, template)
	if b, err := os.ReadFile(to); err == nil && sum(b) == templateSum {
		return to, nil
	}
	fmt.Println("Loading Godot's web template (10 MB)")
	ctx, cancel := context.WithTimeout(ctx, 5*time.Minute)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodHead, templates, nil)
	if err != nil {
		return "", err
	}
	res, err := http.DefaultClient.Do(req)
	if err != nil {
		return "", err
	}
	res.Body.Close()
	if res.StatusCode != http.StatusOK || res.ContentLength <= 0 {
		return "", fmt.Errorf("%s: %s", templates, res.Status)
	}
	// The address after all redirects, so that not every piece asks its way again.
	z, err := zip.NewReader(&far{ctx: ctx, url: res.Request.URL.String(), size: res.ContentLength}, res.ContentLength)
	if err != nil {
		return "", err
	}
	in, err := z.Open("templates/" + template)
	if err != nil {
		return "", err
	}
	defer in.Close()
	b, err := io.ReadAll(io.LimitReader(in, 64<<20))
	if err != nil {
		return "", err
	}
	if sum(b) != templateSum {
		return "", errors.New("the web template is not the one that was released")
	}
	if err := os.MkdirAll(filepath.Dir(to), 0o755); err != nil {
		return "", err
	}
	return to, os.WriteFile(to, b, 0o644)
}

func sum(b []byte) string {
	s := sha256.Sum256(b)
	return hex.EncodeToString(s[:])
}

// --- the game, made smaller -------------------------------------------------------------------------------------------------

var sizeLimit = regexp.MustCompile(`(?m)^process/size_limit=\d+$`)

// limitFor says how large a picture may be on the web. Colours matter more than bumps, and what one stands on more than what
// stands on a shelf. Pictures of the interface stay sharp.
func limitFor(path string) int {
	name := strings.ToLower(filepath.Base(path))
	fine := !strings.Contains(name, "nor") && !strings.Contains(name, "arm") && !strings.Contains(name, "rough") && !strings.Contains(name, "metal")
	switch {
	case strings.HasPrefix(path, "ui/"):
		return 0
	case strings.HasPrefix(path, "assets/materials/"):
		if fine {
			return 1024
		}
		return 512
	case strings.HasPrefix(path, "assets/hdri/"):
		return 1024
	case path == "characters/age/lines.webp": // two squares, one above the other
		return 512
	case strings.HasPrefix(path, "characters/age/"): // wrinkles and grey hair, drawn over the pictures of the people
		return 256
	case fine:
		return 512
	}
	return 256
}

func leftOut(path string, dir bool) bool {
	base := filepath.Base(path)
	if dir {
		return base == ".godot" || base == "tests" || base == "dev2" || base == "dev" && path != "dev"
	}
	// Of the tools only what the evening is played from.
	return strings.HasPrefix(path, "dev/") && !strings.HasPrefix(path, "dev/fixtures/") && !strings.HasPrefix(path, "dev/film/voices/") || path == "export_presets.cfg"
}

// mirror makes a copy that keeps what did not change, with the time of it, so that Godot prepares only what is new.
func mirror(from, to string) error {
	keep := map[string]bool{"export_presets.cfg": true}
	err := filepath.WalkDir(from, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		rel, _ := filepath.Rel(from, p)
		rel = filepath.ToSlash(rel)
		if rel == "." {
			return os.MkdirAll(to, 0o755)
		}
		if leftOut(rel, d.IsDir()) {
			if d.IsDir() {
				return fs.SkipDir
			}
			return nil
		}
		keep[rel] = true
		target := filepath.Join(to, rel)
		if d.IsDir() {
			return os.MkdirAll(target, 0o755)
		}
		if !d.Type().IsRegular() {
			return nil
		}
		b, err := os.ReadFile(p)
		if err != nil {
			return err
		}
		if strings.HasSuffix(rel, ".import") && bytes.Contains(b, []byte(`importer="texture"`)) {
			if limit := limitFor(strings.TrimSuffix(rel, ".import")); limit > 0 {
				b = sizeLimit.ReplaceAll(b, fmt.Appendf(nil, "process/size_limit=%d", limit))
			}
		}
		if old, err := os.ReadFile(target); err == nil && bytes.Equal(old, b) {
			return nil
		}
		return os.WriteFile(target, b, 0o644)
	})
	if err != nil {
		return err
	}
	return filepath.WalkDir(to, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		rel, _ := filepath.Rel(to, p)
		rel = filepath.ToSlash(rel)
		if rel == "." || keep[rel] {
			return nil
		}
		if d.IsDir() {
			if rel == ".godot" {
				return fs.SkipDir
			}
			if err := os.RemoveAll(p); err != nil {
				return err
			}
			return fs.SkipDir
		}
		return os.Remove(p)
	})
}

func export(ctx context.Context, godot, game, to string) error {
	ctx, cancel := context.WithTimeout(ctx, 15*time.Minute)
	defer cancel()
	cmd := exec.CommandContext(ctx, godot, "--headless", "--path", game, "--export-release", "Web", to)
	said, err := cmd.CombinedOutput()
	if _, missing := os.Stat(strings.TrimSuffix(to, ".html") + ".pck"); err != nil || missing != nil {
		lines := strings.Split(strings.TrimSpace(string(said)), "\n")
		return fmt.Errorf("Godot could not export the game (%v):\n%s", err, strings.Join(lines[max(0, len(lines)-12):], "\n")) //nolint:staticcheck // A name.
	}
	return nil
}

// --- the pack ---------------------------------------------------------------------------------------------------------------

func write(root, raw, out, version, fixture, programs string) error {
	fmt.Println("Packing")
	if err := os.RemoveAll(filepath.Join(out, "p")); err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Join(out, "p"), 0o755); err != nil {
		return err
	}
	fonts := filepath.Join(root, "game", "assets", "fonts")
	for from, to := range map[string]string{
		filepath.Join(root, "web", "index.html"):              "index.html",
		filepath.Join(root, "web", "page.css"):                "page.css",
		filepath.Join(root, "web", "play.js"):                 "play.js",
		filepath.Join(root, "web", "programs.js"):             "programs.js",
		filepath.Join(root, "docs", "images", "castle.webp"):  "castle.webp",
		filepath.Join(fonts, "Cinzel.ttf"):                    "Cinzel.ttf",
		filepath.Join(fonts, "Rajdhani-Medium.ttf"):           "Rajdhani-Medium.ttf",
		filepath.Join(fonts, "Rajdhani-Bold.ttf"):             "Rajdhani-Bold.ttf",
		filepath.Join(raw, "index.js"):                        "engine.js",
		filepath.Join(raw, "index.audio.worklet.js"):          "index.audio.worklet.js",
		filepath.Join(raw, "index.audio.position.worklet.js"): "index.audio.position.worklet.js",
	} {
		b, err := os.ReadFile(from)
		if err != nil {
			return err
		}
		if b, err = mend(to, b); err != nil {
			return err
		}
		if err := os.WriteFile(filepath.Join(out, to), b, 0o644); err != nil {
			return err
		}
	}
	p := pack{Version: version, Piece: partSize, Args: []string{"--fixture=" + fixture}}
	total := 0
	for _, f := range []file{{Name: "index.wasm", Type: "application/wasm"}, {Name: "index.pck", Type: "application/octet-stream"}} {
		if err := split(filepath.Join(raw, f.Name), out, &f); err != nil {
			return err
		}
		for _, one := range f.Parts {
			total += one.Bytes
		}
		p.Files = append(p.Files, f)
	}
	if programs != "" {
		one, err := packPrograms(programs, out)
		if err != nil {
			return err
		}
		p.Programs = one
		total += one.Bytes
	}
	b, err := json.MarshalIndent(p, "", " ")
	if err != nil {
		return err
	}
	if err := os.WriteFile(filepath.Join(out, "pack.json"), append(b, '\n'), 0o644); err != nil {
		return err
	}
	fmt.Printf("%s: %d MB to load, %d MB unpacked\n", out, total>>20, (p.Files[0].Bytes+p.Files[1].Bytes)>>20)
	if total > budget {
		return fmt.Errorf("that is more than the %d MB that we want people to load", budget>>20)
	}
	return nil
}

// What Godot 4.8.0 does in a browser, and what it does here instead.
var mends = map[string][]struct{ old, new string }{
	"engine.js": {
		// It sent a view of its whole buffer, and the browser copies all that is behind a view: 32 KB for every 128 samples.
		{`port.postMessage({cmd:"chunk",data:wbuf.subarray(0,tot_sent)})`,
			`{const piece=wbuf.slice(0,tot_sent);port.postMessage({cmd:"chunk",data:piece},[piece.buffer])}`},
		{`worklet.port.onmessage=event=>{const[id,data]=event.data;`,
			`worklet.port.onmessage=event=>{event.target.postMessage(0);const[id,data]=event.data;`},
		// A microphone that the browser hands over after the key went up was opened all the same, and stayed open.
		{`function gotMediaInput(stream){try{`,
			`GodotAudio.listens=true;function gotMediaInput(stream){if(!GodotAudio.listens||GodotAudio.input){stream.getTracks().forEach(track=>track.stop());return}try{`},
		{`function _godot_audio_input_stop(){`, `function _godot_audio_input_stop(){GodotAudio.listens=false;`},
		// A program of the graphics card that is there already takes the place of the one that was to be made. See web/programs.js.
		{`_emscripten_glLinkProgram=program=>{program=GL.programs[program];GLctx.linkProgram(program);`,
			`_emscripten_glLinkProgram=id=>{const program=GL.programs[id]=GLctx.linkProgram(GL.programs[id])||GL.programs[id];`},
	},
	// Every sound that plays told its position 344 times a second, whether anybody listened or not. While the page was busy, those
	// letters piled up, 2 KB each, until the browser gave up. Now each waits for an answer to the one before.
	"index.audio.position.worklet.js": {
		{`	process(inputs, _outputs, parameters) {`, `	constructor() {
		super();
		this.id = -1;
		this.size = 0;
		this.count = 0;
		this.heard = true;
		this.port.onmessage = () => { this.heard = true; };
	}

	process(inputs, _outputs, parameters) {`},
		{`				const size = input[0].length * parameters['scale'][0];
				this.port.postMessage([parameters['id'][0], size]);
`, `				const id = parameters['id'][0];
				if (id !== this.id) {
					this.id = id;
					this.size = 0;
					this.count = 0;
					this.heard = true;
				}
				this.size += input[0].length * parameters['scale'][0];
				this.count += 1;
				if (this.count >= 4 && this.heard) {
					this.port.postMessage([id, this.size]);
					this.size = 0;
					this.count = 0;
					this.heard = false;
				}
`},
	},
}

func mend(name string, js []byte) ([]byte, error) {
	for _, m := range mends[name] {
		if n := bytes.Count(js, []byte(m.old)); n != 1 {
			return nil, fmt.Errorf("%s is not that of Godot 4.8.0 (%d places for %.60q): look whether it still needs mending", name, n, m.old)
		}
		js = bytes.Replace(js, []byte(m.old), []byte(m.new), 1)
	}
	return js, nil
}

// packPrograms puts what a visit wrote down into the pack.
func packPrograms(from, out string) (*part, error) {
	b, err := os.ReadFile(from)
	if err != nil {
		return nil, err
	}
	var list struct {
		Texts    []json.RawMessage `json:"texts"`
		Programs []json.RawMessage `json:"programs"`
	}
	if err := json.Unmarshal(b, &list); err != nil {
		return nil, fmt.Errorf("%s: %w", from, err)
	}
	if len(list.Programs) == 0 {
		return nil, fmt.Errorf("%s names no programs", from)
	}
	var packed bytes.Buffer
	z, _ := gzip.NewWriterLevel(&packed, gzip.BestCompression)
	_, _ = z.Write(b)
	_ = z.Close()
	p := &part{"p/programs." + sum(packed.Bytes())[:12] + ".bin", packed.Len()}
	fmt.Printf("%d programs of the graphics card, %d KB\n", len(list.Programs), packed.Len()>>10)
	return p, os.WriteFile(filepath.Join(out, p.Path), packed.Bytes(), 0o644)
}

// split packs pieces of equal length, each for itself, so that the page can load and unpack them side by side.
func split(from, out string, f *file) error {
	b, err := os.ReadFile(from)
	if err != nil {
		return err
	}
	f.Bytes = int64(len(b))
	step := partSize // Never larger than this, even if nothing can be packed.
	count := (len(b) + step - 1) / step
	f.Parts = make([]part, count)
	errs := make([]error, count)
	var wg sync.WaitGroup
	slots := make(chan struct{}, 3)
	for i := range count {
		wg.Go(func() {
			slots <- struct{}{}
			defer func() { <-slots }()
			var packed bytes.Buffer
			z, _ := gzip.NewWriterLevel(&packed, 7)
			_, _ = z.Write(b[i*step : min(len(b), (i+1)*step)])
			_ = z.Close()
			// Named after what is in it, so that a browser may keep it for ever.
			f.Parts[i] = part{fmt.Sprintf("p/%s.%d.%s.bin", f.Name, i, sum(packed.Bytes())[:12]), packed.Len()}
			errs[i] = os.WriteFile(filepath.Join(out, f.Parts[i].Path), packed.Bytes(), 0o644)
		})
	}
	wg.Wait()
	return errors.Join(errs...)
}
