package manager

import (
	"cmp"
	"encoding/json"
	"errors"
	"os/exec"
	"slices"
	"strings"
)

// harness is a coding agent that TUIOS knows, by the id and the program that TUIOS has for it.
type harness struct {
	id, label, program string
	// also are other names that people use for it.
	also []string
}

// knownHarnesses are the ones in the manifests of TUIOS. The first ones are offered also when they are not installed.
var knownHarnesses = []harness{
	{"claude-code", "Claude Code", "claude", []string{"claudecode"}},
	{"codex", "Codex", "codex", []string{"codex-cli", "openai-codex"}},
	{"gemini-cli", "Gemini CLI", "gemini", nil},
	{"opencode", "opencode", "opencode", nil},
	{"aider", "Aider", "aider", nil},
	{"amp", "Amp", "amp", nil},
	{"antigravity", "Antigravity", "agy", []string{"antigravity-cli"}},
	{"cline", "Cline", "cline", nil},
	{"copilot", "GitHub Copilot", "copilot", []string{"copilot-cli", "github-copilot"}},
	{"crush", "Crush", "crush", nil},
	{"cursor-agent", "Cursor Agent", "cursor-agent", []string{"cursor"}},
	{"devin", "Devin", "devin", nil},
	{"droid", "Droid", "droid", []string{"factory"}},
	{"goose", "goose", "goose", nil},
	{"grok", "Grok", "grok", []string{"grok-cli", "grok-build"}},
	{"hermes", "Hermes", "hermes", []string{"hermes-agent"}},
	{"kilo", "Kilo Code", "kilo", []string{"kilo-code", "kilocode"}},
	{"kimi", "Kimi", "kimi", []string{"kimi-cli", "kimi-code"}},
	{"kiro", "Kiro", "kiro-cli", nil},
	{"letta", "Letta", "letta", nil},
	{"maki", "Maki", "maki", nil},
	{"omh", "Oh My Hermes", "omh", []string{"oh-my-hermes"}},
	{"omp", "oh-my-pi", "omp", nil},
	{"pi", "Pi", "pi", nil},
	{"qoder", "Qoder", "qoder", []string{"qodercli"}},
	{"qwen", "Qwen Code", "qwen", []string{"qwen-code"}},
	{"rovo", "Rovo CLI", "rovo", []string{"rovo-cli"}},
	{"vibe", "Mistral Vibe", "vibe", []string{"mistral-vibe", "vibe-cli", "vibe-rs"}},
}

const alwaysOffered = 4

// HarnessLabel is the display name of a harness, or "" when it is not known here.
func HarnessLabel(id string) string {
	for _, h := range knownHarnesses {
		if h.id == id {
			return h.label
		}
	}
	return ""
}

// harnessID gives TUIOS's id for what a person calls a harness, or "".
func harnessID(name string) string {
	name = strings.ToLower(strings.TrimSpace(name))
	for _, h := range knownHarnesses {
		if name == h.id || name == h.program || name == strings.ToLower(h.label) || slices.Contains(h.also, name) {
			return h.id
		}
	}
	return ""
}

// setHarness takes only a harness that is known. Another one would start without its rules and without our tools.
func setHarness(c *Config, raw json.RawMessage) error {
	s, err := readText(raw)
	if err != nil {
		return err
	}
	id := harnessID(s)
	if id == "" && strings.TrimSpace(s) != "" {
		return errors.New("must be a coding agent that TUIOS knows, such as claude-code, codex or gemini-cli. For another program leave it empty and give command")
	}
	c.Manager.Harness = id
	return nil
}

// lookForChoices says which agents could be hired. It only looks for the programs: to ask TUIOS (agent-readiness) would run
// them, to see whether somebody is signed in, and before the choice nobody allowed that.
func lookForChoices() []Choice {
	choices := []Choice{}
	for i, h := range knownHarnesses {
		_, err := exec.LookPath(h.program)
		if err == nil || i < alwaysOffered {
			choices = append(choices, Choice{ID: h.id, Label: h.label, Installed: err == nil, SignedIn: "unknown"})
		}
	}
	slices.SortStableFunc(choices, func(a, b Choice) int { return cmp.Compare(boolInt(!a.Installed), boolInt(!b.Installed)) })
	return choices
}
