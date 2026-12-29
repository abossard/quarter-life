// Command voicebench measures the voice engine on this machine, and speaks or writes down a file by hand.
//
//	go run ./internal/voice/voicebench -download           load, speaking and listening latency, word errors
//	go run ./internal/voice/voicebench -voices 100         also checks the first 100 voices of the cast by round trip
//	go run ./internal/voice/voicebench -say "Hello." -o hello.wav [-voice 12] [-age 70] [-pace 0.9] [-pitch -1]
//	go run ./internal/voice/voicebench -hear recording.wav [-hints "Gulnara, Rizal, goroutine"]
package main

import (
	"context"
	"encoding/binary"
	"errors"
	"flag"
	"fmt"
	"log"
	"math"
	"math/rand/v2"
	"os"
	"os/signal"
	"regexp"
	"runtime"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"

	"quarterlife/internal/voice"
)

// lines are things that people say to agents, and agents to people.
var lines = []string{
	"All tests pass.",
	"The build is green again. I fixed the race in the session router.",
	"Please refactor the session router and run the tests again.",
	"Push the branch and open a pull request against main.",
	"Can you use a mutex instead of a channel in the socket handler?",
	"Roll back the last migration and check the server logs.",
	"Add a retry with exponential backoff to the client.",
	"Approve it, but do not touch the production database.",
	"Give me a short summary of what you did today.",
	"Increase the timeout to thirty seconds and log every request.",
}

const longLine = "I looked at the failing job. The cache key did not include the platform, so the runner restored files that were built for another system. " +
	"I added the platform to the key, cleared the old entries and started the pipeline again. It is green now, and it is two minutes faster than before."

func main() {
	log.SetFlags(0)
	var (
		dir      = flag.String("dir", "", "folder with the models (default: the user cache)")
		download = flag.Bool("download", false, "fetch missing models")
		light    = flag.Bool("light", false, "use the light recognition model and leave out the second voice model")
		threads  = flag.Int("threads", 0, "CPU threads for one job (default: half of the cores, at most 4)")
		voices   = flag.Int("voices", 0, "check this many voices of the cast by round trip")
		say      = flag.String("say", "", "speak this text and stop")
		speaker  = flag.Int("voice", voice.PickVoice("f", 0), "speaker for -say, -2 is the announcer")
		age      = flag.Float64("age", 0, "years, for -say")
		pace     = flag.Float64("pace", 1, "for -say: 0.7 is slow, 1.3 is fast")
		pitch    = flag.Float64("pitch", 0, "semitones, for -say")
		out      = flag.String("o", "say.wav", "file for -say")
		hear     = flag.String("hear", "", "write down this 16-bit mono WAV file and stop")
		hints    = flag.String("hints", "", "names and terms for -hear, with commas between them")
	)
	flag.Parse()
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	defer stop()

	idle := memory()
	start := time.Now()
	e, err := voice.Open(ctx, voice.Options{
		Dir: *dir, Download: *download, Light: *light, Threads: *threads, NoTTS: *hear != "", NoSTT: *say != "",
		Progress: func(what string, f float64) { fmt.Fprintf(os.Stderr, "\r%s %3.0f%% ", what, 100*f) },
	})
	if err != nil {
		log.Fatal(err)
	}
	defer e.Close()
	<-e.Ready()
	st := e.Status()
	switch {
	case *say != "":
		s, err := e.SayAs(ctx, voice.Speakable(*say, 0), *speaker, voice.Manner{Pace: *pace, Pitch: *pitch, Age: *age})
		if err != nil {
			log.Fatal(err)
		}
		if err := os.WriteFile(*out, wav(s), 0o644); err != nil {
			log.Fatal(err)
		}
		fmt.Printf("%s: %q, %.2f s, %d mouth shapes\n", *out, s.Spoken, s.Duration().Seconds(), len(s.Visemes))
		return
	case *hear != "":
		pcm, rate, err := readWAV(*hear)
		if err != nil {
			log.Fatal(err)
		}
		text, err := e.HearWith(ctx, pcm, rate, strings.Split(*hints, ","))
		if err != nil {
			log.Fatal(err)
		}
		fmt.Println(text)
		return
	}
	fmt.Printf("engine     %s, %s/%s, %d cores\n", st.Engine, runtime.GOOS, runtime.GOARCH, runtime.NumCPU())
	if st.Problem != "" {
		fmt.Printf("problem    %s\n", st.Problem)
	}
	fmt.Printf("load       %.2f s, %d MB\n", time.Since(start).Seconds(), memory()-idle)
	if st.TTS {
		secondModel(ctx, e)
		speaking(ctx, e)
	}
	if st.TTS && st.STT {
		listening(ctx, e)
		if *voices > 0 {
			checkVoices(ctx, e, *voices)
		}
	}
	fmt.Printf("memory     %d MB\n", memory()-idle)
}

