//go:build unix

package web

import (
	"os"
	"syscall"
)

// mine says whether a file, or the link itself, belongs to this person or to root.
func mine(path string) bool {
	st, err := os.Lstat(path)
	if err != nil {
		return false
	}
	s, ok := st.Sys().(*syscall.Stat_t)
	return ok && (s.Uid == 0 || int(s.Uid) == os.Geteuid())
}
