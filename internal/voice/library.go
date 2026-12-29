package voice

import (
	"debug/elf"
	"debug/macho"
	"os"
	"path/filepath"
	"strings"
)

// Neural says that this build has voices and speech recognition of its own.
const Neural = neural

// Library is the folder in which this program finds the libraries of the voices. It is "" when they lie next to the
// program, when this build has none, and when the program does not say.
func Library() string {
	if !neural {
		return ""
	}
	exe, err := os.Executable()
	if err == nil {
		exe, err = filepath.EvalSymlinks(exe)
	}
	if err != nil {
		return ""
	}
	return libraryOf(exe)
}

func libraryOf(exe string) string {
	first := ""
	for _, dir := range searched(exe) {
		if found, _ := filepath.Glob(filepath.Join(dir, "libsherpa-onnx-c-api.*")); len(found) == 0 {
			continue
		}
		if filepath.Clean(dir) == filepath.Dir(exe) {
			return ""
		}
		if first == "" {
			first = dir
		}
	}
	return first
}

// searched reads from a program where the system looks for its libraries.
func searched(exe string) (dirs []string) {
	if f, err := elf.Open(exe); err == nil {
		defer f.Close()
		for _, tag := range []elf.DynTag{elf.DT_RPATH, elf.DT_RUNPATH} {
			list, _ := f.DynString(tag)
			for _, s := range list {
				dirs = append(dirs, filepath.SplitList(s)...)
			}
		}
	} else if f, err := macho.Open(exe); err == nil {
		defer f.Close()
		for _, l := range f.Loads {
			if r, ok := l.(*macho.Rpath); ok {
				dirs = append(dirs, r.Path)
			}
		}
	}
	for i, dir := range dirs {
		for _, here := range []string{"$ORIGIN", "@loader_path", "@executable_path"} {
			dir = strings.Replace(dir, here, filepath.Dir(exe), 1)
		}
		dirs[i] = dir
	}
	return dirs
}
