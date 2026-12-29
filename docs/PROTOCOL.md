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
First frame. `{type, v:1, bridge:"0.1.0", tuios:{connected, version, human}, voice:{tts, stt, engine}, demo}`.
`human` is false when the daemon refused a presence (the game was started from inside a pane); then `respond` is not available.

### `world`
The whole structure. Sent after `hello` and after every structural change (coalesced to at most 4 a second).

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

`since` is when the agent's own session began; `People.age_of` turns it into years. `display_name` may be empty: show `name` then. Where both exist show both.

`state` is one of `working needs_input idle done errored limit_reached unknown`. `context_percent` is -1 when unknown.
`avatar` is an id in `game/characters/roster.json` and `voice` a speaker of the voice engine that fits it. Both are stable for a window.

A session may also carry what TUIOS knows about the work in it. Every key is left out when there is nothing:

```json
{"branch":"feat/retry","base":"main","group":"add-retry","dirty":true,"worktree":true,
 "tasks":[{"id":"t3","title":"Retry on 502","state":"doing","window":"b06e9efe-…","by":"planner"}],
 "ports":[{"port":3000,"window":"b06e9efe-…","program":"vite"}]}
```

`group` is the fan that the session is one attempt of: rooms of one group carry the same banner. A task's `state` is `todo`, `doing`, `review`, `done` or `dropped`.
`window` and `by` may be empty. At most 24 tasks and 12 ports.

A window may also carry `branch` (when it differs from the session's), `checkpoints` (how many there are), `recording:true`,
`hold:{by, reason, since}` (somebody asked the others to keep their hands off this pane), and `command:{line, exit, ended}` (the last one that finished in a shell).

### `command`
A command finished in a pane. `{type, window, line, exit, ms, at}`. The desk bell rings, or thuds when `exit` is not 0.

### `manager`
The manager, sent after `hello` and on every change. `{type, mode:"ask"|"agent"|"builtin"|"off", window, name, pronouns, avatar, voice, harness, state, choices:[{id,label,installed,signed_in}]}`.
`window` is `manager` in every request about them, whatever pane they are in. `choices` is there while `mode` is `ask`.

### `manager_says`
`{type, id, text, spoken, reply_to, urgency:"low"|"normal"|"high", at}`. A line for the person. Fetch the voice with `tts` (`window:"manager"`). `reply_to` is the `req_id` of a `say`.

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

### `prompt`
What a blocked agent is waiting on; sent when it blocks, when it changes and on `peek`.
`{type, window, open, kind:"approval"|"question"|"plan"|"auth", summary, lines:[…], options:[{n,label}], actions:["approve","approve_always","deny","choose","text"], prompt_id, request_id, risk:[{rule,why}], can_answer, why_not}`.
`open:false` means that it is gone.

### `prompt_status`
Progress of something you said. `{type, req_id, window, status:"queued"|"taken"|"working"|"answered"|"stalled"|"failed", detail}`

### `answer`
`{type, req_id, window, question, text, spoken, at}`. `req_id` is that of the `say` or `read_answer`. `spoken` is a short, speakable version.

### `transcript`
Speech to text of what you said. `{type, req_id, text, error}`

### `result`
`{type, req_id, ok, error:{code, message}|null, data}` for every request that carries a `req_id`.

### `notice`
`{type, level:"info"|"warn"|"error", text}`: bridge status for the HUD (daemon lost, voice model downloading with `progress` 0-1).
It may also carry `tuios {connected, version, human}` and `voice {tts, stt, engine}`, which replace the values of `hello`.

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
| `voice_end` | `req_id, action:"transcribe"\|"cancel"` | gives `transcript`. The game then sends `say` itself |
| `tts` | `req_id, window, voice, text, purpose:"mail"\|"reply"\|"status"\|"announce"` | gives a speech frame. `voice` -1 = the window's own, -2 = the announcer. The bridge turns markdown, paths and code into speakable text and shortens it |
| `peek` | `window` | gives `prompt` |
| `respond` | `req_id, window, action, value, prompt_id, request_id, risk_ack:[rule…]` | answers the open prompt as the person |
| `read_answer` | `req_id, window` | gives `answer` with the last finished answer |
| `term` | `window, data` | raw bytes typed into the pane, for the in-game terminal |
| `interrupt` | `req_id, window` | presses Escape in the pane |
| `look_set` | `req_id, session, look, preview` | merges a partial look. `null` as a value takes a key back to the theme's own. `preview:true` is not saved and not sent back |
| `look_undo` | `req_id, session` | takes back the last change |
| `name_set` | `req_id, window, display_name, title, pronouns, locked` | the person's own choice; only the keys that change. `locked` (true or false) keeps the manager from changing it |
| `manager_set` | `req_id, manager` | a partial `manager` config, also the answer to `mode:"ask"`: then `mode` and `harness` together |

`say`, `voice_begin` and `tts` take `window:"manager"`. The person's place goes along as `here:{session, window}` so that "this room" and "her" mean something.

## Fixtures

`game/dev/fixtures/*.json` replays a session without a bridge: `{"timeline":[{"t":0.0,"msg":{…}}, …], "audio":{"exact spoken text":"res://…wav"}}`.
`t` is in game seconds, so a movie render is deterministic. The fixture client answers `tts` from `audio`, or with synthetic babble and matching visemes.
