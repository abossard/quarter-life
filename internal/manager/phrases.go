package manager

import (
	"fmt"
	"slices"
	"strings"
	"time"
)

// phrases are the lines of the built-in manager. Each is one or two short sentences that sound right out loud.
// Several for one occasion, because nobody likes to hear the same line twice.
var phrases = map[string][]string{
	"look": {
		"There. %s, adjusted.", "Done. %s wears it well.", "As you wish, in %s.", "%s has been seen to.", "Consider %s changed.",
		"That is %s taken care of. Say undo if it was better before.", "A small change in %s. The paperwork is on its way.", "%s, as requested.",
	},
	"look-theme": {
		"%s is now %s. Mind the paint.", "Lights out for a second, and %s becomes %s.", "I had %s turned into %s.",
		"I have always thought that %s had %s in it.", "%s, meet your new life as %s.",
	},
	"look-same": {
		"That is as far as it goes in %s.", "%s is at the stop already.", "The dial for %s does not turn any further.", "%s is like that already.",
	},
	"look-reset": {
		"%s is back to how it was built.", "I took my things out of %s. It is as the architect meant it.", "%s, factory settings.",
	},
	"undo": {
		"Taken back. %s is as it was.", "It never happened. %s, one step earlier.", "Undone, in %s. I kept no opinion.", "%s, restored. Say it again for one more step.",
	},
	"room-name": {
		"The sign now says %s.", "%s it is. The sign writer is fast.", "From today this is %s.", "%s. That will look good in brass.",
	},
	"room-motto": {
		"I had it engraved in %s.", "The motto hangs in %s now.", "Fine words for %s. They are up.",
	},
	"person-name": {
		"%s it is. The badge is printed.", "Noted: %s. Nobody but you may change that now.", "%s, from now on.", "I have told the front desk. %s.",
	},
	"pronouns": {
		"Of course. %s, %s. Everybody knows.", "Noted for %s: %s.", "Thank you. %s, %s, on every badge.",
	},
	"your-pronouns": {
		"Thank you for telling me. I only ever say you to you, but it is good to know.", "Good to know, thank you. To me you are simply you.",
	},
	"undo-name": {
		"%s again. The old badge was still in the drawer.", "Taken back. It is %s, as before.", "Back to %s. I kept no opinion.",
	},
	"way": {
		"This way. %s.", "Follow the light to %s.", "%s, coming up. Mind the step.", "I will take you to %s.", "To %s, then.",
	},
	"prop": {
		"%s, in %s.", "I put %s in %s. It fits, more or less.", "%s for %s. You can move it in build mode.", "There is %s in %s now.",
	},
	"prop-gone": {
		"The %s has left %s.", "I had the %s taken out of %s.", "The %s is gone from %s.",
	},
	"props-clear": {
		"%s is cleared. Only the furniture that came with it stays.", "Everything we added to %s is in storage.",
	},
	"needs-one": {
		"%s in %s %s.", "Just one. %s in %s %s.", "One person: %s in %s %s.",
	},
	"needs-many": {
		"%s of them. %s", "%s people wait for you. %s", "There is a queue of %s. %s",
	},
	"needs-none": {
		"Nobody needs you. Enjoy it while it lasts.", "No one. The keep runs itself for the moment.", "Not a soul. Have a coffee.", "Nothing waits for you right now.",
		"All quiet. I checked twice.",
	},
	"status": {
		"%s, %s working. %s", "We are %s, and %s at work. %s", "%s in the keep, %s of them busy. %s",
	},
	"nobody": {
		"Nobody, as far as I can see.", "No one at the moment.", "I looked. Nobody.",
	},
	"thanks": {
		"Any time.", "It is what I am here for.", "You are welcome.", "Do not mention it.", "Glad to help.", "My pleasure.", "I will put it in the log.",
	},
	"hello": {
		"Hello. The keep still stands.", "Good to see you. What do you need?", "Hello there. I was just counting the rooms.", "At your service.",
	},
	"self": {
		"I am %s. I run the keep: names, rooms, and who waits for whom.", "%s, manager. I know where everybody sits.",
	},
	"help": {
		"I name people, change rooms and show you the way. Try: make this room a greenhouse. Or: who needs me?",
		"Tell me to make a room warmer, to call somebody something else, or to take you to someone.",
		"Rooms, names, directions. You can also say undo.",
	},
	"lost": {
		"I did not get that. I can change rooms, name people and show you the way.", "Say that another way? Rooms, names and directions are my trade.",
		"That one is beyond me. Try: who needs me?", "I would only guess, so I leave it. Ask me about a room or a name.",
		"No idea, I am afraid. But I do lights, signs and directions.",
	},
	"left": {
		"Understood. I leave it as it is.", "Then nothing changes.", "Fine. Hands off.",
	},
	"one-moment": {
		"One moment.", "Let me look into that.", "Bear with me.", "Just a second.", "Give me a moment.", "I am on it.", "Let me see.", "Hold on, I am checking.",
	},
	"still-on-it": {
		"Still on it. I will call you when I have it.", "This takes a little longer. Walk on, I will find you.", "I have not forgotten you. A bit more time.",
		"It is a longer one. I will speak up when it is done.",
	},
	"silent": {
		"I am done with that. What I wrote is on my screen.", "That is seen to. The details are at my desk.", "Finished. My notes lie on my screen, if you want them.",
	},
	"blocked": {
		"I am stuck on a question at my own desk. Answer it there and I carry on.", "My own terminal wants a yes or a no from you before I can go on.",
		"I need you at my desk for a moment. Something there asks for your permission.",
	},
	"limit": {
		"I have used up my allowance for now. Rooms, names and directions still work.", "I am over my limit, so I keep it simple for a while: rooms, names, directions.",
		"My thinking hours are spent for now. The simple things I still do.",
	},
	"gone": {
		"I lost my train of thought and have to start again. Ask me once more in a minute.", "That went wrong on my side. Give me a minute and ask again.",
		"I had to restart. Say it again in a moment, please.",
	},
	"errored": {
		"Something broke at my desk. Rooms, names and directions still work.", "I have an error on my screen, so I keep to the simple things for now.",
	},
	"failed": {
		"I cannot think that far at the moment. Rooms, names and directions still work.", "The clever part of me is not running. The simple things I still do.",
		"I can only do the simple things right now: rooms, names, directions.",
	},
	"keeps-dying": {
		"The agent I run on keeps stopping, so I gave up on it. The simple things still work, and you can hire again in the settings.",
	},
	"cannot-start": {
		"The agent I should run on did not start. I do without it for now. The settings say why.",
	},
	"still-waiting": {
		"%s in %s has been waiting for you for a while.", "When you have a minute: %s, in %s, still needs you.", "A reminder, no more: %s in %s is waiting.",
	},
}

