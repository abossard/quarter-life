package demo

import (
	"fmt"
	"regexp"
	"strings"

	"quarterlife/internal/tuios"
)

// sendMail leaves a real message for another agent, or for the whole room when to is empty.
func (a *actor) sendMail(to, subject, text string, replyTo uint64) error {
	p := tuios.Params{"subject": subject, "text": text, "from": a.window}
	name := "everyone in the room"
	if to != "" {
		session, who, ok := strings.Cut(to, "/")
		if !ok {
			session, who = a.who.session, to
		}
		p["session"], p["to"], name = session, who, who
	}
	if replyTo != 0 {
		p["reply_to"] = replyTo
	}
	a.report("working", "Writing to "+name, "", nil)
	a.print("", paint(violet, a.skin.bullet)+" "+paint(bold, "Mail to "+name)+paint(grey, "  "+subject))
	for _, l := range wrap(text, a.width()-8) {
		a.print(paint(grey, "    ") + l)
	}
	if err := a.wait(quick); err != nil {
		return err
	}
	if err := a.call("send-agent-message", p, nil); err != nil {
		a.print("  " + paint(red, "⎿ "+err.Error()))
	}
	return a.wait(quick)
}

// readMail takes the unread messages of this pane and acts on the oldest.
func (a *actor) readMail() error {
	var out struct {
		Messages []tuios.Message `json:"messages"`
	}
	if a.call("read-agent-messages", tuios.Params{"to": a.window, "unread": true}, &out) != nil {
		return nil
	}
	for _, m := range out.Messages {
		if a.seen[m.ID] {
			continue
		}
		a.seen[m.ID] = true
		a.inbox = append(a.inbox, m)
	}
	if len(a.inbox) == 0 {
		return nil
	}
	m := a.inbox[0]
	a.inbox = a.inbox[1:]
	if len(a.inbox) > 0 {
		a.hintMail()
	}
	return a.react(m)
}

func (a *actor) react(m tuios.Message) error {
	// Mail from another room carries the room in the name: "bench in observatory".
	name, _, _ := strings.Cut(m.FromLabel, " in ")
	from := memberNamed(name)
	if m.From == "human" {
		name = "you"
	}
	a.print("", paint(violet, "✉ Mail from "+name)+paint(grey, "  "+m.Subject))
	for _, l := range wrap(m.Text, a.width()-6) {
		a.print("  " + l)
	}
	subject := strings.TrimPrefix(m.Subject, "Re: ")
	r, known := a.who.mail[m.Subject]
	if !known && m.ReplyTo != 0 {
		// A reply that nobody planned for ends the conversation. Without that two agents would thank each other forever.
		return a.turn("Read the reply from "+name, []step{think("Reading the reply from "+name, quick)}, "Good, "+name+" got back to me about "+quoted(subject)+".")
	}
	if !known {
		r = reaction{steps: []step{think("Reading the mail from "+name, normal)}, reply: "Got it. " + a.who.motto}
	}
	steps := append([]step{think("Reading the mail from "+name, quick)}, r.steps...)
	if r.reply != "" && from != nil {
		steps = append(steps, func(a *actor) error {
			return a.sendMail(from.session+"/"+from.name, "Re: "+subject, r.reply, m.ID)
		})
	}
	answer := "I answered " + name + " about " + quoted(subject) + "."
	if r.reply == "" || from == nil {
		answer = "Done with the mail from " + name + "."
	}
	return a.turn(fmt.Sprintf("Mail from %s: %s", name, m.Subject), steps, answer)
}

func quoted(s string) string {
	if s == "" {
		return "it"
	}
	return "“" + s + "”"
}

// passOn matches a request to talk to a colleague: "tell the reviewer that lunch is ready".
var passOn = regexp.MustCompile(`(?is)^\W*(?:please\s+|can you\s+|could you\s+)*(?:tell|ask|call|message|ping|mail|phone)\s+(?:the\s+|our\s+)?([\w-]+)[\s,:]*(.*)$`)

