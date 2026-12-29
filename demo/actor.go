package demo

import (
	"context"
	"errors"
	"fmt"
	"hash/fnv"
	"math/rand/v2"
	"os"
	"os/signal"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"syscall"
	"time"

	"quarterlife/internal/tuios"
)

const (
	frameTime = 220 * time.Millisecond
	patience  = 2 * time.Minute // How long an agent waits for an answer before it goes on without one.
	// breather is how long an agent sits still after each turn, at any speed. tuios types what the person said
	// only into an agent that rests.
	breather   = 2500 * time.Millisecond
	maxHistory = 400
	contextMax = 200_000
)

// errStopped ends a turn that the person interrupted, errOver one that failed.
var (
	errStopped = errors.New("interrupted")
	errOver    = errors.New("the turn is over")
	errClosed  = errors.New("the terminal is gone")
	errGone    = errors.New("they went home")
)

// actor plays one agent in one pane.
type actor struct {
	who    *member
	skin   skin
	rng    *rand.Rand
	tty    *tty
	tuios  *tuios.Client
	window string
	record *record

	keys  chan key
	mail  chan struct{}   // a hint that there is something to read
	inbox []tuios.Message // read, but not acted on yet

	history []string
	draft   string
	queued  []string
	seen    map[uint64]bool

	verb    string
	working bool
	since   time.Time
	frame   int
	tokens  int
	context int // tokens
	dialog  *dialog
	picked  int
	lastJob string
	stuck   bool     // the last turn went wrong
	why     string   // and this is why
	cards   []string // the ids of their cards on the task board, one for each task
}

// Environment of an actor.
const (
	envSeed = "QUARTERLIFE_SEED"
	envPace = "QUARTERLIFE_PACE"
)

// playFlag comes before the name of whom a program of the crew plays.
const playFlag = "--play"

// ActorName returns who this process plays, such as the guard, or "" when it is the real quarterlife. The crew runs this program under other names.
func ActorName() string {
	self := filepath.Base(os.Args[0])
	if _, ok := machines[self]; ok || self == guardName {
		return self
	}
	for _, name := range programs {
		if name != self {
			continue
		}
		if i := slices.Index(os.Args, playFlag); i > 0 && i+1 < len(os.Args) { // TUIOS adds flags of its own.
			return os.Args[i+1]
		}
		return self // Somebody typed it in a shell of the demo.
	}
	return ""
}

// RunActor plays a member of the crew or one of its machines until the pane closes.
func RunActor(name string) error {
	if name == guardName && len(os.Args) > 1 {
		return standGuard(os.Args[1])
	}
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGTERM, syscall.SIGHUP)
	defer stop()
	seed, _ := strconv.ParseUint(os.Getenv(envSeed), 10, 64)
	h := fnv.New64a()
	_, _ = h.Write([]byte(name))
	rng := rand.New(rand.NewPCG(seed, h.Sum64()))
	if m, ok := machines[name]; ok {
		return runMachine(ctx, m, rng)
	}
	who := memberNamed(name)
	for _, program := range programs {
		if name == program {
			fmt.Printf("This is the stand-in of the demo for %s. No real agent runs here.\n", name)
			return nil
		}
	}
	if who == nil {
		return fmt.Errorf("the demo has nobody called %q", name)
	}
	window, socket := os.Getenv("TUIOS_PANE_ID"), os.Getenv("TUIOS_SOCKET")
	if window == "" || socket == "" {
		return errors.New("the crew of the demo works only inside its own TUIOS")
	}
	t, err := openTTY()
	if err != nil {
		return err
	}
	defer t.close()
	a := &actor{
		who: who, skin: skins[who.harness], rng: rng, tty: t, tuios: tuios.New(socket), window: window,
		keys: make(chan key, 64), mail: make(chan struct{}, 1), seen: map[uint64]bool{},
		context: 20_000 + rng.IntN(50_000),
	}
	defer a.tuios.Close()
	a.record = newRecord(who.harness)
	go readKeys(a.keys)
	go a.listen(ctx, socket)
	a.start()
	if err := a.live(ctx); ctx.Err() == nil && !errors.Is(err, errClosed) && !errors.Is(err, errGone) {
		return err
	}
	return nil
}

func (a *actor) hintMail() {
	select {
	case a.mail <- struct{}{}:
	default:
	}
}

// listen notes when mail for this pane arrives.
func (a *actor) listen(ctx context.Context, socket string) {
	for ctx.Err() == nil {
		_ = tuios.Follow(ctx, socket, []string{"agent-message"}, func(ev tuios.Event) {
			if ev.Window == a.window {
				a.hintMail()
			}
		})
		select {
		case <-ctx.Done():
		case <-time.After(time.Second):
		}
	}
}

