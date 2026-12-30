package main

import (
	"compress/gzip"
	"io"
	"os"
	"path/filepath"
	"testing"
)

func TestPackPrograms(t *testing.T) {
	dir := t.TempDir()
	if err := os.Mkdir(filepath.Join(dir, "p"), 0o755); err != nil {
		t.Fatal(err)
	}
	list := filepath.Join(dir, "list.json")
	for text, good := range map[string]bool{
		`{"context":{},"lines":["a","b"],"texts":[[0],[1,0]],"programs":[[0,1]]}`: true,
		`{"context":{},"lines":[],"texts":[],"programs":[]}`:                      false,
		`{"context":`: false,
		``:            false,
	} {
		if err := os.WriteFile(list, []byte(text), 0o644); err != nil {
			t.Fatal(err)
		}
		p, err := packPrograms(list, dir)
		if (err == nil) != good {
			t.Errorf("%q: %v", text, err)
		}
		if err != nil {
			continue
		}
		f, err := os.Open(filepath.Join(dir, p.Path))
		if err != nil {
			t.Fatal(err)
		}
		defer f.Close()
		z, err := gzip.NewReader(f)
		if err != nil {
			t.Fatal(err)
		}
		if b, err := io.ReadAll(z); err != nil || string(b) != text {
			t.Errorf("packed as %q, %v", b, err)
		}
		if st, err := f.Stat(); err != nil || st.Size() != int64(p.Bytes) {
			t.Errorf("%d bytes are named, %v", p.Bytes, err)
		}
	}
}
