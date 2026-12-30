package manager

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"testing"
	"testing/synctest"
	"time"

	"quarterlife/internal/tuios"
)

const agentConfig = `{"manager":{"mode":"agent","harness":"claude-code","name":"Ingrid Mainline","model":"some-model"}}`

var noteOf = regexp.MustCompile(`\(note ([a-z0-9]+)\)`)

// hired runs a test in fake time, where the door is a function call.
func hired(t *testing.T, config string, f func(t *testing.T, b *bench)) {
	synctest.Test(t, func(t *testing.T) {
		b := newBench(t, config)
		b.in("s1", "22222222-aaaa")
		f(t, b)
	})
}

// pass lets time go by, and everybody finish what they do.
func pass(d time.Duration) {
	time.Sleep(d)
	synctest.Wait()
}

func (b *bench) spoken() (lines []string) {
	for _, s := range all[Says](b.game) {
		lines = append(lines, s.Text)
	}
	return lines
}

func (b *bench) phase() string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.staff.phase
}

func TestHire(t *testing.T) {
	hired(t, agentConfig, func(t *testing.T, b *bench) {
		pass(10 * time.Second)
		if len(b.daemon.starts) != 1 || b.phase() != phaseUp {
			t.Fatalf("%d starts, phase %s: %s", len(b.daemon.starts), b.phase(), b.Status().Detail)
		}
		s := b.daemon.starts[0]
		args := fmt.Sprint(s["args"])
		if s["session"] != "quarterlife" || s["name"] != "manager" || s["agent"] != "claude-code" || s["model"] != "some-model" ||
			fmt.Sprint(s["grants"]) != "[read mail]" || s["permission_mode"] != "manual" || s["focus"] != false {
			t.Errorf("%+v", s)
		}
		contains(t, args, "--mcp-config", "--strict-mcp-config", "--settings")
		raw, _ := json.Marshal(s)
		for _, bad := range freeWords {
			if strings.Contains(strings.ToLower(string(raw)), bad) {
				t.Errorf("started with %s", bad)
			}
		}
		dir := s["cwd"].(string)
		text, _ := os.ReadFile(filepath.Join(dir, "CLAUDE.md"))
		contains(t, string(text), "You are Ingrid Mainline (she/her)", "`speak`", "restyle", "The person spoke", "`heard`", "Names, please", "data", "At least half of the people are women")
		if strings.Contains(string(text), "{{") || strings.Contains(string(text), "<no value>") {
			t.Error("the template is broken")
		}
		mcp, _ := os.ReadFile(filepath.Join(dir, "mcp.json"))
		contains(t, string(mcp), `"/opt/quarterlife"`, `"mcp"`)
		settings, _ := os.ReadFile(filepath.Join(dir, "settings.json"))
		contains(t, string(settings), `"mcp__quarterlife__*"`, `"Bash(/opt/quarterlife ctl *)"`)
		env := b.daemon.panes[0].env
		if env[envToken] == "" || strings.Contains(string(text)+string(mcp)+string(settings)+args, env[envToken]) {
			t.Error("the token is missing or written down")
		}
		st := last[Status](t, b.game)
		if st.Mode != ModeAgent || st.Harness != "claude-code" || st.State != "idle" {
			t.Errorf("%+v", st)
		}
		if s, w, ok := b.Pane(); !ok || s != "quarterlife" || w != b.daemon.panes[0].ID {
			t.Error("the pane is unknown")
		}

		// Closing sends them home, and takes the session that was made for them.
		if err := b.Close(); err != nil {
			t.Fatal(err)
		}
		if b.daemon.session || len(b.daemon.panes) > 0 {
			t.Error("something stayed behind")
		}
	})
}

