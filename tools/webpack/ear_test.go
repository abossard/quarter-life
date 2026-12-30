package main

import (
	"os/exec"
	"testing"
)

// The page's part of the microphone.
func TestEar(t *testing.T) {
	node, err := exec.LookPath("node")
	if err != nil {
		t.Skip("no node here")
	}
	if b, err := exec.Command(node, "../web/ear_test.js").CombinedOutput(); err != nil {
		t.Fatalf("%v\n%s", err, b)
	}
}
