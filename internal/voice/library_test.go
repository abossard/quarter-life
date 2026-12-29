package voice

import (
	"path/filepath"
	"runtime"
	"testing"
)

// The program that go build makes needs the libraries where Go unpacked them. The libraries themselves look for each other
// next to themselves, as the program from tools/dist.sh does.
func TestWhereTheLibrariesAre(t *testing.T) {
	if !neural || runtime.GOOS == "windows" {
		t.Skip("this build has no libraries")
	}
	dir := Library()
	if found, _ := filepath.Glob(filepath.Join(dir, "libsherpa-onnx-c-api.*")); dir == "" || len(found) != 1 {
		t.Fatalf("they are in %q: %q", dir, found)
	}
	for _, name := range []string{
		filepath.Join(dir, "libonnxruntime.*"),
		filepath.Join(dir, "../../../sherpa-onnx-go-macos@*/lib/*/libonnxruntime.*"), // when Go fetched it
	} {
		found, _ := filepath.Glob(name)
		for _, lib := range found {
			if dirs := searched(lib); len(dirs) != 1 || dirs[0] != filepath.Dir(lib) || libraryOf(lib) != "" {
				t.Errorf("%s looks in %q", lib, dirs)
			}
		}
	}
	if got := searched("library.go"); got != nil {
		t.Errorf("a text looks in %q", got)
	}
}
