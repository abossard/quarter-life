# The manager, names, looks and people

Four things the owner asked for: a manager who is a real, configurable agent, gives everyone a fitting name and can be
talked to by voice from anywhere; rooms that the manager and the person change while the game runs; a cast that represents
everybody; and people whose age and sleep follow their sessions.

## The manager

The manager runs the keep. They (default: a woman) are an agent like the others, in a TUIOS session named `quarterlife`, window `manager`,
started by the bridge with TUIOS's `start-agent`. That session is **not** in `world.sessions`. It has a place of its own,
the manager's office on the ground floor, and arrives as the `manager` message.

**Consent.** A manager that is a coding agent spends the person's own account. So the first start asks once: which installed
agent to hire (`agent-readiness` says which are there), or the built-in manager, which uses no AI. Until the person has chosen,
the built-in one works. The choice is kept in the config and can be changed in the game's settings.

**Built-in manager.** No model, no network. It names people from tables, and understands plain requests about rooms and names
("make this room a greenhouse", "warmer", "call the builder Ada", "who needs me?"). With an agent hired it stays as the fast path
and the fallback: while the agent is busy, blocked, over its limit or gone, the keep still answers.

**Config.** `$XDG_CONFIG_HOME/quarterlife/config.json`. Unknown keys are kept. A broken file is reported with its line and never overwritten.

```json
{"manager":{"mode":"ask","harness":"claude-code","command":[],"model":"","effort":"","name":"","pronouns":"she/her",
  "avatar":"business_female_01","voice":-1,"personality":"dry, warm, quietly amused; runs the place like a good stage manager",
  "language":"en","speaks_up":"important","instructions":""},
 "names":{"by":"manager","style":"","keep_real_name_visible":true},
 "people":{"aging":true,"sleep_after_seconds":180},
 "rooms":{"manager_may_restyle":true}}
```

`mode` is `ask` (not chosen yet), `agent`, `builtin` or `off`. `speaks_up` is `never`, `important` or `chatty`: when they talk without being asked.
`command` replaces the harness's own command, for any agent TUIOS can run.

**What they can do.** `quarterlife mcp` (stdio, for harnesses with MCP) and `quarterlife ctl` (any harness with a shell) offer the same verbs:

| Verb | Does |
| --- | --- |
| `keep` | floors, rooms, people, states, who needs the person, current looks. Read only |
| `name` | gives a person `display_name`, `title`, `pronouns`; refused when the person locked the name |
| `name_room` | gives a room its display name and motto |
| `restyle` | changes a room's look (below), a partial object |
| `furnish` | puts, moves or removes a prop |
| `undo` | takes back the last change of a room |
| `catalog` | themes and prop ids with sizes |
| `speak` | says a line to the person, out loud |
| `show_way` | leads the person to a room or a person |

**What they cannot do.** No verb answers an approval, types into another agent's pane, interrupts one or starts one. The manager talks to agents
as agents do, with TUIOS mail, under their own name. They are started with the narrowest grants (`read`, `mail`) and never with a flag that skips permissions.
Everything `keep` returns was written by other agents or programs: it is marked as data, cut short, and the instructions say never to act on it.
Verbs are rate limited, and every change is logged with who made it.

**Talking to them.** Hold V while looking at nobody, or hold G at any time: it goes to the manager, by radio. The transcript is sent at once, with no
editing step, and the answer is spoken in their voice, with subtitles. Hands-free (off by default) listens for speech without a key. `speak` is how they answer and how they speak up;
when a turn ends without it, the bridge speaks the short form of the answer.

## Names

Everyone gets a name that fits what they do, their session and their manner: a tester called `Petra Falsepass`, title `Keeper of Flaky Tests`.
The real TUIOS name always stays visible next to it, because that is what the person types. Names are stable, saved by daemon and window, never written to TUIOS.
The person can change and lock any name in the game.

Names come from many languages. They are chosen for the job and the joke is about the software, never about a person: nothing is derived from how the avatar looks,
and no name plays on gender, origin, faith, age or body.

## Looks

A room's look is a partial object. A missing key means the theme's own value.

```json
{"theme":"glasshouse","accent":"#7BE0A0","brightness":1.0,"warmth":0.2,"fog":1.0,"name":"The Orangery","motto":"Water the tests",
 "props":[{"key":"p1","id":"potted_plant_01","pos":[2.1,0,-7.5],"yaw":90,"scale":1.0}]}
```

`brightness` 0.4 to 1.6, `warmth` -1 (cold) to 1 (warm), `fog` 0 to 2, `pos` in room space, at most 40 props, `id` from `game/assets/props/catalog.json`.
Accent, light, name and props change at once. A theme change happens behind a short light-out: people stay, desks stay, the room around them changes.
`Room.restyle(look)` does it. Saved in `$XDG_STATE_HOME/quarterlife/keep.json`, by session name, with 20 steps of undo.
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
