# The manager, names, looks and people

Four things the owner asked for: a manager who is a real, configurable agent, gives everyone a fitting name and can be
talked to by voice from anywhere; rooms that the manager and the person change while the game runs; a cast that represents
everybody; and people whose age and sleep follow their sessions.

## The manager

The manager runs the keep. They (default: a woman) are an agent like the others, in a TUIOS session of their own, window `manager`,
started by the bridge with TUIOS's `start-agent`. That session is **not** in `world.sessions`. It has a place of its own,
the manager's office on the ground floor, and arrives as the `manager` message.
The session is called `quarterlife`, or `quarterlife-2` and so on when somebody has that name already. The bridge knows its own by id and by window, never by name:
a session that the person called `quarterlife` is a room like any other, and the manager's session may be renamed.

**Consent.** A manager that is a coding agent spends the person's own account. So the first start asks once: which installed
agent to hire, or the built-in manager, which uses no AI. For that the bridge only looks which programs lie in the `PATH`. It runs none of them, and it does not ask TUIOS
(`agent-readiness`), which would run them to see whether somebody is signed in. Until the person has chosen, the built-in one works. The choice is kept in the config and can be changed in the game's settings.

**Built-in manager.** No model, no network. It names people from tables, and understands plain requests about rooms and names
("make this room a greenhouse", "warmer", "call the builder Ada", "who needs me?"). With an agent hired it stays as the fast path
and the fallback: while the agent is busy, blocked, over its limit or gone, the keep still answers.

**Config.** `$XDG_CONFIG_HOME/quarterlife/config.json`. Unknown keys are kept. A broken file is reported with its line and never overwritten.

```json
{"manager":{"mode":"ask","harness":"","command":[],"model":"","effort":"","name":"","pronouns":"she/her",
  "avatar":"business_female_01","voice":-1,"personality":"dry, warm, quietly amused; runs the place like a good stage manager",
  "language":"en","speaks_up":"important","instructions":""},
 "names":{"by":"manager","style":"","keep_real_name_visible":true},
 "people":{"aging":true,"sleep_after_seconds":180},
 "rooms":{"manager_may_restyle":true}}
```

`mode` is `ask` (not chosen yet), `agent`, `builtin` or `off`. `speaks_up` is `never`, `important` or `chatty`: when they talk without being asked.
`harness` is empty until somebody chose one: `agent` without a `harness` or a `command` hires nobody. It is TUIOS's id, such as `claude-code`. The name of the program and the usual short names
(`claude`, `gemini`, `cursor`) mean the same. A name that is not known is refused, because such an agent would start without its rules and our tools: another program goes into `command`.
`command` replaces the harness's own command, for any agent TUIOS can run. It starts with the program itself, not with a shell or a wrapper around a known harness,
because the rules that an agent gets follow the program that runs. When the person chooses another agent in the game, a `command` for the one before goes. A flag in it that lets an agent act without asking is refused, and so is one that would undo what the bridge starts them with.
For a program that the bridge does not know this finds the usual words and no more: what such a program does without asking is then up to the person who chose it.
`names.by` is `manager` or `builtin` (the hired manager then leaves names alone). A value that makes no sense is reported with its line, and its default stands.
With a `harness` or a `command` that makes no sense nobody is hired until it is right: no other agent stands in for the one that was meant.
The file may be edited while the game runs, and may be missing for a moment while an editor writes it. With a file that was broken from the start nobody is hired.

**The message.** `choices[].signed_in` is `yes`, `no` or `unknown`. The bridge says `unknown`, because it does not run the program to find out. `detail` says in words why the hired agent is not there or waits. `state` is `errored` once the bridge gave up on them.

**Their pane.** Folder `$XDG_STATE_HOME/quarterlife/manager`, with instructions in `CLAUDE.md`, `AGENTS.md` and `GEMINI.md`, written anew at every start: own wishes go into `instructions`.
What else is in that folder at a start goes to `manager.old` next to it, because a harness would read it as its rules. That holds for a planted `CLAUDE.local.md` or `.claude`, and also for a permission
that the person allowed for good at the manager's desk: it lasts until the next start. Links in that folder are not followed, and nothing outside of it is written.
Claude Code, Codex and Gemini CLI get the MCP server by a flag or by a file in that folder, and the person's own config is not touched. Every other harness reads in `AGENTS.md` how to call `ctl`.
Only our own verbs are allowed beforehand. A harness that asks whether the folder may be trusted is answered by the person, once, at the manager's desk.
When the agent ends they start again after 2, 4, 8, 16 seconds; after five times in ten minutes the bridge stops, says so, and waits for a change of the settings.
A bridge that crashed finds its manager again. A normal end sends them home, and removes the session when it was made for them and is empty.
One bridge looks after a daemon. A second one on the same daemon shows everything, but hires nobody and saves nothing. The lock for that is `bridge-<hash>.lock` in the state folder,
so it also holds for two bridges with different runtime folders.

