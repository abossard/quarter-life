//go:build unix

package main

import (
	"os/signal"
	"syscall"
)

// stayInBackground lets the bridge run on when the person puts it into the background. Reading the terminal would stop it
// there; without the signal it is only an error.
func stayInBackground() { signal.Ignore(syscall.SIGTTIN) }
