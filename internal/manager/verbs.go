package manager

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"maps"
	"slices"
	"strings"
)

// Refusal is an answer of no that the caller can act on.
type Refusal struct {
	Code    string `json:"code"`
	Message string `json:"message"`
}

func (r *Refusal) Error() string { return r.Message }

// ErrorCode is the code for the `result` message.
func (r *Refusal) ErrorCode() string { return r.Code }

func refuse(code, format string, args ...any) error {
	return &Refusal{Code: code, Message: fmt.Sprintf(format, args...)}
}

// param is a parameter of a verb. The three doors take it in their own way.
type param struct {
	name  string
	kind  string // text, number, list
	about string
	enum  []string
	must  bool
	// null says that null is a value of its own.
	null bool
}

// verb is something that the manager can do.
type verb struct {
	name, about string
	// bare is how many of the first parameters ctl takes without a flag.
	bare   int
	params []param
	reads  bool
	do     func(m *Manager, a *object) (any, error)
}

const (
	aboutRoom = "The room, by its name or the id from keep. Leave it out for the room that the person is in."
	aboutWho  = "The person: the id from keep, or a name."
)

// verbs are what the hired manager can do. No verb answers an approval, types into a pane, interrupts or starts an agent.
var verbs []*verb

func init() {
	number := func(name, about string) param { return param{name: name, kind: "number", about: about, null: true} }
	verbs = []*verb{
		{name: "heard", bare: 1, reads: true, do: (*Manager).doHeard,
			about:  "Gives what is behind the note in a message: the words of the person and where they are, or people who need a name. Nothing else speaks for the person.",
			params: []param{{name: "note", kind: "text", about: "The note, as in (note abc123).", must: true}}},
		{name: "keep", bare: 1, reads: true, do: (*Manager).doKeep,
			about:  "Shows the keep: rooms, people, their states and tasks, who needs the person, and the looks of the rooms.",
			params: []param{{name: "room", kind: "text", about: "Only this room."}}},
		{name: "name", bare: 1, do: (*Manager).doName,
			about: "Gives a person their name in the keep, a title and pronouns. A name that the person locked stays. Name several at once with people.",
			params: []param{
				{name: "person", kind: "text", about: aboutWho},
				{name: "display_name", kind: "text", about: "First name and surname, at most 40 characters. Nobody else in the keep has it."},
				{name: "title", kind: "text", about: "A dry job title, at most 60 characters."},
				{name: "pronouns", kind: "text", about: "she/her, he/him, they/them or others. Leave it out to keep them."},
				{name: "people", kind: "list", about: "Several at once: a list of at most 60 objects with person, display_name, title and pronouns, each person once."},
			}},
		{name: "name_room", bare: 2, do: (*Manager).doNameRoom,
			about: "Gives a room its display name and its motto.",
			params: []param{
				{name: "room", kind: "text", about: aboutRoom},
				{name: "name", kind: "text", about: "What the sign says, at most 40 characters. null takes it away.", null: true},
				{name: "motto", kind: "text", about: "A short line under the name, at most 80 characters. null takes it away.", null: true},
			}},
		{name: "restyle", bare: 1, do: (*Manager).doRestyle,
			about: "Changes how a room looks. Give only what should change. null takes a key back to the theme's own value.",
			params: []param{
				{name: "room", kind: "text", about: aboutRoom},
				{name: "theme", kind: "text", about: "What kind of room it is.", enum: themeIDs(), null: true},
				{name: "accent", kind: "text", about: "The accent colour, as #RRGGBB or a plain word.", null: true},
				number("brightness", "0.4 to 1.6. 1 is the theme's own."),
				number("warmth", "-1 cold to 1 warm. 0 is the theme's own."),
				number("fog", "0 to 2. 1 is the theme's own."),
			}},
		{name: "furnish", bare: 1, do: (*Manager).doFurnish,
			about: "Puts a prop into a room, moves it, or takes it away. At most 40 props in a room.",
			params: []param{
				{name: "room", kind: "text", about: aboutRoom},
				{name: "action", kind: "text", about: "put is the default, or move when there is a key and no id.", enum: []string{"put", "move", "remove", "clear"}},
				{name: "id", kind: "text", about: "What to put, an id from catalog."},
				{name: "key", kind: "text", about: "Which one to move or remove, a key from the look of the room."},
				{name: "place", kind: "text", about: "Where, in words. A free spot is found.", enum: places},
				{name: "pos", kind: "list", about: "Where exactly: [x, y, z] in metres. x -6 left to 6 right, y 0 is the floor, z -1 at the door to -19 at the back."},
				number("yaw", "Turned by this many degrees."),
				number("scale", "0.2 to 4. 1 is its real size."),
			}},
		{name: "undo", bare: 1, do: (*Manager).doUndo,
			about: "Takes back the last change of a room, or the last name of a person. Without either it takes back whatever changed last.",
			params: []param{
				{name: "room", kind: "text", about: "The room, by its name or the id from keep."},
				{name: "person", kind: "text", about: aboutWho + " They get their last name back."},
			}},
		{name: "catalog", bare: 1, reads: true, do: (*Manager).doCatalog,
			about:  "Lists the themes, and the props with their sizes in metres.",
			params: []param{{name: "find", kind: "text", about: "Only props with this word in the id, such as plant."}}},
		{name: "speak", bare: 1, do: (*Manager).doSpeak,
			about: "Says a line to the person, out loud. This is how you answer them. One or two short sentences.",
			params: []param{
				{name: "text", kind: "text", about: "Plain spoken words: no lists, no code, no paths.", must: true},
				{name: "urgency", kind: "text", about: "Only high interrupts.", enum: []string{"low", "normal", "high"}},
			}},
		{name: "show_way", bare: 1, do: (*Manager).doShowWay,
			about:  "Leads the person to a room or to somebody, when they asked for it.",
			params: []param{{name: "to", kind: "text", about: "A room or a person, by name or by the id from keep.", must: true}}},
	}
}

