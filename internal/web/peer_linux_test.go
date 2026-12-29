package web

import (
	"net"
	"net/http"
	"net/netip"
	"os"
	"os/exec"
	"runtime"
	"strings"
	"syscall"
	"testing"
)

func TestOwnerOf(t *testing.T) {
	if !canTell() {
		t.Skip("this kernel does not tell")
	}
	l, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	for _, network := range []string{"tcp4", "tcp"} {
		c, err := net.Dial(network, l.Addr().String())
		if err != nil {
			t.Fatal(err)
		}
		here, err := l.Accept()
		if err != nil {
			t.Fatal(err)
		}
		theirs, ours := addrOf(here.RemoteAddr()), addrOf(here.LocalAddr())
		if uid, open, err := ownerOf(theirs, ours); uid != os.Getuid() || !open || err != nil {
			t.Errorf("my own end belongs to %d, %v, %v", uid, open, err)
		}
		_ = c.Close()
		// Older kernels forget whose it was and say 0. Newer ones remember.
		if uid, open, err := ownerOf(theirs, ours); uid != 0 && uid != os.Getuid() || open || err != nil {
			t.Errorf("an end that was closed belongs to %d, %v, %v", uid, open, err)
		}
		_ = here.Close()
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

// Another user who does not wait for an answer. What they sent can be read when they have gone, and it would use the key up
// and put the person out.
func TestAnotherUserWhoHangsUpAtOnce(t *testing.T) {
	if os.Getuid() != 0 {
		t.Skip("only root can become somebody else")
	}
	r := newRig(t, nil)
	key := r.key()
	ask := "POST /enter HTTP/1.1\r\nHost: " + r.host + "\r\nOrigin: http://" + r.host + "\r\nContent-Length: 26\r\n\r\n" + key
	for _, linger := range []int{0, 1} { // With 0 the connection is cut off, else it ends as usual.
		var failed error
		done := make(chan struct{})
		go func() {
			defer close(done)
			runtime.LockOSThread() // And never unlocked, so this thread ends with its user.
			if _, _, no := syscall.RawSyscall(syscall.SYS_SETRESUID, 65534, 65534, 65534); no != 0 {
				failed = no
				return
			}
			for range 100 {
				fd, err := syscall.Socket(syscall.AF_INET, syscall.SOCK_STREAM|syscall.SOCK_CLOEXEC, 0)
				if err != nil {
					failed = err
					return
				}
				to := netip.MustParseAddrPort(r.host)
				_ = syscall.SetsockoptLinger(fd, syscall.SOL_SOCKET, syscall.SO_LINGER, &syscall.Linger{Onoff: int32(1 - linger)})
				if failed = syscall.Connect(fd, &syscall.SockaddrInet4{Port: int(to.Port()), Addr: to.Addr().As4()}); failed == nil {
					_, _ = syscall.Write(fd, []byte(ask))
				}
				_ = syscall.Close(fd)
				if failed != nil {
					return
				}
			}
		}()
		<-done
		if failed != nil {
			t.Fatal(failed)
		}
	}
	if token, why := r.enter(key); token == "" {
		t.Errorf("the key of the person is %s", why)
	}
}
