// Package world turns what a TUIOS daemon says into the messages of docs/PROTOCOL.md, and the
// requests of the game into calls to the daemon.
package world

import (
	"encoding/json"

	"quarterlife/internal/voice"
)

// Message is one text frame for the game.
type Message interface{ MessageType() string }

// Tuios says how the bridge stands with the daemon.
type Tuios struct {
	Connected bool   `json:"connected"`
	Version   string `json:"version"`
	Human     bool   `json:"human"`
}

// Voice says which halves of the voice engine work.
type Voice struct {
	TTS    bool   `json:"tts"`
	STT    bool   `json:"stt"`
	Engine string `json:"engine"`
}

// World is the whole structure.
type World struct {
	Type     string    `json:"type"`
	Rev      int       `json:"rev"`
	Sessions []Session `json:"sessions"`
}

// Session is a room.
type Session struct {
	ID         string      `json:"id"`
	Name       string      `json:"name"`
	Label      string      `json:"label"`
	Space      string      `json:"space"`
	Host       string      `json:"host"`
	Accent     string      `json:"accent"`
	Rank       int         `json:"rank"`
	Dir        string      `json:"dir"`
	Created    int64       `json:"created"`
	Attached   bool        `json:"attached"`
	Workspaces []Workspace `json:"workspaces"`
	Windows    []Window    `json:"windows"`
	// What follows is left out when there is nothing to say.
	Branch   string `json:"branch,omitempty"`
	Base     string `json:"base,omitempty"`
	Group    string `json:"group,omitempty"` // the fan that this session is one attempt of
	Dirty    bool   `json:"dirty,omitempty"`
	Worktree bool   `json:"worktree,omitempty"` // a checkout of its own, not the main one of the repository
	Tasks    []Task `json:"tasks,omitempty"`
	Ports    []Port `json:"ports,omitempty"`
	// Look is what the person or the manager changed about the room.
	Look json.RawMessage `json:"look,omitempty"`
}

// Task is a card on the task board of a room.
type Task struct {
	ID    string `json:"id"`
	Title string `json:"title"`
	// State is the lane: todo, doing, review or done. Stage is the word of tuios, which has more of them.
	State   string `json:"state"`
	Stage   string `json:"stage"`
	Since   int64  `json:"since"`
	Window  string `json:"window"` // who works on it
	By      string `json:"by"`     // who wrote it
	Blocked string `json:"blocked,omitempty"`
}

// Port is a TCP port that a program in a window listens on.
type Port struct {
	Port    int    `json:"port"`
	Window  string `json:"window"`
	Program string `json:"program"`
}

// Workspace is a bay in a room.
type Workspace struct {
	N    int    `json:"n"`
	Name string `json:"name"`
}

// The kinds of a window.
const (
	KindAgent   = "agent"
	KindProcess = "process"
	KindShell   = "shell"
)

// Window is a workstation.
type Window struct {
	ID        string   `json:"id"`
	Session   string   `json:"session"`
	Title     string   `json:"title"`
	Workspace int      `json:"workspace"`
	Cwd       string   `json:"cwd"`
	Kind      string   `json:"kind"`
	Cols      int      `json:"cols"`
	Rows      int      `json:"rows"`
	Focused   bool     `json:"focused"`
	Exited    bool     `json:"exited"`
	Process   *Process `json:"process"`
	Agent     *Agent   `json:"agent"`
	// What follows is left out when there is nothing to say.
	Branch      string   `json:"branch,omitempty"` // when it is not that of the session
	Checkpoints int      `json:"checkpoints,omitempty"`
	Recording   bool     `json:"recording,omitempty"`
	Hold        *Hold    `json:"hold,omitempty"`
	Command     *Command `json:"command,omitempty"`
}

// Hold is a lock that somebody in a window keeps, such as a quiet hour for measurements.
type Hold struct {
	Name   string `json:"name"`
	By     string `json:"by"`
	Reason string `json:"reason"`
	Since  int64  `json:"since"`
	Until  int64  `json:"until,omitempty"`
}

// Command is the last one that finished in a shell. Exit is nil, and left out, when the shell did not say how.
type Command struct {
	Line  string `json:"line"`
	Exit  *int   `json:"exit,omitempty"`
	Ended int64  `json:"ended"`
}

// Process is the program that holds a terminal.
type Process struct {
	Name    string `json:"name"`
	Cmdline string `json:"cmdline"`
	PID     int    `json:"pid"`
}

// Agent is a person at a workstation.
type Agent struct {
	Name           string     `json:"name"`
	Harness        string     `json:"harness"`
	HarnessLabel   string     `json:"harness_label"`
	State          string     `json:"state"`
	StateSince     int64      `json:"state_since"`
	Message        string     `json:"message"`
	BlockedBy      string     `json:"blocked_by"`
	NeedsYou       bool       `json:"needs_you"`
	Unread         int        `json:"unread"`
	Queued         int        `json:"queued"`
	FinishedUnread bool       `json:"finished_unread"`
	Subagents      []Subagent `json:"subagents"`
	Model          string     `json:"model"`
	ContextPercent int        `json:"context_percent"`
	Now            string     `json:"now"`
	Avatar         string     `json:"avatar"`
	Voice          int        `json:"voice"`
	// The name, title and pronouns are the keep's own. TUIOS knows the agent only by Name.
	DisplayName string `json:"display_name"`
	Title       string `json:"title"`
	Pronouns    string `json:"pronouns"`
	Since       int64  `json:"since"`   // when the agent's own session began
	Parent      string `json:"parent"`  // the window of the agent that started this one
	HeldBy      string `json:"held_by"` // who keeps the hold of this window
}

