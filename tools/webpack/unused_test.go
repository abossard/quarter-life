package main

import (
	"bytes"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// Everybody who opens the page loads all that lies in the folder of the game, so nothing lies there that nobody can see.
// The catalog names the props that the manager may put into a room, also those that the game itself never uses.
func TestNothingUnused(t *testing.T) {
	game := filepath.Join("..", "..", "game")
	var text bytes.Buffer
	catalog, err := os.ReadFile(filepath.Join(game, "assets", "props", "catalog.json"))
	if err != nil {
		t.Fatal(err)
	}
	text.Write(catalog)
	err = filepath.WalkDir(game, func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() && (d.Name() == ".godot" || d.Name() == "tests" || d.Name() == "assets") {
			return fs.SkipDir
		}
		switch filepath.Ext(p) {
		case ".gd", ".json", ".tscn", ".tres":
			b, err := os.ReadFile(p)
			if err != nil {
				return err
			}
			text.Write(b)
		}
		return nil
	})
	if err != nil {
		t.Fatal(err)
	}
	for _, of := range []string{"props/*", "materials/*", "hdri/*.hdr"} {
		all, err := filepath.Glob(filepath.Join(game, "assets", of))
		if err != nil || len(all) == 0 {
			t.Fatalf("no %s (%v)", of, err)
		}
		for _, p := range all {
			if name := strings.TrimSuffix(filepath.Base(p), ".hdr"); !bytes.Contains(text.Bytes(), []byte(name)) {
				t.Errorf("nobody uses %s", p)
			}
		}
	}
}
