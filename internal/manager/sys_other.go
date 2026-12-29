//go:build !unix

package manager

import "os"

// lockFile does not lock here: two bridges on one daemon are not told apart.
func lockFile(string) (unlock func(), busy bool, err error) { return func() {}, false, nil }

const openNow = 0

func ownDir(dir string) error { return os.MkdirAll(dir, 0o700) }