// secondModel measures what the first line with one of the accents costs, and the next one.
func secondModel(ctx context.Context, e *voice.Engine) {
	ids := voice.Voices("")
	i := slices.IndexFunc(ids, func(id int) bool { return voice.Accent(id) != voice.Accent(ids[0]) })
	if i < 0 {
		return
	}
	say := func(text string, id int) time.Duration {
		start := time.Now()
		if _, err := e.Say(ctx, text, id); err != nil {
			log.Fatal(err)
		}
		return time.Since(start)
	}
	say(lines[0], ids[0]) // the first line of a model is slower than the next
	usual, before := say(lines[1], ids[0]), memory()
	first := say(lines[0], ids[i])
	fmt.Printf("accents    first line %.2f s and %d MB, next line %d ms, one of the first model %d ms\n",
		first.Seconds(), memory()-before, say(lines[1], ids[i]).Milliseconds(), usual.Milliseconds())
}

func speaking(ctx context.Context, e *voice.Engine) {
	fmt.Println("\nspeaking   characters   median   worst   audio   x real time")
	for _, text := range []string{lines[0], lines[1], longLine} {
		var took []time.Duration
		var audio time.Duration
		for i := range 5 {
			start := time.Now()
			s, err := e.Say(ctx, text, voice.PickVoice([]string{"f", "m"}[i%2], uint64(i)))
			if err != nil {
				log.Fatal(err)
			}
			took = append(took, time.Since(start))
			audio += s.Duration()
		}
		slices.Sort(took)
		var sum time.Duration
		for _, t := range took {
			sum += t
		}
		fmt.Printf("           %10d %6d ms %4d ms %5.1f s %8.1f\n", len(text), took[2].Milliseconds(), took[4].Milliseconds(), audio.Seconds()/5, audio.Seconds()/sum.Seconds())
	}
	start := time.Now()
	if _, err := e.Say(ctx, longLine, voice.PickVoice("f", 4)); err != nil { // the line that came last
		log.Fatal(err)
	}
	fmt.Printf("again      %s from the cache\n", time.Since(start).Round(time.Microsecond))

	start = time.Now()
	var wg sync.WaitGroup
	for i := range 8 {
		wg.Go(func() {
			if _, err := e.Say(ctx, lines[2+i], voice.PickVoice("m", uint64(i))); err != nil {
				log.Print(err)
			}
		})
	}
	wg.Wait()
	fmt.Printf("crowd      8 lines at once in %.2f s\n", time.Since(start).Seconds())
}

// listening writes down lines that the engine spoke, clean and with noise.
func listening(ctx context.Context, e *voice.Engine) {
	fmt.Println("\nlistening            word errors   median   worst   x real time")
	for _, c := range []struct {
		name string
		snr  float64
	}{{"clean", 60}, {"noise, 15 dB", 15}, {"noise, 5 dB", 5}} {
		var took []time.Duration
		var audio, sum time.Duration
		wrong, words := 0, 0
		for i, text := range lines {
			s, err := e.Say(ctx, text, voice.PickVoice([]string{"f", "m"}[i%2], uint64(10+i)))
			if err != nil {
				log.Fatal(err)
			}
			pcm := noisy(s.PCM, c.snr, uint64(i))
			start := time.Now()
			got, err := e.Hear(ctx, pcm, s.Rate)
			if err != nil && !errors.Is(err, voice.ErrNoSpeech) {
				log.Fatal(err)
			}
			took = append(took, time.Since(start))
			sum += took[i]
			audio += s.Duration()
			d, n := wordErrors(text, got)
			wrong, words = wrong+d, words+n
		}
		slices.Sort(took)
		fmt.Printf("           %-14s %5.1f%% %6d ms %5d ms %8.1f\n", c.name, 100*float64(wrong)/float64(words),
			took[len(took)/2].Milliseconds(), took[len(took)-1].Milliseconds(), audio.Seconds()/sum.Seconds())
	}
}

