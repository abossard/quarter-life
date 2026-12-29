package tuios

// Hello is what the daemon says about itself.
type Hello struct {
	Protocol      int    `json:"protocol"`
	MinProtocol   int    `json:"min_protocol"`
	DaemonVersion string `json:"daemon_version"`
	PID           int    `json:"pid"`
	Sessions      int    `json:"sessions"`
}

// Session is one row of list-sessions.
type Session struct {
	ID          string `json:"id"`
	Name        string `json:"name"`
	DisplayName string `json:"display_name"`
	Accent      string `json:"accent"`
	Space       string `json:"space"`
	Dir         string `json:"dir"`
	Created     int64  `json:"created"`
	Rank        int    `json:"rank"`
	Attached    bool   `json:"attached"`
	Branch      string `json:"branch"`
	// Worktree is there when the session works in a git checkout.
	Worktree *Worktree `json:"worktree"`
	// Windows is a summary. Only the branch in it is not in list-windows.
	Windows []struct {
		ID     string `json:"id"`
		Branch string `json:"branch"`
	} `json:"windows"`
}

// Worktree is the checkout of a session. list-worktrees adds how many files are changed in it.
type Worktree struct {
	Session string `json:"session"`
	Branch  string `json:"branch"`
	Base    string `json:"base"`
	Group   string `json:"group"`
	Main    bool   `json:"main"` // the main checkout of the repository
	Changes int    `json:"changes"`
}

// SessionInfo is the part of session-info that list-sessions leaves out.
type SessionInfo struct {
	WorkspaceNames map[string]string `json:"workspace_names"`
}

// Process is one program in the foreground of a pane.
type Process struct {
	PID     int    `json:"pid"`
	Name    string `json:"name"`
	Cmdline string `json:"cmdline"`
}

// Window is one row of list-windows with foreground. An older daemon does not know foreground. Then ForegroundCmd has to
// do, the name of the program, which is up to a second old.
type Window struct {
	ID              string    `json:"window_id"`
	CustomName      string    `json:"custom_name"`
	DisplayName     string    `json:"display_name"`
	Title           string    `json:"title"`
	Workspace       int       `json:"workspace"`
	Cwd             string    `json:"cwd"`
	Width           int       `json:"width"`
	Height          int       `json:"height"`
	Focused         bool      `json:"focused"`
	Exited          bool      `json:"exited"`
	Recording       bool      `json:"recording"`
	ForegroundState string    `json:"foreground_state"`
	Processes       []Process `json:"foreground_processes"`
	ForegroundCmd   string    `json:"foreground_cmd"`
	// Of a shell that marks its commands.
	RunningCmdline string `json:"running_cmdline"`
	AtPrompt       bool   `json:"at_prompt"`
	PID            int    `json:"pid"`
}

// Command is one row of command-history. Exit is nil when the shell did not say how it ended.
type Command struct {
	Window     string `json:"window"`
	Cmdline    string `json:"cmdline"`
	Exit       *int   `json:"exit"`
	At         int64  `json:"at"` // when it started, in milliseconds
	DurationMS int64  `json:"duration_ms"`
}

// Subagent is a helper that an agent started.
type Subagent struct {
	ID          string `json:"id"`
	Type        string `json:"type"`
	Description string `json:"description"`
	State       string `json:"state"`
	EndedAt     int64  `json:"ended_at"`
}

// Context says how full an agent's context is.
type Context struct {
	Percent *float64 `json:"percent"`
}

// Agent is one row of list-agents.
type Agent struct {
	Session        string            `json:"session"`
	WindowID       string            `json:"window_id"`
	Name           string            `json:"name"`
	State          string            `json:"state"`
	StateAt        int64             `json:"agent_state_at"`
	Message        string            `json:"message"`
	HarnessID      string            `json:"harness_id"`
	BlockedBy      string            `json:"blocked_by"`
	NeedsYou       bool              `json:"needs_you"`
	Unread         int               `json:"unread"`
	Queued         int               `json:"queued"`
	FinishedUnread bool              `json:"finished_unread"`
	Subagents      []Subagent        `json:"subagent_list"`
	Meta           map[string]string `json:"meta"`
	Context        *Context          `json:"context"`
	Exited         bool              `json:"exited"`
	// Conversation is the harness's own id for its session.
	Conversation string  `json:"agent_session_id"`
	Parent       *Parent `json:"parent"`
}

// Parent is the agent that started another one.
type Parent struct {
	Window string `json:"window"`
	Gone   bool   `json:"gone"`
}

// Hold is a lock with a name that every pane can see. Holder is the pane that took it, or empty.
type Hold struct {
	Name      string `json:"name"`
	Reason    string `json:"reason"`
	Holder    string `json:"holder"`
	Label     string `json:"label"`
	TakenAt   int64  `json:"taken_at"`
	ExpiresAt int64  `json:"expires_at"`
}

// Task is a card of a session's task board.
type Task struct {
	ID      string `json:"id"`
	Session string `json:"session"`
	Title   string `json:"title"`
	Stage   string `json:"stage"`
	StageAt int64  `json:"stage_at"`
	By      string `json:"by"` // human, shell, or the id of a window
	Holder  *struct {
		Window string `json:"window"`
	} `json:"holder"`
	Blocked *struct {
		Reason string `json:"reason"`
	} `json:"blocked"`
}

// Port is a TCP port that a program in a pane listens on.
type Port struct {
	Session string `json:"session"`
	Window  string `json:"window"`
	Port    int    `json:"port"`
	Comm    string `json:"comm"`
}

