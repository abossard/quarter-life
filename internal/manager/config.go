package manager

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"maps"
	"math"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"time"
	"unicode/utf8"
)

// The modes of the manager.
const (
	ModeAsk     = "ask"
	ModeAgent   = "agent"
	ModeBuiltin = "builtin"
	ModeOff     = "off"
)

// Config is config.json. docs/MANAGER.md says what each key does.
type Config struct {
	Manager ManagerConfig `json:"manager"`
	Names   NamesConfig   `json:"names"`
	People  PeopleConfig  `json:"people"`
	Rooms   RoomsConfig   `json:"rooms"`
}

// ManagerConfig says who the manager is.
type ManagerConfig struct {
	Mode         string   `json:"mode"`
	Harness      string   `json:"harness"`
	Command      []string `json:"command"`
	Model        string   `json:"model"`
	Effort       string   `json:"effort"`
	Name         string   `json:"name"`
	Pronouns     string   `json:"pronouns"`
	Avatar       string   `json:"avatar"`
	Voice        int      `json:"voice"`
	Personality  string   `json:"personality"`
	Language     string   `json:"language"`
	SpeaksUp     string   `json:"speaks_up"`
	Instructions string   `json:"instructions"`

	// unclear says why nobody can be hired: what the person wrote about the agent makes no sense. Another agent than the
	// one that they asked for is never hired instead.
	unclear string
}

// NamesConfig says who names people, and how.
type NamesConfig struct {
	By                  string `json:"by"`
	Style               string `json:"style"`
	KeepRealNameVisible bool   `json:"keep_real_name_visible"`
}

// PeopleConfig is for the game.
type PeopleConfig struct {
	Aging             bool `json:"aging"`
	SleepAfterSeconds int  `json:"sleep_after_seconds"`
}

// RoomsConfig says what the manager may do to rooms.
type RoomsConfig struct {
	ManagerMayRestyle bool `json:"manager_may_restyle"`
}

func defaultConfig() Config {
	return Config{
		Manager: ManagerConfig{
			Mode: ModeAsk, Pronouns: "she/her", Avatar: "business_female_01", Voice: -1,
			Personality: "dry, warm, quietly amused; runs the place like a good stage manager",
			Language:    "en", SpeaksUp: "important",
		},
		Names:  NamesConfig{By: "manager", KeepRealNameVisible: true},
		People: PeopleConfig{Aging: true, SleepAfterSeconds: 180},
		Rooms:  RoomsConfig{ManagerMayRestyle: true},
	}
}

