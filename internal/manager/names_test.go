package manager

import (
	"encoding/json"
	"fmt"
	"slices"
	"strings"
	"testing"
	"unicode/utf8"
)

func TestJobs(t *testing.T) {
	for _, c := range []struct {
		p    Person
		want string
	}{
		{Person{Real: "e2e-tests"}, "tests"}, {Person{Real: "testRunner_2"}, "tests"}, {Person{Real: "reviewer"}, "review"},
		{Person{Real: "security-audit"}, "security"}, {Person{Real: "release"}, "deploy"}, {Person{Real: "ci-fixer"}, "build"},
		{Person{Real: "claude", Harness: "claude", Task: "fixing a crash in the parser"}, "debug"},
		{Person{Real: "codex", SessionName: "docs"}, "docs"}, {Person{Real: "claude", SessionName: "website", Task: "react buttons"}, "frontend"},
		{Person{Real: "postgres-migration"}, "data"}, {Person{Real: "planner"}, "lead"}, {Person{Real: "bob"}, general}, {Person{}, general},
		{Person{Real: "latest"}, general}, {Person{Real: "contest"}, general}, {Person{Real: "claude"}, general},
	} {
		if got := jobOf(c.p); got != c.want {
			t.Errorf("%+v is %s, want %s", c.p, got, c.want)
		}
	}
}

func TestNamesAreFair(t *testing.T) {
	for run := range 30 {
		c := newCompany()
		count := map[string]int{}
		seen, firsts := map[string]bool{}, map[string]bool{}
		byJob := map[string]int{}
		const people = 80
		for i := range people {
			j := jobs[(i*7+run)%len(jobs)].id
			n := makeName(seedOf(fmt.Sprint(run, "-", i)), j, "", c)
			c.add(n, false)
			count[n.Pronouns]++
			if n.Pronouns == "she/her" {
				byJob[j]++
			}
			first, _, _ := strings.Cut(n.Display, " ")
			if seen[n.Display] || firsts[first] {
				t.Errorf("%s was given twice", n.Display)
			}
			seen[n.Display], firsts[first] = true, true
			if utf8.RuneCountInString(n.Display) > maxName || utf8.RuneCountInString(n.Title) > maxTitle {
				t.Errorf("%+v is too long", n)
			}
			if 2*count["she/her"] < i+1 {
				t.Errorf("after %d people there are %d women", i+1, count["she/her"])
			}
		}
		if count["she/her"] > people*7/10 || count["he/him"] < people/10 || count["they/them"] == 0 {
			t.Errorf("run %d dealt %v", run, count)
		}
		if len(byJob) < len(jobs)/2 {
			t.Errorf("women work in %d kinds of work only", len(byJob))
		}
	}
}

func TestNamesAreStable(t *testing.T) {
	b := newBench(t, builtinConfig)
	p := Person{Window: "w1", Session: "s1", SessionName: "api", Real: "reviewer", Harness: "codex"}
	first := b.NameOf(p)
	p.Real, p.Task = "deployer", "shipping"
	if again := b.NameOf(p); again != first {
		t.Errorf("%+v became %+v", first, again)
	}
	if o := b.NameOf(Person{Window: "w2", Session: "s1", Pronouns: "he/him"}); o.Pronouns != "he/him" {
		t.Errorf("the wish for pronouns was lost: %+v", o)
	}
	if m := b.NameOf(Person{Window: "manager"}); m.Display != "Ingrid Mainline" || m.Pronouns != "she/her" {
		t.Errorf("manager %+v", m)
	}
}

// Somebody who came without work gets a fitting title once, and keeps the name.
func TestTitleFollowsTheFirstWork(t *testing.T) {
	b := newBench(t, builtinConfig)
	was := b.NameOf(Person{Window: "w1", Real: "claude", Harness: "claude"})
	now := b.NameOf(Person{Window: "w1", Real: "claude", Harness: "claude", Task: "deploy to staging"})
	if now.Display != was.Display || now.Title == was.Title || !slices.Contains(byID["deploy"].titles, now.Title) {
		t.Errorf("%+v became %+v", was, now)
	}
	if again := b.NameOf(Person{Window: "w1", Real: "tests"}); again != now {
		t.Errorf("%+v changed again to %+v", now, again)
	}
	waitFor(t, "the bridge to hear", func() bool { b.game.mu.Lock(); defer b.game.mu.Unlock(); return slices.Contains(b.game.names, "w1") })
}

