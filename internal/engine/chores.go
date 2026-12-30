package engine

import (
	"bytes"
	"crypto/md5" //nolint:gosec // It only makes the names that Godot gives its files.
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// longChore is how many ordinary files take as long as one picture in high quality. There are a hundred of those among two
// thousand files, and they are two thirds of the wait.
const longChore = 50

// chores is what Godot has to make from the files of the game. The numbers in its log are no measure for the person: it
// counts to 99% twice, first for a mere list, and takes every file for equally long.
type chores struct {
	open      map[string]chore // by the file that Godot writes when it is done with one
	all, done int
}

type chore struct {
	weight int
	was    time.Time // when that file was written the last time, zero if it is not there
}

// findChores looks which files of the game are newer than what Godot made from them.
func findChores(game string) (*chores, error) {
	c := &chores{open: map[string]chore{}}
	err := filepath.WalkDir(game, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if d.IsDir() && d.Name() == ".godot" {
			return filepath.SkipDir
		}
		file, ok := strings.CutSuffix(path, ".import")
		if !ok || d.IsDir() {
			return nil
		}
		st, err := os.Stat(file)
		if errors.Is(err, fs.ErrNotExist) {
			return nil // What says how to import it was left behind.
		}
		if err != nil {
			return err
		}
		rel, err := filepath.Rel(game, file)
		if err != nil {
			return err
		}
		how, err := os.ReadFile(path)
		if err != nil {
			return err
		}
		made := filepath.Join(game, ".godot", "imported", fmt.Sprintf("%s-%x.md5", filepath.Base(file), md5.Sum([]byte("res://"+filepath.ToSlash(rel)))))
		it := chore{weight: 1, was: written(made)}
		if !it.was.Before(st.ModTime()) {
			return nil
		}
		if bytes.Contains(how, []byte("compress/mode=2\n")) && bytes.Contains(how, []byte("compress/high_quality=true\n")) {
			it.weight = longChore
		}
		c.open[made] = it
		c.all += it.weight
		return nil
	})
	return c, err
}

func written(path string) time.Time {
	st, err := os.Stat(path)
	if err != nil {
		return time.Time{}
	}
	return st.ModTime()
}

// look returns how much of all is done, from 0 to 1.
func (c *chores) look() float64 {
	for made, it := range c.open {
		if !written(made).Equal(it.was) {
			c.done += it.weight
			delete(c.open, made)
		}
	}
	return float64(c.done) / float64(max(c.all, 1))
}
