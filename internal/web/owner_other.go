//go:build !unix

package web

// mine cannot tell here. Other people cannot make files in the folders above that of a person.
func mine(string) bool { return true }