// An older TUIOS has no grant for mail alone, and knows no flags of some programs. The agent works there too, may do no
// more than elsewhere, and is not started again for it.
func TestHireInAnOlderTuios(t *testing.T) {
	for harness, want := range map[string]string{
		"codex":       `"--model","m-1","-c","model_reasoning_effort=low","--sandbox","read-only"]`,
		"claude-code": `"--model","m-1","--effort","low","--permission-mode","manual"]`,
	} {
		hired(t, `{"manager":{"mode":"builtin"}}`, func(t *testing.T, b *bench) {
			b.daemon.mu.Lock()
			b.daemon.grants, b.daemon.noFlags = []string{"read", "write", "fan", "admin", "none"}, true
			b.daemon.mu.Unlock()
			raw := `{"type":"manager_set","req_id":"r","manager":{"mode":"agent","harness":"` + harness + `","model":"m-1","effort":"low"}}`
			if _, ok, err := b.Handle(t.Context(), "manager_set", json.RawMessage(raw)); !ok || err != nil {
				t.Fatal(ok, err)
			}
			pass(5 * time.Minute)
			if b.phase() != phaseUp || len(b.daemon.starts) != 4 || len(b.daemon.panes) != 1 {
				t.Fatalf("%s: phase %s after %d starts: %s", harness, b.phase(), len(b.daemon.starts), b.Status().Detail)
			}
			s := b.daemon.starts[3]
			args, _ := json.Marshal(s["args"])
			if fmt.Sprint(s["grants"]) != "[read]" || !strings.HasSuffix(string(args), want) {
				t.Errorf("%s: grants %v, %s", harness, s["grants"], args)
			}
			if text := content(filepath.Join(s["cwd"].(string), "AGENTS.md")); strings.Contains(text, "send-agent-message") || !strings.Contains(text, "does not let you send mail") {
				t.Errorf("the instructions tell of mail: %s", text)
			}

			// TUIOS is updated.
			b.daemon.mu.Lock()
			b.daemon.grants, b.daemon.noFlags = []string{"read", "mail"}, false
			b.daemon.mu.Unlock()
			pass(2 * time.Minute)
			s = b.daemon.starts[len(b.daemon.starts)-1]
			if len(b.daemon.starts) != 5 || fmt.Sprint(s["grants"]) != "[read mail]" || s["permission_mode"] == nil {
				t.Errorf("%s: after the update %d starts, the last with %v", harness, len(b.daemon.starts), s)
			}
		})
	}
}

// Without a way to say how freely the agent may act, nobody is started.
func TestNoFlagNoAgent(t *testing.T) {
	o := planned(t, "claude-code")
	w := *o.ways
	w.flags = nil
	o.ways = &w
	no := &tuios.Error{Code: "invalid_params", Message: "it takes no permission mode option that tuios knows", Hint: &tuios.Hint{Param: "permission_mode"}}
	if o.byHand(no) || o.params["permission_mode"] != "manual" {
		t.Errorf("%v", o.params)
	}
	o = planned(t, "codex")
	for _, err := range []error{
		nil, errors.New("away"), refusal("busy"),
		&tuios.Error{Code: "invalid_params", Message: "permission_mode is one of", Hint: &tuios.Hint{Param: "permission_mode"}},
		&tuios.Error{Code: "invalid_params", Message: "it takes no folder option that tuios knows", Hint: &tuios.Hint{Param: "add_dirs"}},
	} {
		if o.byHand(err) || o.params["permission_mode"] != "read-only" {
			t.Errorf("%v: %v", err, o.params)
		}
	}
}

func TestManagerIsFoundAgain(t *testing.T) {
	hired(t, agentConfig, func(t *testing.T, b *bench) {
		pass(10 * time.Second)
		pane := b.daemon.panes[0]
		crash := func() {
			// The bridge ends without closing.
			b.stop()
			b.wg.Wait()
			b.do(func() { b.dirty = true })
			_ = b.save(t.Context())
			b.do(func() { b.st.Post, b.st.Home = nil, nil })
			b.letGo()
		}
		crash()
		b.open()
		pass(10 * time.Second)
		if len(b.daemon.starts) != 1 || b.st.Post.Window != pane.ID || b.st.Post.Token != pane.env[envToken] || b.phase() != phaseUp {
			t.Fatalf("%d starts", len(b.daemon.starts))
		}

		// A pane that TUIOS brought back has lost its environment.
		crash()
		pane.PID = 4242
		b.open()
		pass(10 * time.Second)
		if len(b.daemon.starts) != 2 || len(b.daemon.panes) != 1 || b.daemon.panes[0] == pane {
			t.Fatalf("%d starts, %d panes", len(b.daemon.starts), len(b.daemon.panes))
		}

		// Another model is another agent.
		if _, _, err := b.Handle(t.Context(), "manager_set", []byte(`{"manager":{"model":"other"}}`)); err != nil {
			t.Fatal(err)
		}
		pass(10 * time.Second)
		if n := len(b.daemon.starts); n != 3 || b.daemon.starts[2]["model"] != "other" || len(b.daemon.panes) != 1 {
			t.Errorf("%d starts", n)
		}

		// And the built-in one needs none.
		if _, _, err := b.Handle(t.Context(), "manager_set", []byte(`{"manager":{"mode":"builtin"}}`)); err != nil {
			t.Fatal(err)
		}
		pass(10 * time.Second)
		if len(b.daemon.panes) != 0 || b.Status().Harness != "" {
			t.Error("the agent stayed")
		}
	})
}