func TestTables(t *testing.T) {
	women, seen := len(firstNames["she/her"]), map[string]string{}
	if women < len(firstNames["he/him"]) || women < 100 {
		t.Errorf("%d names for women", women)
	}
	for p, list := range firstNames {
		for _, n := range list {
			if seen[n] != "" {
				t.Errorf("%s is under %s and %s", n, seen[n], p)
			}
			seen[n] = p
			if _, err := cleanName(n, maxName); err != nil {
				t.Errorf("%s: %v", n, err)
			}
		}
	}
	for _, j := range jobs {
		if len(j.surnames) < 8 || len(j.titles) < 8 {
			t.Errorf("%s has too few names", j.id)
		}
		for _, s := range append(slices.Clone(j.surnames), j.titles...) {
			if _, err := cleanName(s, maxTitle); err != nil {
				t.Errorf("%s: %v", s, err)
			}
			// Words that could turn a joke about software into one about a person.
			for _, bad := range []string{"blind", "dumb", "lame", "crazy", "insane", "master", "slave", "black", "white", "old ", "fat", "slim", "virgin", "sexy", "god", "holy", "native", "foreign", "alien", "girl", "boy", "lady", "gentle", "wife", "husband",
				"nonce", "token", "loot", "overseer", "second class", "impoten", "idempoten", "queer", "gay", "thug", "ghetto", "tribal", "exotic", "savage", "coon", "cripple", "retard", "spast", "colored", "oriental", "primitive",
				// Harmless about software, but not behind the name of somebody who is trans or non-binary, or who came from elsewhere.
				"maybe", "provisional", "openquestion", "falsepass", "passmore", "passing", "rename", "deadname", "landfill", "garbage", "trash",
				// Nobody chooses which first name and which pronouns these stand next to.
				"airplane", "aeroplane", "nonb", "non-b", "creditor", "debt", "money", "second attempt", "namer", "dead"} {
				if strings.Contains(strings.ReplaceAll(strings.ToLower(s), "flame", "")+" ", bad) {
					t.Errorf("%s: %q holds %q", j.id, s, bad)
				}
			}
		}
	}
}

func TestNameSet(t *testing.T) {
	b := newBench(t, `{"manager":{"mode":"builtin","name":"Ingrid Mainline"}}`)
	set := func(body string) error {
		_, ok, err := b.Handle(t.Context(), "name_set", []byte(body))
		if !ok {
			t.Fatal("name_set is not taken")
		}
		return err
	}
	if err := set(`{"window":"22222222-aaaa","display_name":"Ada Lockfile","title":"Mother of Builds","pronouns":"They","locked":true}`); err != nil {
		t.Fatal(err)
	}
	if n := b.name("22222222-aaaa"); n.Name != (Name{"Ada Lockfile", "Mother of Builds", "they/them", true}) || n.By != byPerson {
		t.Errorf("%+v", n)
	}
	_, err := b.verb("name", `{"person":"22222222","display_name":"Zofia Makefile"}`)
	wantCode(t, err, "locked")
	wantCode(t, set(`{"window":"11111111-aaaa","display_name":"ada lockfile"}`), "taken")
	wantCode(t, set(`{"window":"11111111-aaaa","display_name":"Ingrid Mainline"}`), "taken")
	wantCode(t, set(`{"window":"11111111-aaaa","display_name":"<b>x</b>"}`), "bad_name")
	wantCode(t, set(`{"window":"nope","display_name":"Ada"}`), "no_such_person")
	if err := set(`{"window":"manager","display_name":"Wanjiru Uptime"}`); err != nil || b.Status().Name != "Wanjiru Uptime" {
		t.Errorf("%v %s", err, b.Status().Name)
	}
	if err := set(`{"window":"22222222-aaaa","display_name":"Ada Lockfile","locked":false}`); err != nil {
		t.Fatal(err)
	}
	b.must("name", `{"person":"22222222","display_name":"Zofia Makefile"}`)
}