func findVerb(name string) *verb {
	name = strings.ReplaceAll(name, "-", "_")
	for _, v := range verbs {
		if v.name == name {
			return v
		}
	}
	return nil
}

// check says what is wrong with the parameters, in words that a model can use.
func (v *verb) check(a *object) error {
	for _, key := range slices.Clone(a.keys) {
		i := slices.IndexFunc(v.params, func(p param) bool { return p.name == key })
		if i < 0 {
			names := make([]string, len(v.params))
			for i, p := range v.params {
				names[i] = p.name
			}
			return refuse("bad_request", "%s has no parameter %q. It takes %s.", v.name, cut(oneLine(key), 40), strings.Join(names, ", "))
		}
		p, raw := v.params[i], a.vals[key]
		if string(raw) == "null" {
			if !p.null {
				a.remove(key)
			}
			continue
		}
		ok := true
		switch p.kind {
		case "text":
			ok = raw[0] == '"'
		case "number":
			_, ok = readNumber(raw)
		case "list":
			ok = raw[0] == '['
		}
		if !ok {
			return refuse("bad_request", "%s must be a %s.", key, p.kind)
		}
	}
	for _, p := range v.params {
		if _, ok := a.vals[p.name]; p.must && !ok {
			return refuse("bad_request", "%s needs %s. %s", v.name, p.name, p.about)
		}
	}
	return nil
}

func (o *object) text(key string) string {
	raw, ok := o.vals[key]
	if !ok {
		return ""
	}
	s, _ := readText(raw)
	return s
}

func (o *object) has(key string) bool { _, ok := o.vals[key]; return ok }

// pick takes some keys out of o.
func (o *object) pick(keys ...string) json.RawMessage {
	out := newObject()
	for _, k := range keys {
		if v, ok := o.vals[k]; ok {
			out.set(k, v)
		}
	}
	raw, _ := json.Marshal(out)
	return raw
}

// run does a verb for the hired manager.
func (m *Manager) run(_ context.Context, name string, args json.RawMessage) (any, error) {
	v := findVerb(name)
	if v == nil {
		return nil, refuse("no_such_verb", "There is no verb %q.", cut(oneLine(name), 40))
	}
	if len(args) == 0 || string(args) == "null" {
		args = json.RawMessage("{}")
	}
	a, err := parseObject(args)
	if err != nil {
		return nil, refuse("bad_request", "The parameters are not a JSON object.")
	}
	if err := v.check(a); err != nil {
		return nil, err
	}
	m.catchUp()
	var data any
	m.do(func() {
		if m.cfg.cfg.Manager.Mode == ModeOff {
			err = ErrOff
			return
		}
		data, err = v.do(m, a)
	})
	return data, err
}

