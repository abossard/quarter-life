package web

import (
	"bytes"
	"encoding/binary"
	"errors"
	"net"
	"net/netip"
	"os"
	"sync"
	"syscall"
)

// What the kernel calls these, in linux/sock_diag.h, linux/inet_diag.h and net/tcp_states.h.
const (
	netlinkSockDiag  = 4
	sockDiagByFamily = 20
	tcpEstablished   = 1
	diagRequest      = 56 // struct inet_diag_req_v2
	diagAnswer       = 72 // struct inet_diag_msg
	diagUID          = 64
)

// stranger says whether the other end of a connection belongs to another user of this machine, and to which (-1 is
// somebody who hung up). Root may do everything anyway. Whoever cannot be found is a stranger too: what a program sent can
// still be read when it has gone, and that is enough to use a key up.
func stranger(c net.Conn) (uid int, yes bool) {
	if !canTell() {
		return 0, false
	}
	uid, open, err := ownerOf(addrOf(c.RemoteAddr()), addrOf(c.LocalAddr()))
	switch {
	case errors.Is(err, syscall.ENOENT) && inWindows():
		return 0, false // The browser of the Windows around this Linux.
	case err != nil || uid == 0 && !open: // An older kernel forgets who it was.
		return -1, true
	}
	return uid, uid != 0 && uid != os.Geteuid()
}

// canTell says whether the kernel knows who is at the end of a connection. One that cannot tell gives the same answer as for
// a connection that does not exist, so this asks for a real one.
var canTell = sync.OnceValue(func() bool {
	l, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		return false
	}
	defer l.Close()
	c, err := net.Dial("tcp4", l.Addr().String())
	if err != nil {
		return false
	}
	defer c.Close()
	uid, open, err := ownerOf(addrOf(c.LocalAddr()), addrOf(c.RemoteAddr()))
	return err == nil && open && uid == os.Geteuid()
})

var inWindows = sync.OnceValue(func() bool {
	b, _ := os.ReadFile("/proc/sys/kernel/osrelease")
	return bytes.Contains(bytes.ToLower(b), []byte("microsoft"))
})

func addrOf(a net.Addr) netip.AddrPort {
	if t, ok := a.(*net.TCPAddr); ok {
		return t.AddrPort()
	}
	return netip.AddrPort{}
}

// ownerOf asks the kernel who has the socket with this end of a connection. open says that it still belongs to a program.
func ownerOf(end, other netip.AddrPort) (uid int, open bool, err error) {
	if !end.Addr().Unmap().Is4() || !other.Addr().Unmap().Is4() {
		return 0, false, syscall.EAFNOSUPPORT
	}
	fd, err := syscall.Socket(syscall.AF_NETLINK, syscall.SOCK_DGRAM|syscall.SOCK_CLOEXEC, netlinkSockDiag)
	if err != nil {
		return 0, false, err
	}
	defer syscall.Close(fd)
	if err := syscall.SetsockoptTimeval(fd, syscall.SOL_SOCKET, syscall.SO_RCVTIMEO, &syscall.Timeval{Sec: 1}); err != nil {
		return 0, false, err
	}
	m := make([]byte, syscall.NLMSG_HDRLEN+diagRequest)
	binary.NativeEndian.PutUint32(m, uint32(len(m)))
	binary.NativeEndian.PutUint16(m[4:], sockDiagByFamily)
	binary.NativeEndian.PutUint16(m[6:], syscall.NLM_F_REQUEST)
	q := m[syscall.NLMSG_HDRLEN:]
	q[0], q[1] = syscall.AF_INET, syscall.IPPROTO_TCP
	binary.NativeEndian.PutUint32(q[4:], 1<<32-1) // in every state
	binary.BigEndian.PutUint16(q[8:], end.Port())
	binary.BigEndian.PutUint16(q[10:], other.Port())
	from, to := end.Addr().Unmap().As4(), other.Addr().Unmap().As4()
	copy(q[12:], from[:])
	copy(q[28:], to[:])
	binary.NativeEndian.PutUint64(q[48:], 1<<64-1) // whatever its number
	if err := syscall.Sendto(fd, m, 0, &syscall.SockaddrNetlink{Family: syscall.AF_NETLINK}); err != nil {
		return 0, false, err
	}
	b := make([]byte, 4096)
	n, _, err := syscall.Recvfrom(fd, b, 0)
	if err != nil {
		return 0, false, err
	}
	if b = b[:n]; n < syscall.NLMSG_HDRLEN+4 {
		return 0, false, syscall.EBADMSG
	}
	a := b[syscall.NLMSG_HDRLEN:]
	switch kind := binary.NativeEndian.Uint16(b[4:]); {
	case kind == syscall.NLMSG_ERROR:
		return 0, false, syscall.Errno(-int32(binary.NativeEndian.Uint32(a)))
	case kind != sockDiagByFamily || len(a) < diagAnswer:
		return 0, false, syscall.EBADMSG
	}
	return int(binary.NativeEndian.Uint32(a[diagUID:])), a[1] == tcpEstablished, nil
}
