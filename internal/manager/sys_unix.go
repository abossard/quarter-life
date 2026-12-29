//go:build unix

package manager

import (
	"errors"
	"fmt"
	"os"
	"syscall"
)

// openNow keeps the opening of a file from waiting: a pipe that somebody put there has no other end.
const openNow = syscall.O_NONBLOCK

// lockFile takes the lock on path, which the system lets go when the process ends. busy is true when somebody else has it.
func lockFile(path string) (unlock func(), busy bool, err error) {
	f, err := os.OpenFile(path, os.O_CREATE|os.O_RDWR|openNow, 0o600)
	if err != nil {
		return nil, false, err
	}
	for {
		err = syscall.Flock(int(f.Fd()), syscall.LOCK_EX|syscall.LOCK_NB)
		if !errors.Is(err, syscall.EINTR) {
			break
		}
	}
	if err != nil {
		_ = f.Close()
		return nil, errors.Is(err, syscall.EWOULDBLOCK), err
	}
	return func() { _ = f.Close() }, false, nil
}

// ownDir makes dir for this user alone, and refuses one that somebody else could have put there.
func ownDir(dir string) error {
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return err
	}
	info, err := os.Lstat(dir)
	if err != nil {
		return err
	}
	st, ok := info.Sys().(*syscall.Stat_t)
	if !info.IsDir() || !ok || int(st.Uid) != os.Getuid() {
		return fmt.Errorf("%s is not a folder of yours", dir)
	}
	if info.Mode().Perm()&0o077 != 0 {
		return os.Chmod(dir, 0o700)
	}
	return nil
}