func (m *Manager) doKeep(a *object) (any, error) {
	var only *keepRoom
	if a.has("room") {
		r, err := m.findRoom(a.text("room"))
		if err != nil {
			return nil, err
		}
		only = r
	}
	return m.view(only), nil
}

func (m *Manager) doName(a *object) (any, error) {
	if m.cfg.cfg.Names.By != "manager" {
		return nil, refuse("not_allowed", "The person wants the built-in names. You cannot change them.")
	}
	if !a.has("people") {
		if !a.has("person") {
			return nil, refuse("bad_request", "name needs person, or people for several at once.")
		}
		return m.nameOne(a)
	}
	var list []json.RawMessage
	if json.Unmarshal(a.vals["people"], &list) != nil || len(list) > maxBatch {
		return nil, refuse("bad_request", "people is a list of at most %d objects.", maxBatch)
	}
	type outcome struct {
		Person string `json:"person"`
		OK     bool   `json:"ok"`
		Name   any    `json:"name,omitempty"`
		Why    string `json:"why,omitempty"`
	}
	results := []outcome{}
	done := map[string]bool{}
	for _, raw := range list {
		one, err := parseObject(raw)
		if err == nil && one.has("people") {
			err = errors.New("people cannot hold people")
		}
		if err == nil {
			err = findVerb("name").check(one)
		}
		if err != nil {
			results = append(results, outcome{Why: err.Error()})
			continue
		}
		o := outcome{Person: cut(oneLine(one.text("person")), 60)}
		if who, err := m.findPerson(one.text("person")); err == nil && done[who.Window] {
			o.Why = "This person is in the list twice. The first name counts."
		} else if named, err := m.nameOne(one); err != nil {
			o.Why = err.Error()
		} else {
			done[who.Window] = true
			o.OK, o.Name = true, named
		}
		results = append(results, o)
	}
	return results, nil
}

// maxBatch is how many people one call may name.
const maxBatch = 60

// weight is how much one call counts for the limits: a list counts for everybody in it.
func (v *verb) weight(args json.RawMessage) int {
	var a struct{ People []json.RawMessage }
	if v.name != "name" || json.Unmarshal(args, &a) != nil {
		return 1
	}
	return min(max(len(a.People), 1), maxBatch)
}

func (m *Manager) nameOne(a *object) (any, error) {
	who, err := m.findPerson(a.text("person"))
	if err != nil {
		return nil, err
	}
	if who.Name.Locked {
		return nil, refuse("locked", "The person chose the name %s and locked it. It stays.", who.Name.Display)
	}
	n := who.Name
	if s := a.text("pronouns"); s != "" {
		if n.Pronouns, err = cleanPronouns(s); err != nil {
			return nil, refuse("bad_name", "Those %s.", err)
		}
		if who.Name.Pronouns == "she/her" && n.Pronouns != "she/her" && !m.keepsHalf(who.Window) {
			return nil, refuse("not_allowed", "At least half of the people here are women. Leave the pronouns of %s as they are.", n.Display)
		}
	}
	if err := m.rename(who.Window, n, a, byManager); err != nil {
		return nil, err
	}
	return m.st.People[who.Window].Name, nil
}

// keepsHalf says whether at least half of the people are women when this one is not. m.mu is held.
func (m *Manager) keepsHalf(window string) bool {
	women, all := 0, 0
	for _, s := range m.everybody() {
		all++
		if s.Name.Pronouns == "she/her" && s.Window != window {
			women++
		}
	}
	return 2*women >= all
}

// rename takes display_name and title from a, checks them and saves n. m.mu is held.
func (m *Manager) rename(window string, n Name, a *object, by string) error {
	var err error
	if s := a.text("display_name"); s != "" {
		if n.Display, err = cleanName(s, maxName); err != nil {
			return err
		}
	}
	if s := a.text("title"); s != "" {
		if n.Title, err = cleanName(s, maxTitle); err != nil {
			return err
		}
	}
	if n.Display == "" {
		return refuse("bad_name", "Give a display_name.")
	}
	if err := m.freeName(window, n.Display, by); err != nil {
		return err
	}
	p := m.st.People[window]
	if p == nil {
		p = &person{}
		m.st.People[window] = p
	}
	was := pastName{p.Name, p.By}
	if was.Display != "" && was.Name != n {
		p.Undo = append(p.Undo, was)
		if n := len(p.Undo) - maxNameUndo; n > 0 {
			p.Undo = slices.Delete(p.Undo, 0, n)
		}
	}
	m.giveName(window, p, n, by)
	if was.Name != n {
		m.last = change{window: window, at: m.now()}
		m.log(by, "name", window, fmt.Sprintf("%s, %s (%s), was %s", n.Display, n.Title, n.Pronouns, was.Display))
	}
	return nil
}

