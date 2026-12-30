// Command voices speaks the lines of a film with the voices of the game, before the film is shot.
//
//	go run ./tools/film/voices [-out game/dev/film/voices] lines.jsonl...
//
// Each line of the input is {"voice": 370, "text": "All tests pass."}; voice -2 is the announcer. A fixture writes such a file
// itself when the game runs with --missing=FILE. There is one WAV for each line, and index.json maps "voice|text" to the file and
// the shapes of the mouth. A line that is there already is left as it is. With -check our own ears listen: a line that they
// get wrong is spoken again, a little slower or faster, and the best one stays. Files are Ogg Vorbis, a tenth of the size,
// which needs ffmpeg, except for the voices in -wav: the game cuts the words of the announcer apart, and the microphone of the films
// needs what the visitor says, sample by sample.
package main

import (
	"bufio"
	"bytes"
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"hash/fnv"
	"io/fs"
	"log"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"unicode"

	"quarterlife/internal/manager"
	"quarterlife/internal/voice"
)

type line struct {
	Voice int    `json:"voice"`
	Text  string `json:"text"`
}

func (l line) key() string { return fmt.Sprintf("%d|%s", l.Voice, l.Text) }

// entry is what game/net/fixture.gd reads.
type entry struct {
	File    string  `json:"file"`
	Seconds float64 `json:"seconds"`
	// Visemes are [start in ms, shape, weight], as in the protocol.
	Visemes [][3]float64 `json:"visemes"`
}

func main() {
	log.SetFlags(0)
	out := flag.String("out", "game/dev/film/voices", "folder for the sound files, inside of game/")
	dir := flag.String("models", os.Getenv("QUARTERLIFE_VOICE_DIR"), "folder with the voice models (default: the user cache)")
	check := flag.Bool("check", false, "listen to each new line, and speak it again when the words are not clear")
	plain := flag.String("wav", "-2,726", "voices whose files stay WAV")
	flag.Parse()
	if err := run(*out, *dir, *check, strings.Split(*plain, ","), flag.Args()); err != nil {
		log.Fatal(err)
	}
}

func run(out, models string, check bool, plain, files []string) error {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	defer stop()
	res, err := resourcePath(out)
	if err != nil {
		return err
	}
	indexFile := filepath.Join(out, "index.json")
	index := map[string]entry{}
	switch b, err := os.ReadFile(indexFile); {
	case err == nil:
		if err := json.Unmarshal(b, &index); err != nil {
			return fmt.Errorf("%s: %w", indexFile, err)
		}
	case !errors.Is(err, fs.ErrNotExist):
		return err
	}
	var todo []line
	seen := map[string]bool{}
	for _, f := range files {
		lines, err := readLines(f)
		if err != nil {
			return err
		}
		for _, l := range lines {
			if seen[l.key()] || l.Text == "" {
				continue
			}
			seen[l.key()] = true
			if e, ok := index[l.key()]; ok {
				if _, err := os.Stat(filepath.Join(out, filepath.Base(e.File))); err == nil {
					continue
				}
			}
			todo = append(todo, l)
		}
	}
	fmt.Printf("%d lines, %d of them new\n", len(seen), len(todo))
	if len(todo) == 0 {
		return nil
	}
	e, err := voice.Open(ctx, voice.Options{Dir: models, NoSTT: !check})
	if err != nil {
		return err
	}
	defer e.Close()
	select {
	case <-e.Ready():
	case <-ctx.Done():
		return ctx.Err()
	}
	if st := e.Status(); !st.TTS {
		return fmt.Errorf("no voice: %s", st.Problem)
	} else if check && !st.STT {
		fmt.Println("Nobody can listen, so nothing is checked:", st.Problem)
		check = false
	}
	for _, l := range todo {
		sp, err := speak(ctx, e, l, check)
		if err != nil {
			return fmt.Errorf("%q: %w", l.Text, err)
		}
		h := fnv.New64a()
		h.Write([]byte(l.key()))
		name := fmt.Sprintf("%016x.wav", h.Sum64())
		if !slices.Contains(plain, strconv.Itoa(l.Voice)) {
			name = strings.TrimSuffix(name, ".wav") + ".ogg"
			cmd := exec.CommandContext(ctx, "ffmpeg", "-nostdin", "-loglevel", "error", "-y", "-i", "-", "-c:a", "libvorbis", "-q:a", "2", filepath.Join(out, name))
			cmd.Stdin, cmd.Stderr = bytes.NewReader(wav(sp)), os.Stderr
			if err := cmd.Run(); err != nil {
				return fmt.Errorf("ffmpeg cannot write Ogg Vorbis: %w", err)
			}
		} else if err := os.WriteFile(filepath.Join(out, name), wav(sp), 0o644); err != nil {
			return err
		}
		en := entry{File: res + "/" + name, Seconds: sp.Duration().Seconds()}
		for _, v := range sp.Visemes {
			en.Visemes = append(en.Visemes, [3]float64{float64(v.MS), float64(v.Shape), v.Weight})
		}
		index[l.key()] = en
		// At once, so that nothing is spoken twice when somebody stops it.
		b, err := json.MarshalIndent(index, "", " ")
		if err != nil {
			return err
		}
		if err := os.WriteFile(indexFile, b, 0o644); err != nil {
			return err
		}
		fmt.Printf("%5.1f s  %4d  %s\n", en.Seconds, l.Voice, l.Text)
	}
	return nil
}