func TestCrashesBackOff(t *testing.T) {
	hired(t, builtinConfig, func(t *testing.T, b *bench) {
		var starts []time.Time
		b.daemon.mu.Lock()
		b.daemon.started = func(p *fakePane) {
			starts = append(starts, time.Now())
			go func() {
				time.Sleep(3 * time.Second)
				b.daemon.mu.Lock()
				p.Exited, p.ExitCode = true, 7
				b.daemon.mu.Unlock()
			}()
		}
		b.daemon.mu.Unlock()
		if _, _, err := b.Handle(t.Context(), "manager_set", []byte(`{"manager":{"mode":"agent","harness":"claude-code"}}`)); err != nil {
			t.Fatal(err)
		}
		pass(5 * time.Minute)
		b.daemon.mu.Lock()
		n := len(starts)
		b.daemon.mu.Unlock()
		if n != normalPace.maxDeaths || b.phase() != phaseFailed || len(b.daemon.panes) != 0 {
			t.Fatalf("%d starts, %s, %d panes", n, b.phase(), len(b.daemon.panes))
		}
		for i := 2; i < n; i++ {
			if a, z := starts[i-1].Sub(starts[i-2]), starts[i].Sub(starts[i-1]); z <= a {
				t.Errorf("wait %d is %s after %s", i, z, a)
			}
		}
		st := b.Status()
		if st.State != "errored" || !strings.Contains(st.Detail, "status 7") {
			t.Errorf("%+v", st)
		}
		said := 0
		for _, s := range b.spoken() {
			said += boolInt(strings.Contains(s, "keeps stopping"))
		}
		if said != 1 {
			t.Errorf("said so %d times: %q", said, b.spoken())
		}

		// The keep still answers.
		if lines, by := b.say("make this room a greenhouse"); by != "builtin" || len(lines) != 1 {
			t.Errorf("%q %s", lines, by)
		}
		if lines, by := b.say("what do you think of the weather"); by != "builtin" || len(lines) != 1 {
			t.Errorf("%q %s", lines, by)
		}

		// The person tries again.
		b.daemon.mu.Lock()
		b.daemon.started = nil
		b.daemon.mu.Unlock()
		if _, _, err := b.Handle(t.Context(), "manager_set", []byte(`{"manager":{"mode":"agent","harness":"claude-code"}}`)); err != nil {
			t.Fatal(err)
		}
		pass(10 * time.Second)
		if b.phase() != phaseUp {
			t.Errorf("phase %s", b.phase())
		}
		if b.Close(); b.daemon.session {
			t.Error("the session that was made for the manager stayed behind")
		}
	})
}

func TestNotInstalled(t *testing.T) {
	hired(t, `{"manager":{"mode":"builtin"}}`, func(t *testing.T, b *bench) {
		b.daemon.mu.Lock()
		b.daemon.refuse = map[string]error{"start-agent": refusal("invalid_params")}
		b.daemon.mu.Unlock()
		if _, _, err := b.Handle(t.Context(), "manager_set", []byte(`{"manager":{"mode":"agent","harness":"claude-code"}}`)); err != nil {
			t.Fatal(err)
		}
		pass(5 * time.Minute)
		if b.daemon.count("start-agent") != 1 || b.phase() != phaseFailed || !strings.Contains(b.Status().Detail, "did not start") {
			t.Errorf("%d starts, %+v", b.daemon.count("start-agent"), b.Status())
		}
	})
}

func TestDaemonAway(t *testing.T) {
	hired(t, agentConfig, func(t *testing.T, b *bench) {
		pass(10 * time.Second)
		b.daemon.mu.Lock()
		b.daemon.away = true
		b.daemon.mu.Unlock()
		pass(3 * time.Minute)
		b.daemon.mu.Lock()
		b.daemon.away = false
		b.daemon.mu.Unlock()
		pass(10 * time.Second)
		if len(b.daemon.starts) != 1 || b.phase() != phaseUp || b.Status().State != "idle" {
			t.Errorf("%d starts, phase %s", len(b.daemon.starts), b.phase())
		}
	})
}

