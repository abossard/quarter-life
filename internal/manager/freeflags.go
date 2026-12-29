package manager

import (
	"fmt"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
)

// The manager reads what other agents wrote, so it never runs in a mode where it acts without asking. tooFree refuses a
// command of the person's own that asks for one. For a program that is not known here this is the best that can be done:
// it finds the usual words, and no more.

// freeWords are parts of a flag or a value that mean "without asking", for any program.
var freeWords = []string{"dangerously", "bypasspermissions", "bypass-permissions", "danger-full-access", "yolo", "auto-approve", "autoapprove", "allow-all", "trust-all",
	"skip-permission", "disable-permission", "no-permission", "acceptedits", "accept-edits", "auto_edit", "auto-edit", "full-auto", "full_auto", "approve-for-me", "always-approve", "smart-approve", "auto-accept", "no-confirm"}

// freeFlags are whole flags with that meaning, for any program.
var freeFlags = []string{"-y", "--yes", "--yes-always", "--always-yes", "--force", "--auto", "--autopilot", "--allow-tool", "--allowedtools", "--allowed-tools", "--trust-tools", "--approval-mode", "--approval-policy"}

// freeValues are values with that meaning, of a flag whose name is about modes or permissions.
var freeValues = []string{"never", "auto", "autopilot", "dontask", "dont-ask", "auto-run", "unsafe"}

// ownFlags are flags of one program: those with that meaning, and those that would undo what we start it with. A short
// flag may have its value attached.
var ownFlags = map[string][]string{
	"claude": {"--permission-mode", "--permission-prompt-tool", "--settings", "--setting-sources", "--agents"},
	"codex":  {"--sandbox", "-s", "--ask-for-approval", "-a"},
	"cline":  {"-f"}, "cursor-agent": {"-f", "--trust"}, "kiro-cli": {"-a"}, "vibe": {"--trust"},
}

var (
	// freeKeys are settings that Codex takes as KEY=VALUE, and freeNames are variables in front of a program.
	freeKeys  = regexp.MustCompile(`(?i)(sandbox|approv|permission|trust|projects|profile)|["'\\\\]`)
	freeNames = regexp.MustCompile(`(?i)(mode$|yolo|permission|approv|sandbox|always|_yes|trust|auto_)`)
	about     = regexp.MustCompile(`(?i)(mode|permission|approv|sandbox|trust|ask|confirm|run|exec)`)
)

var (
	shells    = []string{"sh", "bash", "zsh", "dash", "fish", "ksh"}
	launchers = []string{"env", "exec", "nice", "nohup", "setsid", "stdbuf", "time", "timeout", "command", "sudo", "doas", "npx", "bunx", "pnpx", "uvx", "pipx", "npm", "pnpm", "yarn", "bun", "deno", "node", "python", "python3"}
	assigns   = regexp.MustCompile(`^[A-Za-z_][A-Za-z0-9_]*=`)
)

// tooFree says why a command is refused, or gives nil.
func tooFree(argv []string) error {
	bad := func(a string) error {
		return fmt.Errorf("must not hold %s: the manager never runs without permissions", quote(a))
	}
	program, args, wrapped := argv0(argv)
	if w := harnessOf(program); w != nil && wrapped {
		return fmt.Errorf("must start with %q itself: only then does it get its rules", w.program)
	}
	for i, a := range argv {
		if name, _, ok := strings.Cut(a, "="); ok && assigns.MatchString(a) && freeNames.MatchString(name) {
			return bad(a)
		}
		if i == 0 || !slices.Contains(shells, base(argv[0])) {
			continue
		}
		// A script. Its words count like any other.
		words := strings.FieldsFunc(a, func(r rune) bool { return strings.ContainsRune(" \t\n;|&()\"'`", r) })
		if len(words) > 1 {
			if err := tooFree(words); err != nil {
				return err
			}
		}
	}
	for i, a := range args {
		low := strings.ToLower(a)
		flag, value, hasValue := strings.Cut(low, "=")
		if !hasValue && !strings.HasPrefix(a, "-") && i > 0 {
			flag, value = strings.ToLower(args[i-1]), low // --flag value
		}
		short := len(a) > 1 && a[0] == '-' && a[1] != '-'
		switch {
		case slices.ContainsFunc(freeWords, func(w string) bool { return strings.Contains(low, w) }),
			strings.HasPrefix(a, "-") && slices.Contains(freeFlags, flag),
			strings.HasPrefix(flag, "-") && about.MatchString(flag) && slices.Contains(freeValues, strings.Trim(value, `"' `)),
			// -dy is -d and -y.
			short && len(a) < 6 && (program == "gemini" || program == "qwen") && strings.Contains(low, "y"):
			return bad(a)
		case slices.ContainsFunc(ownFlags[program], func(f string) bool {
			return flag == f && strings.HasPrefix(a, "-") || len(f) == 2 && short && strings.HasPrefix(low, f)
		}):
			return fmt.Errorf("must not hold %s: Quarter-Life sets that itself, so that the manager asks before they act", quote(a))
		case program == "codex":
			// The key decides, because a value can hide what it says behind escapes. So can a quoted key.
			set := strings.TrimPrefix(low, "--config=")
			if short {
				set = strings.TrimPrefix(strings.TrimPrefix(low, "-c"), "=")
			}
			if key, _, ok := strings.Cut(set, "="); ok && !strings.HasPrefix(key, "-") && freeKeys.MatchString(key) {
				return bad(a)
			}
		}
	}
	return nil
}

func base(program string) string {
	return strings.TrimSuffix(strings.ToLower(filepath.Base(program)), ".exe")
}

// argv0 finds the program that really runs, behind env, npx and their like.
func argv0(argv []string) (program string, args []string, wrapped bool) {
	for i := 0; i < len(argv); i++ {
		a := argv[i]
		switch b := base(a); {
		case assigns.MatchString(a), i > 0 && strings.HasPrefix(a, "-"):
		case slices.Contains(shells, b) || slices.Contains(launchers, b):
		case i > 0 && slices.Contains([]string{"x", "dlx", "run", "tool", "-m"}, a):
		default:
			return knownAs(b), argv[i+1:], i > 0
		}
	}
	if len(argv) == 0 {
		return "", nil, false
	}
	return base(argv[0]), argv[1:], false
}

// knownAs gives the program behind the name of a package, such as @openai/codex@latest.
func knownAs(b string) string {
	b, _, _ = strings.Cut(b, "@")
	switch b {
	case "claude-code":
		return "claude"
	case "gemini-cli":
		return "gemini"
	case "qwen-code":
		return "qwen"
	}
	return b
}

func harnessOf(program string) *ways {
	for i := range harnesses {
		if harnesses[i].program == program {
			return &harnesses[i]
		}
	}
	return nil
}