func (m *Manager) giveName(window string, p *person, n Name, by string) {
	if p.Name != n {
		m.renamed(window)
	}
	p.Name, p.By, p.Asked, p.Seen = n, by, true, m.now().UnixMilli()
	m.dirty = true
}

// freeName refuses a name that somebody else who is here has. m.mu is held.
func (m *Manager) freeName(window, name, by string) error {
	if plain(name) == plain(m.ownName()) {
		return refuse("taken", "%s is the manager's own name.", name)
	}
	for _, s := range m.everybody() {
		if s.Window == window {
			continue
		}
		if plain(s.Name.Display) == plain(name) {
			return refuse("taken", "Somebody in %s is called %s already.", quote(s.Room.Name), name)
		}
		if soundOf(firstOf(s.Name.Display)) == soundOf(firstOf(name)) && by == byManager {
			return refuse("taken", "%s is in %s already. Take a first name that sounds different, so that the person can call them.", s.Name.Display, quote(s.Room.Name))
		}
	}
	return nil
}

// undoName gives somebody the name back that they had before, with its lock. m.mu is held.
func (m *Manager) undoName(window, by string) (Name, error) {
	p := m.st.People[window]
	if p == nil || len(p.Undo) == 0 {
		who := "them"
		if p != nil {
			who = p.Display
		}
		return Name{}, refuse("nothing_to_undo", "There is no earlier name of %s.", who)
	}
	last := p.Undo[len(p.Undo)-1]
	if err := m.freeName(window, last.Display, byPerson); err != nil {
		return Name{}, err
	}
	p.Undo = p.Undo[:len(p.Undo)-1]
	was := p.Display
	m.giveName(window, p, last.Name, last.By)
	m.last = change{window: window, at: m.now()}
	m.log(by, "undo", window, fmt.Sprintf("%s, %s (%s), was %s", last.Display, last.Title, last.Pronouns, was))
	return last.Name, nil
}

func (m *Manager) mayRestyle() error {
	if !m.cfg.cfg.Rooms.ManagerMayRestyle {
		return refuse("not_allowed", "The person does not want the manager to change rooms.")
	}
	return nil
}

// lookResult is what the verbs for rooms answer.
type lookResult struct {
	Room  string   `json:"room"`
	Look  Look     `json:"look"`
	Rev   int      `json:"rev"`
	Notes []string `json:"notes,omitempty"`
	Key   string   `json:"key,omitempty"`
}

func (m *Manager) doNameRoom(a *object) (any, error) {
	if !a.has("name") && !a.has("motto") {
		return nil, refuse("bad_request", "name_room needs name or motto.")
	}
	return m.patchLook(a, "name", "motto")
}

func (m *Manager) doRestyle(a *object) (any, error) {
	return m.patchLook(a, "theme", "accent", "brightness", "warmth", "fog")
}

func (m *Manager) patchLook(a *object, keys ...string) (any, error) {
	if err := m.mayRestyle(); err != nil {
		return nil, err
	}
	r, err := m.findRoom(a.text("room"))
	if err != nil {
		return nil, err
	}
	return m.changeLook(r, a.pick(keys...), byManager)
}

// changeLook merges a partial look into that of a room, saves it and tells the game. m.mu is held.
func (m *Manager) changeLook(r *keepRoom, patch json.RawMessage, by string) (*lookResult, error) {
	look, notes, err := m.lookOf(r.Name).merge(patch)
	if err != nil {
		return nil, err
	}
	return m.setLook(r, look, notes, by), nil
}

func (m *Manager) lookOf(sessionName string) Look {
	if s := m.st.Rooms[sessionName]; s != nil {
		return s.Look
	}
	return Look{}
}

func (m *Manager) setLook(r *keepRoom, look Look, notes []string, by string) *lookResult {
	s := m.st.Rooms[r.Name]
	if s == nil {
		s = &roomState{ID: r.ID, By: "default"}
		m.st.Rooms[r.Name] = s
	}
	if !s.Look.equal(look) {
		s.Undo = append(s.Undo, pastLook{s.Look, s.By})
		if len(s.Undo) > maxUndo {
			// The last look that the person made themselves stays, however much the manager does after it.
			theirs := -1
			for i, u := range s.Undo {
				if u.By == byPerson {
					theirs = i
				}
			}
			s.Undo = slices.Delete(s.Undo, boolInt(theirs == 0), 1+boolInt(theirs == 0))
		}
		m.showLook(r, s, look, by)
		m.log(by, "look", r.Name, compact(look))
	}
	return &lookResult{Room: r.shown(), Look: s.Look, Rev: s.Rev, Notes: notes}
}