// phrase picks a line for an occasion that was not heard lately.
func (t *talk) phrase(key string, args ...any) string {
	lines := phrases[key]
	if t.next == nil {
		t.next = map[string]int{}
	}
	pick := ""
	for i := range lines {
		n := (t.next[key] + i) % len(lines)
		pick = lines[n]
		if strings.Contains(pick, "%") {
			pick = fmt.Sprintf(pick, args...)
		}
		if !t.heard(pick) {
			t.next[key] = n + 1
			return sentences(pick)
		}
	}
	t.next[key]++
	return sentences(pick)
}

const (
	rememberLines = 12
	rememberFor   = 10 * time.Minute
)

// heard says whether the person heard this line lately.
func (t *talk) heard(line string) bool { return slices.Contains(t.said, plain(line)) }

func (t *talk) remember(line string) {
	t.said = append(t.said, plain(line))
	if n := len(t.said) - rememberLines; n > 0 {
		t.said = slices.Delete(t.said, 0, n)
	}
}

// sentences begins each sentence with a capital, also where a name in small letters stands first.
func sentences(s string) string {
	parts := strings.SplitAfter(s, ". ")
	for i := range parts {
		parts[i] = capital(parts[i])
	}
	return strings.Join(parts, "")
}

func capital(s string) string {
	r := []rune(s)
	if len(r) > 0 {
		r[0] = []rune(strings.ToUpper(string(r[0])))[0]
	}
	return string(r)
}