// Every part of the world has names for women and for men, as many for women, and nowhere are most of them they/them.
func TestNamesComeFromEverywhere(t *testing.T) {
	seen := map[string]string{}
	for _, p := range peoples {
		she, he, they := strings.Fields(p.she), strings.Fields(p.he), strings.Fields(p.they)
		if len(she) < 2 || len(he) < 2 || len(she) < len(he) || 2*len(they) > len(she)+len(he)+len(they) {
			t.Errorf("%s has %d for women, %d for men, %d for anybody", p.region, len(she), len(he), len(they))
		}
		for _, n := range slices.Concat(she, he, they) {
			if seen[n] != "" {
				t.Errorf("%s is from %s and from %s", n, seen[n], p.region)
			}
			seen[n] = p.region
		}
	}
	if len(peoples) < 20 || len(seen) < 300 {
		t.Errorf("%d names from %d regions", len(seen), len(peoples))
	}
	for name := range heardAs {
		if seen[name] == "" {
			t.Errorf("%s is heard and does not exist", name)
		}
	}
	for name := range saidAs {
		if seen[name] == "" {
			t.Errorf("%s is said and does not exist", name)
		}
	}
	// What the names are for: with many people from the tables, many regions are there.
	c, regions := newCompany(), map[string]bool{}
	for i := range 40 {
		n := makeName(seedOf(fmt.Sprint("r", i)), general, "", c)
		c.add(n, false)
		regions[seen[firstOf(n.Display)]] = true
	}
	if len(regions) < 12 {
		t.Errorf("40 people come from %d regions", len(regions))
	}
}

// Nobody shares a first name with somebody who is here, however many came and went before.
func TestNamesAfterManyCameAndWent(t *testing.T) {
	b := newBench(t, builtinConfig)
	var desks []string
	women := 0
	for step := range 900 {
		id := fmt.Sprintf("%08x-%d", seedOf(fmt.Sprint(step))&0xffffffff, step)
		if desks = append(desks, id); len(desks) > 20 {
			b.do(func() { delete(b.present, desks[0]) }) // As takeWorld does after a while.
			desks = desks[1:]
		}
		var windows []any
		for _, d := range desks {
			windows = append(windows, map[string]any{"id": d, "agent": map[string]any{"name": "claude", "state": "working"}})
		}
		raw, _ := json.Marshal(map[string]any{"type": "world", "sessions": []any{map[string]any{"id": "s1", "name": "api", "windows": windows}}})
		b.Observe(raw)
		b.do(func() {
			firsts := map[string]bool{}
			for _, s := range b.everybody() {
				f := soundOf(firstOf(s.Name.Display))
				if firsts[f] {
					t.Fatalf("after %d arrivals there are two that sound like %s", step+1, s.Name.Display)
				}
				firsts[f] = true
				women += boolInt(s.Window == id && s.Name.Pronouns == "she/her")
			}
		})
	}
	if women < 450 || women > 650 {
		t.Errorf("%d of 900 are women", women)
	}
}

// Signs that carry a vowel are part of a name, in every script.
func TestNamesInOtherScripts(t *testing.T) {
	for _, p := range [][2]string{{"मीना", "मोना"}, {"গীতা", "গতি"}, {"கமலா", "கிமலி"}, {"กานดา", "กินดี"}, {"ရီ", "ရာ"}, {"רותי", "רינה"}, {"ليلى", "ليال"}} {
		if match(p[0], p[1]) >= 2 || match(p[0], p[0]) != 3 {
			t.Errorf("%s and %s are the same: %q %q", p[0], p[1], plain(p[0]), plain(p[1]))
		}
		b := newBench(t, builtinConfig)
		b.in("s1", "22222222-aaaa")
		b.must("name", `{"person":"11111111","display_name":"`+p[0]+`"}`)
		b.say("call her " + p[1])
		if got := b.name("22222222-aaaa").Display; got != p[1] {
			t.Errorf("call her %s gave %s", p[1], got)
		}
		b.say("take me to " + p[1])
		if g := last[GuideTo](t, b.game); g.Window != "22222222-aaaa" {
			t.Errorf("the way to %s leads to %+v", p[1], g)
		}
	}
	// Accents may be written in two ways and are the same. Speech recognition often leaves them away.
	for _, p := range [][2]string{{"E\u0301va Kovacs", "Éva Kovacs"}, {"Zoë", "zoe"}, {"Łukasz", "lukasz"}, {"Şule", "sule"}, {"Đức", "duc"}, {"Nguyễn", "nguyen"}, {"Eun-ji", "eun ji"}} {
		if match(p[0], p[1]) < 2 {
			t.Errorf("%s and %s are two", p[0], p[1])
		}
	}
	for _, n := range []string{"伟", "Gal·la Makefile", "Nguyễn Thị Minh Khai", "Kahaʻi Makefile", "Ọlá Makefile", "Ng", "Anne-Marie d’Arc", "می‌نا"} {
		if got, err := cleanName(n, maxName); err != nil || got != n {
			t.Errorf("%s became %q: %v", n, got, err)
		}
	}
}

