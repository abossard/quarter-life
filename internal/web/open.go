package web

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"runtime"
	"strings"
	"time"
)

// openPatience is how long the program that opens the browser may take to say that it cannot.
const openPatience = 4 * time.Second

// Open opens an address in the person's browser. The address has a key in it, so it goes only where other people on the
// machine cannot use it.
func Open(address string) error {
	if runtime.GOOS == "linux" && os.Getenv("DISPLAY") == "" && os.Getenv("WAYLAND_DISPLAY") == "" {
		return errors.New("there is no display here")
	}
	if runtime.GOOS == "linux" && !canTell() {
		return errors.New("this Linux does not tell who asks for the page, and everybody could read the address on a command line")
	}
	if os.Getenv("SSH_CONNECTION") != "" {
		return errors.New("you are on this machine from another one")
	}
	args, in, err := opener(runtime.GOOS, address)
	if err != nil {
		return err
	}
	cmd := exec.Command(args[0], args[1:]...)
	cmd.Stdin = strings.NewReader(in)
	detach(cmd) // Else Ctrl+C at the bridge would also end the browser.
	if err := cmd.Start(); err != nil {
		return err
	}
	ended := make(chan error, 1)
	go func() { ended <- cmd.Wait() }()
	select {
	case err := <-ended:
		if err != nil {
			return fmt.Errorf("%s: %w", args[0], err)
		}
	case <-time.After(openPatience): // Some stay as long as the browser runs.
	}
	return nil
}

// opener is the command that opens an address, and what it gets on stdin.
func opener(system, address string) (args []string, in string, err error) {
	switch system {
	case "darwin":
		// Everybody can read a command line there, and "open" needs the address on it.
		return []string{"/usr/bin/osascript"}, `open location "` + address + "\"\n", nil
	case "linux":
		// Everybody can read this one too, but the bridge talks to nobody else. See stranger.
		return []string{"xdg-open", address}, "", nil
	case "windows":
		return []string{"rundll32", "url.dll,FileProtocolHandler", address}, "", nil
	}
	return nil, "", errors.New("it is not known how to open a browser on " + system)
}
