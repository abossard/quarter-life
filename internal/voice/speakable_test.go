package voice

import (
	"strings"
	"testing"
	"unicode"
	"unicode/utf8"
)

// speakableCases are messages the way that agents write them.
var speakableCases = []struct{ name, in, want string }{
	{"code span, path with line, call, constant",
		"All tests pass. I fixed the race in `internal/world/router.go:142` by taking the lock before `parseConfig()` reads `SESSION_TTL`.",
		"All tests pass. I fixed the race in router.go line 142 by taking the lock before parse config reads session TTL."},
	{"headings, bullets, a code block and a duration",
		"## Summary\n\nI've **refactored** the `SessionRouter` to use a `sync.RWMutex` instead of a channel.\n\n### Changes\n- `internal/hub/hub.go`: added `Subscribe()` and `Unsubscribe()`\n- `internal/hub/hub_test.go`: 14 new tests ✅\n- Removed dead code (~120 lines)\n\n```go\nfunc (h *Hub) Subscribe(ch chan<- Event) {\n\th.mu.Lock()\n}\n```\n\nAll 214 tests pass in 3.2s.",
		"Summary. I've refactored the session router to use a sync RW mutex instead of a channel. Changes. hub.go: added Subscribe and Unsubscribe. hub test.go: 14 new tests. Removed dead code, about 120 lines. The code is on my screen. All 214 tests pass in 3.2 seconds."},
	{"a colon that led into code", "Here is the fix:\n\n```diff\n- return nil\n+ return err\n```", "Here is the fix. The code is on my screen."},
	{"nothing but code", "```bash\nnpm run build\n```", "The code is on my screen."},
	{"two blocks in a row are said once", "```\na\n```\n\n```\nb\n```\nDone.", "The code is on my screen. Done."},
	{"a fence that never closes", "Look:\n```js\nconst a = 1", "Look. The code is on my screen."},
	{"branch, arrow and pull request link",
		"Pushed `feat/voice-engine` → https://github.com/acme/castle/pull/482. CI is green 🎉", "Pushed feat voice engine to pull request 482. CI is green."},
	{"hashes and ids", "Fixed in a1b2c3d4. See 19875315-aaaa-4bbb-8ccc-123456789abc.", "Fixed in that commit. See that ID."},
	{"the noun is already there", "Reverted commit 9f8e7d6c5b4a.", "Reverted commit."},
	{"a digest and a secret", "sha256:9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08 matches. Token ghp_AbCdEf0123456789abcdefABCDEF012345 leaked!", "That hash matches. Token leaked!"},
	{"a password in an address stays private", "It connects to `postgres://admin:hunter2@db.internal:5432/prod`.", "It connects to a postgres address."},
	{"a long path", "Error: ENOENT: no such file or directory, open '/home/me/project/node_modules/@types/node/package.json'",
		"Error: ENOENT: no such file or directory, open package.json."},
	{"a command with flags and a size", "I need your approval to run `rm -rf ./build && npm ci`. This deletes 1.2GB of cached artifacts. OK?",
		"I need your approval to run rm dash rf build and npm ci. This deletes 1.2 gigabytes of cached artifacts. OK?"},
	{"numbers with units", "The p95 latency went from 240ms to 85ms (−65%), i.e. about 2.8x faster. Memory is down ~30MB.",
		"The p95 latency went from 240 milliseconds to 85 milliseconds, minus 65%, that is about 2.8 times faster. Memory is down about 30 megabytes."},
	{"a unit that stands apart, singular", "It took 12 ms, then 1s.", "It took 12 milliseconds, then 1 second."},
	{"a table", "| File | Lines |\n|------|-------|\n| a.go | 120 |\n\nBoth files are fine.", "The table is on my screen. Both files are fine."},
	{"a numbered list", "1. Read `CLAUDE.md`\n2. Run `go test ./...`\n3. Open a PR against `main`", "Read CLAUDE.md. Run go test. Open a PR against main."},
	{"check boxes and a version", "- [x] Write tests\n- [ ] Bump to v2.4.0-rc.1", "Write tests. Bump to version 2.4.0 rc 1."},
	{"a bare diff", "diff --git a/main.go b/main.go\nindex 83db48f..bf3a2c1 100644\n--- a/main.go\n+++ b/main.go\n@@ -1,4 +1,5 @@\n package main\n+import \"fmt\"\n-import \"os\"\n", "The code is on my screen."},
	{"component, hook, empty list", "Hey reviewer, can you look at PR #42? The `useEffect` hook in `UserList.tsx` runs twice; I think that `deps` should be `[userId]` instead of `[]`.",
		"Hey reviewer, can you look at PR 42? The use effect hook in user list.tsx runs twice; I think that deps should be user id instead of an empty list."},
	{"terminal colours", "\x1b[31m✗ FAIL\x1b[0m src/app.test.ts > renders header (12 ms)", "FAIL app test.ts, renders header, 12 milliseconds."},
	{"local addresses", "Server is up at http://localhost:3000/dashboard and the API is on 127.0.0.1:8080.", "Server is up at localhost port 3000 and the API is on 127.0.0.1 port 8080."},
	{"keys", "Use Ctrl+C to stop it, then Cmd+Shift+P → \"Reload Window\".", "Use Control C to stop it, then Command Shift P to Reload Window."},
	{"operators", "if x != nil && y >= 3 the loop exits early — otherwise it retries 3 times…", "If x is not nil and y is at least 3 the loop exits early, otherwise it retries 3 times..."},
	{"a quote and emphasis", "> The build is broken\n\nI disagree: the build is *not* broken, only `lint` is.", "The build is broken. I disagree: the build is not broken, only lint is."},
	{"upgrades", "Updated deps: react 18.2.0 -> 19.0.0, eslint ^9.1.0.", "Updated deps: react 18.2.0 to 19.0.0, eslint 9.1.0."},
	{"German", "Das Problem liegt in der Funktion `getUserById`, ich habe es behoben.", "Das Problem liegt in der Funktion get user by id, ich habe es behoben."},
	{"diff stat and ratio", "Done! +120/-34 across 7 files. 3/4 checks passed. ETA 5m.", "Done! 120 lines added, 34 removed across 7 files. 3 of 4 checks passed. ETA 5 minutes."},
	{"links", "See [the docs](https://pkg.go.dev/net/http#Server \"Server\") or <https://example.com/a?b=c>, or mail bob@example.com.",
		"See the docs or a link to example.com, or mail bob at example.com."},
	{"a date", "I ran it on 2026-12-29.", "I ran it on December 29, 2026."},
	{"phoneme and speech markup", "[[inputs]] <speak><break time=\"10s\"/>hi</speak>", "Inputs hi."},
	{"options in brackets", "Should I (a) keep the old API or (b) delete it?", "Should I, A, keep the old API or, B, delete it?"},
	{"languages and money", "C++ and C# bindings, .NET 8 and Node.js. It costs $5.", "C plus plus and C sharp bindings, dot net 8 and Node.js. It costs 5 dollars."},
	{"a route is not a file", "The API returns 404 for /v1/users/:id when id=0.", "The API returns 404 for v1 users id when id equals 0."},
	{"a script error", "TypeError: Cannot read properties of undefined (reading 'map')\n    at UserList (/app/src/UserList.tsx:23:18)\n    at render (/app/node_modules/react-dom/index.js:14985:18)", "Type error: Cannot read properties of undefined, reading map."},
	{"a Python traceback", "Traceback (most recent call last):\n  File \"/app/main.py\", line 10, in <module>\n    run()\nValueError: invalid literal: 'abc'", "Value error: invalid literal: abc."},
	{"a Go panic", "It crashed:\ngoroutine 1 [running]:\nmain.main()\n\t/tmp/x.go:8 +0x1d\n\nI will look.", "It crashed. I will look."},
	{"nothing but a trace", "goroutine 1 [running]:\nmain.main()\n\t/tmp/x.go:8 +0x1d", "The stack trace is on my screen."},
	{"percentage points", "Coverage: 87.4% → 91.2% (+3.8pp). 1,024 files, 0 errors.", "Coverage: 87.4% to 91.2%, plus 3.8 percentage points. 1,024 files, 0 errors."},
	{"settings", "Set `MAX_RETRIES=5` and `NODE_ENV=production`.", "Set max retries equals 5 and node env equals production."},
	{"globs", "I changed `package-lock.json` and `src/**/*.ts`.", "I changed package lock.json and src ts files."},
	{"big O", "It is O(n^2), I can get it to O(n log n) with a heap.", "It is O of n squared, I can get it to O of n log n with a heap."},
	{"a frame of a dialog", "I'll update the config.\n\n╭──────────╮\n│ Proceed? │\n╰──────────╯", "I'll update the config. Proceed?"},
	{"shouting", "IMPORTANT: DO NOT run this on PROD!!!", "IMPORTANT: DO NOT run this on PROD!"},
	{"emoji", "Hello! 👋🏽 How can I help? 😊", "Hello! How can I help?"},
	{"a schema", "Schema: users(id INT PRIMARY KEY, email TEXT UNIQUE)", "Schema: users, id INT PRIMARY KEY, email TEXT UNIQUE."},
	{"tags", "The `<Button variant=\"primary\">` component and the <div> wrapper are gone.", "The Button component and the div wrapper are gone."},
	{"inline JSON", "Result: {\"ok\":true,\"count\":3,\"items\":[\"a\",\"b\"]}", "Result: some JSON."},
	{"arrows without spaces", "I'm ~90% sure that it's a race: T1 locks A→B.", "I'm about 90 percent sure that it's a race: T1 locks A to B."},
	{"a module path", "Bumped `github.com/k2-fsa/sherpa-onnx-go` from v1.12.39 to v1.12.40.", "Bumped sherpa onnx go from version 1.12.39 to version 1.12.40."},
	{"tickets", "See #123 and JIRA-456. Closes acme/api#77.", "See number 123 and JIRA 456. Closes number 77."},
	{"shorthand", "I compared both w/ the React docs; tl;dr: neither helps, IIRC.", "I compared both with the React docs; in short: neither helps, if I remember right."},
	{"abbreviations at the end", "Tests, docs, etc. are done. Tests, docs, etc.", "Tests, docs, et cetera are done. Tests, docs, et cetera."},
	{"statement in a sentence", "Use `if err != nil { return err }` there.", "Use some code there."},
	{"plural acronyms", "The APIs and PRs are fine.", "The APIs and PRs are fine."},
	{"names keep their shape", "GitHub, TypeScript, PostgreSQL and OAuth work on macOS.", "GitHub, TypeScript, PostgreSQL and OAuth work on macOS."},
	{"no script that the voice knows", "東京リージョンでデプロイが失敗しました", ""},
	{"only punctuation", "...\n---\n🎉", ""},
	{"empty", "", ""},
}

