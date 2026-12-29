package voice

import (
	"strings"
	"testing"
)

func TestPronounce(t *testing.T) {
	for in, want := range map[string]string{
		"All 214 tests pass in 3.2 seconds, router.go line 142.": "All two hundred fourteen tests pass in three point two seconds, router dot go line one hundred forty two.",
		"Read CLAUDE.md, README.md and Node.js docs.":            "Read CLAUDE dot M D, README dot M D and Node dot J S docs.",
		"127.0.0.1 port 8080 at 3:45 or 12:05.":                  "one hundred twenty seven dot zero dot zero dot one port eighty eighty at three forty five or twelve oh five.",
		"It shipped on December 29, 2026.":                       "It shipped on December twenty ninth, twenty twenty six.",
		"kubectl and tmux run async jobs.":                       "kube control and tee mux run eh sync jobs.",
		"The JSON config is 100% valid.":                         "The jason con-fig is one hundred percent valid.",
		"CI, IDE and AWS fail, the API works.":                   "C I, I D E and eh W S fail, the API works.",
		"Two PRs and three APIs.":                                "Two P R's and three APIs.",
		"p95 is 1,234,567 on x86.":                               "P ninety five is one million two hundred thirty four thousand five hundred sixty seven on X eighty six.",
		"The 2nd and 42nd of 1000.":                              "The second and forty second of one thousand.",
		"FAIL. DONE.":                                            "fail. done.",
		"Version 1.12.40 works.":                                 "Version one point twelve point forty works.",
		"[[inpt PHON]] hi":                                       "inpt P H O N hi",
		"K8s's API":                                              "kubernetes's API",
		"":                                                       "",
	} {
		if got := pronounce(in); got != want {
			t.Errorf("%q\n got  %q\n want %q", in, got, want)
		}
	}
}

func TestCardinal(t *testing.T) {
	for n, want := range map[int]string{
		0: "zero", 7: "seven", 13: "thirteen", 20: "twenty", 99: "ninety nine", 100: "one hundred", 101: "one hundred one", 1000: "one thousand",
		27864: "twenty seven thousand eight hundred sixty four", 1_000_000: "one million", 2_000_000_001: "two billion one",
	} {
		if got := cardinal(n); got != want {
			t.Errorf("%d: got %q, want %q", n, got, want)
		}
	}
	for in, want := range map[string]string{
		"2005": "two thousand five", "1905": "nineteen oh five", "1500": "fifteen hundred", "3000": "three thousand", "007": "zero zero seven",
		"0.50": "zero point five zero", "1.2.3.4.": "", "12:3a": "", "99999999999999": strings.TrimSpace(strings.Repeat("nine ", 14)),
	} {
		if got := sayNumber(in); got != want {
			t.Errorf("%q: got %q, want %q", in, got, want)
		}
	}
}

func codes(s string) string {
	var b strings.Builder
	for _, p := range phonemes(s) {
		b.WriteByte(p.code)
	}
	return b.String()
}

func TestPhonemes(t *testing.T) {
	for in, want := range map[string]string{
		"the API, please": ".9x epYa,plYz.", "judge": ".j^j.", "codebase": ".kodbes.", "refactored": ".rYf@ktRd.", "APIs": ".epYaz.",
		"zorblax": ".zOrbl@ks.", "Grüße": ".Gr^s.", "eh P I": ".e pY a.", "wait... what?": ".wet.w^t.", "...": ".", "": ".", "don't": ".dont.",
	} {
		if got := codes(in); got != want {
			t.Errorf("%q: got %q, want %q", in, got, want)
		}
	}
	for _, c := range codes("The quick brown fox jumps over the lazy dog, says a kubernetes goroutine in Österreich.") {
		if c != '.' && c != ',' && c != ' ' && phoneClass[byte(c)] == nil {
			t.Errorf("phone %q has no class", c)
		}
	}
}

// Every phone in the dictionary and in the rules must have a mouth shape.
func TestPhonesAreKnown(t *testing.T) {
	check := func(s string) {
		for i := range len(s) {
			if s[i] != '\'' && phoneClass[s[i]] == nil {
				t.Fatalf("phone %q in %q is unknown", s[i], s)
			}
		}
	}
	lines := strings.Split(strings.TrimSpace(string(cmudict())), "\n")
	if len(lines) < 100_000 {
		t.Fatalf("%d words", len(lines))
	}
	for _, l := range lines {
		_, p, _ := strings.Cut(l, " ")
		check(p)
	}
	for _, s := range spellings {
		check(s.phones)
	}
	for _, s := range letterNames {
		check(s)
	}
	for _, m := range []map[byte]string{shortVowel, longVowel} {
		for _, s := range m {
			check(s)
		}
	}
}

func TestLookupWord(t *testing.T) {
	d := strings.Split(strings.TrimSpace(string(cmudict())), "\n")
	for _, i := range []int{0, 1, len(d) / 2, len(d) - 2, len(d) - 1} {
		w, want, _ := strings.Cut(d[i], " ")
		if got, ok := lookupWord(w); !ok || got != want {
			t.Errorf("%q: got %q %v, want %q", w, got, ok, want)
		}
	}
	for _, w := range []string{"", "zzzzzz", "qqq", "a b"} {
		if p, ok := lookupWord(w); ok {
			t.Errorf("%q was found: %q", w, p)
		}
	}
}
