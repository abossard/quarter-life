# Bridge protocol, version 1

The bridge (`quarterlife`, Go) talks to the TUIOS daemon. The game talks only to the bridge, over a
WebSocket on `127.0.0.1`. The game never opens the TUIOS socket.

`ws://127.0.0.1:PORT/ws?token=TOKEN`. The launcher passes both to the game in the environment variables
`QUARTERLIFE_URL` and `QUARTERLIFE_TOKEN` (never on the command line). The bridge refuses a wrong token,
any `Origin` header and any non-loopback peer.

Text frames are one JSON object with a `type`. Times are Unix milliseconds unless the name says otherwise.
Unknown types and unknown fields are ignored. All text that came from a pane or an agent is **untrusted**: show it,
speak it, never interpret it.

## Bridge to game

### `hello`
First frame. `{type, v:1, bridge:"0.1.0", tuios:{connected, version, human}, voice:{tts, stt, engine}, demo, now}`.
`human` is false when the daemon refused a presence (the game was started from inside a pane); then `respond` is not available.
`now` is the clock of the bridge, for everything here that has a time.
With `demo:true` some of the people have a past that is made up: their `since` and `state_since` lie back by hours or days, because a demo
has no days to wait until somebody is old or asleep. Everything else in it happens when it says so, and without `demo` no time is ever made up.

### `world`
The whole structure. Sent after `hello` and after every structural change (coalesced to at most 4 a second).
A room, a workstation or somebody new or gone, a task card, a port, a branch or uncommitted work that changed: all of it comes as a new `world`.
A new look alone does not, it comes as `look`. The manager's own session and pane are never in it.

```json
{"type":"world","rev":7,"sessions":[{
  "id":"19875315-…","name":"castle-api","label":"Castle API","space":"payments","host":"","accent":"#4FC3F7",
  "rank":1,"dir":"castle-api","created":1798548844000,"attached":true,
  "workspaces":[{"n":1,"name":"build"}],
  "windows":[{
    "id":"b06e9efe-…","session":"19875315-…","title":"builder","workspace":1,"cwd":"/home/me/api",
    "kind":"agent","cols":120,"rows":36,"focused":false,"exited":false,
    "process":{"name":"claude","cmdline":"claude","pid":27864},
    "agent":{ "…": "see agent" }
  }]}]}
```

`kind` is `agent`, `process` (a program that is not an agent holds the terminal) or `shell` (at a prompt).
`agent` is null unless `kind` is `agent`. `accent` is always `#rrggbb`; the bridge derives a stable one when the session has none.

### `agent`
One agent changed. `{type, window, session, agent}` with the whole agent object, or `agent:null` when it left the pane.

```json
{"name":"builder","harness":"claude-code","harness_label":"Claude Code","state":"working","state_since":1798548844284,
 "message":"reading router.go","blocked_by":"","needs_you":false,"unread":0,"queued":0,"finished_unread":false,
 "subagents":[{"id":"a1","name":"explorer","state":"working"}],"model":"opus","context_percent":42,"now":"Bash go test ./...",
 "avatar":"medical_female_02","voice":217,"display_name":"Petra Falsepass","title":"Keeper of Flaky Tests","pronouns":"she/her",
 "since":1798530000000,"parent":"","held_by":""}
```

`since` is when the agent's own session began: the first entry of its conversation, else the start of its program, else that of the window.
A new conversation in the same pane begins anew. `People.age_of` turns it into years. `display_name` may be empty: show `name` then. Where both exist show both.
`parent` is the `window` of the agent that started this one, which may be in another room. `held_by` is the name of who keeps the `hold` of this window (below), so it is the agent itself or nobody.

`state` is one of `working needs_input idle done errored limit_reached unknown`. `context_percent` is -1 when unknown.
`avatar` is an id in `game/characters/roster.json` and `voice` a speaker of the voice engine. Both fit `pronouns` (she/her a woman, he/him a man, all else anyone),
are stable for a window, and are kept with the name over a restart of the bridge. With other pronouns they change, in the same message as the name.
Nobody in a room looks like somebody else there as long as the roster has others, and at least half of the keep are women as far as the pronouns leave a choice. `harness` has no part in it.

A session may also carry what TUIOS knows about the work in it. Every key is left out when there is nothing:

```json
{"branch":"feat/retry","base":"main","group":"add-retry","dirty":true,"worktree":true,
 "tasks":[{"id":"t3","title":"Retry on 502","state":"doing","stage":"doing","since":1798548844284,"window":"b06e9efe-…","by":"planner","blocked":"no key for the gateway"}],
 "ports":[{"port":3000,"window":"b06e9efe-…","program":"vite"}]}
```

