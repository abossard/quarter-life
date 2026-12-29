package web

import (
	"crypto/rand"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"net"
	"os"
	"path/filepath"
	"slices"

	"quarterlife/internal/hub"
	"quarterlife/internal/manager"
)

const (
	portList = "browser-ports.json"
	// Systems hand out ports above these to programs that do not care, and other programs like the round ones below.
	firstPort = 20000
	lastPort  = 32767
	mostPorts = 8
)

// Listen opens the port that the page had the last time, because a browser keeps settings and permissions for an address
// with its port. dir is where the port is remembered. say tells the person when it had to be another one. close also lets
// the port go for another quarterlife of the same person.
func Listen(dir string, say func(string)) (l net.Listener, close func(), err error) {
	if err := os.MkdirAll(dir, 0o755); err != nil {
		say("The port cannot be remembered, so the browser forgets its settings: " + err.Error())
		l, err := hub.Listen(0)
		return l, func() {}, err
	}
	known := readPorts(dir)
	for _, port := range slices.Clone(known) {
		l, unlock, busy, err := take(dir, port)
		if err == nil {
			writePorts(dir, known, say)
			return l, unlock, nil
		}
		if busy {
			continue // Another quarterlife of the same person. It keeps its port, and this one has the next.
		}
		// A stranger. For the browser it now is the same page as ours, with all that it may do, so we never go back there.
		known = slices.DeleteFunc(known, func(p int) bool { return p == port })
		say(fmt.Sprintf("Another program uses port %d, where the keep was the last time. The keep moves for good, and the browser asks for the microphone once more.\n"+
			"Close every old tab of http://127.0.0.1:%d, and take the microphone away from that address in your browser: it is not Quarter-Life.", port, port))
	}
	for range 100 {
		port := draw()
		if slices.Contains(known, port) {
			continue
		}
		l, unlock, _, err := take(dir, port)
		if err != nil {
			continue
		}
		writePorts(dir, append(known, port), say)
		return l, unlock, nil
	}
	return nil, nil, errors.New("no port is free on 127.0.0.1")
}

// take listens on a port. busy says that another quarterlife of this person has it.
func take(dir string, port int) (l net.Listener, unlock func(), busy bool, err error) {
	unlock, busy, err = manager.Lock(filepath.Join(dir, fmt.Sprintf("browser-%d.lock", port)))
	if busy {
		return nil, nil, true, err
	}
	if err != nil {
		unlock = func() {} // It works without the lock too.
	}
	l, err = hub.Listen(port)
	if err != nil {
		unlock()
		return nil, nil, false, err
	}
	return l, unlock, false, nil
}

func draw() int {
	var b [4]byte
	_, _ = rand.Read(b[:]) // It never fails.
	return firstPort + int(binary.LittleEndian.Uint32(b[:])%(lastPort-firstPort+1))
}

func readPorts(dir string) (ports []int) {
	b, err := os.ReadFile(filepath.Join(dir, portList))
	if err != nil || json.Unmarshal(b, &ports) != nil {
		return nil
	}
	ports = slices.DeleteFunc(ports, func(p int) bool { return p < firstPort || p > lastPort })
	return ports[:min(len(ports), mostPorts)]
}

func writePorts(dir string, ports []int, say func(string)) {
	if slices.Equal(ports, readPorts(dir)) {
		return
	}
	b, _ := json.Marshal(ports) // Numbers always work.
	to := filepath.Join(dir, portList)
	tmp := fmt.Sprintf("%s.%d.tmp", to, os.Getpid())
	err := os.WriteFile(tmp, append(b, '\n'), 0o600)
	if err == nil {
		err = os.Rename(tmp, to)
	}
	if err != nil {
		_ = os.Remove(tmp)
		if !errors.Is(err, fs.ErrNotExist) {
			say("The port cannot be remembered, so the browser forgets its settings: " + err.Error())
		}
	}
}
