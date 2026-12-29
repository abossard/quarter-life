package manager

import (
	"encoding/json"
	"testing"
)

func TestSettingsPageSeesAndChangesEverything(t *testing.T) {
	b := newBench(t, "{}")
	set := func(body string) Status {
		t.Helper()
		data, _, err := b.Handle(t.Context(), "manager_set", json.RawMessage(`{"manager":`+body+`}`))
		if err != nil {
			t.Fatal(err)
		}
		return data.(Status)
	}
	if s := b.Status().Settings; !s.MayRestyle || s.SpeaksUp != "important" || s.Language != "en" {
		t.Fatalf("the usual settings are %+v", s)
	}
	s := set(`{"may_restyle":false,"speaks_up":"never","personality":"stern"}`).Settings
	if s.MayRestyle || s.SpeaksUp != "never" || s.Personality != "stern" {
		t.Fatalf("after the change: %+v", s)
	}
	if s = set(`{"may_restyle":true}`).Settings; !s.MayRestyle || s.Personality != "stern" {
		t.Fatalf("one key alone: %+v", s)
	}
	if _, _, err := b.Handle(t.Context(), "manager_set", json.RawMessage(`{"manager":{"may_restyle":"yes"}}`)); err == nil {
		t.Fatal("may_restyle took a text")
	}
}