var (
	idWord       = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9_.:/@\[\]-]{0,79}$`)
	pronounsForm = regexp.MustCompile(`^[a-z]{1,8}/[a-z]{1,8}(/[a-z]{1,8})?$`)
	languageForm = regexp.MustCompile(`^[A-Za-z]{2,3}([-_][A-Za-z0-9]{2,8})*$`)
)

// setter puts one value into a Config, or says what the value must be.
type setter func(c *Config, raw json.RawMessage) error

// settings are the known keys, by section.
var settings = map[string]map[string]setter{
	"manager": {
		"mode":         oneOf(func(c *Config) *string { return &c.Manager.Mode }, ModeAsk, ModeAgent, ModeBuiltin, ModeOff),
		"harness":      setHarness,
		"command":      command,
		"model":        word(func(c *Config) *string { return &c.Manager.Model }, true),
		"effort":       word(func(c *Config) *string { return &c.Manager.Effort }, true),
		"name":         words(func(c *Config) *string { return &c.Manager.Name }, maxName),
		"pronouns":     pronouns,
		"avatar":       word(func(c *Config) *string { return &c.Manager.Avatar }, true),
		"voice":        whole(func(c *Config) *int { return &c.Manager.Voice }, -1, 1<<20),
		"personality":  words(func(c *Config) *string { return &c.Manager.Personality }, 1000),
		"language":     language,
		"speaks_up":    oneOf(func(c *Config) *string { return &c.Manager.SpeaksUp }, "never", "important", "chatty"),
		"instructions": prose(func(c *Config) *string { return &c.Manager.Instructions }, 8000),
	},
	"names": {
		"by":                     oneOf(func(c *Config) *string { return &c.Names.By }, "manager", "builtin"),
		"style":                  words(func(c *Config) *string { return &c.Names.Style }, 500),
		"keep_real_name_visible": yesNo(func(c *Config) *bool { return &c.Names.KeepRealNameVisible }),
	},
	"people": {
		"aging":               yesNo(func(c *Config) *bool { return &c.People.Aging }),
		"sleep_after_seconds": whole(func(c *Config) *int { return &c.People.SleepAfterSeconds }, 5, 7*24*3600),
	},
	"rooms": {
		"manager_may_restyle": yesNo(func(c *Config) *bool { return &c.Rooms.ManagerMayRestyle }),
	},
}

func readText(raw json.RawMessage) (string, error) {
	var s string
	if raw[0] != '"' || json.Unmarshal(raw, &s) != nil {
		return "", errors.New("must be a text in quotes")
	}
	return s, nil
}

func oneOf(at func(*Config) *string, values ...string) setter {
	return func(c *Config, raw json.RawMessage) error {
		s, err := readText(raw)
		if s = strings.ToLower(strings.TrimSpace(s)); err != nil || !slices.Contains(values, s) {
			return fmt.Errorf("must be one of %s", strings.Join(values, ", "))
		}
		*at(c) = s
		return nil
	}
}

func word(at func(*Config) *string, empty bool) setter {
	return func(c *Config, raw json.RawMessage) error {
		s, err := readText(raw)
		if err != nil {
			return err
		}
		if s = strings.TrimSpace(s); (s != "" || !empty) && !idWord.MatchString(s) {
			return errors.New("must be one word")
		}
		*at(c) = s
		return nil
	}
}

func words(at func(*Config) *string, limit int) setter {
	return func(c *Config, raw json.RawMessage) error {
		s, err := readText(raw)
		if err != nil {
			return err
		}
		if s = oneLine(s); utf8.RuneCountInString(s) > limit {
			return fmt.Errorf("must be at most %d characters", limit)
		}
		*at(c) = s
		return nil
	}
}

func prose(at func(*Config) *string, limit int) setter {
	return func(c *Config, raw json.RawMessage) error {
		s, err := readText(raw)
		if err != nil {
			return err
		}
		if utf8.RuneCountInString(s) > limit {
			return fmt.Errorf("must be at most %d characters", limit)
		}
		*at(c) = strings.TrimSpace(s)
		return nil
	}
}

func whole(at func(*Config) *int, low, high int) setter {
	return func(c *Config, raw json.RawMessage) error {
		var f float64
		if json.Unmarshal(raw, &f) != nil || f != math.Trunc(f) || f < float64(low) || f > float64(high) {
			return fmt.Errorf("must be a whole number from %d to %d", low, high)
		}
		*at(c) = int(f)
		return nil
	}
}

func yesNo(at func(*Config) *bool) setter {
	return func(c *Config, raw json.RawMessage) error {
		if s := string(raw); s != "true" && s != "false" {
			return errors.New("must be true or false")
		}
		*at(c) = raw[0] == 't'
		return nil
	}
}

func pronouns(c *Config, raw json.RawMessage) error {
	s, err := readText(raw)
	if err != nil {
		return err
	}
	p, err := cleanPronouns(s)
	if err != nil {
		return err
	}
	c.Manager.Pronouns = p
	return nil
}

func language(c *Config, raw json.RawMessage) error {
	s, err := readText(raw)
	if err != nil || !languageForm.MatchString(s) {
		return errors.New(`must be a language code such as "en" or "pt-BR"`)
	}
	c.Manager.Language = s
	return nil
}

func command(c *Config, raw json.RawMessage) error {
	var argv []string
	if json.Unmarshal(raw, &argv) != nil || len(argv) > 64 {
		return errors.New(`must be a list of texts such as ["my-agent", "--flag"]`)
	}
	for i, a := range argv {
		if i == 0 && strings.TrimSpace(a) == "" || strings.ContainsRune(a, 0) {
			return errors.New("must start with a program")
		}
	}
	if err := tooFree(argv); err != nil {
		return err
	}
	c.Manager.Command = argv
	return nil
}

func cleanPronouns(s string) (string, error) {
	s = strings.Trim(strings.ToLower(strings.TrimSpace(s)), "().")
	s = strings.ReplaceAll(strings.Join(strings.Fields(strings.ReplaceAll(s, "/", " ")), "/"), "|", "/")
	switch s {
	case "she", "her", "she/her/hers", "female", "woman":
		s = "she/her"
	case "he", "him", "he/him/his", "male", "man":
		s = "he/him"
	case "they", "them", "they/them/theirs":
		s = "they/them"
	}
	if s == "any/pronouns" || s == "any" {
		return "any", nil
	}
	if !pronounsForm.MatchString(s) {
		return "", errors.New("must be pronouns such as she/her, he/him or they/them")
	}
	return s, nil
}

// readConfig reads config.json. A broken file gives err. A value that makes no sense gives a problem, and the default stands.
func readConfig(data []byte) (cfg Config, root *object, problems []string, err error) {
	cfg = defaultConfig()
	if len(bytes.TrimSpace(data)) == 0 {
		return cfg, newObject(), nil, nil
	}
	root, err = parseObject(data)
	if err != nil {
		return cfg, nil, nil, err
	}
	for _, section := range []string{"manager", "names", "people", "rooms"} {
		raw, ok := root.vals[section]
		if !ok {
			continue
		}
		start := root.at[section]
		o, err := parseObject(raw)
		if err != nil {
			problems = append(problems, fmt.Sprintf("line %d: %s must be an object. The default is used instead", lineOf(data, start), section))
			continue
		}
		for _, key := range o.keys {
			set, ok := settings[section][key]
			if !ok {
				continue
			}
			if err := set(&cfg, o.vals[key]); err != nil {
				where, instead := fmt.Sprintf("line %d: %s.%s %s", lineOf(data, start+o.at[key]), section, key, err), "The default is used instead"
				if section == "manager" && (key == "harness" || key == "command") {
					cfg.Manager.unclear, instead = fmt.Sprintf("Nobody is hired, because %s.%s %s", section, key, err), "Nobody is hired until it is right"
				}
				problems = append(problems, where+". "+instead)
			}
		}
	}
	if c := &cfg.Manager; c.unclear == "" && c.Harness == "" && len(c.Command) == 0 {
		c.unclear = "Nobody is hired, because nobody said which agent. Choose one in the settings, or give harness or command in config.json"
	}
	return cfg, root, problems, nil
}

// patchConfig merges a partial section into the text of a config file. A null takes the key back to its default.
func patchConfig(data []byte, section string, partial json.RawMessage) ([]byte, Config, error) {
	_, root, _, err := readConfig(data)
	if err != nil {
		return nil, Config{}, err
	}
	patch, err := parseObject(partial)
	if err != nil {
		return nil, Config{}, refuse("bad_request", "This is not a set of settings.")
	}
	inner := newObject()
	if raw, ok := root.vals[section]; ok {
		if inner, err = parseObject(raw); err != nil {
			return nil, Config{}, fmt.Errorf("%s is not an object", section)
		}
	}
	for _, key := range patch.keys {
		set, ok := settings[section][key]
		if !ok {
			known := slices.Sorted(maps.Keys(settings[section]))
			return nil, Config{}, refuse("bad_request", "There is no setting %q here. There are %s.", key, strings.Join(known, ", "))
		}
		raw := patch.vals[key]
		if string(raw) == "null" {
			inner.remove(key)
			continue
		}
		scratch := defaultConfig()
		if err := set(&scratch, raw); err != nil {
			return nil, Config{}, refuse("bad_request", "%s %s.", key, err)
		}
		inner.set(key, raw)
	}
	if section == "manager" && patch.has("harness") && !patch.has("command") && outdated(inner) {
		inner.remove("command")
	}
	raw, err := json.Marshal(inner)
	if err != nil {
		return nil, Config{}, err
	}
	root.set(section, raw)
	raw, err = json.Marshal(root)
	if err != nil {
		return nil, Config{}, err
	}
	var b bytes.Buffer
	if err := json.Indent(&b, raw, "", "  "); err != nil {
		return nil, Config{}, err
	}
	b.WriteByte('\n')
	cfg, _, _, err := readConfig(b.Bytes())
	if c := cfg.Manager; err == nil && section == "manager" && patch.has("mode") && c.Mode == ModeAgent && c.unclear != "" {
		return nil, Config{}, refuse("bad_config", "%s.", c.unclear)
	}
	return b.Bytes(), cfg, err
}

// outdated says that the command in the settings starts another program than the harness that the person chose just now.
func outdated(settings *object) bool {
	var c Config
	if !settings.has("harness") || !settings.has("command") || setHarness(&c, settings.vals["harness"]) != nil || c.Manager.Harness == "" {
		return false
	}
	return command(&c, settings.vals["command"]) != nil || c.Manager.runs() != c.Manager.Harness
}

func (o *object) remove(key string) {
	delete(o.vals, key)
	o.keys = slices.DeleteFunc(o.keys, func(k string) bool { return k == key })
}

// configFile is config.json on disk. The person may edit it at any time, so it is read again when it changed.
type configFile struct {
	path     string
	cfg      Config
	broken   error
	problems []string
	modified time.Time
	size     int64
	gone     time.Time // since when the file is missing
}

// settle is how long a file must rest before it is read again: an editor may write it in more than one step.
const settle = 400 * time.Millisecond

// load reads the file when it changed since the last time, and reports whether it did.
func (f *configFile) load() (changed bool) {
	var modified time.Time
	size := int64(-1)
	first := f.modified.IsZero() && f.size == 0
	info, err := os.Stat(f.path)
	switch {
	case err == nil:
		modified, size, f.gone = info.ModTime(), info.Size(), time.Time{}
	case first:
	case !errors.Is(err, fs.ErrNotExist):
		return false // It is there and cannot be read right now. What was read last stands.
	case f.gone.IsZero():
		f.gone = time.Now()
		return false // Some editors delete a file and write it again.
	case time.Since(f.gone) < settle:
		return false
	}
	if modified.Equal(f.modified) && size == f.size {
		return false
	}
	if age := time.Since(modified); !first && age >= 0 && age < settle {
		return false
	}
	f.modified, f.size = modified, size
	data, err := readFile(f.path)
	if err != nil {
		f.fail(err, first)
		return true
	}
	cfg, _, problems, err := readConfig(data)
	if err != nil {
		f.fail(err, first)
		return true
	}
	f.cfg, f.problems, f.broken = cfg, problems, nil
	return true
}

// fail keeps what is known. With nothing known the built-in manager works, because nobody can say that an agent was chosen.
func (f *configFile) fail(err error, first bool) {
	f.broken, f.problems = err, nil
	if first {
		f.cfg = defaultConfig()
		f.cfg.Manager.Mode = ModeBuiltin
	}
}

func (f *configFile) complaint() string {
	name := filepath.Base(f.path)
	if f.broken != nil {
		return fmt.Sprintf("%s is broken and was left as it is. %s", name, f.broken)
	}
	if len(f.problems) > 0 {
		return fmt.Sprintf("%s: %s.", name, strings.Join(f.problems, ". "))
	}
	return ""
}

// patch changes one section on disk.
func (f *configFile) patch(section string, partial json.RawMessage) error {
	data, err := readFile(f.path)
	if err != nil {
		return err
	}
	out, cfg, err := patchConfig(data, section, partial)
	if r := (*Refusal)(nil); errors.As(err, &r) {
		return err
	}
	if err != nil {
		return refuse("config_broken", "Nothing was changed, because %s is broken. %s", f.path, err)
	}
	if err := writeFile(f.path, out); err != nil {
		return err
	}
	f.cfg, f.broken = cfg, nil
	if info, err := os.Stat(f.path); err == nil {
		f.modified, f.size = info.ModTime(), info.Size()
	}
	return nil
}