// call asks tuios for something. The show goes on when it refuses.
func (a *actor) call(verb string, params tuios.Params, out any) error {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	return a.tuios.Call(ctx, verb, params, out)
}

func (a *actor) start() {
	s := a.skin
	a.history = []string{
		paint(s.color, "╭"+strings.Repeat("─", 46)+"╮"),
		paint(s.color, "│ ") + paint(bold+white, pad(a.who.name, 14)) + paint(grey, pad(a.who.job, 30)) + paint(s.color, " │"),
		paint(s.color, "│ ") + paint(grey, pad("demo crew: a script, no model is running", 44)) + paint(s.color, " │"),
		paint(s.color, "╰"+strings.Repeat("─", 46)+"╯"), "",
	}
	a.report("idle", "", "", nil)
	a.meter()
	a.show()
}

// live runs the tasks one after the other, with rests in between.
func (a *actor) live(ctx context.Context) error {
	order := make([]int, len(a.who.tasks))
	for i := range order {
		order[i] = i
	}
	a.fillBoard()
	if err := a.rest(ctx, a.pace(a.who.first)); err != nil {
		return err
	}
	for len(order) == 0 { // They have nothing to do until somebody talks to them.
		if err := a.rest(ctx, time.Hour); err != nil {
			return err
		}
	}
	for {
		for _, i := range order {
			t := a.who.tasks[i]
			a.print("", paint(said+white, clip(a.skin.prompt+" "+t.prompt+" ", a.width())))
			a.lastJob = t.prompt
			a.takeCard(i)
			err := a.turn(t.prompt, t.steps, t.answer)
			if err != nil {
				return err
			}
			a.handInCard(i)
			if a.who.hired {
				return a.goHome(ctx)
			}
			if err := a.rest(ctx, a.pace(a.between())); err != nil {
				return err
			}
			a.move(i, "done")
		}
		a.clearBoard()
		a.rng.Shuffle(len(order), func(i, j int) { order[i], order[j] = order[j], order[i] })
	}
}

func (a *actor) between() time.Duration {
	return a.who.rest + time.Duration(a.rng.Int64N(int64(a.who.rest)))
}

// pace scales a time by the speed of the demo.
func (a *actor) pace(d time.Duration) time.Duration { return time.Duration(float64(d) * speed()) }

// speed is what every time of the script is multiplied with. Tests make it small.
func speed() float64 {
	if f, err := strconv.ParseFloat(os.Getenv(envPace), 64); err == nil && f > 0 {
		return f
	}
	return 1
}

// rest waits at the prompt. What the person types is handled as it comes, and mail after a breather.
func (a *actor) rest(ctx context.Context, d time.Duration) error {
	still := time.Now().Add(breather)
	until := time.Now().Add(max(d, breather))
	tick := time.NewTicker(frameTime)
	defer tick.Stop()
	a.show()
	for {
		if len(a.queued) > 0 {
			text := a.queued[0]
			a.queued = a.queued[1:]
			if err := a.answerPerson(text); err != nil {
				return err
			}
			still = time.Now().Add(breather)
			continue
		}
		mail := a.mail
		if time.Now().Before(still) {
			mail = nil
		} else if time.Now().After(until) {
			return nil
		}
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-tick.C:
		case <-mail:
			if err := a.readMail(); err != nil {
				return err
			}
			still = time.Now().Add(breather)
		case k, ok := <-a.keys:
			if !ok {
				return errClosed
			}
			a.typed(k)
			a.show()
		}
	}
}

// typed edits the draft. Enter puts it in the queue, which is empty again at once when the agent rests.
func (a *actor) typed(k key) {
	switch k.name {
	case "enter":
		if text := strings.TrimSpace(a.draft); text != "" {
			a.queued = append(a.queued, text)
		}
		a.draft = ""
	case "backspace":
		if r := []rune(a.draft); len(r) > 0 {
			a.draft = string(r[:len(r)-1])
		}
	case "esc":
		a.draft = ""
	case "":
		a.draft += k.text
	}
}

