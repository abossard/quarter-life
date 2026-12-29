package voice

import (
	"fmt"
	"slices"
	"strings"
	"sync"
)

// accentHalf is the second voice model, the one with many accents of English. It costs as much memory as the first,
// so it is only loaded when somebody who has one of its voices speaks. Until it is here, and where it is left out,
// a voice of the first model stands in.
type accentHalf struct {
	half            // ready means that the files are here, not that they are loaded
	load sync.Mutex // held while the model loads
	dir  string     // empty: not here
	open func(dir string, threads int) (synth, error)
}

// getAccents looks for the files of the second model and downloads them if that is allowed.
func (e *Engine) getAccents() {
	dir, err := e.fetch(accentModel, &e.accents.half, func() {})
	if err != nil {
		if e.ctx.Err() == nil {
			err = fmt.Errorf("some accents are missing: %w", err)
		} else {
			err = nil
		}
		e.accents.set(stateOff, "", err)
		return
	}
	e.accents.load.Lock()
	e.accents.dir = dir
	e.accents.load.Unlock()
	e.accents.set(stateReady, " + vctk", nil)
}

// wakeAccents loads the second model unless that is done. It returns false if there is none.
func (e *Engine) wakeAccents() bool {
	a := &e.accents
	a.load.Lock()
	defer a.load.Unlock()
	if a.dir == "" || e.ctx.Err() != nil {
		return false
	}
	e.use.RLock()
	loaded := e.accentVoice != nil
	e.use.RUnlock()
	if loaded {
		return true
	}
	s, err := a.open(a.dir, e.opt.Threads)
	if err != nil {
		a.dir = ""
		a.set(stateOff, "", fmt.Errorf("some accents are missing: %w", err))
		return false
	}
	e.use.Lock()
	defer e.use.Unlock()
	if e.ctx.Err() != nil { // Close was faster
		s.close()
		return false
	}
	e.accentVoice = s
	return true
}

// standIn is the voice of the first model that speaks for one of the second.
func standIn(m member) member {
	crew := men
	if slices.ContainsFunc(women, func(w member) bool { return w.id == m.id }) {
		crew = women
	}
	home := slices.DeleteFunc(slices.Clone(crew), func(c member) bool { return c.id >= accentBase })
	return home[m.id%len(home)]
}

// The second model reads everything the way people do in the south of England. Most of its speakers do not say "brahnch",
// and speech recognition hears "brunch" when they are made to. It is the word that matters most here.
var respellAccent = strings.NewReplacer("branch", "brannch", "Branch", "Brannch")

// longestPause is where the second model stops for a comma, in ms. By itself it waits up to a second.
const longestPause = 240
