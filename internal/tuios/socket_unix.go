//go:build !windows

package tuios

import (
	"os"
	"syscall"
)

// privateDir reports whether dir is a real folder of this user that nobody else can open.
func privateDir(dir string) bool {
	st, err := os.Lstat(dir)
	if err != nil || !st.IsDir() || st.Mode().Perm() != 0o700 {
		return false
	}
	sys, ok := st.Sys().(*syscall.Stat_t)
	return ok && int(sys.Uid) == os.Getuid()
}