func (m *Manager) showLook(r *keepRoom, s *roomState, look Look, by string) {
	did := by
	if by == byVoice {
		by, did = byPerson, byManager
	}
	s.Look, s.By, s.Seen = look, by, m.now().UnixMilli()
	s.Rev++
	m.dirty, m.last = true, change{room: r.ID, at: m.now()}
	m.emit(LookChange{Type: "look", Session: r.ID, Look: look, By: did, Rev: s.Rev})
}

// undoLook takes back the last change of a room. m.mu is held.
func (m *Manager) undoLook(r *keepRoom, by string) (*lookResult, error) {
	s := m.st.Rooms[r.Name]
	if s == nil || len(s.Undo) == 0 {
		return nil, refuse("nothing_to_undo", "There is nothing to take back in %s.", quote(r.Name))
	}
	last := s.Undo[len(s.Undo)-1]
	s.Undo = s.Undo[:len(s.Undo)-1]
	m.showLook(r, s, last.Look, last.By)
	m.log(by, "undo", r.Name, compact(last.Look))
	return &lookResult{Room: r.shown(), Look: s.Look, Rev: s.Rev}, nil
}

func compact(v any) string {
	raw, _ := json.Marshal(v)
	return cut(string(raw), 2000)
}

func (m *Manager) doUndo(a *object) (any, error) {
	window := ""
	switch {
	case a.has("person"):
		who, err := m.findPerson(a.text("person"))
		if err != nil {
			return nil, err
		}
		window = who.Window
	case !a.has("room"):
		window = m.last.window
	}
	if window != "" {
		if m.cfg.cfg.Names.By != "manager" {
			return nil, refuse("not_allowed", "The person wants the built-in names. You cannot change them.")
		}
		if p := m.st.People[window]; p != nil && p.Locked {
			return nil, refuse("locked", "The person chose the name %s and locked it. They take it back themselves, by saying undo that.", p.Display)
		}
		n, err := m.undoName(window, byManager)
		if err != nil {
			return nil, err
		}
		return n, nil
	}
	if err := m.mayRestyle(); err != nil {
		return nil, err
	}
	if !a.has("room") {
		if r := m.lastRoom(); r != nil {
			return result(m.undoLook(r, byManager))
		}
	}
	r, err := m.findRoom(a.text("room"))
	if err != nil {
		return nil, err
	}
	return result(m.undoLook(r, byManager))
}

// lastRoom is the room that changed last, or nil when that was a name.
func (m *Manager) lastRoom() *keepRoom {
	for _, r := range m.rooms {
		if m.last.room != "" && r.ID == m.last.room {
			return r
		}
	}
	return nil
}

func (m *Manager) doFurnish(a *object) (any, error) {
	if err := m.mayRestyle(); err != nil {
		return nil, err
	}
	r, err := m.findRoom(a.text("room"))
	if err != nil {
		return nil, err
	}
	for _, e := range []struct {
		key    string
		values []string
	}{{"action", []string{"put", "move", "remove", "clear"}}, {"place", places}} {
		if s := a.text(e.key); s != "" && !slices.Contains(e.values, s) {
			return nil, refuse("bad_request", "%s must be one of %s.", e.key, strings.Join(e.values, ", "))
		}
	}
	return m.furnish(r, a, byManager)
}

