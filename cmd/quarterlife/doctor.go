package main

import (
	"context"
	"errors"
	"fmt"
	"io"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"time"

	"quarterlife/demo"
	"quarterlife/internal/engine"
	"quarterlife/internal/hub"
	"quarterlife/internal/tuios"
	"quarterlife/internal/voice"
)

// finding is the result of one check. A problem stops the game, a remark does not.
type finding struct {
	ok      bool
	remark  bool
	text    string
	details []string
}

func good(format string, args ...any) finding {
	return finding{ok: true, text: fmt.Sprintf(format, args...)}
}

func remark(text string, details ...string) finding {
	return finding{remark: true, text: text, details: details}
}

func problem(text string, details ...string) finding { return finding{text: text, details: details} }

// lines takes an error apart: what is wrong, and what helps.
func lines(err error) (first string, rest []string) {
	all := strings.Split(err.Error(), "\n")
	return all[0], all[1:]
}

func doctor(ctx context.Context, o options, out io.Writer) error {
	checks := []struct {
		name string
		look func(context.Context, options) finding
	}{
		{"TUIOS", checkDaemon}, {"Person", checkPresence}, {"Demo", checkTuios}, {"Display", checkScreen}, {"Game", checkGame},
		{"Godot", checkGodot}, {"Voice", checkVoices}, {"Bridge", checkPort}, {"Browser", checkPack},
	}
	bad := 0
	for _, c := range checks {
		f := c.look(ctx, o)
		mark := "ok"
		switch {
		case f.remark:
			mark = "note"
		case !f.ok:
			mark = "FAIL"
			bad++
		}
		fmt.Fprintf(out, "%-4s  %-8s %s\n", mark, c.name, f.text)
		for _, d := range f.details {
			fmt.Fprintf(out, "%16s%s\n", "", d)
		}
	}
	if bad > 0 {
		return fmt.Errorf("%d of %d checks failed", bad, len(checks))
	}
	fmt.Fprintln(out, "\nThe keep is ready.")
	return nil
}

func checkDaemon(ctx context.Context, o options) finding {
	socket, err := findSocket(o)
	if err != nil {
		first, rest := lines(err)
		if _, missing := exec.LookPath("tuios"); errors.Is(err, errNotRunning) && missing == nil {
			return remark(first, "That is fine before you have started it, and the demo works without it.",
				"For your own sessions start tuios first, and then "+me+" in another, ordinary terminal window.")
		}
		return problem(first, rest...)
	}
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	conn, err := tuios.Dial(ctx, socket)
	if err != nil {
		return problem(err.Error())
	}
	defer conn.Close()
	hello, err := tuios.Greet(ctx, conn)
	if err != nil {
		return problem("the daemon at "+socket+" does not answer", err.Error())
	}
	var list struct {
		Agents []tuios.Agent `json:"agents"`
	}
	if err := conn.Call(ctx, "list-agents", tuios.Params{"all_sessions": true}, &list); err != nil {
		return problem("the daemon at "+socket+" does not list its agents", err.Error())
	}
	f := good("version %s at %s, %d sessions, %d agents", hello.DaemonVersion, socket, hello.Sessions, len(list.Agents))
	var known verbList
	if err := conn.Call(ctx, "list-verbs", nil, &known); err != nil {
		return remark(f.text, "It does not say what it can do: "+err.Error())
	}
	if missing := known.missing(); len(missing) > 0 {
		f.details = []string{"Quarter-Life was made for a newer one. All works with this one too, only these are missing: " + strings.Join(missing, ", ") + "."}
	}
	return f
}

// verbList is the answer of list-verbs.
type verbList struct {
	Verbs []struct {
		Verb    string
		Params  []verbField
		Returns []verbField
	}
}

type verbField struct {
	Name     string
	Accepted []string
}

// field finds a parameter of a verb, or a field of its answer.
func (l verbList) field(verb, name string) (f verbField, ok bool) {
	for _, v := range l.Verbs {
		for _, f := range slices.Concat(v.Params, v.Returns) {
			if v.Verb == verb && f.Name == name {
				return f, true
			}
		}
	}
	return f, false
}

// missing is what a player does not get from a TUIOS that knows only these verbs.
func (l verbList) missing() (out []string) {
	has := func(verb, name string) bool { _, ok := l.field(verb, name); return ok }
	if !has("take-hold", "name") {
		out = append(out, "who asked the others to wait (holds)")
	}
	if !has("list-windows", "foreground") { // No verb says that list-sessions got the branches at that time too.
		out = append(out, "the branch of a single pane")
	}
	if !has("request-approval", "edit") {
		out = append(out, "changes to a file on a page of their own before you allow them")
	}
	if !has("peek-prompt", "partial") {
		out = append(out, "a warning when a question may go on above the screen")
		// It comes from the descriptions of the agents, which are as old as this.
		out = append(out, "own words as the answer to a question of Claude Code (type them into the terminal of the agent)")
	}
	if grants, _ := l.field("start-agent", "grants"); !slices.Contains(grants.Accepted, "mail") {
		out = append(out, "mail from a hired manager to the others")
	}
	return out
}

