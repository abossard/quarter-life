// Package world turns what a TUIOS daemon says into the messages of docs/PROTOCOL.md, and the
// requests of the game into calls to the daemon.
package world

import "quarterlife/internal/voice"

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

// Option is one numbered answer.
type Option struct {
	N     int    `json:"n"`
	Label string `json:"label"`
}

// Risk is a risk rule that a call matched.
type Risk struct {
	Rule string `json:"rule"`
	Why  string `json:"why"`
}

// Prompt is what a blocked agent waits on. With Open false it is gone.
type Prompt struct {
	Type      string   `json:"type"`
	Window    string   `json:"window"`
	Open      bool     `json:"open"`
	Kind      string   `json:"kind"`
	Summary   string   `json:"summary"`
	Lines     []string `json:"lines"`
	Options   []Option `json:"options"`
	Actions   []string `json:"actions"`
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
	Type  string         `json:"type"`
	ReqID string         `json:"req_id"`
	OK    bool           `json:"ok"`
	Error *Fault         `json:"error"`
	Data  map[string]any `json:"data"`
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
