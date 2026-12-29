package voice

import (
	"errors"
	"slices"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

// twoModels is an engine whose second model lies on disk.
func twoModels(t *testing.T, first, second *fakeVoice, openErr error) (*Engine, *atomic.Int32) {
	t.Helper()
	e := testEngine(t, first, nil)
	opened := &atomic.Int32{}
	e.accents.dir = "somewhere"
	e.accents.open = func(dir string, _ int) (synth, error) {
		opened.Add(1)
		time.Sleep(5 * time.Millisecond)
		if dir != "somewhere" {
			t.Errorf("opened %q", dir)
		}
		return second, openErr
	}
	e.accents.set(stateReady, " + accents", nil)
	return e, opened
}

func TestAccentsLoadWhenNeeded(t *testing.T) {
	first, second := &fakeVoice{}, &fakeVoice{}
	e, opened := twoModels(t, first, second, nil)
	if _, err := e.Say(t.Context(), "Hello there.", 12); err != nil || opened.Load() != 0 {
		t.Errorf("a voice of the first model: %v, the second was opened %d times", err, opened.Load())
	}
	if st := e.Status(); st.Engine != "fake voice + accents" || !st.TTS {
		t.Errorf("status %+v", st)
	}
	var wg sync.WaitGroup
	for i := range 8 {
		wg.Go(func() {
			if _, err := e.Say(t.Context(), "Hello there.", accentBase+i); err != nil {
				t.Error(err)
			}
		})
	}
	wg.Wait()
	if opened.Load() != 1 {
		t.Errorf("opened %d times", opened.Load())
	}
	if got := second.speakers(); !slices.Equal(got, []int{0, 1, 2, 3, 4, 5, 6, 7}) {
		t.Errorf("speakers of the second model: %v", got)
	}
	if got := first.speakers(); !slices.Equal(got, []int{12}) {
		t.Errorf("speakers of the first model: %v", got)
	}
	e.Close()
	if !first.closed.Load() || !second.closed.Load() {
		t.Error("a model was not freed")
	}
	if _, err := e.Say(t.Context(), "Hello there.", accentBase); !errors.Is(err, ErrOff) {
		t.Errorf("after Close: %v", err)
	}
}

func TestStandIn(t *testing.T) {
	first := &fakeVoice{}
	e := testEngine(t, first, nil) // there is no second model
	for _, crew := range [][]member{women, men} {
		for _, m := range crew {
			if m.id < accentBase {
				continue
			}
			s := standIn(m)
			if s.id >= accentBase || !slices.Contains(crew, s) {
				t.Errorf("%d is replaced by %d", m.id, s.id)
			}
			before := first.calls.Load()
			if _, err := e.Say(t.Context(), "Hello there.", m.id); err != nil || first.calls.Load() == before && !slices.Contains(first.speakers(), s.id) {
				t.Errorf("%d: %v", m.id, err)
			}
		}
	}

	e, opened := twoModels(t, first, nil, errors.New("not enough memory"))
	for range 3 {
		if _, err := e.Say(t.Context(), "Hello there.", women[1].id); err != nil {
			t.Error(err)
		}
		if _, err := e.Say(t.Context(), "Hello there.", accentBase); err != nil {
			t.Error(err)
		}
	}
	if st := e.Status(); opened.Load() != 1 || !st.TTS || st.Problem == "" {
		t.Errorf("opened %d times, %+v", opened.Load(), st)
	}
}

// While the engine closes, a load that is on its way must not leave a model behind.
func TestCloseWhileAccentsLoad(t *testing.T) {
	loads := 0
	for range 20 {
		second := &fakeVoice{}
		e, opened := twoModels(t, &fakeVoice{}, second, nil)
		var wg sync.WaitGroup
		wg.Go(func() {
			if _, err := e.Say(t.Context(), "Hello there.", accentBase); err != nil && !errors.Is(err, ErrOff) {
				t.Error(err)
			}
		})
		time.Sleep(3 * time.Millisecond)
		e.Close()
		wg.Wait()
		if opened.Load() > 0 {
			loads++
			if !second.closed.Load() {
				t.Fatal("the second model is still open")
			}
		}
	}
	if loads == 0 {
		t.Skip("this machine is too busy to close the engine during a load")
	}
}

func TestOnsetOf(t *testing.T) {
	for want, lines := range map[onset][]string{
		onsetHard: {"Careful, it failed.", "Two tests fail.", "The build is green.", "Push it.", "Good.", "She wrote it.", "Just a moment.",
			"Check the logs.", "He is here.", "Very good.", "Four files."},
		onsetSoft: {"My branch", "No.", "Nobody knows.", "Approve it.", "A test fails.", "Another one.", "Enable it.", "Eleven files.", "Okay."},
		onsetSafe: {"It works.", "Our server", "All done.", "Under the hood", "Let me see.", "Run it.", "We are done.", "You have mail.", "..."},
	} {
		for _, line := range lines {
			if got := onsetOf(pronounce(line)); got != want {
				t.Errorf("%q: %v", line, got)
			}
		}
	}
}

func TestRunUpIsCutOff(t *testing.T) {
	first, second := &fakeVoice{}, &fakeVoice{}
	e, _ := twoModels(t, first, second, nil)
	for _, voice := range []int{389, accentBase} {
		say := func(text string) *Speech {
			t.Helper()
			s, err := e.Say(t.Context(), text, voice)
			if err != nil {
				t.Fatal(err)
			}
			checkSpeech(t, s)
			if s.Spoken != text {
				t.Errorf("%q is shown as %q", text, s.Spoken)
			}
			return s
		}
		safe, hard := say("All tests pass on the branch."), say("Both tests pass on the branch.")
		if d := hard.Duration() - safe.Duration(); d > 150*time.Millisecond || d < -150*time.Millisecond {
			t.Errorf("voice %d: the run-up is still there: %v and %v", voice, safe.Duration(), hard.Duration())
		}
	}
}

func TestDips(t *testing.T) {
	level := func(es ...float32) []frame {
		var fs []frame
		for _, e := range es {
			fs = append(fs, frame{e})
		}
		return fs
	}
	for _, c := range []struct {
		fs   []frame
		want []int
	}{
		{nil, nil},
		{level(-4, -4, 0, 0, -0.1, 0), nil}, // the start and a flicker are none
		{level(-4, 0, 0, -1, -2, -1, 0, 0), []int{4}},
		{level(0, -2, 0, -1, -3, -2.9, 0, -4), []int{1, 4}},
	} {
		if got := dips(c.fs); !slices.Equal(got, c.want) {
			t.Errorf("%v: %v, not %v", c.fs, got, c.want)
		}
	}
}
