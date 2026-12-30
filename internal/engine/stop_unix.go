//go:build !windows

package engine

import (
	"os"
	"syscall"
)

func interrupt(p *os.Process) error { return p.Signal(syscall.SIGTERM) }

// killed says whether a process was ended by force, by itself or by somebody else. A crash is another signal.
func killed(s *os.ProcessState) bool {
	w, ok := s.Sys().(syscall.WaitStatus)
	return ok && w.Signaled() && w.Signal() == syscall.SIGKILL
}

// interrupted says whether somebody pressed Ctrl+C. The terminal sends that to the game too, which may be gone before this
// program has heard of it itself.
func interrupted(s *os.ProcessState) bool {
	w, ok := s.Sys().(syscall.WaitStatus)
	return ok && w.Signaled() && w.Signal() == syscall.SIGINT
}

// handOver returns a stdin that holds the token and then ends. It is a pair of sockets, because on Linux every program
// of the same user can open the pipe of another one through /proc and read it first. Nobody can open a socket there.
func handOver(token string) (*os.File, error) {
	syscall.ForkLock.RLock()
	fds, err := syscall.Socketpair(syscall.AF_UNIX, syscall.SOCK_STREAM, 0)
	if err == nil {
		syscall.CloseOnExec(fds[0])
		syscall.CloseOnExec(fds[1])
	}
	syscall.ForkLock.RUnlock()
	if err != nil {
		return nil, os.NewSyscallError("socketpair", err)
	}
	return fill(os.NewFile(uintptr(fds[0]), "token"), os.NewFile(uintptr(fds[1]), "token"), token)
}