func checkPresence(ctx context.Context, o options) finding {
	socket, err := findSocket(o)
	if err != nil {
		return remark("not checked, because no TUIOS is running")
	}
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	conn, err := tuios.Dial(ctx, socket)
	if err != nil {
		return problem(err.Error())
	}
	defer conn.Close()
	nonce, err := tuios.Attach(ctx, conn)
	switch {
	case err != nil:
		return problem("the daemon does not answer", err.Error())
	case nonce == "":
		return remark(inAPane, elsewhere())
	}
	return good("TUIOS takes your answers in the game as yours")
}

func checkTuios(_ context.Context, _ options) finding {
	path, err := demo.Program(demo.Options{})
	if err != nil {
		first, _ := lines(err)
		return remark(first)
	}
	return good("%s demo can use %s", me, path)
}

func checkScreen(context.Context, options) finding {
	if err := checkDisplay(); err != nil {
		first, rest := lines(err)
		return problem(first, rest...)
	}
	return good("there is one")
}

func checkGame(_ context.Context, o options) finding {
	game, err := engine.FindGame(o.game)
	if err != nil {
		return problem(err.Error())
	}
	need, err := engine.NeedsImport(game)
	if err != nil {
		return problem(err.Error())
	}
	if need {
		return remark(game + " has to be prepared once, which takes a few minutes")
	}
	return good("%s is prepared", game)
}

func checkGodot(ctx context.Context, o options) finding {
	path, err := engine.FindGodot(ctx, o.godot)
	if errors.Is(err, engine.ErrNoGodot) {
		return remark(engine.GodotVersion + " is not here yet; it is downloaded from its official release the first time")
	}
	if err != nil {
		return problem(err.Error())
	}
	if since, ok := engine.WasBlind(); ok {
		return remark(fmt.Sprintf("%s at %s, with plainer graphics, because the graphics card stopped drawing on %s; %s --graphics full tries again", engine.GodotVersion, path, since, me))
	}
	return good("%s at %s", engine.GodotVersion, path)
}

func checkVoices(ctx context.Context, o options) finding {
	f := voices(ctx, o)
	f.details = append(f.details, aboutLibrary(voice.Library())...)
	return f
}

// aboutLibrary warns of voice libraries that are only in Go's module cache. The program does not start at all without them.
func aboutLibrary(dir string) []string {
	if !strings.Contains(filepath.ToSlash(dir), "github.com/k2-fsa/sherpa-onnx-go") {
		return nil
	}
	return []string{"Its libraries are only in Go's module cache, and without them this program does not start:", dir,
		"Build it again after go clean -modcache. tools/dist.sh makes a folder that can be moved and copied."}
}

func voices(ctx context.Context, o options) finding {
	if o.noVoice {
		return remark("off")
	}
	v, err := voice.Open(ctx, voice.Options{})
	if err != nil {
		return remark("the voice engine does not start", err.Error())
	}
	defer v.Close()
	if !voice.Neural {
		<-v.Ready()
		if s := v.Status(); s.TTS {
			return remark("this build speaks with " + s.Engine + " and has no speech recognition, so you type")
		}
		return remark("this build has no voices, so there are only subtitles, and you type")
	}
	// The models load in the background. Those that are not here are not worth waiting for.
	select {
	case <-v.Ready():
	case <-time.After(15 * time.Second):
	case <-ctx.Done():
		return remark("not checked")
	}
	s := v.Status()
	if s.TTS && s.STT {
		return good("speech and microphone, with %s", s.Engine)
	}
	if s.TTS {
		return remark("speech works, the microphone does not yet; its model is downloaded when the game starts")
	}
	return remark("the voices are not here yet; they are downloaded when the game starts, and until then there are subtitles")
}

func checkPort(context.Context, options) finding {
	l, err := hub.Listen(0)
	if err != nil {
		return problem("nothing can listen on 127.0.0.1", err.Error())
	}
	defer l.Close()
	return good("the game can reach the bridge on 127.0.0.1")
}

func checkPack(_ context.Context, o options) finding {
	g, err := findGate(o)
	if err != nil {
		first, rest := lines(err)
		return remark(me+" --browser does not work yet: "+first, rest...)
	}
	return good("%s --browser can use %s, version %s", me, g.pack.Dir, g.pack.Version)
}
