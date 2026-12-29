package manager

// Lock takes the lock on path for as long as this program runs, or until unlock. busy is true when somebody else has it.
func Lock(path string) (unlock func(), busy bool, err error) { return lockFile(path) }