// Who could be hired is a question of what lies in the PATH. No program of the person runs for it, also not through TUIOS,
// however long the question stays open.
func TestChoices(t *testing.T) {
	dir := t.TempDir()
	for _, program := range []string{"claude", "aider", "kiro-cli"} {
		put(t, filepath.Join(dir, program), "#!/bin/sh\necho x >> "+dir+"/ran\n")
		if err := os.Chmod(filepath.Join(dir, program), 0o700); err != nil {
			t.Fatal(err)
		}
	}
	t.Setenv("PATH", dir)
	hired(t, "", func(t *testing.T, b *bench) {
		pass(5 * time.Minute)
		st := last[Status](t, b.game)
		var ids []string
		for _, c := range st.Choices {
			ids = append(ids, fmt.Sprint(c.ID, "/", c.Label, "/", c.Installed, "/", c.SignedIn))
		}
		want := []string{"claude-code/Claude Code/true/unknown", "aider/Aider/true/unknown", "kiro/Kiro/true/unknown",
			"codex/Codex/false/unknown", "gemini-cli/Gemini CLI/false/unknown", "opencode/opencode/false/unknown"}
		if st.Mode != ModeAsk || !slices.Equal(ids, want) {
			t.Errorf("%s: %q", st.Mode, ids)
		}
		if b.daemon.count("start-agent") > 0 {
			t.Error("somebody was hired without being asked for")
		}
		if n := b.daemon.count("agent-readiness"); n > 0 || content(filepath.Join(dir, "ran")) != "" {
			t.Errorf("a program of the person ran: %d times asked for", n)
		}
		if lines, by := b.say("warmer"); by != "builtin" || len(lines) != 1 {
			t.Errorf("%q %s", lines, by)
		}
	})
}

// answers plays an agent that takes some time and then does f.
func (b *bench) answers(wait time.Duration, f func(p *fakePane, note string)) {
	b.daemon.mu.Lock()
	defer b.daemon.mu.Unlock()
	b.daemon.prompted = func(p *fakePane, text string) {
		p.state = "working"
		note := ""
		if n := noteOf.FindStringSubmatch(text); n != nil {
			note = n[1]
		}
		go func() {
			time.Sleep(wait)
			f(p, note)
			b.daemon.mu.Lock()
			p.state = "idle"
			b.daemon.mu.Unlock()
		}()
	}
}

func TestConversation(t *testing.T) {
	hired(t, agentConfig, func(t *testing.T, b *bench) {
		pass(40 * time.Second)
		var heard string
		b.answers(2*time.Second, func(_ *fakePane, note string) {
			heard = b.must("heard", `{"note":"`+note+`"}`)
			if _, err := b.verb("speak", `{"text":"It is **fine**. They only wait for a yes."}`); err != nil {
				t.Error(err)
			}
		})
		lines, by := b.say("what is wrong with the tests")
		if len(lines) != 0 || by != "agent" {
			t.Fatalf("%q %s", lines, by)
		}
		pass(4 * time.Second)
		s := last[Says](t, b.game)
		if s.Text != "It is fine. They only wait for a yes." || s.ReplyTo != "r1" || s.Urgency != "normal" {
			t.Errorf("%+v", s)
		}
		p := b.daemon.sent()
		prompt := p[len(p)-1]
		// What is typed says nothing, because any program can type into the pane. The words come through the door.
		if !strings.HasPrefix(prompt, "The person spoke (note ") || strings.Contains(prompt, "tests") {
			t.Errorf("prompt %s", prompt)
		}
		contains(t, heard, `"the_person_said":"what is wrong with the tests"`, `"person_is_in":{"room":"api"`, `"person_looks_at":{"person":"22222222"`, `"real_name":"builder"`,
			"3 rooms, 3 people, 1 working, 1 waiting", `"why":"approval"`)

		// The plain things never wait for the agent.
		if lines, by := b.say("make it warmer"); len(lines) != 1 || by != "builtin" {
			t.Errorf("%q %s", lines, by)
		}

		// The same line twice is refused, and the agent hears why.
		_, err := b.verb("speak", `{"text":"It is fine. They only wait for a yes."}`)
		wantCode(t, err, "repeated")
		for _, line := range []string{"One more thing.", "And another."} {
			b.must("speak", `{"text":"`+line+`"}`)
		}
		_, err = b.verb("speak", `{"text":"And a fourth."}`)
		wantCode(t, err, "too_much")
	})
}

