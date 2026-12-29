//go:build !linux

package web

import "net"

// stranger cannot tell here. The key keeps other people out, and it is on no command line that they can read.
func stranger(net.Conn) (uid int, yes bool) { return 0, false }

func canTell() bool { return false }
