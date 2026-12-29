package demo

import "time"

// member is one agent of the demo.
type member struct {
	name    string
	job     string
	harness string
	model   string
	session string
	space   int // workspace
	file    string
	check   string // the command that runs its tests
	motto   string
	first   time.Duration // rest before the first task
	rest    time.Duration // shortest rest between tasks; the longest is twice that
	worked  time.Duration // how long they have been here when the demo starts
	rested  time.Duration // how long they had nothing to do by then
	hired   bool          // They come when somebody asks for them, do one thing and go home.
	tasks   []task
	mail    map[string]reaction // by subject
}

func memberNamed(name string) *member {
	for i := range crew {
		if crew[i].name == name {
			return &crew[i]
		}
	}
	return nil
}

const (
	claude   = "claude-code"
	codex    = "codex"
	gemini   = "gemini-cli"
	opencode = "opencode"

	day = 24 * time.Hour
)

var crew = []member{
	{
		name: "builder", job: "keeps the drawbridge moving", harness: claude, model: "opus (demo)", session: "drawbridge", space: 1,
		file: "hoist/retry.go", check: "go test ./...", motto: "Measure twice, hoist once.", first: 3 * time.Second, rest: 14 * time.Second, worked: 5 * time.Hour,
		tasks: []task{
			{"Make the hoist try again when a lift fails", []step{
				think("Reading how the hoist lifts today", normal),
				use("Read", "hoist/lift.go", quick, "118 lines"),
				use("Grep", "time.Sleep", quick, "hoist/lift.go:61", "hoist/retry.go:22"),
				edit("hoist/retry.go", " func (h *Hoist) Lift(ctx context.Context) error {", "-	return h.pull(ctx)", "+	return backoff.Do(ctx, h.limits, h.pull)", " }"),
				flop("Bash", "go test ./hoist/...", normal, "--- FAIL: TestLiftGivesUp (0.31s)", "    retry_test.go:44: pulled 6 times, want 5"),
				think("Off by one. The first pull is not a retry", quick),
				edit("hoist/retry.go", "-	for try := 0; try <= limits.Tries; try++ {", "+	for try := 0; try < limits.Tries; try++ {"),
				use("Bash", "go test ./hoist/...", normal, "ok  drawbridge/hoist	1.204s"),
				commit("hoist: try again with backoff"),
				tell("reviewer", "Hoist backoff is ready", "The hoist now tries five times with growing pauses. Could you look at retry.go before I lower the bridge?"),
			}, "The hoist tries again up to five times, and waits longer after each failure. All tests pass, and the reviewer has it now."},
			{"Find out why the gate opens twice at midnight", []step{
				send(
					helper{"explorer", "Follow every caller of gate.Open", 9 * time.Second, "Two callers: the timer and the timer's test"},
					helper{"log reader", "Read last night's gate log", 13 * time.Second, "Opened at 00:00:00 and 00:00:01, same request id"},
				),
				think("The clock strikes twice because two clocks strike", normal),
				edit("gate/schedule.go", "+	if g.last.Equal(at) {", "+		return nil // This stroke was already answered.", "+	}"),
				inWorkshop("sh check.sh bell"),
				hire("apprentice", "writes a test for the bell", claude),
				use("Bash", "go test ./gate/...", normal, "ok  drawbridge/gate	0.533s"),
				tell("", "The midnight gate is fixed", "The gate opened twice because two timers were running. One is retired now."),
			}, "Two timers were running, and both opened the gate. Now the second one does nothing, and there is a test that proves it."},
			{"Raise the torque limit for the winter gate", []step{
				use("Read", "hoist/limits.go", quick, "36 lines"),
				think("Winter ropes are heavier than they look", normal),
				change("hoist/limits.go", "const MaxTorque = 40 // newton metres\n", "const MaxTorque = 55 // newton metres, wet rope included\n"),
				inWorkshop("sh check.sh winch"),
				use("Bash", "go vet ./... && go test ./...", normal, "ok  drawbridge/hoist	1.198s", "ok  drawbridge/gate	0.412s"),
			}, "The limits are settled and the tests pass. I left a comment about wet rope for whoever comes next."},
		},
		mail: map[string]reaction{
			"Re: Hoist backoff is ready": {steps: []step{
				edit("hoist/retry.go", "-	pause := base << try", "+	pause := jitter(base << try)"),
				use("Bash", "go test -race ./hoist/...", normal, "ok  drawbridge/hoist	2.871s"),
			}, reply: "Done, the pauses have jitter now. The race detector is quiet too. Lowering the bridge."},
			"Numbers for the hoist": {steps: []step{use("Read", "bench/hoist.txt", quick, "24 lines")}, reply: "Forty percent less waiting, I will take it. Merging your numbers into the changelog."},
		},
	},
	{
		name: "reviewer", job: "reads every line twice", harness: claude, model: "sonnet (demo)", session: "drawbridge", space: 1,
		file: "hoist/retry_test.go", check: "go test -race ./...", motto: "If it is not tested, it is a rumour.", first: 52 * time.Second, rest: 22 * time.Second, worked: 2 * day,
		tasks: []task{
			{"Review the open changes to the gate", []step{
				use("Bash", "git diff main --stat", quick, " gate/schedule.go | 14 +++--", " hoist/limits.go  |  2 +-"),
				think("Reading it as if I had to repair it at night", normal),
				choose("Error handling", "The gate drops an error from the bell. What should it do?", "Wrap it and return it", "Log it and go on", "Ring the bell louder"),
				inWorkshop("git log --oneline -3"),
				use("Bash", "go test -race ./gate/...", normal, "ok  drawbridge/gate	1.020s"),
			}, "The change is good. I left two remarks, one about an error and one about a pun in a comment."},
			{"Check that the hoist cannot be talked into lifting forever", []step{
				think("Imagining a very patient attacker", normal),
				use("Bash", "go test -fuzz=FuzzLift -fuzztime=5s ./hoist", long, "fuzz: elapsed: 5s, execs: 412087", "PASS"),
			}, "I ran the fuzzer over the hoist and it found nothing. It gives up after five tries, whatever you send it."},
		},
		mail: map[string]reaction{
			"Hoist backoff is ready": {steps: []step{
				use("Bash", "git diff main -- hoist/retry.go", quick, "+	return backoff.Do(ctx, h.limits, h.pull)"),
				think("Looking for the thundering herd", normal),
				use("Bash", "go test -count=20 ./hoist/...", normal, "ok  drawbridge/hoist	9.412s"),
			}, reply: "Nice and small. One thing: every hoist waits the same time, so they all pull at once. Add some jitter and it is approved."},
			"A question about the glossary": {steps: []step{use("Grep", "portcullis", quick, "17 matches")}, reply: "A portcullis goes up and down, a drawbridge tilts. Please never write gate thing again."},
		},
	},
	{
		name: "painter", job: "draws the user interface", harness: codex, model: "gpt (demo)", session: "portcullis", space: 1,
		file: "src/Banner.tsx", check: "npm test", motto: "A button should look like it wants to be pressed.", first: 9 * time.Second, rest: 16 * time.Second, worked: 40 * time.Minute,
		tasks: []task{
			{"Give the banner of each room its own colour", []step{
				use("Read", "src/Banner.tsx", quick, "74 lines"),
				think("Mixing a palette that works by torchlight", normal),
				edit("src/theme.css", "+  --banner-north: #4fc3f7;", "+  --banner-tower: #ffb74d;"),
				use("Bash", "npm test -- Banner", normal, "✓ Banner takes the colour of its room", "✓ Banner survives a room without one"),
				tell("contrast", "New banner colours", "Two new banner colours are in theme.css. Can people read white text on them?"),
			}, "Each room has a banner in its own colour now. I asked contrast to check that people can read it."},
			{"Animate the portcullis on the login page", []step{
				think("Counting the iron bars", quick),
				edit("src/Gate.tsx", "+  const lift = useSpring({ y: open ? -240 : 0 });"),
				flop("Bash", "npm run build", normal, "✗ src/Gate.tsx:12 'useSpring' is not defined"),
				edit("src/Gate.tsx", "+import { useSpring } from '@react-spring/web';"),
				use("Bash", "npm run build", normal, "✓ built in 1.92s"),
				commit("gate: rattle up at the login"),
			}, "The portcullis rattles up when you sign in. It respects reduced motion, and simply opens for people who prefer that."},
			{"Make the settings page work on a small screen", []step{
				use("Read", "src/Settings.tsx", quick, "212 lines"),
				edit("src/Settings.tsx", "-      <aside className=\"w-72\">", "+      <aside className=\"w-full md:w-72\">"),
				allow("npm install --save-dev @playwright/test", "The tests need a browser to see the page on a phone.",
					[]step{use("Bash", "npm install --save-dev @playwright/test", normal, "added 4 packages in 3s"), use("Bash", "npx playwright test settings", normal, "✓ 6 passed (4.1s)")},
					[]step{say("Then I check it by hand with a narrow window.")}),
			}, "The settings page fits on a phone now. The side bar moves to the top when there is no room for it."},
		},
		mail: map[string]reaction{
			"Re: New banner colours": {steps: []step{edit("src/theme.css", "-  --banner-tower: #ffb74d;", "+  --banner-tower: #b45f06;")}, reply: "Darker orange it is. Thank you for saving everybody's eyes."},
		},
	},
	{
		name: "contrast", job: "makes sure that everyone can read it", harness: gemini, model: "gemini (demo)", session: "portcullis", space: 1,
		file: "a11y/report.md", check: "npm run a11y", motto: "Squinting is a bug.", first: 60 * time.Second, rest: 20 * time.Second, worked: 3 * time.Hour,
		tasks: []task{
			{"Compare the colours of all buttons with the guideline", []step{
				use("ReadFile", "src/theme.css", quick, "58 lines"),
				think("Doing the arithmetic of light", normal),
				runDry("You've hit your usage limit. It resets in a minute."),
			}, ""},
			{"Check every page with a screen reader", []step{
				think("Closing my eyes to see the page", normal),
				allow("npx pa11y-ci --sitemap http://localhost:5173/sitemap.xml", "Opens every page of the local site and lists what a screen reader cannot use.",
					[]step{use("Shell", "npx pa11y-ci", long, "✓ 14 of 15 pages", "✗ /login: the gate has no name")}, []step{say("Then I read the source instead.")}),
				edit("src/Gate.tsx", "-    <svg className=\"gate\">", "+    <svg className=\"gate\" role=\"img\" aria-label=\"A closed portcullis\">"),
			}, "One page had an image without a name. It is called a closed portcullis now, which is what it is."},
		},
		mail: map[string]reaction{
			"New banner colours": {steps: []step{
				use("ReadFile", "src/theme.css", quick, "60 lines"),
				use("Shell", "node a11y/contrast.js", normal, "#4fc3f7 on white text  1.9 : 1", "#ffb74d on white text  1.7 : 1"),
			}, reply: "Neither is readable with white text. Use dark text on the blue one, and a darker orange for the tower."},
		},
	},
	{
		name: "deploy", job: "lowers releases into the moat", harness: claude, model: "opus (demo)", session: "moat", space: 1,
		file: "runbooks/release.md", check: "make smoke", motto: "Nothing goes out on a Friday.", first: 6 * time.Second, rest: 25 * time.Second, worked: 9 * day,
		tasks: []task{
			{"Get release 1.4 ready", []step{
				use("Bash", "git log --oneline v1.3..HEAD", quick, "a41f9c2 hoist: try again with backoff", "77be013 gate: one stroke at midnight", "0c9d7aa docs: what a portcullis is"),
				quiet("release", "nobody merges while the smoke tests run", use("Bash", "make smoke", normal, "ok  smoke	3.310s")),
				think("The release branch has to be rebased first", quick),
				allow("git push --force-with-lease origin release/1.4", "Puts the rebased release branch on the server.",
					[]step{use("Bash", "git push --force-with-lease origin release/1.4", normal, "+ 9f1c2aa...a41f9c2 release/1.4 -> release/1.4 (forced update)")},
					[]step{say("Understood. The branch stays here until you say so.")}),
				tell("", "Release 1.4", "Release 1.4 is staged. Please do not touch the winch until the smoke clears."),
			}, "Release 1.4 is staged. The smoke tests pass, and the notes name everybody who touched the hoist."},
			{"Roll out the new gate to one tower in ten", []step{
				plan("Roll out the gate, one tower in ten\n\n1. Turn the flag on for tower 7 only\n2. Watch the error rate for ten minutes\n3. Go on to all towers in steps of ten percent\n4. Turn the flag off at once when errors pass 1 percent",
					[]step{
						use("Bash", "flagctl set new-gate --towers 7", quick, "new-gate: 1 of 10 towers"),
						use("Bash", "flagctl watch new-gate --errors", long, "0.02 percent, 0.01 percent, 0.02 percent"),
					},
					[]step{say("I keep the old gate everywhere, and write down why.")}),
			}, "Tower seven runs the new gate and is quiet. I go on with the others when you are at your desk."},
			{"Clean up the old build folders", []step{
				use("Bash", "du -sh build/*", quick, "2.1G	build/2024", "3.4G	build/2025"),
				allow("rm -rf build/2024 build/2025", "Frees 5.5 GB. Both folders can be built again.",
					[]step{use("Bash", "rm -rf build/2024 build/2025", quick, "ok")}, []step{say("They stay. I only list them in the report.")}),
			}, "The build folders are dealt with. The disk has room for another winter."},
		},
		mail: map[string]reaction{
			"The wall is drifting": {steps: []step{use("Bash", "terraform show | head", normal, "moat_wall.north: height = 4.2")}, reply: "Hold on to the wall. I freeze the release until the plan is clean again."},
		},
	},
	{
		name: "digger", job: "digs networks and fills them with water", harness: opencode, model: "open model (demo)", session: "moat", space: 1,
		file: "infra/moat.tf", check: "terraform validate", motto: "There is no cloud, only somebody else's moat.", first: 14 * time.Second, rest: 20 * time.Second, worked: 26 * time.Hour,
		tasks: []task{
			{"Find out why the plan is not empty", []step{
				use("bash", "terraform plan", long, "~ moat_wall.north: height 4.0 -> 4.2", "Plan: 0 to add, 1 to change, 0 to destroy."),
				think("Somebody raised the wall by hand", normal),
				tell("deploy", "The wall is drifting", "The north wall is twenty centimetres higher than the code says. Somebody changed it by hand. Shall I write that down or tear it down?"),
			}, "The north wall was raised by hand, so the plan is never empty. I asked deploy what should count, the wall or the code."},
			{"Add a second sluice in the west", []step{
				use("read", "infra/moat.tf", quick, "143 lines"),
				edit("infra/moat.tf", "+resource \"moat_sluice\" \"west\" {", "+  width = 2.4", "+}"),
				flop("bash", "terraform apply -target=moat_sluice.west", normal, "Error: timeout while waiting for the water"),
				breakDown("Lost the connection to the provider after 3 tries"),
			}, ""},
			{"Try the west sluice again", []step{
				think("Waiting for the water to calm down", quick),
				use("bash", "terraform apply -target=moat_sluice.west", long, "moat_sluice.west: Creation complete after 4s"),
			}, "The west sluice is in place. The first try failed because the provider was asleep, not because of the code."},
		},
	},
	{
		name: "writer", job: "writes what the others forgot to say", harness: claude, model: "sonnet (demo)", session: "scriptorium", space: 1,
		file: "docs/handbook.md", check: "npm run lint:docs", motto: "Short words. Long candles.", first: 11 * time.Second, rest: 18 * time.Second, worked: 4 * day,
		tasks: []task{
			{"Rewrite the first chapter of the handbook", []step{
				use("Read", "docs/handbook.md", quick, "402 lines"),
				think("Finding out who this chapter is for", normal),
				plan("Rewrite chapter one of the handbook\n\n- Start with what a visitor wants to do, not with our history\n- One picture of the keep, with every floor named\n- Move the ghost story to the appendix\n- Every command on the page is run once before it is printed",
					[]step{
						edit("docs/handbook.md", "-In the beginning there was a mainframe.", "+You want to open the gate. Here is how."),
						use("Bash", "npm run lint:docs", quick, "✓ no dead links, 3 fewer semicolons"),
					},
					[]step{say("Then the ghost story stays on page one.")}),
				tell("proofreader", "Chapter one, fresh ink", "Chapter one is rewritten. Please read it as someone who has never seen a gate."),
			}, "Chapter one now begins with what you want to do. The proofreader has it."},
			{"Write the entry for portcullis in the glossary", []step{
				film("glossary.cast",
					use("Read", "docs/glossary.md", quick, "88 lines"),
					edit("docs/glossary.md", "+**Winch**: what you turn to lift something heavier than you are."),
					say("That one is recorded, for the people who like to watch somebody write."),
				),
				tell("drawbridge/reviewer", "A question about the glossary", "What is the difference between a portcullis and a drawbridge, in one line? The glossary calls both gate thing."),
				think("Sharpening a quill", normal),
				edit("docs/glossary.md", "+**Portcullis**: an iron grid that comes down. Not a drawbridge."),
				commit("docs: what a portcullis is"),
			}, "The glossary has an entry for portcullis. I asked the reviewer to be sure, and got a firm answer."},
			{"Pick a tone for the error messages", []step{
				use("Grep", "Error:", quick, "61 matches"),
				choose("Tone", "How should our error messages sound?", "Plain, and say what to do next", "Formal, like a letter from the king", "Rhyming"),
				edit("docs/style.md", "+An error message says what happened, and what to do next."),
			}, "The style guide has a rule for error messages now, with three good examples and one that made me cry."},
		},
		mail: map[string]reaction{
			"Re: Chapter one, fresh ink": {steps: []step{edit("docs/handbook.md", "-Raise the gate thing.", "+Raise the portcullis.")}, reply: "Both fixed. You have the eyes of a falcon."},
		},
	},
	{
		name: "proofreader", job: "hunts commas", harness: gemini, model: "gemini (demo)", session: "scriptorium", space: 1,
		file: "docs/style.md", check: "vale docs", motto: "Its is not it's.", first: 48 * time.Second, rest: 24 * time.Second, worked: time.Hour,
		tasks: []task{
			{"Look for words that nobody uses", []step{
				use("Shell", "vale docs", normal, "docs/handbook.md:12  'utilize' -> 'use'", "docs/handbook.md:57  'in order to' -> 'to'"),
				edit("docs/handbook.md", "-Utilize the winch in order to lower the bridge.", "+Use the winch to lower the bridge."),
			}, "I took out eleven long words and nobody will miss them. The handbook is one page shorter."},
			{"Read the release notes out loud", []step{
				think("Reading release 1.4 out loud", normal),
				use("Shell", "vale CHANGELOG.md", quick, "✓ no issues"),
				tell("moat/deploy", "Your release notes", "I read the notes for 1.4 out loud. They are clear. Only the word synergize had to leave the building."),
			}, "The release notes sound like a person wrote them. I told deploy."},
		},
		mail: map[string]reaction{
			"Chapter one, fresh ink": {steps: []step{
				use("ReadFile", "docs/handbook.md", normal, "377 lines"),
				think("Pretending that I have never seen a gate", normal),
			}, reply: "I could open the gate after one page, so it works. Two things: a comma is missing in line nine, and it still says gate thing once."},
		},
	},
	{
		name: "astronomer", job: "sends helpers to far places", harness: claude, model: "opus (demo)", session: "observatory", space: 1,
		file: "notes/schedulers.md", check: "make figures", motto: "Everything is an orbit if you wait.", first: 5 * time.Second, rest: 20 * time.Second, worked: 12 * day,
		tasks: []task{
			{"Read what others wrote about fair queues", []step{
				think("Making a list of who has been there before", quick),
				send(
					helper{"explorer", "Find papers on fair queueing", 11 * time.Second, "Nine papers, four of them worth reading"},
					helper{"librarian", "Read the three that everybody cites", 18 * time.Second, "They disagree about bursts"},
					helper{"sceptic", "Look for results that nobody could repeat", 15 * time.Second, "Two, both with beautiful charts"},
				),
				think("Putting three opinions in one paragraph", normal),
				edit("notes/schedulers.md", "+## What we know", "+Weighted queues are fair. Bursts are where people stop agreeing."),
			}, "I sent out three helpers. They agree that weighted queues are fair, and disagree about bursts. My notes say which side has the better data."},
			{"Draw the figure for the talk", []step{
				use("Bash", "make figures", normal, "fig-3.svg: 840 x 520"),
				think("The legend covers the interesting part", quick),
				edit("figures/plot.py", "-ax.legend(loc='best')", "+ax.legend(loc='upper left')"),
				film("figure-three.cast", use("Bash", "make figures", normal, "fig-3.svg: 840 x 520")),
				commit("figures: move the legend"),
			}, "Figure three is ready. The curve is honest, and the axis starts at zero."},
			{"Ask bench for better numbers", []step{
				think("Doubting my own table", quick),
				tell("bench", "Could you run the queue again?", "My table says the queue takes 80 nanoseconds. That is too good to be true. Could you run it on the slow machine?"),
			}, "I asked bench to measure the queue again. If a number makes me happy, I check it twice."},
		},
		mail: map[string]reaction{
			"Re: Could you run the queue again?": {steps: []step{edit("notes/schedulers.md", "-| queue | 80 ns |", "+| queue | 212 ns |")}, reply: "That is the number I was afraid of. It is in the table, with your name under it."},
		},
	},
	{
		name: "bench", job: "times everything", harness: codex, model: "gpt (demo)", session: "observatory", space: 1,
		file: "benches/queue.rs", check: "cargo test", motto: "One run is an anecdote.", first: 4 * time.Second, rest: 18 * time.Second, worked: 20 * time.Minute,
		tasks: []task{
			{"Measure how long the hoist waits", []step{
				use("Bash", "cargo build --release", normal, "Finished release in 3.81s"),
				quiet("quiet-tower", "timing the hoist, please no big builds",
					use("Bash", "cargo bench --bench hoist", long, "hoist/wait   time: [41.2 ms 41.9 ms 42.7 ms]", "             change: -39.8%  improved"),
				),
				tell("drawbridge/builder", "Numbers for the hoist", "With your backoff the hoist waits forty percent less. I ran it a hundred times on a cold machine."),
			}, "The hoist waits forty percent less than last week. I called the builder with the numbers."},
			{"See whether the queue gets slower with more threads", []step{
				edit("benches/queue.rs", "+    for threads in [1, 2, 4, 8, 16] {", "+        group.bench_with_input(threads, |b, n| b.iter(|| fill(n)));"),
				use("Bash", "cargo bench --bench queue -- threads", long, "threads/1    time: [ 9.8 ms]", "threads/8    time: [ 1.7 ms]", "threads/16   time: [ 1.9 ms]"),
				think("Eight is the last number that helps", normal),
				quiet("quiet-tower", "once more, because one run is an anecdote",
					use("Bash", "cargo bench --bench queue -- threads", long, "threads/8    time: [ 1.7 ms]", "threads/16   time: [ 1.9 ms]"),
				),
			}, "More threads help up to eight. After that they stand in each other's way, like people at a buffet."},
			{"Find the slowest part of the queue", []step{
				allow("sudo perf record -g ./target/release/queue", "Reading the processor's counters needs more rights.",
					[]step{use("Bash", "sudo perf record -g ./target/release/queue", long, "61% spent in clone()")},
					[]step{use("Bash", "cargo flamegraph --bench queue", long, "58% spent in clone()")}),
				edit("src/queue.rs", "-    let job = self.jobs[i].clone();", "+    let job = std::mem::take(&mut self.jobs[i]);"),
				use("Bash", "cargo test", normal, "ok  31 passed"),
			}, "Most of the time went into copying jobs. Now they are moved, and the queue is twice as fast."},
		},
		mail: map[string]reaction{
			"Could you run the queue again?": {steps: []step{use("Bash", "ssh slow-tower cargo bench --bench queue", long, "queue/push   time: [208 ns 212 ns 219 ns]")}, reply: "212 nanoseconds on the slow machine, and it stays there after a hundred runs. Your 80 came from a warm cache."},
		},
	},
	{
		name: "apprentice", job: "lends a hand and learns fast", harness: claude, model: "haiku (demo)", session: "drawbridge", space: 1, hired: true,
		file: "gate/bell_test.go", check: "go test ./gate/...", motto: "I only started today.", first: 3 * time.Second, rest: 14 * time.Second,
		tasks: []task{
			{"Write a test that hears a bell ring twice", []step{
				use("Read", "gate/schedule.go", quick, "61 lines"),
				think("Listening very closely", normal),
				edit("gate/bell_test.go", "+func TestTheBellRingsOnce(t *testing.T) {", "+	g := newGate(t)", "+	g.strike(midnight)", "+	g.strike(midnight)", "+	g.wantRings(1)", "+}"),
				inWorkshop("sh check.sh gate"),
				use("Bash", "go test ./gate/...", normal, "ok  drawbridge/gate	0.601s"),
				tell("builder", "The bell has a test", "I wrote a test that strikes the clock twice and counts the rings. It fails without your fix and passes with it. Can I go home now?"),
			}, "The bell rings once, and there is a test that listens. I told the builder."},
		},
	},
	{
		name: "bellringer", job: "gives the gate a bell for the night", harness: opencode, model: "open model (demo)", session: "night-bell", space: 1, worked: 8 * time.Minute,
		file: "bell/night.go", check: "go test ./bell/...", motto: "Quietly, but on time.", first: 18 * time.Second, rest: 24 * time.Second,
		tasks: []task{
			{"Ring softly between ten and six", []step{
				use("read", "README.md", quick, "3 lines"),
				think("Remembering who sleeps next to the gate", normal),
				edit("bell/night.go", "+package bell", "+", "+// Volume is lower at night, because people live here.", "+func Volume(hour int) float64 {", "+	if hour >= 22 || hour < 6 {", "+		return 0.2", "+	}", "+	return 1", "+}"),
				use("bash", "go test ./bell/...", normal, "ok  drawbridge/bell	0.204s"),
				commit("bell: softly at night"),
			}, "The bell rings softly from ten to six. It is on the branch feat/night-bell, and nobody has to wake up for it."},
			{"Let the guard turn the bell off for one night", []step{
				think("Asking what happens the morning after", normal),
				edit("bell/night.go", "+// Mute lasts until sunrise, so nobody forgets to turn it on again.", "+func Mute() { mutedUntil = sunrise() }"),
				flop("bash", "go test ./bell/...", normal, "--- FAIL: TestMute (0.00s)", "    night_test.go:21: undefined: sunrise"),
				edit("bell/night.go", "+func sunrise() time.Time { return almanac.Next(almanac.Sunrise) }"),
				use("bash", "go test ./bell/...", normal, "ok  drawbridge/bell	0.198s"),
			}, "The guard can mute the bell until sunrise. I have not committed it yet, because I want to hear it first."},
		},
	},
	{
		name: "swift", job: "tries the quick way", harness: claude, model: "sonnet (demo)", session: "observatory-faster-queue", space: 1, worked: 4 * time.Minute,
		file: "src/queue.rs", check: "cargo test", motto: "Ship it, then look at it.", first: 40 * time.Second, rest: 30 * time.Second,
		tasks: []task{
			{fanPrompt, []step{
				think("Throwing the lock out of the window", normal),
				edit("src/queue.rs", "-    let guard = self.lock.lock();", "+    let slot = self.head.fetch_add(1, Ordering::AcqRel);"),
				flop("Bash", "cargo test", normal, "test two_at_once ... FAILED", "30 passed, 1 failed"),
				edit("src/queue.rs", "+    while self.ready[slot].load(Ordering::Acquire) == EMPTY {", "+        spin_loop();", "+    }"),
				use("Bash", "cargo bench --bench queue", long, "queue/push   time: [88 ns 91 ns 97 ns]", "             change: -57%  improved"),
				commit("queue: no lock"),
			}, "The queue takes 91 nanoseconds without the lock, down from 212. One test needed a second look, and so did I."},
			{"Say in the code why there is no lock", []step{
				edit("src/queue.rs", "+// There is no lock. A slot belongs to whoever counted it."),
				use("Bash", "cargo test", quick, "ok  31 passed"),
			}, "There is a comment now for whoever wonders at three in the morning."},
		},
	},
	{
		name: "steady", job: "tries the careful way", harness: codex, model: "gpt (demo)", session: "observatory-faster-queue-2", space: 1, worked: 4 * time.Minute,
		file: "src/queue.rs", check: "cargo test", motto: "Slow is smooth.", first: 44 * time.Second, rest: 34 * time.Second,
		tasks: []task{
			{fanPrompt, []step{
				use("Bash", "cargo flamegraph --bench queue", long, "58% spent in clone()", "19% spent waiting"),
				think("Most of the time nothing is waiting for the lock", normal),
				edit("src/queue.rs", "-    let job = self.jobs[i].clone();", "+    let job = std::mem::take(&mut self.jobs[i]);"),
				use("Bash", "cargo test", normal, "ok  31 passed"),
				use("Bash", "cargo bench --bench queue", long, "queue/push   time: [101 ns 104 ns 108 ns]", "             change: -51%  improved"),
				commit("queue: move jobs instead of copying them"),
			}, "104 nanoseconds, and the lock stays. It is a little slower than taking the lock out, and I can explain every line of it."},
			{"Try it with sixty-four threads", []step{
				quiet("quiet-tower", "sixty-four threads need the whole machine", use("Bash", "cargo bench --bench queue -- threads/64", long, "threads/64   time: [2.2 ms]")),
			}, "It holds up with sixty-four threads. Nobody will ever do that, and now we know."},
		},
	},
	{
		name: "archivist", job: "keeps the old logs, and naps on them", harness: claude, model: "opus (demo)", session: "scriptorium", space: 1, worked: 16 * day, rested: 5 * time.Hour,
		file: "archive/index.md", check: "sha256sum -c archive.sums", motto: "It is in here somewhere.", rest: 20 * time.Second,
	},
	{
		name: "porter", job: "carries what is too heavy", harness: gemini, model: "gemini (demo)", session: "moat", space: 2, worked: 3 * time.Hour, rested: 25 * time.Minute,
		file: "yard/loads.csv", check: "make lint", motto: "Lift with your legs.", rest: 20 * time.Second,
	},
}