// Message is one entry of read-agent-messages.
type Message struct {
	ID            uint64 `json:"id"`
	Kind          string `json:"kind"`
	Session       string `json:"session"`
	From          string `json:"from"`
	FromLabel     string `json:"from_label"`
	To            string `json:"to"`
	ToLabel       string `json:"to_label"`
	Subject       string `json:"subject"`
	Text          string `json:"text"`
	ReplyTo       uint64 `json:"reply_to"`
	ThreadID      uint64 `json:"thread_id"`
	SentAt        int64  `json:"sent_at"`
	Origin        string `json:"origin"`
	OriginHost    string `json:"origin_host"`
	VerifiedHuman bool   `json:"verified_human"`
}

// Option is one numbered answer of a prompt.
type Option struct {
	N     int    `json:"n"`
	Label string `json:"label"`
}

// Peek is the answer of peek-prompt.
type Peek struct {
	State      string   `json:"state"`
	StateAt    int64    `json:"state_at"`
	Blocked    bool     `json:"blocked"`
	Found      bool     `json:"found"`
	Answerable bool     `json:"answerable"`
	Partial    *bool    `json:"partial"` // nil from an older TUIOS, which does not say it.
	Reason     string   `json:"reason"`
	Kind       string   `json:"kind"`
	Message    string   `json:"message"`
	PromptID   string   `json:"prompt_id"`
	Lines      []string `json:"lines"`
	Detail     []string `json:"detail"` // What it is about, when that does not stand in the lines.
	Options    []Option `json:"options"`
	Actions    []string `json:"actions"`
}

// Attention is one Inbox item.
type Attention struct {
	ID        string   `json:"id"`
	Kind      string   `json:"kind"`
	Host      string   `json:"host"`
	Session   string   `json:"session"`
	Window    string   `json:"window"`
	Summary   string   `json:"summary"`
	Options   []string `json:"options"`
	RequestID string   `json:"request_id"`
	Risk      []string `json:"risk"`
	HeldEdit  bool     `json:"held_edit"`
}

// Risk is a risk rule that a call matched.
type Risk struct {
	Rule string `json:"rule"`
	Why  string `json:"why"`
}

// Hunk is one replacement of a held edit.
type Hunk struct {
	Old        string `json:"old"`
	New        string `json:"new"`
	ReplaceAll bool   `json:"replace_all"`
}

// Edit is the body of a held edit.
type Edit struct {
	Tool  string `json:"tool"`
	Path  string `json:"path"`
	Hunks []Hunk `json:"hunks"`
}

// Approval is the answer of get-approval.
type Approval struct {
	RequestID   string   `json:"request_id"`
	Kind        string   `json:"kind"`
	Session     string   `json:"session"`
	Window      string   `json:"window"`
	Summary     string   `json:"summary"`
	Tool        string   `json:"tool"`
	Target      string   `json:"target"`
	Options     []string `json:"options"`
	AlwaysScope []string `json:"always_scope"`
	Plan        string   `json:"plan"`
	PlanSHA     string   `json:"plan_sha"`
	Edit        *Edit    `json:"edit"`
	EditSHA     string   `json:"edit_sha"`
	Risk        []Risk   `json:"risk"`
	DenyMessage bool     `json:"deny_message"`
}

// PromptState says what became of a prompt that was sent.
type PromptState struct {
	ID     string `json:"id"`
	Status string `json:"status"`
	Taken  bool   `json:"taken"`
	Proof  string `json:"proof"`
	SentAt int64  `json:"sent_at"`
	Final  bool   `json:"final"`
}

// Turn is one finished turn of an agent's conversation.
type Turn struct {
	Question string `json:"question"`
	End      string `json:"end"`
	Answer   string `json:"answer"`
	Detail   string `json:"detail"`
}

// ReadAgent is the answer of read-agent.
type ReadAgent struct {
	State  string       `json:"state"`
	Prompt *PromptState `json:"prompt"`
	Turns  []Turn       `json:"turns"`
	Note   string       `json:"note"`
}

// Queued is a prompt in the queue of a pane. It leaves when the agent took it. State is waiting, delivering or stalled.
type Queued struct {
	ID      string `json:"id"`
	State   string `json:"state"`
	Preview string `json:"preview"`
}

// Entry is one piece of an agent's transcript.
type Entry struct {
	At    int64     `json:"at"`   // in milliseconds, or 0
	Role  string    `json:"role"` // user, assistant or tool
	Kind  string    `json:"kind"`
	Text  string    `json:"text"`
	Image *struct{} `json:"image"`
}

// Content is the answer of capture-pane.
type Content struct {
	Content  string `json:"content"`
	Revision int64  `json:"revision"`
}

// Event is one line of the event stream.
type Event struct {
	Seq       uint64     `json:"seq"`
	Type      string     `json:"type"`
	BootID    string     `json:"boot_id"`
	Session   string     `json:"session"`
	Window    string     `json:"window"`
	Host      string     `json:"host"`
	State     string     `json:"state"`
	Title     string     `json:"title"`
	Action    string     `json:"action"`
	Reason    string     `json:"reason"`
	Body      string     `json:"body"`
	Dropped   uint64     `json:"dropped"`
	Attention *Attention `json:"attention"`
	// Of command-finished.
	Cmdline    string `json:"cmdline"`
	ExitCode   *int   `json:"exit_code"`
	DurationMS int64  `json:"duration_ms"`
}
