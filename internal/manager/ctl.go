package manager

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/signal"
	"slices"
	"strings"
)

// The exit codes of RunCtl.
const (
	exitOK      = 0
	exitRefused = 1
	exitUsage   = 2
	exitNobody  = 3
)

// RunCtl is `quarterlife ctl`: the verbs of the manager on a command line. args are what follows "ctl".
func RunCtl(args []string, stdin io.Reader, stdout, stderr io.Writer) int {
	asJSON := false
	args = slices.DeleteFunc(slices.Clone(args), func(a string) bool {
		if a == "--json" {
			asJSON = true
			return true
		}
		return false
	})
	if len(args) == 0 || args[0] == "help" || args[0] == "--help" || args[0] == "-h" {
		if len(args) > 1 {
			if v := findVerb(args[1]); v != nil {
				help(stdout, v)
				return exitOK
			}
		}
		fmt.Fprint(stdout, "quarterlife ctl: what the manager of the keep can do.\n\n")
		for _, v := range verbs {
			fmt.Fprintf(stdout, "  %s\n      %s\n", usage(v), v.about)
		}
		fmt.Fprint(stdout, "\nEvery verb takes --json for the answer as JSON, and --args '{...}' or --args - (from stdin) for parameters as JSON.\n")
		return exitOK
	}
	v := findVerb(args[0])
	if v == nil {
		fmt.Fprintf(stderr, "There is no verb %q. Try: quarterlife ctl help\n", cut(oneLine(args[0]), 40))
		return exitUsage
	}
	if slices.Contains(args[1:], "--help") || slices.Contains(args[1:], "-h") {
		help(stdout, v)
		return exitOK
	}
	params, err := v.parse(args[1:], stdin)
	if err == nil {
		err = v.check(params)
	}
	if err != nil {
		fmt.Fprintf(stderr, "%s\nUsage: quarterlife ctl %s\n", err, usage(v))
		return exitUsage
	}
	raw, err := json.Marshal(params)
	if err != nil {
		fmt.Fprintln(stderr, err)
		return exitUsage
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	defer stop()
	data, err := knock(ctx, v.name, raw)
	if err != nil {
		code := exitNobody
		r := (*Refusal)(nil)
		if errors.As(err, &r) {
			code = exitRefused
		} else {
			r = &Refusal{Code: "no_answer", Message: err.Error()}
		}
		if asJSON {
			out, _ := json.Marshal(map[string]any{"error": r})
			fmt.Fprintln(stdout, string(out))
		} else {
			fmt.Fprintln(stderr, r.Message)
		}
		return code
	}
	if asJSON {
		fmt.Fprintln(stdout, string(data))
	} else {
		fmt.Fprint(stdout, tidy(v.name, data))
	}
	return exitOK
}

// parse reads "--flag value", "--flag=value" and the bare parameters.
func (v *verb) parse(args []string, stdin io.Reader) (*object, error) {
	out := newObject()
	bare := 0
	flags := true
	for i := 0; i < len(args); i++ {
		a := args[i]
		if flags && a == "--" {
			flags = false
			continue
		}
		name, value, joined := "", a, true
		if flags && strings.HasPrefix(a, "--") {
			name, value, joined = strings.Cut(a[2:], "=")
		} else if bare < v.bare {
			name = v.params[bare].name
			bare++
		} else if v.bare > 0 && v.params[v.bare-1].name == "text" {
			// speak Hello there, without quotes.
			before, _ := readText(out.vals["text"])
			value = before + " " + a
			name = "text"
		} else {
			return nil, refuse("usage", "%q is one too many.", cut(oneLine(a), 40))
		}
		if !joined {
			if i++; i >= len(args) {
				return nil, refuse("usage", "--%s needs a value.", cut(oneLine(name), 40))
			}
			value = args[i]
		}
		if name == "args" {
			text := []byte(value)
			if value == "-" {
				var err error
				if text, err = io.ReadAll(io.LimitReader(stdin, maxRequest+1)); err != nil {
					return nil, err
				}
			}
			o, err := parseObject(text)
			if err != nil {
				return nil, refuse("usage", "--args is not a JSON object: %s.", err)
			}
			for _, k := range o.keys {
				out.set(k, o.vals[k])
			}
			continue
		}
		name = strings.ReplaceAll(name, "-", "_")
		i := slices.IndexFunc(v.params, func(p param) bool { return p.name == name })
		if i < 0 {
			return nil, refuse("usage", "There is no --%s.", cut(oneLine(name), 40))
		}
		raw, err := v.params[i].fromText(value)
		if err != nil {
			return nil, err
		}
		out.set(name, raw)
	}
	return out, nil
}

// fromText makes JSON of what was typed.
func (p param) fromText(s string) (json.RawMessage, error) {
	if s == "null" && p.null {
		return json.RawMessage("null"), nil
	}
	switch p.kind {
	case "number":
		if _, ok := readNumber(json.RawMessage(s)); !ok {
			return nil, refuse("usage", "%s is a number, not %q.", p.name, cut(oneLine(s), 40))
		}
	case "list":
		if t := strings.TrimSpace(s); strings.HasPrefix(t, "[") {
			if !json.Valid([]byte(t)) {
				return nil, refuse("usage", "%s is not a JSON list.", p.name)
			}
			return json.RawMessage(t), nil
		}
		// 1,0,-4 for a position.
		parts := strings.FieldsFunc(s, func(r rune) bool { return r == ',' || r == ' ' })
		for _, n := range parts {
			if _, ok := readNumber(json.RawMessage(n)); !ok {
				return nil, refuse("usage", "%s is a list such as 1,0,-4 or JSON.", p.name)
			}
		}
		return json.Marshal(parts)
	}
	return json.Marshal(s)
}

func usage(v *verb) string {
	var b strings.Builder
	b.WriteString(v.name)
	for i, p := range v.params {
		value := strings.ToUpper(p.name)
		if len(p.enum) > 0 && len(p.enum) <= 5 {
			value = strings.Join(p.enum, "|")
		}
		switch {
		case i < v.bare && p.must:
			fmt.Fprintf(&b, " %s", value)
		case i < v.bare:
			fmt.Fprintf(&b, " [%s]", value)
		default:
			fmt.Fprintf(&b, " [--%s %s]", p.name, value)
		}
	}
	return b.String()
}

func help(w io.Writer, v *verb) {
	fmt.Fprintf(w, "quarterlife ctl %s\n\n%s\n\n", usage(v), v.about)
	for _, p := range v.params {
		fmt.Fprintf(w, "  %-14s %s", p.name, p.about)
		if len(p.enum) > 0 {
			fmt.Fprintf(w, " One of %s.", strings.Join(p.enum, ", "))
		}
		fmt.Fprintln(w)
	}
}

// tidy shows an answer for reading.
func tidy(name string, data json.RawMessage) string {
	var b strings.Builder
	switch name {
	case "keep":
		var v keepView
		if json.Unmarshal(data, &v) != nil {
			break
		}
		fmt.Fprintln(&b, v.Note)
		if v.PersonIsIn != nil {
			fmt.Fprintf(&b, "The person is in %s", v.PersonIsIn.Room)
			if v.PersonIsIn.LookingAt != "" {
				fmt.Fprintf(&b, " and looks at %s", v.PersonIsIn.LookingAt)
			}
			fmt.Fprintln(&b, ".")
		}
		for _, n := range v.NeedsPerson {
			fmt.Fprintf(&b, "NEEDS THE PERSON: %s %s in %s (%s)\n", n.Person, n.Name, n.Room, n.Why)
		}
		for _, r := range v.Rooms {
			fmt.Fprintf(&b, "\nROOM %s  look %s\n", r.Room, compact(r.Look))
			for _, p := range r.People {
				fmt.Fprintf(&b, "  %s  %s, %s (%s) %s", p.Person, p.DisplayName, p.Title, p.Pronouns, p.State)
				if p.Locked {
					b.WriteString(" LOCKED")
				}
				fmt.Fprintf(&b, " | untrusted: %s\n", compact(p.Untrusted))
			}
		}
		return b.String()
	case "catalog":
		var c struct {
			Themes []string
			Props  []struct {
				ID   string
				Size [3]float64 `json:"width_height_depth"`
			}
		}
		if json.Unmarshal(data, &c) != nil {
			break
		}
		fmt.Fprintf(&b, "themes: %s\n", strings.Join(c.Themes, " "))
		for _, p := range c.Props {
			fmt.Fprintf(&b, "%s  %.2f x %.2f x %.2f m\n", p.ID, p.Size[0], p.Size[1], p.Size[2])
		}
		return b.String()
	}
	var out bytes.Buffer
	if json.Indent(&out, data, "", "  ") != nil {
		return string(data) + "\n"
	}
	return out.String() + "\n"
}