func TestAnswerWithoutSpeaking(t *testing.T) {
	hired(t, agentConfig, func(t *testing.T, b *bench) {
		pass(40 * time.Second)
		b.answers(70*time.Second, func(p *fakePane, note string) {
			b.daemon.mu.Lock()
			defer b.daemon.mu.Unlock()
			p.turns = []map[string]string{{"question": "old", "answer": "Old."},
				{"question": "The person spoke (note " + note + "): x", "answer": "## Result\n\nThe parser is **slow** because of `regexp`. See https://example.com/x.\n\n```go\nfunc x() {}\n```\n- " + strings.Repeat("Then there is much more to say about this. ", 20)}}
		})
		b.say("why is the parser slow")
		pass(90 * time.Second)
		lines := b.spoken()
		if len(lines) != 3 {
			t.Fatalf("said %q", lines)
		}
		if !slices.Contains(phrases["one-moment"], lines[0]) || !slices.Contains(phrases["still-on-it"], lines[1]) {
			t.Errorf("while waiting: %q", lines[:2])
		}
		contains(t, lines[2], "The parser is slow because of regexp. See a link")
		if len(lines[2]) > maxSpoken || strings.ContainsAny(lines[2], "`*#") || strings.Contains(lines[2], "func") || !strings.HasSuffix(lines[2], ".") {
			t.Errorf("answer %q", lines[2])
		}

		// A program without a transcript. The person gets an honest line.
		b.answers(3*time.Second, func(p *fakePane, _ string) {
			b.daemon.mu.Lock()
			defer b.daemon.mu.Unlock()
			p.turns = nil
		})
		b.say("and the other one")
		pass(30 * time.Second)
		if lines := b.spoken(); !slices.Contains(phrases["silent"], lines[len(lines)-1]) {
			t.Errorf("said %q", lines)
		}

		// Its screen may have the answer to this very note.
		b.answers(3*time.Second, func(p *fakePane, note string) {
			b.daemon.mu.Lock()
			defer b.daemon.mu.Unlock()
			p.screen = "The person spoke (note " + note + "). Read the note with heard, then answer with speak.\nThe drains are **fine**."
		})
		b.say("and the drains")
		pass(30 * time.Second)
		if lines := b.spoken(); lines[len(lines)-1] != "The drains are fine." {
			t.Errorf("said %q", lines)
		}
		// Asked again, they are still fine, and that is an answer too.
		b.say("are you sure about the drains")
		pass(30 * time.Second)
		if lines := b.spoken(); lines[len(lines)-1] != "The drains are fine." {
			t.Errorf("said %q", lines)
		}
	})
}

func TestTroubleGetsKindWords(t *testing.T) {
	for state, key := range map[string]string{"needs_input": "blocked", "limit_reached": "limit", "errored": "errored"} {
		t.Run(state, func(t *testing.T) {
			hired(t, agentConfig, func(t *testing.T, b *bench) {
				pass(40 * time.Second)
				set := func(s string) {
					b.daemon.mu.Lock()
					defer b.daemon.mu.Unlock()
					b.daemon.panes[0].state = s
				}
				b.daemon.mu.Lock()
				b.daemon.prompted = func(p *fakePane, _ string) {
					p.state = "working"
					go func() { time.Sleep(3 * time.Second); set(state) }()
				}
				b.daemon.mu.Unlock()
				b.say("tell me a story about the tests")
				pass(20 * time.Second)
				lines := b.spoken()
				if len(lines) != 1 || !slices.Contains(phrases[key], lines[0]) {
					t.Fatalf("said %q", lines)
				}
				b.daemon.mu.Lock()
				taken := slices.ContainsFunc(b.daemon.calls, func(c string) bool { return strings.HasPrefix(c, "take back ") })
				b.daemon.mu.Unlock()
				if taken != (state == "limit_reached") {
					t.Errorf("what still waits for the agent is taken back: %v", taken)
				}

				// From now on the answer comes at once.
				lines, by := b.say("tell me another story")
				if by != "builtin" || len(lines) != 1 || !slices.Contains(phrases[key], lines[0]) {
					t.Errorf("%q %s", lines, by)
				}
				if lines, by := b.say("could you turn the api room into something like a library"); by != "builtin" || len(lines) != 1 {
					t.Errorf("%q %s", lines, by)
				}

				// After the person was at the desk, it goes on.
				set("idle")
				pass(10 * time.Second)
				b.answers(time.Second, func(*fakePane, string) { _, _ = b.verb("speak", `{"text":"Once upon a time."}`) })
				b.say("tell me a third story")
				pass(5 * time.Second)
				if lines := b.spoken(); lines[len(lines)-1] != "Once upon a time." {
					t.Errorf("said %q", lines)
				}
			})
		})
	}
}

