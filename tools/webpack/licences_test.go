package main

import (
	"strings"
	"testing"

	"quarterlife/internal/engine"
)

// Whoever passes the pack on, as our page does, has to pass these on with it.
func TestLicences(t *testing.T) {
	godot, err := engine.FindGodot(t.Context(), "")
	if err != nil {
		t.Skip("no Godot here: ", err)
	}
	b, err := licences(t.Context(), godot, "../..", t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	for _, want := range []string{"MIT License", "SIL OPEN FONT LICENSE", "Rocketbox", "CC BY 4.0", "Juan Linietsky", "FreeType", "Mbed TLS", "Michael Bostock", "game/station/fonts/Kalam-OFL.txt"} {
		if !strings.Contains(string(b), want) {
			t.Errorf("%q is missing", want)
		}
	}
}
