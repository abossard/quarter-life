package voice

import (
	"bytes"
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"time"
)

// systemVoice speaks with a program that comes with the system: say on macOS, espeak-ng on Linux.
type systemVoice struct {
	program      string
	female, male []string // names that the program knows
	announcer    string
	args         func(name string, speaker int, speed float32) []string
	toFile       bool // writes a file instead of its standard output
}

// systemTimeout is generous for a phrase and short for a program that hangs.
const systemTimeout = 20 * time.Second

// findSystemVoice returns nil if the system has no voice that can write audio. (spd-say can only play it.)
func findSystemVoice() (synth, string, error) {
	if runtime.GOOS == "darwin" {
		return findSay()
	}
	for _, name := range []string{"espeak-ng", "espeak"} {
		if program, err := exec.LookPath(name); err == nil {
			return espeakVoice(program), "system (" + name + ")", nil
		}
	}
	return nil, "", errors.New("found neither espeak-ng nor espeak")
}

func espeakVoice(program string) *systemVoice {
	return &systemVoice{
		program: program, announcer: "en-us+m3",
		female: []string{"en-us+f1", "en-us+f2", "en-us+f3", "en-us+f4", "en-gb+f2", "en-gb+f4"},
		male:   []string{"en-us+m1", "en-us+m2", "en-us+m3", "en-us+m4", "en-us+m6", "en-us+m7", "en-gb+m1", "en-gb+m4"},
		args: func(name string, speaker int, speed float32) []string {
			pitch := 38 + speaker*7%28 // two agents with one variant still differ
			return []string{"-v", name, "-p", fmt.Sprint(pitch), "-s", fmt.Sprint(int(160 * speed)), "--stdin", "--stdout"}
		},
	}
}

func findSay() (synth, string, error) {
	program, err := exec.LookPath("say")
	if err != nil {
		return nil, "", err
	}
	ctx, cancel := context.WithTimeout(context.Background(), systemTimeout)
	defer cancel()
	list, err := exec.CommandContext(ctx, program, "-v", "?").Output()
	if err != nil {
		return nil, "", err
	}
	v := sayVoice(program, string(list))
	if len(v.female)+len(v.male) == 0 {
		return nil, "", errors.New("say has no English voice")
	}
	return v, "system (say)", nil
}

var (
	sayWomen = set("Samantha Karen Moira Tessa Fiona Victoria Allison Ava Susan Kate Serena Catherine Martha Nicky Flo Sandy Shelley Zoe Joelle Noelle Kathy")
	sayMen   = set("Alex Daniel Tom Aaron Arthur Gordon Rishi Oliver Reed Rocko Eddy Lee Evan Nathan Ralph")
)

// sayVoice reads the list of "say -v ?": a name, a locale and a sample. Joke voices are left out by name.
func sayVoice(program, list string) *systemVoice {
	v := &systemVoice{program: program, toFile: true, args: func(name string, _ int, speed float32) []string {
		return []string{"-v", name, "-r", fmt.Sprint(int(180 * speed)), "--file-format=WAVE", "--data-format=LEI16@22050", "-f", "-"}
	}}
	for line := range strings.Lines(list) {
		f := strings.Fields(line)
		if len(f) < 2 || !strings.HasPrefix(f[1], "en") {
			continue // names with a space are variants such as "Eddy (English (US))"
		}
		switch {
		case sayWomen[f[0]]:
			v.female = append(v.female, f[0])
		case sayMen[f[0]]:
			v.male = append(v.male, f[0])
		case f[0] == "Fred": // the robot of 1984
			v.announcer = f[0]
		}
	}
	return v
}

func (s *systemVoice) name(speaker int) string {
	if speaker == announcer.id && s.announcer != "" {
		return s.announcer
	}
	names := s.female
	man := slices.ContainsFunc(men, func(m member) bool { return m.id == speaker })
	if len(names) == 0 || man && len(s.male) > 0 {
		names = s.male
	}
	return names[speaker%len(names)]
}

func (s *systemVoice) speak(text string, speaker int, speed float32) ([]float32, int, error) {
	ctx, cancel := context.WithTimeout(context.Background(), systemTimeout)
	defer cancel()
	args := s.args(s.name(speaker), speaker, speed)
	var out string
	if s.toFile {
		dir, err := os.MkdirTemp("", "quarterlife-voice-")
		if err != nil {
			return nil, 0, err
		}
		defer os.RemoveAll(dir)
		out = filepath.Join(dir, "line.wav")
		args = append(args, "-o", out)
	}
	cmd := exec.CommandContext(ctx, s.program, args...)
	cmd.Stdin = strings.NewReader(text) // never an argument: the text is not ours
	var sound, complaint bytes.Buffer
	cmd.Stdout, cmd.Stderr = &sound, &complaint
	if err := cmd.Run(); err != nil {
		return nil, 0, fmt.Errorf("%s: %w %s", filepath.Base(s.program), err, strings.TrimSpace(clip(complaint.String(), 200)))
	}
	wav := sound.Bytes()
	if s.toFile {
		var err error
		if wav, err = os.ReadFile(out); err != nil {
			return nil, 0, err
		}
	}
	return parseWAV(wav)
}

func (s *systemVoice) close() {}

// parseWAV reads 16-bit PCM and mixes it to mono. Programs that write to a pipe leave a false length in the
// header, so the data chunk may end early.
func parseWAV(b []byte) ([]float32, int, error) {
	if len(b) < 12 || string(b[:4]) != "RIFF" || string(b[8:12]) != "WAVE" {
		return nil, 0, errors.New("not a WAV file")
	}
	channels, rate, bits := 0, 0, 0
	for at := 12; at+8 <= len(b); {
		id, size := string(b[at:at+4]), int64(binary.LittleEndian.Uint32(b[at+4:]))
		body := b[at+8:]
		if size > int64(len(body)) {
			size = int64(len(body))
		}
		switch id {
		case "fmt ":
			if size < 16 {
				return nil, 0, errors.New("broken WAV header")
			}
			channels, rate = int(binary.LittleEndian.Uint16(body[2:])), int(binary.LittleEndian.Uint32(body[4:]))
			bits = int(binary.LittleEndian.Uint16(body[14:]))
		case "data":
			if channels < 1 || channels > 8 || bits != 16 || rate < 8000 || rate > 192000 {
				return nil, 0, fmt.Errorf("cannot read WAV with %d channels, %d bits, %d Hz", channels, bits, rate)
			}
			out := make([]float32, int(size)/2/channels)
			for i := range out {
				var sum int
				for c := range channels {
					sum += int(int16(binary.LittleEndian.Uint16(body[2*(i*channels+c):])))
				}
				out[i] = float32(sum) / float32(channels) / 32768
			}
			if len(out) == 0 {
				return nil, 0, errors.New("empty WAV")
			}
			return out, rate, nil
		}
		at += 8 + int(size+size&1)
	}
	return nil, 0, errors.New("WAV without data")
}