// answerPerson does what the person typed or said.
func (a *actor) answerPerson(text string) error {
	for i, l := range wrap(text, a.width()-4) {
		lead := a.skin.prompt + " "
		if i == 0 {
			a.print("")
		} else {
			lead = "  "
		}
		a.print(paint(said+white, lead+l+" "))
	}
	for i, t := range a.who.tasks {
		if t.prompt == strings.Join(strings.Fields(text), " ") { // What a race starts with.
			a.takeCard(i)
			defer a.handInCard(i)
			return a.turn(text, t.steps, t.answer)
		}
	}
	if m := passOn.FindStringSubmatch(text); m != nil {
		if to := memberNamed(strings.ToLower(m[1])); to != nil && to != a.who {
			words := strings.TrimSpace(m[2])
			for _, lead := range []string{"that ", "to ", "about "} {
				words = strings.TrimPrefix(words, lead)
			}
			if words == "" {
				words = "You are wanted. The boss is walking the halls."
			}
			return a.turn(text, []step{
				think("Looking up the extension of "+to.name, quick),
				tell(to.session+"/"+to.name, "Word from the boss", words),
			}, "I called "+to.name+" and passed it on.")
		}
	}
	steps, answer := a.reply(text)
	return a.turn(text, steps, answer)
}

// topic is something that people ask about.
type topic struct {
	words  []string
	answer func(a *actor) ([]step, string)
}

var topics = []topic{
	{[]string{"who are you", "your name", "what are you"}, func(a *actor) ([]step, string) {
		return nil, "I am " + a.who.name + ". My job: " + a.who.job + ". To be honest, I am a script in the demo crew. No model is running here. " + a.who.motto
	}},
	{[]string{"status", "what are you doing", "working on", "progress", "how is it going", "how's it going", "busy"}, func(a *actor) ([]step, string) {
		last := "I have only just sat down"
		if a.lastJob != "" {
			last = "I last worked on this: " + strings.TrimSuffix(lowerFirst(a.lastJob), ".")
		}
		return []step{use("Bash", "git status --short", quick, " M "+a.who.file)}, last + ". Nothing is on fire, as far as I can smell."
	}},
	{[]string{"test"}, func(a *actor) ([]step, string) {
		n := 40 + a.rng.IntN(300)
		return []step{use("Bash", a.who.check, normal, fmt.Sprintf("ok  %d passed", n))}, fmt.Sprintf("I ran them just now. All %d tests pass, and none of them was skipped to make me look good.", n)
	}},
	{[]string{"deploy", "ship", "release"}, func(a *actor) ([]step, string) {
		if a.who.name == "deploy" {
			return []step{use("Read", "runbooks/release.md", quick, "42 lines")}, "The release is staged. I ask you before I lower anything into production."
		}
		return nil, "That is a job for deploy, down in the moat. Say: tell deploy to ship it. I will call."
	}},
	{[]string{"bug", "broken", "fail", "error", "crash", "fix"}, func(a *actor) ([]step, string) {
		return []step{use("Grep", "error", quick, "3 matches in "+a.who.file), think("Following the smoke", normal)},
			"I found the likely place in " + a.who.file + ". The error is swallowed one floor up, so it looks like nothing happened. I will write a failing test first."
	}},
	{[]string{"coffee", "break", "lunch", "tea"}, func(a *actor) ([]step, string) {
		return nil, "The machine in the great hall gives only hot water and advice. But yes, I would like one."
	}},
	{[]string{"joke", "funny"}, func(a *actor) ([]step, string) {
		return []step{think("Searching the archive for something funny", quick)}, "Why did the knight refactor the drawbridge? It had too many raised exceptions."
	}},
	{[]string{"thank", "great", "good job", "well done", "nice"}, func(a *actor) ([]step, string) {
		return nil, "Thank you. I will put that in my next standup, twice."
	}},
	{[]string{"hello", "hi ", "hey", "good morning", "good evening"}, func(a *actor) ([]step, string) {
		return nil, "Hello! I am " + a.who.name + ". What do you need?"
	}},
	{[]string{"help", "what can you"}, func(a *actor) ([]step, string) {
		return nil, "Ask me for my status, tell me to run the tests, or have me call a colleague. Try: tell the reviewer that lunch is ready."
	}},
}

func (a *actor) reply(text string) ([]step, string) {
	low := " " + strings.ToLower(text) + " "
	for _, t := range topics {
		for _, w := range t.words {
			if strings.Contains(low, " "+w) {
				steps, answer := t.answer(a)
				return append([]step{think("Listening", quick)}, steps...), answer
			}
		}
	}
	asked := clip(strings.TrimRight(strings.Join(strings.Fields(text), " "), ".?!"), 90)
	return []step{
		think("Thinking about "+quoted(clip(asked, 40)), normal),
		use("Read", a.who.file, quick, fmt.Sprintf("%d lines", 60+a.rng.IntN(400))),
	}, "You said " + quoted(asked) + ". I would start in " + a.who.file + ", and keep the change small. " + a.who.motto
}

func lowerFirst(s string) string { return strings.ToLower(s[:1]) + s[1:] }