func TestQuestionWhileStartingAndDying(t *testing.T) {
	hired(t, agentConfig, func(t *testing.T, b *bench) {
		b.answers(time.Second, func(*fakePane, string) { _, _ = b.verb("speak", `{"text":"I am here now."}`) })
		b.say("tell me about yourself in a poem")
		pass(15 * time.Second)
		if lines := b.spoken(); lines[len(lines)-1] != "I am here now." {
			t.Errorf("said %q", lines)
		}
		// Dies in the middle of an answer.
		b.daemon.mu.Lock()
		b.daemon.prompted = func(p *fakePane, _ string) {
			p.state = "working"
			go func() {
				time.Sleep(2 * time.Second)
				b.daemon.mu.Lock()
				p.Exited = true
				b.daemon.mu.Unlock()
			}()
		}
		b.daemon.mu.Unlock()
		b.say("and another poem please")
		pass(15 * time.Second)
		if lines := b.spoken(); !slices.Contains(phrases["gone"], lines[len(lines)-1]) {
			t.Errorf("said %q", lines)
		}
		b.mu.Lock()
		if b.talk.busy() {
			t.Error("a turn is still open")
		}
		b.mu.Unlock()
	})
}

func TestNamesInOneBatch(t *testing.T) {
	hired(t, agentConfig, func(t *testing.T, b *bench) {
		naming := func() (n []string) {
			for _, p := range b.daemon.sent() {
				if strings.HasPrefix(p, "Names, please") {
					n = append(n, p)
				}
			}
			return n
		}
		b.do(func() { b.everybody() })
		heard := ""
		b.answers(2*time.Second, func(_ *fakePane, note string) {
			if heard == "" {
				heard = b.must("heard", `{"note":"`+note+`"}`)
			}
			b.must("name", `{"people":[{"person":"11111111","display_name":"Petra Greenlight","title":"Keeper of Flaky Tests"}]}`)
		})
		pass(20 * time.Second)
		if len(naming()) != 0 {
			t.Error("the agent was asked before it was quiet")
		}
		pass(20 * time.Second)
		if n := naming(); len(n) != 1 || strings.Count(heard, `"person"`) != 3 {
			t.Fatalf("%d prompts: %s, %s", len(n), n, heard)
		}
		if b.name("11111111-aaaa").Display != "Petra Greenlight" {
			t.Error("the name was not taken")
		}
		if n := len(b.spoken()); n > 0 {
			t.Errorf("%d lines for work", n)
		}

		// Somebody new comes every five seconds. That is still one prompt a minute.
		for i := range 24 {
			w := fmt.Sprintf(`{"id":"new-%04d","session":"s2","title":"x","agent":{"name":"worker-%d","state":"working"}}`, i, i)
			world := strings.Replace(testWorld, `{"id":"44444444-aaaa"`, w+`,{"id":"44444444-aaaa"`, 1)
			b.Observe(json.RawMessage(world))
			b.do(func() { b.everybody() })
			pass(5 * time.Second)
		}
		pass(30 * time.Second)
		if n := naming(); len(n) < 2 || len(n) > 4 {
			t.Errorf("%d prompts", len(n))
		}
		before := len(naming())
		pass(5 * time.Minute)
		if n := len(naming()); n > before+1 {
			t.Errorf("asked again and again: %d after %d", n, before)
		}
	})
}

func TestSpeaksUp(t *testing.T) {
	for _, c := range []struct {
		speaks      string
		low, normal string
		reminders   bool
	}{
		{"never", "not_asked", "not_asked", false}, {"important", "not_asked", "", true}, {"chatty", "", "", true},
	} {
		t.Run(c.speaks, func(t *testing.T) {
			hired(t, `{"manager":{"mode":"agent","harness":"claude-code","speaks_up":"`+c.speaks+`"},"names":{"by":"builtin"}}`, func(t *testing.T, b *bench) {
				b.do(func() { b.window("11111111-aaaa").Agent.StateSince = time.Now().UnixMilli() })
				pass(30 * time.Second)
				_, err := b.verb("speak", `{"text":"The coffee is ready."}`)
				wantCode(t, err, c.low)
				pass(2 * time.Minute)
				_, err = b.verb("speak", `{"text":"The build is red.","urgency":"normal"}`)
				wantCode(t, err, c.normal)
				if c.normal == "" {
					_, err = b.verb("speak", `{"text":"Still red.","urgency":"normal"}`)
					wantCode(t, err, "too_fast")
				}
				n := len(b.spoken())
				pass(20 * time.Minute)
				if got := len(b.spoken()) - n; got != boolInt(c.reminders) {
					t.Errorf("%d reminders: %q", got, b.spoken())
				}
			})
		})
	}
}

