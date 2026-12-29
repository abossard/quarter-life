package engine

import "os"

func interrupt(p *os.Process) error { return p.Kill() }

// killed says whether a process was ended by force. Windows gives the exit code that the one who did it chose, and for
// Godot that is 0.
func killed(*os.ProcessState) bool { return false }

// handOver returns a stdin that holds the token and then ends.
func handOver(token string) (*os.File, error) {
	r, w, err := os.Pipe()
	if err != nil {
		return nil, err
	}
	return fill(r, w, token)
}
