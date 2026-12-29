package voice

import (
	"encoding/binary"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"testing"
)

func wav(rate, channels int, size uint32, samples []int16) []byte {
	b := []byte("RIFF\x00\x00\x00\x00WAVEfmt \x10\x00\x00\x00\x01\x00")
	b = binary.LittleEndian.AppendUint16(b, uint16(channels))
	b = binary.LittleEndian.AppendUint32(b, uint32(rate))
	b = binary.LittleEndian.AppendUint32(b, uint32(2*channels*rate))
	b = binary.LittleEndian.AppendUint16(b, uint16(2*channels))
	b = binary.LittleEndian.AppendUint16(b, 16)
	b = append(b, "LIST\x03\x00\x00\x00abc\x00data"...) // an odd chunk is padded
	b = binary.LittleEndian.AppendUint32(b, size)
	for _, s := range samples {
		b = binary.LittleEndian.AppendUint16(b, uint16(s))
	}
	return b
}

func TestParseWAV(t *testing.T) {
	// espeak-ng leaves this length in the header when it writes to a pipe.
	x, rate, err := parseWAV(wav(22050, 1, 0x7ffff000, []int16{0, 16384, -32768}))
	if err != nil || rate != 22050 || !slices.Equal(x, []float32{0, 0.5, -1}) {
		t.Errorf("%v %d %v", x, rate, err)
	}
	x, _, err = parseWAV(wav(44100, 2, 8, []int16{100, 300, -100, 100}))
	if err != nil || len(x) != 2 || x[1] != 0 {
		t.Errorf("stereo: %v %v", x, err)
	}
	good := wav(22050, 1, 6, []int16{1, 2, 3})
	for i := range good {
		parseWAV(good[:i]) // must not panic
	}
	for _, bad := range [][]byte{nil, []byte("RIFF"), wav(22050, 0, 6, []int16{1, 2, 3}), wav(1, 1, 6, []int16{1, 2, 3}), wav(22050, 1, 0, nil)} {
		if _, _, err := parseWAV(bad); err == nil {
			t.Errorf("%d bytes were accepted", len(bad))
		}
	}
}

func TestSayVoiceList(t *testing.T) {
	v := sayVoice("/usr/bin/say", `Albert              en_US    # Hello! My name is Albert.
Anna                de_DE    # Hallo! Ich heiße Anna.
Bad News            en_US    # Hello! My name is Bad News.
Daniel              en_GB    # Hello! My name is Daniel.
Eddy (English (US)) en_US    # Hello! My name is Eddy.
Fred                en_US    # I sure like being inside this fancy computer
Karen               en_AU    # Hello! My name is Karen.
Samantha            en_US    # Hello! My name is Samantha.
`)
	if !slices.Equal(v.female, []string{"Karen", "Samantha"}) || !slices.Equal(v.male, []string{"Daniel"}) || v.announcer != "Fred" {
		t.Errorf("%+v", v)
	}
	if got := v.name(announcer.id); got != "Fred" {
		t.Errorf("the announcer is %s", got)
	}
	for _, id := range Voices("f") {
		if n := v.name(id); !slices.Contains(v.female, n) {
			t.Errorf("a woman speaks as %s", n)
		}
	}
	for _, id := range Voices("m") {
		if n := v.name(id); n != "Daniel" {
			t.Errorf("a man speaks as %s", n)
		}
	}
}

// The text comes from agents, so it must reach the program as data and never as an argument.
func TestSystemVoiceRuns(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("needs a shell")
	}
	dir := t.TempDir()
	os.WriteFile(filepath.Join(dir, "sound.wav"), wav(22050, 1, 2000, make([]int16, 1000)), 0o644)
	script := "#!/bin/sh\ncat > " + dir + "/heard\nprintf '%s\\n' \"$@\" > " + dir + "/args\nout=\nwhile [ $# -gt 0 ]; do [ \"$1\" = -o ] && out=$2; shift; done\n" +
		"if [ -n \"$out\" ]; then cp " + dir + "/sound.wav \"$out\"; else cat " + dir + "/sound.wav; fi\n"
	program := filepath.Join(dir, "talk")
	os.WriteFile(program, []byte(script), 0o755)
	text := "--version; $(touch " + dir + "/hacked) `id`"
	say := sayVoice(program, "Daniel en_GB # hi\nKaren en_AU # hi\n")
	for name, v := range map[string]*systemVoice{"say": say, "espeak": espeakVoice(program)} {
		x, rate, err := v.speak(text, 7, 1)
		if err != nil || len(x) != 1000 || rate != 22050 {
			t.Fatalf("%s: %d samples, %d, %v", name, len(x), rate, err)
		}
		heard, _ := os.ReadFile(filepath.Join(dir, "heard"))
		args, _ := os.ReadFile(filepath.Join(dir, "args"))
		if string(heard) != text || strings.Contains(string(args), "version") {
			t.Errorf("%s: heard %q with the arguments %q", name, heard, args)
		}
	}
	e := testEngine(t, say, nil)
	if _, err := e.Say(t.Context(), "Tests are green.", 7); err != nil {
		t.Error(err)
	}
	if heard, _ := os.ReadFile(filepath.Join(dir, "heard")); string(heard) != pronounce("Tests are green.") {
		t.Errorf("the system voice was asked for %q", heard)
	}
	if _, err := os.Stat(filepath.Join(dir, "hacked")); err == nil {
		t.Error("the text was run")
	}
	os.WriteFile(program, []byte("#!/bin/sh\necho no such voice >&2\nexit 3\n"), 0o755)
	if _, _, err := espeakVoice(program).speak("hello", 1, 1); err == nil || !strings.Contains(err.Error(), "no such voice") {
		t.Errorf("a failure: %v", err)
	}
}
