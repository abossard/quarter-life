package web

import (
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"sync"
	"time"

	"quarterlife/internal/hub"
)

const (
	// keyLife is how long a key opens. A browser that starts cold needs a while.
	keyLife = 2 * time.Minute
	// Nobody makes that many in a row; older ones are forgotten.
	mostKeys   = 32
	mostPasses = 256
	// maxSecret is longer than every key and token.
	maxSecret = 128
)

// trouble is why a key or a token is not taken. Code is for the page, the text for the person.
type trouble struct {
	Code   string `json:"error"`
	Text   string `json:"message"`
	status int
}

const again = " Press Enter in the terminal where quarterlife runs, and open the address that it prints."

var (
	used    = &trouble{"used", "This address was used already." + again, 410}
	late    = &trouble{"late", "This address is too old, it is good for two minutes." + again, 410}
	moved   = &trouble{"moved", "The game goes on in another tab. To bring it here:" + again, 410}
	unknown = &trouble{"unknown", "This page is from an earlier start, or its address was used twice." + again, 401}
)

// over closes the line of a page whose token ended.
var over = &hub.Refusal{Code: hub.StatusOver, Why: "This page does not count any more. Press Enter in the terminal of quarterlife for a new address."}

// digest stands for a secret. The secrets themselves are not kept, and the time that comparing takes says nothing about them.
type digest [sha256.Size]byte

func digestOf(secret string) digest { return sha256.Sum256([]byte(secret)) }

func (d digest) is(other digest) bool { return subtle.ConstantTimeCompare(d[:], other[:]) == 1 }

type key struct {
	digest
	made time.Time
	used bool
}

// pass is a token that a page got. Each load of the page gets one of its own.
type pass struct {
	digest
	number int
	ended  *trouble // nil while it counts
}

// door knows the keys and tokens, and with them who is the person.
type door struct {
	now func() time.Time

	mu     sync.Mutex
	keys   []*key
	passes []*pass
	count  int
}

// newKey returns a key that opens once.
func (d *door) newKey() string {
	secret := rand.Text()
	d.mu.Lock()
	defer d.mu.Unlock()
	d.keys = append(d.keys, &key{digest: digestOf(secret), made: d.now()})
	d.keys = d.keys[max(len(d.keys)-mostKeys, 0):]
	return secret
}

// enter trades a key, or the token of an earlier load of the page, for a new token. fresh says that it was a key.
func (d *door) enter(secret string) (token string, fresh bool, no *trouble) {
	got := digestOf(secret)
	d.mu.Lock()
	defer d.mu.Unlock()
	var k *key
	for _, one := range d.keys {
		if one.is(got) {
			k = one
		}
	}
	switch p := d.find(got); {
	case k != nil && d.now().Sub(k.made) > keyLife:
		return "", false, late
	case k != nil && k.used:
		// Two have it, and one of them may be a thief.
		for _, p := range d.passes {
			p.ended = unknown
		}
		return "", false, used
	case k != nil:
		k.used = true
	case p == nil:
		return "", false, unknown
	case p.ended != nil:
		return "", false, p.ended
	}
	token = rand.Text()
	d.count++
	d.passes = append(d.passes, &pass{digest: digestOf(token), number: d.count})
	d.passes = d.passes[max(len(d.passes)-mostPasses, 0):]
	return token, k != nil, nil
}

func (d *door) find(got digest) (hit *pass) {
	for _, p := range d.passes {
		if p.is(got) {
			hit = p
		}
	}
	return hit
}

// open begins a line with a token. That ends the tokens of all earlier loads: the newest page has the game.
func (d *door) open(token string) (number int, err error) {
	d.mu.Lock()
	defer d.mu.Unlock()
	p := d.find(digestOf(token))
	if p == nil {
		return 0, over
	}
	if p.ended != nil {
		return p.number, refusal(p.ended)
	}
	for _, old := range d.passes {
		if old.number < p.number && old.ended == nil {
			old.ended = moved
		}
	}
	return p.number, nil
}

// counts says whether the token with a number still counts, or why not.
func (d *door) counts(number int) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	for _, p := range d.passes {
		if p.number == number && p.ended == nil {
			return nil
		} else if p.number == number {
			return refusal(p.ended)
		}
	}
	return over
}

func refusal(t *trouble) error {
	if t == moved {
		return hub.ErrMoved
	}
	return over
}