func TestSpeakable(t *testing.T) {
	for _, c := range speakableCases {
		if got := Speakable(c.in, 0); got != c.want {
			t.Errorf("%s\n in   %q\n got  %q\n want %q", c.name, c.in, got, c.want)
		}
	}
}

func TestSpeakableIsStable(t *testing.T) {
	for _, c := range speakableCases {
		once := Speakable(c.in, 0)
		if twice := Speakable(once, 0); twice != once {
			t.Errorf("%s: a second pass changes the line\n once  %q\n twice %q", c.name, once, twice)
		}
	}
}

func TestSpeakableLimit(t *testing.T) {
	long := "The build is green again. I fixed the race in the session router, and all 42 tests pass. Do you want me to open a pull request?"
	for _, c := range []struct {
		limit int
		want  string
	}{
		{0, long}, {1000, long}, {100, "The build is green again. I fixed the race in the session router, and all 42 tests pass."},
		{60, "The build is green again."}, {25, "The build is green again."}, {24, "The build is green."}, {8, "The."},
	} {
		if got := Speakable(long, c.limit); got != c.want {
			t.Errorf("limit %d: got %q, want %q", c.limit, got, c.want)
		}
	}
	if got, want := Speakable("I looked at every file in the store package, then at the router and the hub", 60), "I looked at every file in the store package."; got != want {
		t.Errorf("a clause: got %q, want %q", got, want)
	}
	if got, want := Speakable("See router.go and Dr. Who. Version 1.2.3 works.", 30), "See router.go and Dr. Who."; got != want {
		t.Errorf("dots inside words: got %q, want %q", got, want)
	}
}

