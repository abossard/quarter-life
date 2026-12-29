// Package tuios is a client of the TUIOS daemon's JSON verb protocol.
package tuios

import (
	"cmp"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"strconv"
)

const socketName = "tuios.sock"

// ErrNoDaemon means that no daemon listens at the socket.
var ErrNoDaemon = errors.New("no TUIOS daemon is running")

// FindSocket returns the socket that a tuios command started from here would use.
// It follows tuios: $XDG_RUNTIME_DIR/tuios, else /run/user/<uid>/tuios when that folder is
// private to the user, else /tmp/tuios-<uid>; TUIOS_SERVER picks a named server.
// TUIOS_SOCKET only reports a pane's daemon, so it is used only when it is alive and the
// default is not.
func FindSocket() (string, error) {
	base, err := socketBase()
	if err != nil {
		return "", err
	}
	dir := base
	if server := os.Getenv("TUIOS_SERVER"); server != "" {
		if !validServer(server) {
			return "", fmt.Errorf("TUIOS_SERVER is %q, which is not a server name", server)
		}
		dir = filepath.Join(base, "servers", server)
	}
	candidates := []string{filepath.Join(dir, socketName)}
	if dir == base && runtime.GOOS == "linux" && base == systemBase() {
		// An older tuios started over ssh listens here.
		candidates = append(candidates, filepath.Join(legacyBase(), socketName))
	}
	if env := os.Getenv("TUIOS_SOCKET"); env != "" {
		candidates = append(candidates, env)
	}
	for _, path := range candidates {
		if Alive(path) {
			return path, nil
		}
	}
	return candidates[0], fmt.Errorf("%w at %s", ErrNoDaemon, candidates[0])
}

// Alive reports whether something listens at path.
func Alive(path string) bool {
	nc, err := dialSocket(path)
	if err != nil {
		return false
	}
	_ = nc.Close()
	return true
}

func socketBase() (string, error) {
	if runtime.GOOS == "windows" {
		local := os.Getenv("LOCALAPPDATA")
		if local == "" {
			profile := os.Getenv("USERPROFILE")
			if profile == "" {
				return "", errors.New("LOCALAPPDATA and USERPROFILE are not set, so the TUIOS socket cannot be found")
			}
			local = filepath.Join(profile, "AppData", "Local")
		}
		return filepath.Join(local, "tuios"), nil
	}
	if dir := os.Getenv("XDG_RUNTIME_DIR"); dir != "" {
		return filepath.Join(dir, "tuios"), nil
	}
	return cmp.Or(systemBase(), legacyBase()), nil
}

// systemBase is the folder under /run/user, or "" when that is not this user's own private folder.
func systemBase() string {
	if runtime.GOOS != "linux" {
		return ""
	}
	dir := filepath.Join("/run/user", strconv.Itoa(os.Getuid()))
	if !privateDir(dir) {
		return ""
	}
	return filepath.Join(dir, "tuios")
}

func legacyBase() string { return filepath.Join("/tmp", "tuios-"+strconv.Itoa(os.Getuid())) }

func validServer(name string) bool {
	if name == "" || len(name) > 14 {
		return false
	}
	for _, r := range name {
		switch {
		case r >= 'a' && r <= 'z', r >= 'A' && r <= 'Z', r >= '0' && r <= '9', r == '-', r == '_':
		default:
			return false
		}
	}
	return true
}