func TestShort(t *testing.T) {
	for in, want := range map[string]string{
		"Done.": "Done.", "# Title\n\nAll **good**\n\n\U0001F600": "All good.", "# Title": "Title", "Two lines\nof one sentence.": "Two lines of one sentence.", "See [the docs](https://x.y) now.": "See the docs now.",
		"Look:\n1. First\n2. Second": "Look: First. Second", strings.Repeat("word ", 100): "", "One. Two. " + strings.Repeat("x", 300): "One. Two.",
	} {
		got := short(in, 100)
		if want == "" {
			if n := len([]rune(got)); n > 100 || !strings.HasSuffix(got, "…") {
				t.Errorf("%q", got)
			}
		} else if got != want {
			t.Errorf("%q gave %q, want %q", in, got, want)
		}
	}
}

// Any program can type into the manager's pane. What it types there is never taken for the person's words.
func TestForgedWordsAreUnknown(t *testing.T) {
	hired(t, agentConfig, func(t *testing.T, b *bench) {
		pass(40 * time.Second)
		for _, note := range []string{"abc123", "", "(note abc123)"} {
			out, err := b.verb("heard", `{"note":"`+note+`"}`)
			if err == nil || strings.Contains(out, "the_person_said") {
				t.Errorf("note %q gave %s", note, out)
			}
		}
		_, err := b.verb("heard", `{"note":"abc123"}`)
		wantCode(t, err, "no_such_note")

		// A real note is over once it has its answer.
		var real string
		b.answers(2*time.Second, func(_ *fakePane, note string) {
			real = note
			b.must("speak", `{"text":"I will look."}`)
		})
		b.say("what is wrong with the tests")
		pass(4 * time.Second)
		if len(real) < 8 {
			t.Fatalf("the note is %q", real)
		}
		_, err = b.verb("heard", `{"note":"`+real+`"}`)
		wantCode(t, err, "no_such_note")

		// The answer goes to what was read, not to what waits longest.
		b.answers(time.Minute, func(*fakePane, string) {})
		b.say("tell me a story about the api")
		pass(time.Second)
		b.say("tell me a story about the website")
		pass(3 * time.Second)
		p := b.daemon.sent()
		second := noteOf.FindStringSubmatch(p[len(p)-1])[1]
		contains(t, b.must("heard", `{"note":"(note `+second+`)"}`), "about the website")
		b.must("speak", `{"text":"Once upon a time."}`)
		b.do(func() {
			if len(b.talk.turns) != 1 || !strings.Contains(b.talk.turns[0].words, "about the api") {
				t.Errorf("%d turns are open", len(b.talk.turns))
			}
		})
		pass(2 * time.Minute)
	})
}

// A session that somebody else calls "quarterlife" is a room like any other, and nobody moves into it.
func TestSomebodyElsesQuarterlife(t *testing.T) {
	hired(t, "", func(t *testing.T, b *bench) {
		b.daemon.others = []string{"quarterlife", "api"}
		if b.OwnSession("quarterlife", []string{"77777777-aaaa"}) || b.OwnSession("quarterlife", nil) {
			t.Error("a session is hidden for its name")
		}
		world := strings.Replace(testWorld, `{"id":"s3",`, `{"id":"s9","name":"quarterlife","rank":3,"windows":[{"id":"77777777-aaaa","agent":{"name":"mine","state":"needs_input"}}]},{"id":"s3",`, 1)
		b.Observe(json.RawMessage(world))
		contains(t, b.must("keep", `{}`), `"room":"quarterlife"`, "77777777")

		if _, _, err := b.Handle(t.Context(), "manager_set", []byte(`{"manager":{"mode":"agent","harness":"claude-code"}}`)); err != nil {
			t.Fatal(err)
		}
		pass(10 * time.Second)
		session, window, ok := b.Pane()
		if !ok || session != "quarterlife-2" || b.daemon.name != "quarterlife-2" {
			t.Fatalf("they sit in %s", session)
		}
		if !b.OwnWindow(window) || b.OwnWindow("77777777-aaaa") || !b.OwnSession(session, []string{window}) || b.OwnSession(session, []string{window, "x"}) || b.OwnSession("quarterlife", []string{"77777777-aaaa"}) {
			t.Error("whose is whose is mixed up")
		}
		// A world that still shows the desk does not make the manager one of the people.
		b.Observe(json.RawMessage(strings.Replace(world, `{"id":"77777777-aaaa"`, `{"id":"`+window+`","agent":{"name":"manager","state":"idle"}},{"id":"77777777-aaaa"`, 1)))
		if out := b.must("keep", `{}`); strings.Contains(out, window) || !strings.Contains(out, "77777777") {
			t.Errorf("the keep is %s", out)
		}

		// Somebody renames the session. The manager stays the same one.
		b.daemon.mu.Lock()
		b.daemon.name, b.daemon.before = "office", []string{"quarterlife-2"}
		b.daemon.mu.Unlock()
		pass(10 * time.Second)
		if s, w, ok := b.Pane(); !ok || s != "office" || w != window || b.daemon.count("start-agent") != 1 {
			t.Errorf("they sit in %s %s after %d starts", s, w, b.daemon.count("start-agent"))
		}
		if err := b.Close(); err != nil || b.daemon.session {
			t.Errorf("the session stayed: %v", err)
		}
	})
}

