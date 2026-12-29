package web

import (
	"encoding/binary"
	"fmt"
	"net"
	"net/netip"
	"os"
	"strconv"
	"strings"
)

// stranger says whether the other end of a connection belongs to another user of this machine, and to which (-1 is nobody
// any more). Root may do everything anyway, and the browser of a Windows around this Linux comes in as root or not at all in the
// list of the system.
func stranger(c net.Conn) (uid int, yes bool) {
	theirs, ours := addrOf(c.RemoteAddr()), addrOf(c.LocalAddr())
	for _, file := range []string{"/proc/net/tcp", "/proc/net/tcp6"} {
		b, err := os.ReadFile(file)
		if err != nil {
			continue
		}
		if uid, open, found := ownerOf(string(b), theirs, ours); found {
			me := os.Geteuid()
			switch {
			case uid == me || uid == 0 && open:
				return uid, false
			case uid == 0: // Somebody hung up already, and the system does not know any more who.
				return -1, true
			}
			return uid, true
		}
	}
	return 0, false
}

func addrOf(a net.Addr) netip.AddrPort {
	if t, ok := a.(*net.TCPAddr); ok {
		return t.AddrPort()
	}
	return netip.AddrPort{}
}

// ownerOf looks for one end of a connection in the system's list. open says that it still belongs to a program.
func ownerOf(list string, end, other netip.AddrPort) (uid int, open, found bool) {
	for line := range strings.Lines(list) {
		// sl local_address rem_address st tx_queue:rx_queue tr:tm->when retrnsmt uid …
		f := strings.Fields(line)
		if len(f) < 8 || !sameEnd(f[1], end) || !sameEnd(f[2], other) {
			continue
		}
		uid, err := strconv.Atoi(f[7])
		if err != nil {
			continue
		}
		return uid, f[3] == "01", true
	}
	return 0, false, false
}

// sameEnd compares an address of the list, which is written as numbers in the order of this machine, such as 0100007F:1F90.
func sameEnd(text string, a netip.AddrPort) bool {
	words := func(b []byte) (s string) {
		for ; len(b) >= 4; b = b[4:] {
			s += fmt.Sprintf("%08X", binary.NativeEndian.Uint32(b))
		}
		return s
	}
	ip, port := a.Addr().Unmap(), fmt.Sprintf(":%04X", a.Port())
	long := ip.As16()
	if ip.Is4() {
		short := ip.As4()
		if text == words(short[:])+port {
			return true
		}
	}
	return text == words(long[:])+port
}
