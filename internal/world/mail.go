package world

import (
	"cmp"
	"context"
	"time"

	"quarterlife/internal/manager"
	"quarterlife/internal/tuios"
)

const (
	mailLimit  = 50
	maxSubject = 200
	maxMail    = 16 << 10
	personName = "human"
	daemonName = "tuios"
)

// letterbox is how far the mail of a session was told. A daemon counts its mail, and 0.13.3 counts from 1 again after
// a restart, so between two daemons only the time says what is new. last is 0 until this daemon showed a letter of it.
type letterbox struct {
	last uint64
	at   int64
}

// refreshMail tells the game about the mail that came since the last time. Reading with peek and without a
// recipient leaves every message as it is.
func (l *Live) refreshMail(ctx context.Context, d dirty) error {
	newest := time.Now().UnixNano()
	if d.baseline {
		for id, box := range l.letters {
			box.last = 0
			l.letters[id] = box
		}
	}
	for _, s := range l.facts.sessions {
		if !d.everything && !d.mail[s.Name] {
			continue
		}
		room := s.ID
		if l.keeper.OwnSession(s.Name, l.facts.windowsOf(s.Name)) {
			room = "" // The game knows no such session.
		}
		var out struct {
			Messages []tuios.Message `json:"messages"`
		}
		limit := mailLimit
		if !l.mailKnown {
			limit = 1
		}
		err := l.call(ctx, "read-agent-messages", tuios.Params{"session": s.Name, "peek": true, "limit": limit}, &out)
		if tuios.Code(err) != "" {
			l.refused("read-agent-messages", err)
			continue
		}
		if err != nil {
			return err
		}
		box, known := l.letters[s.ID]
		now := box
		for _, m := range out.Messages {
			var fresh bool
			switch {
			case !known:
				// A session that was never read may be one that TUIOS saved long ago.
				fresh = l.mailKnown && m.SentAt > l.mailFrom
			case box.last == 0:
				fresh = box.at == 0 || m.SentAt > box.at
			default:
				fresh = m.ID > box.last
			}
			if fresh {
				l.emit(l.nameParties(newMail(room, m)))
			}
			now.last, now.at = max(now.last, m.ID), max(now.at, m.SentAt)
		}
		l.letters[s.ID] = now
		newest = max(newest, now.at)
	}
	if !l.mailKnown && d.everything {
		l.mailKnown, l.mailFrom = true, newest
	}
	return nil
}

// nameParties calls the agents and windows by the names that they have in the world.
func (l *Live) nameParties(m Mail) Mail {
	for _, p := range []*Party{&m.From, m.To} {
		if p == nil || p.Window == "" {
			continue
		}
		if p.Window = l.gameID(p.Window); p.Window == manager.Window {
			p.Name = l.keeper.Status().Name
			continue
		}
		if at, err := l.place(p.Window); err == nil {
			p.Name = at.Title
			if at.Agent != nil {
				p.Name = at.Agent.Name
			}
		}
	}
	return m
}

func newMail(session string, m tuios.Message) Mail {
	out := Mail{
		Type: "mail", ID: int64(m.ID), Session: session, Thread: int64(cmp.Or(m.ThreadID, m.ID)), ReplyTo: int64(m.ReplyTo),
		Kind: m.Kind, From: sender(m), Subject: line(m.Subject, maxSubject), Text: block(m.Text, maxMail),
		At: m.SentAt / int64(time.Millisecond),
	}
	if m.Kind == "message" && m.ReplyTo != 0 {
		out.Kind = "reply"
	}
	switch {
	case m.To == personName:
		out.To = &Party{Kind: "human", Name: "you"}
	case m.To != "":
		out.To = &Party{Kind: "agent", Window: m.To, Name: line(m.ToLabel, maxName)}
	}
	return out
}

func sender(m tuios.Message) Party {
	name := line(m.FromLabel, maxName)
	switch {
	case m.Origin == "link":
		host := line(m.OriginHost, maxName)
		if name != "" && host != "" {
			name += " on " + host
		}
		return Party{Kind: "remote", Name: cmp.Or(name, host, "someone on another machine")}
	case m.From == personName:
		// Without the daemon's word for it, this is only a claim.
		if m.VerifiedHuman {
			return Party{Kind: "human", Name: "you"}
		}
		return Party{Kind: "human", Name: "someone at a shell"}
	case m.From == daemonName, m.From == "" && m.FromLabel == daemonName:
		return Party{Kind: "system", Name: "TUIOS"}
	case m.From == "":
		return Party{Kind: "system", Name: cmp.Or(name, "a shell")}
	}
	return Party{Kind: "agent", Window: m.From, Name: name}
}
