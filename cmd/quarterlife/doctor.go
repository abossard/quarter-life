package main

import (
	"context"
	"errors"
	"fmt"
	"io"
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

func doctor(ctx context.Context, o options, out io.Writer) error {
	checks := []struct {
		name string
		look func(context.Context, options) finding
	}{
		{"TUIOS", checkDaemon}, {"Person", checkPresence}, {"Demo", checkTuios}, {"Display", checkScreen}, {"Game", checkGame},
		{"Godot", checkGodot}, {"Voice", checkVoices}, {"Bridge", checkPort},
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
		first, rest, _ := strings.Cut(err.Error(), "\n")
		return problem(first, strings.Split(rest, "\n")...)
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
	return good("%s at %s, %d sessions, %d agents", hello.DaemonVersion, socket, hello.Sessions, len(list.Agents))
}

func checkPresence(ctx context.Context, o options) finding {
	socket, err := findSocket(o)
	if err != nil {
		return remark("not checked without a daemon")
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
		return remark("TUIOS does not take this terminal for you, most likely because it is a pane of TUIOS.",
			"You can walk around and talk, but not approve anything. Start quarterlife from another terminal for that.")
	}
	return good("TUIOS takes your answers in the game as yours")
}

func checkTuios(_ context.Context, _ options) finding {
	path, err := demo.Program(demo.Options{})
	if err != nil {
		return remark(err.Error())
	}
	return good("quarterlife demo can use %s", path)
}

func checkScreen(context.Context, options) finding {
	if err := checkDisplay(); err != nil {
		first, rest, _ := strings.Cut(err.Error(), "\n")
		return problem(first, rest)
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
		return remark(engine.GodotVersion + " is not here yet; quarterlife downloads it from its official release the first time")
	}
	if err != nil {
		return problem(err.Error())
	}
	return good("%s at %s", engine.GodotVersion, path)
}

func checkVoices(ctx context.Context, o options) finding {
	if o.noVoice {
		return remark("off")
	}
	v, err := voice.Open(ctx, voice.Options{})
	if err != nil {
		return remark("the voice engine does not start", err.Error())
	}
	defer v.Close()
	// The models load in the background.
	for deadline := time.Now().Add(15 * time.Second); time.Now().Before(deadline); {
		if s := v.Status(); s.TTS && s.STT {
			return good("speech and microphone, with %s", s.Engine)
		}
		select {
		case <-ctx.Done():
			return remark("not checked")
		case <-time.After(200 * time.Millisecond):
		}
	}
	s := v.Status()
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
