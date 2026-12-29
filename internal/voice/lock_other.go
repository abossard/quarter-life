//go:build !unix

package voice

import "os"

// tryLock always succeeds where the system has no simple file lock. Two first starts at once would then
// fail a hash check and try again.
func tryLock(*os.File) bool { return true }
