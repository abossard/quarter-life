//go:build ignore

// This program writes catalog.json, the sizes of the props, from the catalog of the game.
package main

import (
	"encoding/json"
	"log"
	"os"
)

func main() {
	raw, err := os.ReadFile("../../game/assets/props/catalog.json")
	if err != nil {
		log.Fatal(err)
	}
	var props map[string]struct {
		AABB json.RawMessage `json:"aabb"`
	}
	if err := json.Unmarshal(raw, &props); err != nil {
		log.Fatal(err)
	}
	sizes := map[string]json.RawMessage{}
	for id, p := range props {
		sizes[id] = p.AABB
	}
	out, err := json.Marshal(sizes)
	if err != nil {
		log.Fatal(err)
	}
	if err := os.WriteFile("catalog.json", append(out, '\n'), 0o644); err != nil {
		log.Fatal(err)
	}
}