// speak does it as the bridge does: it reads what can be read, and spells the names as they sound.
func speak(ctx context.Context, e *voice.Engine, l line, check bool) (*voice.Speech, error) {
	paces := []float64{1, 0.98, 1.02, 0.96, 0.94}
	if !check {
		paces = paces[:1]
	}
	var best *voice.Speech
	least := 1 << 30
	for _, pace := range paces {
		sp, err := e.SayAs(ctx, manager.Voiced(voice.Speakable(l.Text, 0)), l.Voice, voice.Manner{Pace: pace})
		if err != nil || !check {
			return sp, err
		}
		heard, err := e.Hear(ctx, sp.PCM, sp.Rate)
		if ctx.Err() != nil {
			return nil, ctx.Err()
		} else if err != nil {
			heard = "" // too short a word for our ears
		}
		if wrong := unlike(words(l.Text), words(heard)); wrong < least {
			best, least = sp, wrong
		} else {
			continue
		}
		if least == 0 {
			break
		}
		fmt.Printf("         heard: %s\n", heard)
	}
	return best, nil
}

func words(s string) []string {
	return strings.FieldsFunc(strings.ToLower(s), func(r rune) bool { return !unicode.IsLetter(r) && !unicode.IsDigit(r) && r != '\'' })
}

// unlike counts the words that have to be changed, put in or left out to make b of a.
func unlike(a, b []string) int {
	row := make([]int, len(b)+1)
	for j := range row {
		row[j] = j
	}
	for i, x := range a {
		before := row[0]
		row[0] = i + 1
		for j, y := range b {
			same := before
			if x != y {
				same++
			}
			before = row[j+1]
			row[j+1] = min(same, before+1, row[j]+1)
		}
	}
	return row[len(b)]
}

// resourcePath is how the game calls a folder inside of game/.
func resourcePath(dir string) (string, error) {
	abs, err := filepath.Abs(dir)
	if err != nil {
		return "", err
	}
	for at := abs; ; at = filepath.Dir(at) {
		if _, err := os.Stat(filepath.Join(at, "project.godot")); err == nil {
			rel, err := filepath.Rel(at, abs)
			return "res://" + filepath.ToSlash(rel), err
		}
		if at == filepath.Dir(at) {
			return "", fmt.Errorf("%s is not inside of the game's folder", dir)
		}
	}
}

func readLines(file string) ([]line, error) {
	b, err := os.ReadFile(file)
	if errors.Is(err, fs.ErrNotExist) {
		return nil, nil // nothing was missing
	}
	if err != nil {
		return nil, err
	}
	var out []line
	sc := bufio.NewScanner(bytes.NewReader(b))
	for n := 1; sc.Scan(); n++ {
		if len(bytes.TrimSpace(sc.Bytes())) == 0 {
			continue
		}
		var l line
		if err := json.Unmarshal(sc.Bytes(), &l); err != nil {
			return nil, fmt.Errorf("%s:%d: %w", file, n, err)
		}
		out = append(out, l)
	}
	return out, sc.Err()
}

// wav is a file with 16-bit mono samples.
func wav(s *voice.Speech) []byte {
	var b bytes.Buffer
	size := uint32(2 * len(s.PCM))
	b.WriteString("RIFF")
	for _, v := range []any{36 + size, []byte("WAVEfmt "), uint32(16), uint16(1), uint16(1), uint32(s.Rate), uint32(2 * s.Rate), uint16(2), uint16(16), []byte("data"), size, s.PCM} {
		_ = binary.Write(&b, binary.LittleEndian, v)
	}
	return b.Bytes()
}
