//go:build unix

package voice

import (
	"os"
	"syscall"
)

// tryLock takes the lock that the kernel drops when the file closes, even if the process dies.
func tryLock(f *os.File) bool {
	return syscall.Flock(int(f.Fd()), syscall.LOCK_EX|syscall.LOCK_NB) != syscall.EWOULDBLOCK
}