// furnish changes the props of a room. m.mu is held.
func (m *Manager) furnish(r *keepRoom, a *object, by string) (*lookResult, error) {
	look := m.lookOf(r.Name)
	look.Props = slices.Clone(look.Props)
	action, key := a.text("action"), a.text("key")
	if action == "" {
		action = "put"
		if key != "" && !a.has("id") {
			action = "move"
		}
	}
	at := slices.IndexFunc(look.Props, func(p Prop) bool { return p.Key == key })
	switch action {
	case "clear":
		look.Props = nil
		return m.setLook(r, look, nil, by), nil
	case "remove":
		if id, ok := propOf(a.text("id")); ok && key == "" {
			for i, p := range look.Props {
				if p.ID == id {
					at = i
				}
			}
		}
		if at < 0 {
			return nil, m.noProp(look)
		}
		key = look.Props[at].Key
		look.Props = slices.Delete(look.Props, at, at+1)
		out := m.setLook(r, look, nil, by)
		out.Key = key
		return out, nil
	case "move":
		if at < 0 {
			return nil, m.noProp(look)
		}
	case "put":
		if len(look.Props) >= maxProps {
			return nil, refuse("too_many_props", "The room is full: %d props is the most.", maxProps)
		}
	}
	base := Prop{Scale: 1}
	if action == "move" {
		base = look.Props[at]
		look.Props = slices.Delete(look.Props, at, at+1)
	}
	p, notes, err := readProp(a.pick("id", "pos", "yaw", "scale"), base)
	if err != nil {
		return nil, err
	}
	if place := a.text("place"); !a.has("pos") && (place != "" || action == "put") {
		p, notes = look.put(p, place), nil
	}
	if action == "put" {
		p.Key = freeKey(func(k string) bool { return slices.ContainsFunc(look.Props, func(o Prop) bool { return o.Key == k }) })
		look.Props = append(look.Props, p)
	} else {
		look.Props = slices.Insert(look.Props, at, p)
	}
	out := m.setLook(r, look, notes, by)
	out.Key = p.Key
	return out, nil
}

func (m *Manager) noProp(l Look) error {
	if len(l.Props) == 0 {
		return refuse("no_such_prop", "Nobody put a prop there. What belongs to the theme stays.")
	}
	var have []string
	for _, p := range l.Props {
		have = append(have, p.Key+" "+p.ID)
	}
	return refuse("no_such_prop", "Which prop? There are %s.", cut(strings.Join(have, ", "), 600))
}

func (m *Manager) doCatalog(a *object) (any, error) {
	find := strings.ReplaceAll(strings.ToLower(strings.TrimSpace(a.text("find"))), " ", "_")
	type size struct {
		ID    string     `json:"id"`
		Size  [3]float64 `json:"width_height_depth"`
		Hangs bool       `json:"hangs,omitempty"`
	}
	out := struct {
		Themes []string `json:"themes"`
		Props  []size   `json:"props"`
	}{Themes: themeIDs(), Props: []size{}}
	for _, id := range slices.Sorted(maps.Keys(catalog)) {
		if b := catalog[id]; strings.Contains(id, find) {
			out.Props = append(out.Props, size{id, [3]float64{b[3], b[4], b[5]}, b.hangs()})
		}
	}
	return out, nil
}

func (m *Manager) doSpeak(a *object) (any, error) {
	return m.speak(a.text("text"), a.text("urgency"))
}

func (m *Manager) doShowWay(a *object) (any, error) {
	to, err := m.wayTo(a.text("to"))
	if err != nil {
		return nil, err
	}
	// A light that appears for no reason is worse than a line that nobody asked for, so it comes after one.
	if t, now := &m.talk, m.now(); !t.answering(now) && now.Sub(t.unaskedAt) > afterword {
		return nil, refuse("not_asked", "Nobody asked you to lead them. Say first why, with speak.")
	}
	m.emit(to.message)
	return map[string]string{"to": to.name}, nil
}

// way is where to lead the person.
type way struct {
	message GuideTo
	name    string
}

// wayTo finds a person or a room. m.mu is held.
func (m *Manager) wayTo(heard string) (way, error) {
	switch plain(heard) {
	case "you", "the manager", "manager", "your office", "the office", "the manager s office", "the managers office", plain(m.ownName()):
		return way{GuideTo{Type: "guide_to", Window: "manager"}, "my office"}, nil
	case "":
		if strings.TrimSpace(heard) == "" {
			return way{}, refuse("no_such_place", "Say where to: a room or a person.")
		}
	}
	who, r, err := m.seek(heard, false)
	switch {
	case err != nil:
		return way{}, err
	case who != nil:
		return m.wayToPerson(who), nil
	}
	return m.wayToRoom(r), nil
}

func (m *Manager) wayToPerson(who *someone) way {
	return way{GuideTo{Type: "guide_to", Session: who.Room.ID, Window: who.Window}, who.Name.Display}
}

func (m *Manager) wayToRoom(r *keepRoom) way {
	return way{GuideTo{Type: "guide_to", Session: r.ID}, m.callName(r)}
}
