package manager

import (
	"errors"
	"net"
	"os"
	"syscall"
	"unsafe"
)

const (
	solLocal      = 0
	localPeerCred = 1
	localPeerPID  = 2
	xucredVersion = 0
)

// xucred is struct xucred of <sys/ucred.h>.
type xucred struct {
	version uint32
	uid     uint32
	ngroups int16
	groups  [16]uint32
}

// checkPeer refuses a caller that is another user, and gives the process that opened the connection.
func checkPeer(c *net.UnixConn) (pid int, err error) {
	raw, err := c.SyscallConn()
	if err != nil {
		return 0, err
	}
	var cred xucred
	var errno syscall.Errno
	var id int32
	if err := raw.Control(func(fd uintptr) {
		size := uint32(unsafe.Sizeof(cred))
		_, _, errno = syscall.Syscall6(syscall.SYS_GETSOCKOPT, fd, solLocal, localPeerCred,
			uintptr(unsafe.Pointer(&cred)), uintptr(unsafe.Pointer(&size)), 0)
		size = uint32(unsafe.Sizeof(id))
		if _, _, e := syscall.Syscall6(syscall.SYS_GETSOCKOPT, fd, solLocal, localPeerPID,
			uintptr(unsafe.Pointer(&id)), uintptr(unsafe.Pointer(&size)), 0); e != 0 {
			id = 0
		}
	}); err != nil {
		return 0, err
	}
	if errno != 0 {
		return 0, errno
	}
	if cred.version != xucredVersion || int(cred.uid) != os.Getuid() {
		return 0, errors.New("the caller is another user")
	}
	return int(id), nil
}