// A first name of two parts is one name: Min-seo may come while Min-jun is here.
func TestFirstNamesOfTwoParts(t *testing.T) {
	for _, n := range [][2]string{{"Min-jun Greenlight", "Min-seo Makefile"}, {"Jean-Luc Greenlight", "Jean-Marie Makefile"}, {"Seo-yeon Greenlight", "Seo Makefile"}} {
		b := newBench(t, builtinConfig)
		b.must("name", fmt.Sprintf(`{"person":"11111111","display_name":%q}`, n[0]))
		b.must("name", fmt.Sprintf(`{"person":"22222222","display_name":%q}`, n[1]))
		if a, c := b.name("11111111-aaaa").Display, b.name("22222222-aaaa").Display; a != n[0] || c != n[1] {
			t.Errorf("%v became %s and %s", n, a, c)
		}
		if _, err := b.verb("name", fmt.Sprintf(`{"person":"44444444","display_name":%q}`, firstOf(n[0])+" Other")); err == nil {
			t.Errorf("there are two called %s", firstOf(n[0]))
		}
	}
}

// What speech recognition makes of a name still finds the person, and a voice reads the name nearly right.
func TestNamesByEar(t *testing.T) {
	for name, heard := range map[string]string{"Kofi": "coffee", "Nao": "now", "Mei": "may", "Noa": "noah", "Linh": "lin", "Wen": "when", "Jo": "joe", "Zhen": "jen", "Siobhan": "shivon", "Aisha": "ayesha", "Hana": "hannah", "Viktor": "victor",
		"Taylor": "tailor", "Zofia": "sofia", "Ren": "wren", "Yusuf": "yousef", "Niamh": "neve", "Eun-ji": "eunji", "Rafael": "raphael"} {
		b := newBench(t, builtinConfig)
		b.in("s2", "")
		b.must("name", fmt.Sprintf(`{"person":"22222222","display_name":"%s Lockfile"}`, name))
		b.say("take me to " + heard)
		if g := all[GuideTo](b.game); len(g) != 1 || g[0].Window != "22222222-aaaa" {
			t.Errorf("%s, heard as %s: %+v", name, heard, g)
		}
	}
	b := newBench(t, builtinConfig)
	b.in("s1", "22222222-aaaa")
	b.say("call her Yetunde Lockfile")
	s := last[Says](t, b.game)
	if !strings.Contains(s.Text, "Yetunde Lockfile") || strings.Contains(s.Spoken, "Yetunde") || !strings.Contains(s.Spoken, saidAs["Yetunde"]) {
		t.Errorf("%+v", s)
	}
	if got := Voiced("Eun-ji and Kwame's plan: Wendy, Wen."); got != "Unjee and Kwahmeh's plan: Wendy, Wun." {
		t.Errorf("voiced %q", got)
	}
}

// A form of the game may send only what the person changed.
func TestNameSetInParts(t *testing.T) {
	b := newBench(t, builtinConfig)
	set := func(body string) error {
		_, _, err := b.Handle(t.Context(), "name_set", []byte(body))
		return err
	}
	if err := set(`{"window":"22222222-aaaa","display_name":"Ada Lockfile","pronouns":"xe/xem","locked":true}`); err != nil {
		t.Fatal(err)
	}
	if err := set(`{"window":"22222222-aaaa","title":"Head of Compiling"}`); err != nil {
		t.Fatal(err)
	}
	if n := b.name("22222222-aaaa").Name; n != (Name{"Ada Lockfile", "Head of Compiling", "xe/xem", true}) {
		t.Errorf("a new title gave %+v", n)
	}
	was := b.name("11111111-aaaa").Name
	if err := set(`{"window":"11111111-aaaa","locked":true}`); err != nil {
		t.Fatal(err)
	}
	was.Locked = true
	if n := b.name("11111111-aaaa").Name; n != was {
		t.Errorf("a lock gave %+v, want %+v", n, was)
	}
	wantCode(t, set(`{"window":"33333333-aaaa","title":"Shell"}`), "no_such_person")
	wantCode(t, set(`{"window":"22222222-aaaa","locked":"no"}`), "bad_request")
	_, _, err := b.Handle(t.Context(), "look_set", []byte(`{"session":"s1"}`))
	wantCode(t, err, "bad_request")
}