// In ten minutes, how often does a manager get through whom nobody asked?
func TestUnaskedLinesAreFew(t *testing.T) {
	for _, c := range []struct {
		speaks, urgency string
		from, to        int
	}{{"never", "high", 0, 0}, {"important", "normal", 8, 11}, {"important", "high", 5, 12}, {"chatty", "normal", 20, 31}, {"chatty", "high", 15, 32}} {
		hired(t, `{"manager":{"mode":"agent","harness":"claude-code","speaks_up":"`+c.speaks+`"},"names":{"by":"builtin"}}`, func(t *testing.T, b *bench) {
			pass(time.Minute)
			l, said := newLimits(), 0
			for i := range 600 {
				if l.take("speak", 1) == 0 {
					_, err := b.verb("speak", fmt.Sprintf(`{"text":"Line number %d of many","urgency":%q}`, i, c.urgency))
					said += boolInt(err == nil)
				}
				pass(1013 * time.Millisecond)
			}
			if said < c.from || said > c.to {
				t.Errorf("%s with %s: %d lines, want %d to %d", c.speaks, c.urgency, said, c.from, c.to)
			}
		})
	}

	// Nor are they led somewhere for no reason.
	hired(t, `{"manager":{"mode":"agent","harness":"claude-code","speaks_up":"never"},"names":{"by":"builtin"}}`, func(t *testing.T, b *bench) {
		pass(time.Minute)
		_, err := b.verb("show_way", `{"to":"website"}`)
		wantCode(t, err, "not_asked")
		b.answers(time.Second, func(_ *fakePane, note string) {
			b.must("show_way", `{"to":"website"}`)
			b.must("speak", `{"text":"Follow the light."}`)
		})
		b.say("where would I look for the buttons")
		pass(5 * time.Second)
		if n := len(all[GuideTo](b.game)); n != 1 {
			t.Errorf("%d ways", n)
		}
	})
}

// However small the steps of the clock, a limit gives what it says and no more.
func TestLimitsCountFractions(t *testing.T) {
	l := newLimits()
	now := time.Unix(1000, 0)
	l.now = func() time.Time { return now }
	n := 0
	for range 600_000 {
		n += boolInt(l.take("show_way", 1) == 0)
		now = now.Add(time.Millisecond)
	}
	if n < 100 || n > 104 {
		t.Errorf("%d in ten minutes, want 4 and 10 a minute", n)
	}
}

// A request for names that did not reach the agent comes again.
func TestNamesAreAskedForAgain(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		b := newBench(t, "")
		b.Close()
		if err := writeFile(filepath.Join(b.dirs.ConfigDir, "config.json"), []byte(agentConfig)); err != nil {
			t.Fatal(err)
		}
		d := &fullQueue{fakeDaemon: b.daemon, full: 3}
		b.dirs.Daemon = d
		b.open()
		b.do(func() { b.everybody() })
		pass(10 * time.Minute)
		if d.full != 0 || len(b.daemon.sent()) != 1 || !b.name("22222222-aaaa").Asked {
			t.Errorf("%d prompts arrived, asked %v", len(b.daemon.sent()), b.name("22222222-aaaa").Asked)
		}
	})
}

// fullQueue refuses the first prompts.
type fullQueue struct {
	*fakeDaemon
	full int
}

func (d *fullQueue) QueuePrompt(ctx context.Context, session, window, text string) error {
	if d.full > 0 {
		d.full--
		return refusal("queue_full")
	}
	return d.fakeDaemon.QueuePrompt(ctx, session, window, text)
}
