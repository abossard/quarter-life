package manager

// Status is the `manager` message.
type Status struct {
	Type     string `json:"type"`
	Mode     string `json:"mode"`
	Window   string `json:"window"`
	Name     string `json:"name"`
	Pronouns string `json:"pronouns"`
	Avatar   string `json:"avatar"`
	Voice    int    `json:"voice"`
	Harness  string `json:"harness"`
	// State is one of the states of an agent.
	State string `json:"state"`
	// Detail says in words what holds the manager up, or is empty.
	Detail  string   `json:"detail"`
	Choices []Choice `json:"choices,omitempty"`
	// Settings is the rest of what the settings page of the game shows. A manager_set may carry the same keys.
	Settings PageSettings `json:"settings"`
}

// PageSettings is what the person can change about the manager and what Status does not say already.
type PageSettings struct {
	Model        string `json:"model"`
	Effort       string `json:"effort"`
	Personality  string `json:"personality"`
	Language     string `json:"language"`
	SpeaksUp     string `json:"speaks_up"`
	Instructions string `json:"instructions"`
	MayRestyle   bool   `json:"may_restyle"`
}

// Choice is an agent that can be hired.
type Choice struct {
	ID        string `json:"id"`
	Label     string `json:"label"`
	Installed bool   `json:"installed"`
	// SignedIn is yes, no or unknown.
	SignedIn string `json:"signed_in"`
}

// Says is the `manager_says` message.
type Says struct {
	Type    string `json:"type"`
	ID      string `json:"id"`
	Text    string `json:"text"`
	Spoken  string `json:"spoken"`
	ReplyTo string `json:"reply_to"`
	Urgency string `json:"urgency"`
	At      int64  `json:"at"`
}

// LookChange is the `look` message.
type LookChange struct {
	Type    string `json:"type"`
	Session string `json:"session"`
	Look    Look   `json:"look"`
	By      string `json:"by"`
	Rev     int    `json:"rev"`
}

// GuideTo is the `guide_to` message.
type GuideTo struct {
	Type    string `json:"type"`
	Session string `json:"session"`
	Window  string `json:"window"`
}

// Notice is the `notice` message.
type Notice struct {
	Type  string `json:"type"`
	Level string `json:"level"`
	Text  string `json:"text"`
}

// MessageType is the type of the message, as the bridge's own messages have it.
func (Status) MessageType() string     { return "manager" }
func (Says) MessageType() string       { return "manager_says" }
func (LookChange) MessageType() string { return "look" }
func (GuideTo) MessageType() string    { return "guide_to" }
func (Notice) MessageType() string     { return "notice" }