// Subagent is a drone.
type Subagent struct {
	ID    string `json:"id"`
	Name  string `json:"name"`
	State string `json:"state"`
}

// AgentChange tells about one agent. Agent is nil when it left the pane.
type AgentChange struct {
	Type    string `json:"type"`
	Window  string `json:"window"`
	Session string `json:"session"`
	Agent   *Agent `json:"agent"`
}

// WindowChange tells about one window.
type WindowChange struct {
	Type   string `json:"type"`
	Window Window `json:"window"`
}

// CommandDone rings the bell of a desk.
type CommandDone struct {
	Type   string `json:"type"`
	Window string `json:"window"`
	Line   string `json:"line"`
	Exit   *int   `json:"exit,omitempty"`
	MS     int64  `json:"ms"`
	At     int64  `json:"at"`
}

// Screen is what a watched pane shows.
type Screen struct {
	Type    string  `json:"type"`
	Window  string  `json:"window"`
	Rev     int64   `json:"rev"`
	Cols    int     `json:"cols"`
	Rows    int     `json:"rows"`
	Cursor  *[2]int `json:"cursor"`
	Content string  `json:"content"`
}

// Party is one end of a Mail.
type Party struct {
	Kind   string `json:"kind"`
	Window string `json:"window"`
	Name   string `json:"name"`
}

// Mail is a message that an agent, the person or tuios left.
type Mail struct {
	Type    string `json:"type"`
	ID      int64  `json:"id"`
	Session string `json:"session"`
	Thread  int64  `json:"thread"`
	ReplyTo int64  `json:"reply_to"`
	Kind    string `json:"kind"`
	From    Party  `json:"from"`
	To      *Party `json:"to"`
	Subject string `json:"subject"`
	Text    string `json:"text"`
	At      int64  `json:"at"`
}

// Option is one numbered answer. A lasting one may allow more than this one time.
type Option struct {
	N       int    `json:"n"`
	Label   string `json:"label"`
	Lasting bool   `json:"lasting,omitempty"`
}

// Risk is a risk rule that a call matched.
type Risk struct {
	Rule string `json:"rule"`
	Why  string `json:"why"`
}

// Prompt is what a blocked agent waits on. With Open false it is gone. PromptID stands for all that there is to read
// and to press, see openPrompt.seal, and Always says what approve_always allows from now on.
type Prompt struct {
	Type      string   `json:"type"`
	Window    string   `json:"window"`
	Open      bool     `json:"open"`
	Kind      string   `json:"kind"`
	Summary   string   `json:"summary"`
	Lines     []string `json:"lines"`
	Options   []Option `json:"options"`
	Actions   []string `json:"actions"`
	Always    []string `json:"always"`
	PromptID  string   `json:"prompt_id"`
	RequestID string   `json:"request_id"`
	Risk      []Risk   `json:"risk"`
	CanAnswer bool     `json:"can_answer"`
	WhyNot    string   `json:"why_not"`
}

// The progress of a say request.
const (
	StatusQueued   = "queued"
	StatusTaken    = "taken"
	StatusWorking  = "working"
	StatusAnswered = "answered"
	StatusStalled  = "stalled"
	StatusFailed   = "failed"
)

// PromptStatus is the progress of something the person said.
type PromptStatus struct {
	Type   string `json:"type"`
	ReqID  string `json:"req_id"`
	Window string `json:"window"`
	Status string `json:"status"`
	Detail string `json:"detail"`
}

// Answer is what an agent said at the end of a turn.
type Answer struct {
	Type     string `json:"type"`
	ReqID    string `json:"req_id"`
	Window   string `json:"window"`
	Question string `json:"question"`
	Text     string `json:"text"`
	Spoken   string `json:"spoken"`
	At       int64  `json:"at"`
}

// Fault is why a request failed.
type Fault struct {
	Code    string `json:"code"`
	Message string `json:"message"`
}

func (f *Fault) Error() string { return f.Message }

// Result answers a request that carried a req_id.
type Result struct {
	Type  string `json:"type"`
	ReqID string `json:"req_id"`
	OK    bool   `json:"ok"`
	Error *Fault `json:"error"`
	Data  any    `json:"data"`
}

// Notice is the state of the bridge, for the HUD.
type Notice struct {
	Type     string   `json:"type"`
	Level    string   `json:"level"`
	Text     string   `json:"text"`
	Progress *float64 `json:"progress,omitempty"`
	// Tuios and Voice repeat that part of the hello when it changed.
	Tuios *Tuios `json:"tuios,omitempty"`
	Voice *Voice `json:"voice,omitempty"`
}

// MessageType is the value of "type" in the frame.
func (World) MessageType() string        { return "world" }
func (AgentChange) MessageType() string  { return "agent" }
func (WindowChange) MessageType() string { return "window" }
func (CommandDone) MessageType() string  { return "command" }
func (Screen) MessageType() string       { return "screen" }
func (Mail) MessageType() string         { return "mail" }
func (Prompt) MessageType() string       { return "prompt" }
func (PromptStatus) MessageType() string { return "prompt_status" }
func (Answer) MessageType() string       { return "answer" }
func (Result) MessageType() string       { return "result" }
func (Notice) MessageType() string       { return "notice" }

// NewNotice makes a notice without progress.
func NewNotice(level, text string) Notice { return Notice{Type: "notice", Level: level, Text: text} }

// answerSpoken is the longest answer that is read out, in characters.
const answerSpoken = 420

func newAnswer(reqID, window, question, text string, at int64) Answer {
	return Answer{Type: "answer", ReqID: reqID, Window: window, Question: question, Text: text,
		Spoken: voice.Speakable(text, answerSpoken), At: at}
}