// turn plays a turn from the prompt to the answer. It fails only when the terminal is gone.
func (a *actor) turn(prompt string, steps []step, answer string) error {
	if over := len(a.history) - maxHistory; over > 0 {
		a.history = append(a.history[:0], a.history[over:]...)
	}
	a.record.ask(prompt)
	a.working, a.since, a.tokens, a.stuck = true, time.Now(), 0, false
	a.verb = a.skin.verbs[a.rng.IntN(len(a.skin.verbs))]
	a.report("working", prompt, "", tuios.Params{"event": "prompt", "text": prompt})
	err := a.do(steps)
	a.working, a.dialog = false, nil
	switch {
	case err == nil:
		a.speak(answer)
		a.record.answer(answer)
		a.spend(2_000 + a.rng.IntN(9_000))
		a.report("done", firstSentence(answer), "", tuios.Params{"event": "turn_end", "text": answer})
	case errors.Is(err, errStopped):
		a.print("  " + paint(grey, "⎿ ") + paint(red, "Interrupted by you. What should I do instead?"))
		a.record.stop()
		a.report("idle", "", "", tuios.Params{"event": "turn_end"})
	case errors.Is(err, errOver):
		a.record.stop()
		a.stuck = true
	default:
		return err
	}
	a.show()
	return nil
}

func (a *actor) do(steps []step) error {
	for _, s := range steps {
		if err := s(a); err != nil {
			return err
		}
	}
	return nil
}

// wait passes time in the middle of a turn. The spinner turns, and Escape ends the turn.
func (a *actor) wait(d time.Duration) error {
	until := time.NewTimer(a.pace(d))
	defer until.Stop()
	tick := time.NewTicker(frameTime)
	defer tick.Stop()
	for {
		a.show()
		select {
		case <-until.C:
			return nil
		case <-tick.C:
			a.frame++
			a.tokens += 20 + a.rng.IntN(60)
		case k, ok := <-a.keys:
			if !ok {
				return errClosed
			}
			if k.name == "esc" {
				return errStopped
			}
			a.typed(k)
		}
	}
}

func (a *actor) width() int {
	w, _ := a.tty.size()
	return w
}

func (a *actor) print(lines ...string) { a.history = append(a.history, lines...) }

// speak writes text as something that the agent says.
func (a *actor) speak(text string) {
	a.print("")
	for i, l := range wrap(text, a.width()-4) {
		if i == 0 {
			a.print(paint(white, a.skin.bullet) + " " + l)
		} else {
			a.print("  " + l)
		}
	}
	a.show()
}

func (a *actor) show() {
	w, h := a.tty.size()
	v := view{width: w, working: a.working, verb: a.verb, since: time.Since(a.since), frame: a.frame, tokens: a.tokens,
		draft: a.draft, queued: len(a.queued)}
	var low []string
	x, y := -1, 0
	if a.dialog != nil {
		low = a.skin.dialog(*a.dialog, v, a.picked, a.draft)
	} else {
		low, x, y = a.skin.box(v)
	}
	low = low[max(len(low)-h, 0):]
	room := h - len(low)
	above := a.history[max(len(a.history)-room, 0):]
	// The box stays at the bottom, like in a session that has gone on for a while.
	lines := append(append(append([]string{}, above...), make([]string, room-len(above))...), low...)
	a.tty.draw(lines, x, room+y)
}

// report tells tuios the state of this pane, the way a hook of the real program does.
func (a *actor) report(state, message, kind string, activity tuios.Params) {
	p := tuios.Params{"state": state, "message": clip(message, 160), "harness": a.who.harness}
	if kind != "" {
		p["kind"] = kind
	}
	if a.record != nil {
		p["agent_session_id"], p["transcript_path"] = a.record.id, a.record.path
	}
	if activity != nil {
		activity["model"] = a.who.model
		p["activity"] = activity
	}
	_ = a.call("set-agent-state", p, nil)
}

func (a *actor) activity(event tuios.Params) {
	_ = a.call("report-agent-activity", tuios.Params{"harness": a.who.harness, "activity": event}, nil)
}

// spend adds to the context, which is compacted when it is full.
func (a *actor) spend(tokens int) {
	if a.context += tokens; a.context > contextMax*9/10 {
		a.context = contextMax / 5
		a.print("", paint(grey, "  ✻ Conversation compacted"))
	}
	a.meter()
}

func (a *actor) meter() {
	_ = a.call("set-agent-meta", tuios.Params{"source": "quarterlife-demo", "tokens": tuios.Params{
		"model": a.who.model, "context_tokens": strconv.Itoa(a.context), "context_window": strconv.Itoa(contextMax),
	}}, nil)
}

func (a *actor) think(message string, d time.Duration) error {
	a.report("working", message, "", nil)
	a.print("", paint(grey+italic, a.skin.bullet+" "+message))
	return a.wait(d)
}

