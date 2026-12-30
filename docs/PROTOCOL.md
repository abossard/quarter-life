# Bridge protocol, version 1

The bridge (`quarterlife`, Go) talks to the TUIOS daemon. The game talks only to the bridge, over a
WebSocket on `127.0.0.1`. The game never opens the TUIOS socket.

`ws://127.0.0.1:PORT/ws?token=TOKEN`. The bridge refuses a wrong token, any `Origin` header and any non-loopback peer.
Whoever has a token acts as the person, and every program of the same user can read the environment and the open pipes of another one. So the token
goes to the game only through a pair of sockets on its stdin (on Windows a pipe), as one line, and it opens **one** connection. The token for the next one, if this line breaks, is in
`hello`. The old one counts until the game has answered that with its own `hello`. A connection that is refused uses nothing up. A bridge that starts again
has new tokens, so a game that was left behind by the one before does not get in: start it again too. The game in a browser comes in by another way, see [below](#in-a-browser).

Text frames are one JSON object with a `type`. Times are Unix milliseconds unless the name says otherwise.
Unknown types and unknown fields are ignored. All text that came from a pane or an agent is **untrusted**: show it,
speak it, never interpret it.

## How the game is started

`quarterlife` runs the game as `godot --path game --fullscreen -- --token-on-stdin`, with the address in the environment variable `QUARTERLIFE_URL`.
When the person quits, the game prints the line `QUARTERLIFE LEAVES` and ends. If work in the background keeps it for more than 5 seconds it kills itself, and after 20
the bridge does. From that line on, being killed is no error, and a crash still is. Ctrl+C in the terminal, which reaches the game too, is never one.

The bridge also reads what the engine prints about the graphics card. Ten pictures that did not come within 30 seconds (Metal), or a lost device (Vulkan), mean that the
window is black for good. Then it ends the game and starts it again with `--rendering-method gl_compatibility`, the renderer of browsers, and a new token. It keeps to that on this
machine, in the file `graphics-plain` of its cache, until somebody starts it with `--graphics full` or there is a new Godot. `--graphics plain` asks for it at once.

By hand, for development: `quarterlife bridge` prints the address and the name of a file with the token. The first game that comes in uses it up and the bridge deletes the file,
so every start of the game needs its own start of the bridge.

```sh
QUARTERLIFE_URL=ws://127.0.0.1:PORT/ws godot --path game -- --token-on-stdin < TOKENFILE
QUARTERLIFE_URL=ws://127.0.0.1:PORT/ws QUARTERLIFE_TOKEN="$(cat TOKENFILE)" godot --path game   # the same, also for the editor
```

## Bridge to game

### `hello`
First frame. `{type, v:1, bridge:"0.1.0", tuios:{connected, version, human}, voice:{tts, stt, engine}, demo, now, token}`.
`token` opens the next connection after this one. It is no news for the rest of the game, and it appears in no log.
`human` is false when the daemon refused a presence (the game was started from inside a pane); then `respond` is not available.
`now` is the clock of the bridge, for everything here that has a time.
With `demo:true` some of the people have a past that is made up: their `since` and `state_since` lie back by hours or days, because a demo
has no days to wait until somebody is old or asleep. Everything else in it happens when it says so, and without `demo` no time is ever made up.
`recorded:true` never comes from a bridge. It is how a [fixture](#fixtures) says that nobody is at the other end: no TUIOS, no agent, and nobody who hears. The game then says so
where it would speak of the person's own sessions, opens no microphone, and lets the keys for speaking open the box for writing.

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
 "avatar":"medical_female_02","voice":217,"display_name":"Petra Greenlight","title":"Keeper of Flaky Tests","pronouns":"she/her",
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
The manager, sent after `hello` and on every change. `{type, mode:"ask"|"agent"|"builtin"|"off", window, name, pronouns, avatar, voice, harness, state, detail, choices:[{id,label,installed,signed_in}],
settings:{model, effort, personality, language, speaks_up, instructions, may_restyle}}`.
`window` is `manager` in every request about them, whatever pane they are in, and in `prompt` and `screen` too. `choices` is there while `mode` is `ask`.
`settings` is the rest of what the settings page shows; `manager_set` takes the same keys. Without `may_restyle` the manager changes a room only when the person asks for it.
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
with SGR colour already resolved to 24-bit (`38;2;r;g;b`), nothing else. One character carries at most four marks; the rest of a longer
stack is left out. What takes a cell stays, so that the columns are right: blanks of every kind and the private characters that prompts
use as icons. What joins emoji into one stays too, and what keeps two letters of an Indian script apart; other characters that nobody can
see are left out.

### `mail`
An agent, the person or tuios left a message.
`{type, id, session, thread, reply_to, kind:"message"|"notice"|"ask"|"reply", from:{kind:"agent"|"human"|"system"|"remote", window, name}, to:{kind, window, name}|null, subject, text, at}`
For the manager `window` is `manager`, and for what lies in the mailbox of their own office `session` is empty.

### `prompt`
What a blocked agent is waiting on; sent when it blocks, when it changes and on `peek`.
`{type, window, open, kind:"approval"|"question"|"plan"|"auth", summary, lines:[…], options:[{n,label,lasting}], actions:["approve","approve_always","deny","choose","text"], always:[…], prompt_id, request_id, risk:[{rule,why}], can_answer, why_not}`.
`open:false` means that it is gone.
`prompt_id` stands for everything that is to be read and pressed here: the lines, the options, the actions, the risks. When one of them is another one, so is the `prompt_id`, and then it is another prompt, which has to be read anew.
A `request_id` alone does not say that, because what is held under it can change. `prompt_id` is made by the bridge. It is not the one of TUIOS, which the bridge keeps for itself.
Without `can_answer` nobody can say yes from here: the prompt cannot be shown whole, TUIOS cannot tell whether it is whole, or it does not know how to answer it or how to say yes to it. `why_not` says which. `actions` is then empty, or holds `deny` alone: turning down what one cannot read is always right.
A `why_not` is to be shown whenever there is one.
`approve_always` allows this and everything like it from now on, in the agent's own settings or as a rule of TUIOS. `always` says what that covers, one line for each rule, or for a dialog on the screen the words of its option. The last of `lines` say it too when TUIOS holds the prompt.
It is always whole: `approve_always` is there only when that can be kept, and when all that it covers can be told. Show it, and ask once more, before it is sent.
`lasting` marks an option that may allow more than this one time ("Yes, and don't ask again for…"), or of which the bridge cannot tell that it does not. It is asked about once more in the same way. It is left out otherwise.

### `prompt_status`
Progress of something you said. `{type, req_id, window, status:"queued"|"taken"|"working"|"answered"|"stalled"|"failed", detail}`

### `answer`
`{type, req_id, window, question, text, spoken, at}`. `req_id` is that of the `say` or `read_answer`. `spoken` is a short, speakable version.

### `transcript`
Speech to text of what you said. `{type, req_id, text, error}`

### `result`
`{type, req_id, ok, error:{code, message}|null, data}` for every request that carries a `req_id`.
`data` is an object, or for `look_set`, `look_undo`, `name_set` and `manager_set` what came of it: `{room, look, rev}`, `{display_name, title, pronouns, locked}`, or the whole `manager`.
Codes that say more than that it failed: `nobody_hired` (no agent sits at the manager's desk, so there is nothing to watch or interrupt), `manager_off`, `no_voice`, `no_daemon`, `not_human`, `prompt_changed`, `prompt_open`.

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
| `hello` | `v, client` | the answer to the bridge's `hello`, never before it: it ends the token that opened this connection. Whatever comes earlier is ignored |
| `watch` | `windows:[id…]` | replaces the set of panes whose `screen` is sent. At most 24. The first in the list are refreshed fastest |
| `say` | `req_id, window, text` | queues the text as a prompt from the person. Then `prompt_status`, then `answer` |
| `voice_begin` | `req_id, window, rate:16000` | then binary frames `QLM1` + s16le mono |
| `voice_end` | `req_id, action:"transcribe"\|"say"\|"cancel"` | gives `transcript`. With `transcribe` the game sends `say` itself, after the person looked at it. With `say` the bridge hands the words on at once, to the manager or to the agent of `voice_begin`, and the one `result` is that of the `say` |
| `tts` | `req_id, window, voice, text, purpose:"mail"\|"reply"\|"status"\|"announce"` | gives a speech frame. `voice` -1 = the window's own, -2 = the announcer. For the lines of others too the names of the keep are pronounced right. The bridge turns markdown, paths and code into speakable text and shortens it |
| `peek` | `window` | gives `prompt` |
| `respond` | `req_id, window, action, value, prompt_id, request_id, risk_ack:[rule…]` | answers the open prompt as the person. `prompt_id` and `request_id` are those of the prompt that the person sees, and `risk_ack` the risks that they saw and agreed to: every action but `deny` needs all of them. When another prompt is open by now, nothing is pressed and the `result` has the code `prompt_changed` |
| `read_answer` | `req_id, window` | gives `answer` with the last finished answer |
| `term` | `window, data` | raw bytes typed into the pane, for the in-game terminal |
| `interrupt` | `req_id, window` | presses Escape in the pane. Not while the agent waits for an answer, because Escape would be one: then the `result` has the code `prompt_open` |
| `look_set` | `req_id, session, look, preview` | merges a partial look. `null` as a value takes a key back to the theme's own. `preview:true` is not saved and not sent back |
| `look_undo` | `req_id, session` | takes back the last change |
| `name_set` | `req_id, window, display_name, title, pronouns, locked` | the person's own choice; only the keys that change. `locked` (true or false) keeps the manager from changing it |
| `manager_set` | `req_id, manager` | a partial `manager` config, also the answer to `mode:"ask"`: then `mode` and `harness` together |

`say`, `voice_begin`, `tts`, `watch`, `peek`, `respond`, `term` and `interrupt` take `window:"manager"`. The answer to such a `say` is a `manager_says`, not an `answer`. The person's place goes along as `here:{session, window}` so that "this room" and "her" mean something.

## In a browser

The same game, exported for the web, in a page. There are two uses, and both serve the same folder, the **web pack**:

- **Demo**: the pack on any static host. It plays a fixture, knows no bridge, and says on the page that the evening is recorded. Nobody hears there, so among its keys the page
  names `T` for writing, and `V` for talking only when a bridge serves it.
- **Live**: `quarterlife --browser` serves the pack on `127.0.0.1` and opens it. No Godot is needed on the machine.

### The web pack
Made by `tools/web.sh DIR`. Only static files, no secrets: `index.html`, `page.css`, `play.js`, `programs.js` (ours), `engine.js` (Godot's), `licences.txt` (whose all of it is), and
`pack.json` with the large files in parts. Each part is a gzip stream of `piece` bytes of the file, the last one of the rest:

```json
{"version":"4128b32","piece":20971520,"args":["--fixture=res://dev/fixtures/evening.json"],
 "files":[{"name":"index.wasm","type":"application/wasm","bytes":32012415,"parts":[{"path":"p/index.wasm.0.bin","bytes":9595792}]}]}
```

The page loads the parts, shows how much has arrived, puts them together and starts the engine. `args` are the arguments of the game when
nobody gives it a bridge.

`"programs":{"path":"p/programs.….bin","bytes":…}` is there when a visit before this one wrote down which programs the graphics card has to make (gzip, one JSON):
`{"context":{…},"first":800,"lines":["…"],"texts":[[0,1,…]],"programs":[[0,1],[0,2,"35980 out_xform …"]]}`. A text is a list of lines, a program its vertex and fragment text and what it sends
back. `programs.js` has the browser make them side by side: the `first` ones while the parts still arrive, the others, one now and then, after the game has printed
`QUARTERLIFE OPEN`. Never more than a dozen are in the making at once: the engine waits behind all of them, and a browser gives up on a graphics card that does not
answer for long. A minute after the last part has arrived the castle opens in any case. When the graphics card gives up all the same (`webglcontextlost`), the page says so,
and the next visit in that tab goes without this and with `--quality=low`. `engine.js`, mended for it, gets the finished one when it asks for these texts. What is not in the list, or wrong for this graphics card, is made
when it is needed, as ever. So an old list is no harm, only slower.
One list has to do for all machines, so all have to ask for the same: `programs.js` hides the extension for headsets (`OVR_multiview2`) from the engine, which writes other texts where it is missing, as on a Mac. It also writes the number of lights that a Mac's
smaller blocks of data allow (`MAX_LIGHTS`) into the list.
`PROGRAMS=FILE node tools/web/visit.js PACK OUT` writes the list, `PROGRAMS=FILE tools/web.sh DIR` packs it.

### Keys, the mouse and the microphone
A browser keeps some of what a person does for itself, and the engine does not say so. What the game does about it is in `game/ui/web_mouse.gd` and `game/player/voice_recorder.gd`:

- **The mouse** is handed over only after a fresh click or key, and for 1.3 seconds after Escape not at all. So the game asks again with each key press, and the plate that wants a click comes only when somebody needs it. Who
  clicks twice in vain, or presses three keys in vain, reads that the arrow keys look around. At a terminal the mouse is free, so every key arrives there, Escape too.
  Firefox can hand it over after a panel has opened, and then gives no key to the page while Escape is down; the game gives such a mouse back at once.
- **Escape** lets go of the mouse, and the page never sees that key. The game then presses it once more for itself, so it does what the screen says.
  Not so while the browser asks for the microphone: Firefox takes the mouse for that question and leaves the keyboard with the page.
- **The window** can lose the keyboard while keys are down. The engine tells a program so, but not a page. The game listens for `blur` and `focus` of the page and passes them on as the engine would: then every key is up, and nobody records.
- **A held key** repeats, and after each repeat Chrome puts the next picture before everything else. Where a picture takes longer than a repeat, nothing else would have its turn until the key is up: no word of the bridge, and no
  microphone for the key that asks for it. So while a key repeats, `play.js` lets the engine ask for its next picture only after the other work had a turn.
- **The microphone** is asked for when a talk key goes down the first time, and the answer may come long after that key is up. `play.js` therefore stands between the engine and `getUserMedia`, as `window.Ear`:

| | |
|---|---|
| `Ear.listen(on)` | the game says that it listens now, or that it does not. Without it nothing stays open: a late yes is closed at once and never gets to the engine. All who listen share one microphone, so the game says that it does not when the last of them has stopped for 0.2 seconds |
| `Ear.state` | `''` closed, `opening`, `asking` (the browser's question is on the screen), `on`, `refused`, `none` (there is no microphone), `broken` (there is one, and it does not open), `gone` (it was pulled out or forbidden while it was on: the engine hears silence, and the next key asks for a new one) |

### The bridge as a web server
Only with `--browser`. It listens on `127.0.0.1` alone, and every answer except `/bridge.json`, `/enter` and `/ws` is a file of the pack.

| Request | Answer |
|---|---|
| `GET /…` | files of the pack, without directory listings, never anything outside of it, nothing whose name starts with a dot |
| `GET /bridge.json` | `{"bridge":"0.1.0","demo":false}`: how the page knows that somebody lives behind it. A static host has no such file. `demo` is the same as in `hello`: the crew is made up, and the page says so instead of "your own TUIOS" |
| `POST /enter`, the body is the key, or the token that this tab has | `{"token":"…"}`, or `{"error":"…","message":"…"}` |
| `GET /ws?token=…` | the WebSocket |

**Coming in**

- `quarterlife` opens `http://127.0.0.1:PORT/?NEW#KEY`. A fragment never leaves the browser, so neither a server nor a log sees it. `NEW` means nothing and is another one each time: when only the fragment changes, in a tab
  that has the page open, a browser loads nothing. The page removes both from the address at once and trades it at `/enter`. It keeps the token in `sessionStorage`, so a reload of the tab works.
- The key works once and for two minutes. A used key says so on the page, and `quarterlife` prints a new address when the person presses Enter in its terminal.
- **Every** load of the page asks `/enter` before it loads the large files: with the key if the address has one, else with the token that it kept.
  The token in the answer replaces the one that it kept. The token of the load before ends when the new one opens its first line, not earlier, so a reload in the middle of a reload locks nobody out.
- When `/enter` refuses, `message` is what the page shows, and it forgets its token. `error` is `used` (410, somebody brought this key before), `late` (410, the key is older than two minutes),
  `moved` (410, the game goes on in another tab) or `unknown` (401, for example a page of an earlier start of the bridge).
- A key that is brought a second time within its two minutes was read by somebody else, or clicked twice. Nobody can tell which, so everybody is out: all tokens end, the game that runs is closed with 4003 and nothing
  that it sends from then on counts, and the terminal says so. A new address helps the person, and nobody else.
- The page gets `--bridge=ws://HOST/ws` and `--token=…` as arguments of the game. `hello` carries the same token once more, because here it opens every line until a newer load takes its place.

**One game at a time.** The newest tab gets the seat. The old one is closed with 4001 at the moment when the new one opens its line, and its token ends with that, so the two cannot fight for it.
Closing the tab ends neither the bridge nor TUIOS. The bridge ends with Ctrl+C in its terminal.

| Close code | Means | The game |
|---|---|---|
| 1001 | the bridge ends | stops calling |
| 4001 | the game goes on in another tab | stops calling |
| 4003 | this token does not count any more | stops calling |
| any other | the line broke | calls again |

The reason in the close frame is a sentence for the person. A game that calls with a token that does not count gets a line that is closed at once with one of these codes, because a page cannot see the status of a refused WebSocket.
Stopping matters: after the bridge has ended, another program can listen on its port, and a page that goes on calling would tell that one what the person says.

**Who is refused, for every request**

- `Host` must be `127.0.0.1:PORT`. That keeps out a foreign page whose name points here. `localhost:PORT` is refused with a sentence that names the right address: a browser also looks for it at `::1`, where another user of the
  machine may listen, and then takes their page and ours for one.
- `Origin` must be `http://` and that same `Host`, for `/enter` and `/ws`, and a request without one is refused there. Elsewhere it may be missing, but not be another one. Without `--browser` the
  old rule holds: any `Origin` is refused.
- What a browser marks as asked for by another site or another port (`Sec-Fetch-Site`) is refused, except for a link that opens the page. So are pages that are loaded ahead (`Sec-Purpose`), which would use the key up, and
  scripts that want to become a service worker (`Service-Worker`), which would outlive the bridge.
- On Linux the bridge asks the system to whom the other end of a connection belongs, and hangs up on every other user of the machine except root, and on whoever has gone before it could ask. This is why the key may stand on a command line there, which everybody can read. If the system does
  not tell, the address is only printed. On macOS it goes to the browser through the stdin of `osascript`, and on Windows other people cannot read a command line.
- Connections that send their request slowly are closed after a few seconds, and with more than 64 at once the one that was quiet the longest goes.

**Headers.** Every answer has `Cross-Origin-Opener-Policy: same-origin`, `Cross-Origin-Embedder-Policy: require-corp`, `Cross-Origin-Resource-Policy: same-origin`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: same-origin`, a `Permissions-Policy` that leaves only the microphone,
no header that lets another origin read anything (no CORS), no cookie (those go to every port of the machine), and this policy, so the page has **no inline script or style**:

```
default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self'; connect-src 'self' ws://HOST; style-src 'self'; font-src 'self';
img-src 'self' data: blob:; media-src 'self' blob:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'
```

`blob:` is there because Godot makes the picture of a mouse pointer that way. It is not allowed for scripts. Files are kept by the browser but asked for each time (`no-cache` with an `ETag`), so a reload loads nothing again and a new pack is
seen at once. `/enter`, `/bridge.json` and every refusal are `no-store`.

**The port** decides what the browser remembers for the page: settings, the permission for the microphone, the token of a tab. So it is drawn once, between 20000 and 32767, and remembered in `browser-ports.json` in the cache folder.
A second `quarterlife` of the same person beside the first gets a second port that it also keeps. If any other program sits on the port, the bridge says so and leaves that port for good: whoever listens there is, for the browser, the same page as ours was, with
its settings and its microphone. The address in the terminal is the only true one, and an old tab should be closed.

**With `--fixture NAME`** the pack is served without a bridge: no `/bridge.json`, no key, no token, and `args` in `pack.json` name that fixture.

**What this does not protect from**

- Programs of the same person. They can read the key on the command line and be faster (then the page says that the key was used, and the terminal too), and they can read the files of the browser, where the token of a tab lies.
- A program, also one of another user, that sat on the port between two starts while the browser looked there once. Any web page can make a browser look there, with one click of the person. The program can leave a service worker
  behind, which the browser then trusts as part of our page, and which gets the next key. Whoever uses the machine can see which port it is. If the program still sits there at the next start, the bridge notices and moves.
- A bridge that is killed or crashes says no goodbye, so the page goes on calling, and tells the next program on that port what the person says.
- Extensions of the browser that may read every page.

What a browser cannot do, the game leaves away: it does not end the bridge, and it has no other way to TUIOS than the socket.

## Versions of TUIOS

The bridge works with TUIOS 0.13.3 and with later ones. It does not look at the version: it asks for what it wants, and does without what the daemon says it does not know.
A parameter that the daemon may lack is given as `tuios.Optional(…)`. When it is refused by name it is left out from then on, until the daemon comes back. A parameter that guards something is only optional where the
bridge has just looked itself, and `human_nonce` never is. Every other refusal is said once, in the terminal of the bridge, and when a room cannot be read the game gets a `notice`.
`quarterlife doctor` says what is missing. In the messages above that is, with 0.13.3:

- `hold` of a window is missing, and `held_by` is always empty.
- `branch` of a window is missing, also when it is on another branch than its session.
- `prompt`: an edit of a file comes as the dialog on the agent's screen, not as a held request with a `request_id`. TUIOS gives only the last lines of a dialog and
  does not say so. The bridge reads the rest from the screen, and once more before it sends an answer. When it does not find where the dialog begins there, because it is higher than its pane or drawn in a way
  that the bridge does not know, only `deny` is possible from the game. A question of Claude Code has no action `text`: "Type something else" is one of the `options`, and after it the person types into the terminal (`term`).
- `process` of a window is what TUIOS last saw in the foreground, up to four seconds late. Its `cmdline` is only the name, unless the shell marks its commands. A script in a shell without marks may be missing.
- `prompt_status` and `answer` are the same, but come from the queue, the state and the transcript of the agent. An answer that cannot be told from an earlier one is not given: `failed` then says to look at the screen.
- The manager leaves no mail ([MANAGER.md](MANAGER.md)).

## Fixtures

`game/dev/fixtures/*.json` replays a session without a bridge: `{"timeline":[{"t":0.0,"msg":{…}}, …], "audio":{"exact spoken text":"res://…wav"}}`.
`t` is in game seconds, so a movie render is deterministic. The fixture client answers `tts` from `audio`, or with synthetic babble and matching visemes.
A film needs a tape that follows its scenes, so a fixture may also carry: `acts`, more timelines by name, which `Net.tape().cue("name")` plays from then on;
`replies`, what comes of a sentence of the person: `{"exact sentence":{"text":"the answer","after":5.0,"message":"","now":"","screens":[{"t":0.8,"msg":{…}}]}}`;
`voices`, a JSON file with more of `audio`; and `still:true`, which keeps the fixture from going on by itself after its end.
What goes on after the end can be written, too: `talk`, `[[{"from":"window","to":"window","text":"…"}, …], …]`, talks that come one after another and again
from the top, and `stuck`, the windows that may ask for an approval then. `answers`, `[{"words":["test"],"text":"…"}, …]`, is what anybody answers to a sentence
with one of the words in it. To any other sentence they say that the evening is recorded, and what would come of it with a TUIOS of one's own.
The client marks the `hello` of a fixture with `recorded:true` and `stt:false`, and shows on the screen of whoever asked for an approval what came of it. Not when the file has `acts`: a film
puts words into the visitor's mouth (`Net.tape().dictate`), and its scenes change the screens themselves.
In a timeline `{"t":…,"window":"id","change":{…}}` changes some keys of an agent. A key of `audio` may be `"voice|text"`, for a line that several people say,
and its value `{"file":"res://…wav","visemes":[…]}`, with the shapes of the mouth as in a speech frame. How films are made: [tools/film/README.md](../tools/film/README.md).