// checkVoices looks for speakers that mumble, rush, drag or clip.
func checkVoices(ctx context.Context, e *voice.Engine, n int) {
	text := lines[1] + " " + lines[7]
	fmt.Println("\nvoice  gender  accent            words/min  peak  word errors")
	check := func(id int, gender string) {
		s, err := e.Say(ctx, text, id)
		if err != nil {
			log.Fatal(err)
		}
		got, err := e.Hear(ctx, s.PCM, s.Rate)
		if err != nil && !errors.Is(err, voice.ErrNoSpeech) {
			log.Fatal(err)
		}
		peak := 0
		for _, v := range s.PCM {
			peak = max(peak, int(v), -int(v))
		}
		d, words := wordErrors(text, got)
		note := ""
		if d > 1 {
			note = got
		}
		fmt.Printf("%5d  %6s  %-16s  %9.0f  %4.2f  %4.0f%%  %s\n", id, gender, voice.Accent(id), float64(words)/s.Duration().Minutes(), float64(peak)/32768, 100*float64(d)/float64(words), note)
	}
	check(voice.Announcer, "pa")
	for _, gender := range []string{"f", "m"} {
		ids := voice.Voices(gender)
		for _, id := range ids[:min(n, len(ids))] {
			check(id, gender)
		}
	}
}

// noisy adds hiss that falls towards the high notes, like a fan.
func noisy(pcm []int16, snr float64, seed uint64) []int16 {
	var power float64
	for _, v := range pcm {
		power += float64(v) * float64(v)
	}
	level := math.Sqrt(power/float64(len(pcm))) * math.Pow(10, -snr/20)
	rng := rand.New(rand.NewPCG(seed, 9))
	out := make([]int16, len(pcm))
	low := 0.0
	for i, v := range pcm {
		low = 0.95*low + rng.NormFloat64()
		out[i] = int16(max(-32768, min(32767, float64(v)+level*low*math.Sqrt(1-0.95*0.95))))
	}
	return out
}

var word = regexp.MustCompile(`[a-z0-9']+`)

// spellings are the same words written in another way.
var spellings = strings.NewReplacer("back off", "backoff", "time out", "timeout", "30", "thirty", "-", " ")

// wordErrors is the edit distance in words, and the number of words of want.
func wordErrors(want, got string) (wrong, words int) {
	a := word.FindAllString(spellings.Replace(strings.ToLower(want)), -1)
	b := word.FindAllString(spellings.Replace(strings.ToLower(got)), -1)
	row := make([]int, len(b)+1)
	for j := range row {
		row[j] = j
	}
	for i := range a {
		diagonal := row[0]
		row[0] = i + 1
		for j := range b {
			cost := diagonal
			if a[i] != b[j] {
				cost++
			}
			diagonal = row[j+1]
			row[j+1] = min(cost, row[j]+1, row[j+1]+1)
		}
	}
	return row[len(b)], len(a)
}

// memory is the resident size of this process in MB, or 0 where the system does not say.
func memory() int {
	b, err := os.ReadFile("/proc/self/status")
	if err != nil {
		return 0
	}
	_, rest, _ := strings.Cut(string(b), "VmRSS:")
	f := strings.Fields(rest)
	if len(f) == 0 {
		return 0
	}
	kb, _ := strconv.Atoi(f[0])
	return kb / 1024
}

func wav(s *voice.Speech) []byte {
	b := []byte("RIFF")
	b = binary.LittleEndian.AppendUint32(b, uint32(36+2*len(s.PCM)))
	b = append(b, "WAVEfmt \x10\x00\x00\x00\x01\x00\x01\x00"...)
	b = binary.LittleEndian.AppendUint32(b, uint32(s.Rate))
	b = binary.LittleEndian.AppendUint32(b, uint32(2*s.Rate))
	b = append(b, "\x02\x00\x10\x00data"...)
	b = binary.LittleEndian.AppendUint32(b, uint32(2*len(s.PCM)))
	for _, v := range s.PCM {
		b = binary.LittleEndian.AppendUint16(b, uint16(v))
	}
	return b
}

func readWAV(name string) ([]int16, int, error) {
	b, err := os.ReadFile(name)
	if err != nil {
		return nil, 0, err
	}
	i := strings.Index(string(b), "data")
	if len(b) < 44 || string(b[:4]) != "RIFF" || i < 0 || i+8 > len(b) || binary.LittleEndian.Uint16(b[22:]) != 1 || binary.LittleEndian.Uint16(b[34:]) != 16 {
		return nil, 0, fmt.Errorf("%s is not a 16-bit mono WAV file", name)
	}
	pcm := make([]int16, (len(b)-i-8)/2)
	for j := range pcm {
		pcm[j] = int16(binary.LittleEndian.Uint16(b[i+8+2*j:]))
	}
	return pcm, int(binary.LittleEndian.Uint32(b[24:])), nil
}