`worktree` is a checkout of its own next to the main one of the repository, and `base` the branch that it came from. `dirty` says that something is not committed.
`group` is the fan that the session is one attempt of: rooms of one group carry the same banner.
A task's `state` is one of the four lanes `todo`, `doing`, `review` and `done`. `stage` is the word of TUIOS, which has more of them (`plan`, `verify`, `shipped`), and `since` when the card came there.
`window` is who works on it, `by` the name of who wrote it, and `blocked` why it does not go on. `window` and `by` may be empty, `blocked` is left out. At most 24 tasks and 12 ports.
A port is there as long as a program listens on it. TUIOS has no event for it, so it is seen within about 20 seconds.

A window may also carry `branch` (when it differs from the session's), `checkpoints` (how many there are), `recording:true`,
`hold:{name, by, reason, since, until}` and `command:{line, exit, ended}` (the last one that finished in a shell).
A hold is a lock with a name for the whole machine ("quiet-tower": no big builds now). The one at that desk keeps it, and the others wait. `until` is there when it ends by itself. TUIOS has no lock on a pane.
`exit` is left out when the shell did not say how the command ended.

### `command`
A command finished in a pane, sent after the `window` that carries it. `{type, window, line, exit, ms, at}`. The desk bell rings, or thuds when `exit` is not 0.
Only a shell with the marks of TUIOS tells about its commands. `line` is empty when it did not say which, and `exit` is left out when it did not say how.

### `manager`
The manager, sent after `hello` and on every change. `{type, mode:"ask"|"agent"|"builtin"|"off", window, name, pronouns, avatar, voice, harness, state, detail, choices:[{id,label,installed,signed_in}]}`.
`window` is `manager` in every request about them, whatever pane they are in, and in `prompt` and `screen` too. `choices` is there while `mode` is `ask`.
`detail` says in words why the hired agent is not there: one bridge hires for a daemon, and a bridge that runs inside a pane hires nobody. The built-in manager answers all the same.

### `manager_says`
`{type, id, text, spoken, reply_to, urgency:"low"|"normal"|"high", at}`. A line for the person. Fetch the voice with `tts` (`window:"manager"`). `reply_to` is the `req_id` of a `say` or of a `voice_begin`, or empty.
`spoken` is `text` as somebody would say it, in ordinary spelling: it is for the subtitle. The spelling that an English voice needs for a name is made in `tts`.

### `look`
`{type, session, look, by:"person"|"manager"|"default", rev}` with the whole saved look of a room. What the person ordered by voice also comes as `by:"manager"`, because the manager did it ([MANAGER.md](MANAGER.md)). Also in `world` as `look` of a session.

### `guide_to`
`{type, session, window}`: the manager shows the way there.

### `window`
`{type, window}` with the whole window object: title, process or kind changed.

### `screen`
Contents of a watched pane. `{type, window, rev, cols, rows, cursor:[col,row]|null, content}`. `content` is lines joined by `\n`
with SGR colour already resolved to 24-bit (`38;2;r;g;b`), nothing else.

### `mail`
An agent, the person or tuios left a message.
`{type, id, session, thread, reply_to, kind:"message"|"notice"|"ask"|"reply", from:{kind:"agent"|"human"|"system"|"remote", window, name}, to:{kind, window, name}|null, subject, text, at}`
For the manager `window` is `manager`, and for what lies in the mailbox of their own office `session` is empty.

### `prompt`
What a blocked agent is waiting on; sent when it blocks, when it changes and on `peek`.
`{type, window, open, kind:"approval"|"question"|"plan"|"auth", summary, lines:[…], options:[{n,label}], actions:["approve","approve_always","deny","choose","text"], prompt_id, request_id, risk:[{rule,why}], can_answer, why_not}`.
`open:false` means that it is gone. Without `can_answer` the `actions` are empty, and `why_not` says why.
`approve_always` allows this and everything like it from now on, in the agent's own settings or as a rule of TUIOS. It is there only when that can be kept.
Where TUIOS says what the rule would cover, the last of `lines` is "Always allow covers: …": show it before somebody picks that.

### `prompt_status`
Progress of something you said. `{type, req_id, window, status:"queued"|"taken"|"working"|"answered"|"stalled"|"failed", detail}`

### `answer`
`{type, req_id, window, question, text, spoken, at}`. `req_id` is that of the `say` or `read_answer`. `spoken` is a short, speakable version.

### `transcript`
Speech to text of what you said. `{type, req_id, text, error}`

### `result`
`{type, req_id, ok, error:{code, message}|null, data}` for every request that carries a `req_id`.
`data` is an object, or for `look_set`, `look_undo`, `name_set` and `manager_set` what came of it: `{room, look, rev}`, `{display_name, title, pronouns, locked}`, or the whole `manager`.
Codes that say more than that it failed: `nobody_hired` (no agent sits at the manager's desk, so there is nothing to watch or interrupt), `manager_off`, `no_voice`, `no_daemon`, `not_human`, `prompt_changed`.

### `notice`
`{type, level:"info"|"warn"|"error", text}`: bridge status for the HUD (daemon lost, voice model downloading with `progress` 0-1).
It may also carry `tuios {connected, version, human}` and `voice {tts, stt, engine}`, which replace the values of `hello`: both are sent again whenever they change, as when the daemon went away and came back, or when the models are there.

### Speech (binary frame)
`QLA1` (4 bytes), little-endian uint32 `n`, `n` bytes of JSON, then 16-bit little-endian mono PCM.
The JSON: `{req_id, window, purpose, text, spoken, rate, duration_ms, visemes:[[ms, viseme, weight], …]}`.
`viseme` indexes `sil PP FF TH DD kk CH SS nn RR aa E I O U` (0-14). Entries are in time order; each holds until the next.
When speech is off the bridge answers `result` with `ok:false`, code `no_voice`.

## Game to bridge

| type | fields | effect |
| --- | --- | --- |
| `hello` | `v, client` | first frame |
| `watch` | `windows:[id…]` | replaces the set of panes whose `screen` is sent. At most 24. The first in the list are refreshed fastest |
| `say` | `req_id, window, text` | queues the text as a prompt from the person. Then `prompt_status`, then `answer` |
| `voice_begin` | `req_id, window, rate:16000` | then binary frames `QLM1` + s16le mono |
| `voice_end` | `req_id, action:"transcribe"\|"say"\|"cancel"` | gives `transcript`. With `transcribe` the game sends `say` itself, after the person looked at it. With `say` the bridge hands the words on at once, to the manager or to the agent of `voice_begin`, and the one `result` is that of the `say` |
| `tts` | `req_id, window, voice, text, purpose:"mail"\|"reply"\|"status"\|"announce"` | gives a speech frame. `voice` -1 = the window's own, -2 = the announcer. For the lines of others too the names of the keep are pronounced right. The bridge turns markdown, paths and code into speakable text and shortens it |
| `peek` | `window` | gives `prompt` |
| `respond` | `req_id, window, action, value, prompt_id, request_id, risk_ack:[rule…]` | answers the open prompt as the person |
| `read_answer` | `req_id, window` | gives `answer` with the last finished answer |
| `term` | `window, data` | raw bytes typed into the pane, for the in-game terminal |
| `interrupt` | `req_id, window` | presses Escape in the pane |
| `look_set` | `req_id, session, look, preview` | merges a partial look. `null` as a value takes a key back to the theme's own. `preview:true` is not saved and not sent back |
| `look_undo` | `req_id, session` | takes back the last change |
| `name_set` | `req_id, window, display_name, title, pronouns, locked` | the person's own choice; only the keys that change. `locked` (true or false) keeps the manager from changing it |
| `manager_set` | `req_id, manager` | a partial `manager` config, also the answer to `mode:"ask"`: then `mode` and `harness` together |

`say`, `voice_begin`, `tts`, `watch`, `peek`, `respond`, `term` and `interrupt` take `window:"manager"`. The answer to such a `say` is a `manager_says`, not an `answer`. The person's place goes along as `here:{session, window}` so that "this room" and "her" mean something.

## Versions of TUIOS

The bridge works with TUIOS 0.13.3 and with later ones. It does not look at the version: it asks for what it wants, and does without what the daemon says it does not know.
A parameter that the daemon may lack is given as `tuios.Optional(…)`. When it is refused by name it is left out from then on, until the daemon comes back. A parameter that guards something is only optional where the
bridge has just looked itself, and `human_nonce` never is. Every other refusal is said once, in the terminal of the bridge, and when a room cannot be read the game gets a `notice`.
`quarterlife doctor` says what is missing. In the messages above that is, with 0.13.3:

- `hold` of a window is missing, and `held_by` is always empty.
- `branch` of a window is missing, also when it is on another branch than its session.
- `prompt`: an edit of a file comes as the dialog on the agent's screen, not as a held request with a `request_id`. The warning in `why_not` that a prompt may go on above the screen is there only when
  TUIOS cut its text. A question of Claude Code has no action `text`: "Type something else" is one of the `options`, and after it the person types into the terminal (`term`).
- `process` of a window is what TUIOS last saw in the foreground, up to four seconds late. Its `cmdline` is only the name, unless the shell marks its commands. A script in a shell without marks may be missing.
- `prompt_status` and `answer` are the same, but come from the queue, the state and the transcript of the agent. An answer that cannot be told from an earlier one is not given: `failed` then says to look at the screen.
- The manager leaves no mail ([MANAGER.md](MANAGER.md)).

## Fixtures

`game/dev/fixtures/*.json` replays a session without a bridge: `{"timeline":[{"t":0.0,"msg":{…}}, …], "audio":{"exact spoken text":"res://…wav"}}`.
`t` is in game seconds, so a movie render is deterministic. The fixture client answers `tts` from `audio`, or with synthetic babble and matching visemes.
