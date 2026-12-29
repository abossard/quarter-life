// Command godot prints where the Godot of quarterlife is, and fetches it when there is none. For machines that build and test:
//
//	export GODOT="$(go run ./tools/godot)"
package main

import (
	"context"
	"errors"
	"fmt"
	"os"
	"os/signal"

	"quarterlife/internal/engine"
)

func main() {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	defer stop()
	path, err := engine.FindGodot(ctx, "")
	if errors.Is(err, engine.ErrNoGodot) {
		fmt.Fprintln(os.Stderr, "Fetching Godot", engine.GodotVersion)
		path, err = engine.FetchGodot(ctx, func(string, float64) {})
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "godot:", err)
		os.Exit(1)
	}
	fmt.Println(path)
}