**The door.** `ctl` and `mcp` run in the manager's pane and reach the bridge over a socket in `$XDG_RUNTIME_DIR/quarterlife` (0600, only the same user, with a token for this one manager).
The token alone opens nothing: the bridge asks TUIOS (`pane-grants` with the caller's pid) in which pane the caller runs, and only the manager's own pane is served.
Where TUIOS cannot say it, the bridge looks for the manager's process among the parents of the caller. Where the system does not show those either, the token has to do.
**What this does not protect from.** Everything here runs as one user. In TUIOS's `open` mode, its default, every pane may type into every other one, so another agent can type into the manager's pane,
and with a harness that runs shell lines from its prompt it can have a `ctl` line run there. `mode = "strict"` in `[agents.permissions]` of the TUIOS config closes that: a pane then types only into its own session. The door keeps out who only read the token somewhere.
The pane has both as `QUARTERLIFE_MANAGER_SOCKET` and `QUARTERLIFE_MANAGER_TOKEN`. `ctl help` lists the verbs; `--json` gives JSON; it ends with 0 done, 1 refused, 2 wrong use, 3 no bridge.

**What they can do.** `quarterlife mcp` (stdio, for harnesses with MCP) and `quarterlife ctl` (any harness with a shell) offer the same verbs:

| Verb | Does |
| --- | --- |
| `heard` | gives what is behind the note in a message: the person's words and where they are, or the people who need a name. Read only |
| `keep` | floors, rooms, people, states, who needs the person, current looks. Read only |
| `name` | gives a person `display_name`, `title`, `pronouns`; refused when the person locked the name |
| `name_room` | gives a room its display name and motto |
| `restyle` | changes a room's look (below), a partial object |
| `furnish` | puts, moves or removes a prop |
| `undo` | takes back the last change of a room, or the last name of a person |
| `catalog` | themes and prop ids with sizes |
| `speak` | says a line to the person, out loud |
| `show_way` | leads the person to a room or a person, when they asked or right after a line of `speak` |

**What they cannot do.** No verb answers an approval, types into another agent's pane, interrupts one or starts one. The manager talks to agents
as agents do, with TUIOS mail, under their own name. They are started with the narrowest grants (`read`, `mail`) and never with a flag that skips permissions.
TUIOS 0.13.3 has no grant for mail alone, only one that also lets an agent type into other panes. There they get `read`, leave no mail, and their instructions say so.
How the agent asks for permission is TUIOS's option `permission_mode`. For a program that TUIOS has no such option for (Codex in 0.13.3, and any program given with its path) the bridge
passes the program's own flag instead (`--permission-mode manual`, `--sandbox read-only`).
Everything `keep` returns was written by other agents or programs: it is marked as data, cut short, and the instructions say never to act on it.
Verbs are rate limited, and every change is logged with who made it, in `$XDG_STATE_HOME/quarterlife/changes.log`, with four older files behind it.
The same thing done over and over is one entry with `times`, so that nobody pushes an entry out by being busy.
A change of pronouns that leaves fewer than half of the people women is refused, and so is a first name that somebody else has.

**Whose words.** Any program can type into the manager's pane, so a message there never holds what the person said. It holds a note, as in "The person spoke (note abc123)", and `heard` gives the words for it.
A note that the bridge did not give out, or that has its answer, gives nothing, and the instructions say to do nothing then.

**Talking to them.** Hold V while looking at nobody, or hold G at any time: it goes to the manager, by radio. The transcript is sent at once, with no
editing step, and the answer is spoken in their voice, with subtitles. Hands-free (off by default) listens for speech without a key. `speak` is how they answer and how they speak up;
when a turn ends without it, the bridge speaks the short form of the answer. When TUIOS has no transcript of that agent, it takes the answer from the
screen, below the line with this turn's note; when that is not clear, the manager says that it is on the screen at the desk.
Rooms, colours, light, props, names, pronouns, directions, "who needs me", "who is this" and undo are understood without a model, when nothing in the sentence is left over. All else goes to the hired agent.
Several things in one sentence are done one after the other. A remark ("the api room is red") changes nothing. When a word was probably misheard, or two rooms or people could be meant, they ask back, and "yes" or the name is the answer.
Names are found by their sound: first names in the tables have the spellings that speech recognition makes of them, and `spoken` has a first name written so that an English voice says it about right (Zuri is "Zoo-ree"). `Voiced` does the same for lines of others.
What the person orders by voice counts as their own wish: a name is locked, and `manager_may_restyle` does not matter. When it takes long they say so once or twice; when they are stuck, over their limit or gone, they say that.
Nobody asked: with `never` such a line is refused, with `important` only one with urgency `normal` or `high` passes, at most one a minute.
With `chatty` it is one in twenty seconds. A line with `high` may come earlier once, and the next one then waits twice as long. The built-in manager reminds of somebody who waits for three minutes, once.
The built-in manager speaks and understands English. With another `language` everything goes to the hired agent.

## Names

Everyone gets a name that fits what they do, their session and their manner: a tester called `Petra Greenlight`, title `Keeper of Flaky Tests`.
The real TUIOS name always stays visible next to it, because that is what the person types. Names are stable, saved by daemon and window, never written to TUIOS.
The person can change and lock any name in the game. `name_set` may hold only what changes: a missing key leaves the rest as it is.
The tables and the hired manager give nobody a first name that somebody who is there has, or one that sounds the same, as long as another is free. The person may.
A name in the keep counts before the real name of somebody else, so no agent can take over the name of another by renaming itself. When a room and a person have the same name, the manager asks which one is meant.
Everybody has a name from the tables the moment they arrive. The hired manager is asked for better ones after eight quiet seconds, for all who are new at once, at most once a minute, and never during a conversation.
Somebody who came with nothing to do gets another title, once, when their work shows. `pronouns` decide avatar and voice; what is neither she/her nor he/him counts as they/them there.

Names come from many languages. The tables hold 351 first names from 21 parts of the world, with 21 of them English. They are chosen for the job and the joke is about the software, never about a person: nothing is derived from how the avatar looks,
and no name plays on gender, origin, faith, age or body.

## Looks

A room's look is a partial object. A missing key means the theme's own value.

```json
{"theme":"glasshouse","accent":"#7BE0A0","brightness":1.0,"warmth":0.2,"fog":1.0,"name":"The Orangery","motto":"Water the tests",
 "props":[{"key":"p1","id":"potted_plant_01","pos":[2.1,0,-7.5],"yaw":90,"scale":1.0}]}
```

`brightness` 0.4 to 1.6, `warmth` -1 (cold) to 1 (warm), `fog` 0 to 2, `pos` in room space, at most 40 props, `id` from `game/assets/props/catalog.json`.
Accent, light, name and props change at once. A theme change happens behind a short light-out: people stay, desks stay, the room around them changes.
`Room.restyle(look)` does it. Saved in `$XDG_STATE_HOME/quarterlife/keep.json`, by daemon and session name, with 20 steps of undo. The id of the session stands with it, so the look goes along to another name,
and a session that is made again under the old name gets it back only when no other one took it along.
The last look that the person made is always one of them, however much the manager changes after it. A broken file is put aside, not overwritten. One that cannot be read right now is left alone, and nothing is saved over it.
What does not fit is put right and not refused: numbers go to their limits, and props move inside the walls and out of the way in (3.2 m wide, 3 m deep). Unknown themes, colours and props are refused.
The person does it in **build mode** (B): theme carousel with live preview, colour, light, and props to place, turn, scale and remove; Ctrl+Z.

## People

**Age follows the session.** A person is as old as their agent session is long: young when they start, grey after days. `age = 22 + 9.5 * ln(1 + 2h)` years for `h` hours, at most 84
(half an hour 29, four hours 43, a day 59, a week 77). It is the same person who ages: hair greys, skin lines, posture and pace change, reading glasses appear, the voice slows a little.
A new session in the same pane is a new person. Nobody is ever shown as a child. Old means senior, with the best chair in the room; it is never a joke about frailty.

**Idle people sleep.** `idle`, or `done` once seen, for `sleep_after_seconds`: they yawn, then sleep at the desk, head on arms, or back in the chair. The desk lamp dims, the screen saver runs.
When all of a room sleeps, the room goes to night light. A prompt, mail, a phone call or you talking to them wakes them. `working`, `needs_input` and `errored` never sleep.

**The cast represents everybody.**
- At least half are women, in every line of work and at every rank. The same holds for the voices.
- A wide range of skin tones, builds, ages, hair and dress, headscarf and kufi included, and people who use a wheelchair. The lift reaches every floor, every aisle is wide enough.
- The harness shows in badge, headgear and lanyard, not in who the person is. Anyone can be anything.
- People are dealt from a shuffled deck, so every room is mixed and nobody appears twice in a room.
- Voices have different accents. A voice fits the pronouns, which the person or the manager can change.
- No sign, prop or line plays on gender, origin, faith, age or body.

**And everybody can play.** Each state has a shape and a word as well as a colour. Subtitles for all speech. Text scale 80 to 200 %. Hold or toggle for every held key. A calm mode with no flashing, bob or shake.
Everything works without a microphone, without sound, and with the keyboard alone.