func (a *actor) toolLine(tool, target string, color string) string {
	return paint(color, a.skin.bullet) + " " + paint(bold, tool) + "(" + clip(target, a.width()-len(tool)-8) + ")"
}

func (a *actor) useTool(tool, target string, d time.Duration, ok bool, output []string) error {
	a.report("working", tool+" "+target, "", tuios.Params{"event": "tool", "tool": tool, "target": target})
	at := len(a.history) + 1
	a.print("", a.toolLine(tool, target, grey))
	if err := a.wait(d); err != nil {
		return err
	}
	color, event := green, "tool_done"
	if !ok {
		color, event = red, "tool_failed"
	}
	a.history[at] = a.toolLine(tool, target, color)
	for i, l := range output {
		lead := "    "
		if i == 0 {
			lead = "  ⎿ "
		}
		a.print(paint(grey, lead) + tint(clip(untab(l), a.width()-6), ok))
	}
	a.activity(tuios.Params{"event": event, "tool": tool, "target": target, "ok": ok})
	a.spend(500 + a.rng.IntN(3_000))
	return a.wait(quick / 2)
}

func untab(s string) string { return strings.ReplaceAll(s, "\t", "    ") }

// tint colours one line of a tool's output.
func tint(l string, ok bool) string {
	switch {
	case strings.HasPrefix(l, "ok ") || strings.HasPrefix(l, "PASS") || strings.HasPrefix(l, "✓"):
		return paint(green, l)
	case strings.HasPrefix(l, "FAIL") || strings.HasPrefix(l, "--- FAIL") || strings.HasPrefix(l, "✗") || !ok:
		return paint(red, l)
	}
	return paint(grey, l)
}

func (a *actor) showEdit(path string, diff []string) error {
	writeDown(path, diff)
	a.report("working", "Edit "+path, "", tuios.Params{"event": "tool", "tool": "Edit", "target": path, "files": []string{path}})
	a.print("", a.toolLine("Update", path, green))
	n := 20 + a.rng.IntN(180)
	for _, l := range diff {
		text := pad(fmt.Sprintf("%5d %s", n, clip(untab(l), a.width()-14)), a.width()-6)
		switch l[0] {
		case '+':
			text = paint(addBack+green, text)
		case '-':
			text = paint(delBack+red, text)
			n--
		default:
			text = paint(grey, text)
		}
		n++
		a.print("    " + text)
	}
	a.activity(tuios.Params{"event": "tool_done", "tool": "Edit", "target": path, "ok": true})
	return a.wait(quick)
}

func (a *actor) sendHelpers(helpers []helper) error {
	a.print("", paint(green, a.skin.bullet)+" "+paint(bold, fmt.Sprintf("Task(%d helpers)", len(helpers))))
	a.report("working", fmt.Sprintf("%d helpers are out", len(helpers)), "", nil)
	at := len(a.history)
	ids := make([]string, len(helpers))
	for i, h := range helpers {
		ids[i] = fmt.Sprintf("%s-%08x", h.name, a.rng.Uint32())
		a.activity(tuios.Params{"event": "subagent_start", "agent_id": ids[i], "agent_type": h.name, "text": h.job})
		a.print(paint(grey, "  ├─ ") + paint(cyan, h.name) + "  " + h.job)
	}
	started := time.Now()
	done := make([]bool, len(helpers))
	for left := len(helpers); left > 0; {
		if err := a.wait(quick / 2); err != nil {
			for i := range helpers {
				if !done[i] {
					a.activity(tuios.Params{"event": "subagent_stop", "agent_id": ids[i], "agent_type": helpers[i].name})
				}
			}
			return err
		}
		for i, h := range helpers {
			if done[i] || time.Since(started) < a.pace(h.d) {
				continue
			}
			done[i] = true
			left--
			a.activity(tuios.Params{"event": "subagent_stop", "agent_id": ids[i], "agent_type": h.name, "text": h.says})
			a.history[at+i] = paint(grey, "  ├─ ") + paint(green, h.name) + "  " + paint(grey, clip(h.says, a.width()-len(h.name)-10))
		}
	}
	a.spend(4_000 + a.rng.IntN(8_000))
	return nil
}

func (a *actor) fail(state, message string) error {
	a.why = message
	a.print("", paint(red, "  ⎿ "+message))
	a.working = false
	a.report(state, message, "", tuios.Params{"event": "turn_end"})
	a.show()
	return errOver
}

func firstSentence(s string) string {
	if i := strings.IndexAny(s, ".!?"); i > 0 {
		return s[:i+1]
	}
	return s
}