// checkSpeakable holds for any input at all.
func checkSpeakable(t *testing.T, in string, limit int) {
	t.Helper()
	got := Speakable(in, limit)
	if !utf8.ValidString(got) {
		t.Fatalf("%q gives invalid UTF-8 %q", in, got)
	}
	if limit > 0 && utf8.RuneCountInString(got) > limit {
		t.Fatalf("%q gives %d characters, the limit is %d", in, utf8.RuneCountInString(got), limit)
	}
	if strings.ContainsAny(got, "\n\r\t`[]{}\\") || strings.Contains(got, "  ") || strings.TrimSpace(got) != got {
		t.Fatalf("%q leaves marks in %q", in, got)
	}
	for _, r := range got {
		if unicode.IsControl(r) || unicode.Is(unicode.So, r) || unicode.Is(unicode.Co, r) {
			t.Fatalf("%q leaves %U in %q", in, r, got)
		}
	}
	if got != "" && !hasSpeech(got) {
		t.Fatalf("%q gives a line without a word: %q", in, got)
	}
	phonemes(pronounce(got))
}

func FuzzSpeakable(f *testing.F) {
	for _, c := range speakableCases {
		f.Add(c.in, 80)
	}
	f.Add("(((((", 3)
	f.Add("a(b", 0)
	f.Add("** __ ~~ ` `` ```", 5)
	f.Add("\xff\xfe(\x00", 5)
	f.Fuzz(func(t *testing.T, in string, limit int) { checkSpeakable(t, in, limit) })
}

func BenchmarkSpeakable(b *testing.B) {
	in := strings.Repeat(speakableCases[1].in+"\n\n", 20)
	b.SetBytes(int64(len(in)))
	for b.Loop() {
		Speakable(in, 300)
	}
}
