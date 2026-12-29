//go:build !linux && !darwin

package manager

import "net"

// checkPeer trusts the permissions of the folder and the token here.
func checkPeer(*net.UnixConn) (pid int, err error) { return 0, nil }
