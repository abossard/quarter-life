package web

import (
	"net/http"
	"net/netip"
	"os"
	"os/exec"
	"strings"
	"syscall"
	"testing"
)

func TestOwnerOf(t *testing.T) {
	const list = `  sl  local_address rem_address   st tx_queue rx_queue tr tm->when retrnsmt   uid  timeout inode
   0: 0100007F:5BA0 00000000:0000 0A 00000000:00000000 00:00000000 00000000  1000        0 1 1 0 100 0 0 10 0
   1: 0100007F:5BA0 0100007F:C350 01 00000000:00000000 00:00000000 00000000  1000        0 2 1 0 20 4 30 10 -1
   2: 0100007F:C350 0100007F:5BA0 01 00000000:00000000 00:00000000 00000000  1001        0 3 1 0 20 4 30 10 -1
   3: 0100007F:C351 0100007F:5BA0 06 00000000:00000000 03:00000000 00000000     0        0 0 3 0
   4: 0000000000000000FFFF00000100007F:C352 0000000000000000FFFF00000100007F:5BA0 01 00000000:00000000 00:00000000 00000000  1002        0 4 1 0
   junk
`
	ours := netip.MustParseAddrPort("127.0.0.1:23456")
	for end, want := range map[string][3]int{
		"127.0.0.1:50000": {1001, 1, 1}, "127.0.0.1:50001": {0, 0, 1}, "127.0.0.1:50002": {1002, 1, 1}, "[::ffff:127.0.0.1]:50000": {1001, 1, 1}, "127.0.0.1:50003": {0, 0, 0},
	} {
		uid, open, found := ownerOf(list, netip.MustParseAddrPort(end), ours)
		if uid != want[0] || open != (want[1] == 1) || found != (want[2] == 1) {
			t.Errorf("%s: %d %v %v", end, uid, open, found)
		}
	}
}

// A real other user of this machine, who has even read the key.
func TestAnotherUserOfTheMachine(t *testing.T) {
	if os.Getuid() != 0 {
		t.Skip("only root can become somebody else")
	}
	r := newRig(t, nil)
	key := r.key()
	host, port, _ := strings.Cut(r.host, ":")
	ask := func(uid uint32) string {
		cmd := exec.Command("bash", "-c", `exec 3<>/dev/tcp/$0/$1; printf 'POST /enter HTTP/1.1\r\nHost: %s:%s\r\nOrigin: http://%s:%s\r\nContent-Length: 26\r\nConnection: close\r\n\r\n%s' $0 $1 $0 $1 $2 >&3; cat <&3`, host, port, key)
		cmd.SysProcAttr = &syscall.SysProcAttr{Credential: &syscall.Credential{Uid: uid, Gid: uid}}
		cmd.Dir = "/"
		out, err := cmd.CombinedOutput()
		if err != nil && len(out) == 0 {
			t.Logf("user %d: %v", uid, err)
		}
		return string(out)
	}
	if out := ask(65534); strings.Contains(out, "token") || strings.Contains(out, "HTTP") {
		t.Errorf("another user gets %q", out)
	}
	if !strings.Contains(r.said.String(), "number 65534") {
		t.Errorf("the person hears %q", r.said)
	}
	// The same words from the person's own programs open, so it was the user that mattered, and the key is still good.
	if out := ask(0); !strings.Contains(out, `"token"`) {
		t.Errorf("the person gets %q", out)
	}
	if a := r.ask("GET", "/", ""); a.status != http.StatusOK {
		t.Errorf("the page: %d", a.status)
	}
}
