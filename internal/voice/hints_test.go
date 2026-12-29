package voice

import (
	"strings"
	"testing"
)

// The lines on the left are what the recognizer wrote when somebody said the line on the right.
func TestUseHints(t *testing.T) {
	present := []string{"Gulnara", "Rizal", "Malee", "Bongiwe", "Rania", "Mikael", "Mark", "May", "Yuna", "Grafana", "goroutine", "nginx", "kubectl", "landing page"}
	for heard, want := range map[string]string{
		"What is Kulnar working on right now?":           "What is Gulnara working on right now?",
		"What is Riza working on right now?":             "What is Rizal working on right now?",
		"Bong Giwei, could you look at the tests?":       "Bongiwe, could you look at the tests?",
		"Ranya, could you look at the tests?":            "Rania, could you look at the tests?",
		"Tell Kulnar's friend, please.":                  "Tell Gulnara's friend, please.",
		"I think Michael fixed the go routine.":          "I think Mikael fixed the goroutine.",
		"Restart a go routine and the engine X, Kulnar.": "Restart a goroutine and the nginx, Gulnara.",
		"Run kube control. Then ask Rania.":              "Run kubectl. Then ask Rania.",
		"The grafana is down.":                           "The Grafana is down.",

		// Nobody was meant here.
		"Mark it as done, you may stop in May.":     "",
		"You know, could you look at the tests?":    "",
		"The European Union and China talk.":        "",
		"Go to the landing page and tell me.":       "",
		"I'm in London with a Marlene on Monday.":   "",
		"He read a story about an arena and a mall": "",
		"The JSON response is missing. Use Python.": "",
		"Send the MALI notes to the API.":           "",
		"":                                          "",
		"...":                                       "",
	} {
		if want == "" {
			want = heard
		}
		if got := useHints(heard, present); got != want {
			t.Errorf("%q became %q, not %q", heard, got, want)
		}
		if got := useHints(heard, nil); got != heard {
			t.Errorf("without hints %q became %q", heard, got)
		}
	}
}

// Two people whose names sound alike: a guess would be wrong half of the time.
func TestUseHintsDoesNotGuess(t *testing.T) {
	const heard = "Tell Molena to stop."
	if got := useHints(heard, []string{"Milena", "Malena"}); got != heard {
		t.Errorf("%q", got)
	}
	if got := useHints(heard, []string{"Milena"}); got != "Tell Milena to stop." {
		t.Errorf("with one of them: %q", got)
	}
}

func TestUseHintsTakesAnything(t *testing.T) {
	odd := []string{"", " ", "\x00", "\xff\xfe", "a", "X Æ A-12", "Zoë", "李雷", "🙂", strings.Repeat("long ", 100), "-", "'s", "it's", "O'Brien"}
	for range 300 {
		odd = append(odd, "Somebody")
	}
	for _, heard := range append(odd, "Is 李雷 here? Zoe's, O'Brien 's -- 'quoted' word's.", strings.Repeat("Word. ", 500)) {
		got := useHints(heard, odd)
		if strings.Count(got, " ") > strings.Count(heard, " ") {
			t.Errorf("%.60q became %.60q", heard, got)
		}
	}
}

func BenchmarkUseHints(b *testing.B) {
	var names []string
	for range 5 {
		names = append(names, "Gulnara", "Rizal", "Malee", "Bongiwe", "Rania", "Mikael", "Yetunde", "Xiomara", "goroutine", "Postgres")
	}
	for b.Loop() {
		useHints(story+" Ask Kulnar and Michael to look at it, and tell Riza that the go routine leaks.", names)
	}
}
