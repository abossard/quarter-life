# Sounds

Written by `tools/audio/render.py`; do not edit. Every sound is synthesised by the recipes in `tools/audio`.

177 ids, 423 files, 18.4 MB.

## Calls

| Call | What it does |
| --- | --- |
| `Sfx.play(id, dB)` | in the head: the screen, your own hands |
| `Sfx.play_at(id, node, dB, loop)` | in the world; follows the node, fades when the node goes |
| `Sfx.play_loop(id, node, dB, offset)` | a loop at a point in the space of the node, until `Sfx.stop(player, fade)` |
| `Sfx.step(surface, strength)` | your own step; `Sfx.footstep(surface, node, strength)` is somebody else's. Takes surfaces and `Mats` ids |
| `Sfx.speak_at(stream, node, style)` | `face`, `phone_far` or `pa` |
| `Sfx.announce(stream, text)` | chime, then the words one by one through the whole keep. Queues. Can be awaited |
| `Sfx.set_room(theme, size)` | echo, bed of air and far sounds of a place: a theme, `gallery`, `forecourt`, `guard_room`, `office` |
| `Sfx.set_mood(tension)` | which stems of the score one hears, 0 to 1 |

The level in the lists is added to the dB that you pass. Variations are picked at random, never the same one twice in a row.
"near" is gone at 18 m, "mid" at 34 m, "far" at 60 m. A wall in between takes 11 dB and the treble.

## What plays without a call

`cues.gd` listens to `Bus` and looks at the rooms and desks of the `Level`, so do not play these again:

- the loading screen (`build_loop`, `build_done`, `title_sting`), and the score nine seconds after the keep is ready
- the place where you are: it calls `set_room` itself, on `Bus.room_entered` and `room_left`
- your steps and landings, from the signals of the node in the group `player`
- people: typing while `working`, a snore or a quiet breath while asleep, `success`, `attention`, `alarm_error` and
  `machine_stop` when their state changes to done, needs_input, errored and limit_reached
- the big piece of each room: hearth, glass columns, core, clock, radios, forge, orrery, water
- `room_fanfare` when a new room opens; `room_change`, `prop_place`, `prop_remove` and `relay` when a look changes
- `ui_focus`, `ui_toast`, `ui_deny` for an error toast, `crt_on` and `crt_off` for the terminal, `ui_open` and `ui_close` for build mode

## Buses

Master (limiter at -1 dB) takes Music, Ambience, World (echo of the room), UI (dry) and Speech. Far (distant sounds in the
halls) goes to Ambience. Voice, Phone (330 to 3300 Hz), PA (horn, slap echo) and Announcer (long hall) go to Speech.
Music steps back 9 dB and Ambience 4 dB under Speech. Mic feeds only the recorder: it is muted, and `sfx.gd` keeps it so.


## Feet and body

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `step_stone` | footstep on flagstones and masonry | 8 | 0.3 s |  | World | -8 dB | near |
| `step_tile` | footstep on marble, tiles and slate | 6 | 0.2 s |  | World | -8 dB | near |
| `step_metal` | footstep on steel plate | 8 | 0.3 s |  | World | -8 dB | near |
| `step_grate` | footstep on a grating or a catwalk | 8 | 0.3 s |  | World | -8 dB | near |
| `step_wood` | footstep on planks | 8 | 0.3 s |  | World | -8 dB | near |
| `step_carpet` | footstep on carpet and rugs | 6 | 0.4 s |  | World | -12 dB | near |
| `step_gravel` | footstep on gravel, earth and rubble | 8 | 0.5 s |  | World | -8 dB | near |
| `step_water` | footstep in a puddle or a wet cellar | 6 | 0.4 s |  | World | -8 dB | near |
| `jump` | the person jumps: a push and cloth | 4 | 0.4 s |  | World | -8 dB | near |
| `land` | the person lands | 4 | 0.4 s |  | World | -4 dB | near |
| `cloth` | clothes when someone moves, stands up or turns | 5 | 0.8 s |  | World | -14 dB | near |

## Crowbar

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `crowbar_swing` | the crowbar cuts the air | 5 | 0.4 s |  | World | -8 dB | near |
| `crowbar_hit_stone` | the crowbar hits masonry | 6 | 0.7 s |  | World | -4 dB | mid |
| `crowbar_hit_metal` | the crowbar hits steel | 6 | 0.6 s |  | World | -4 dB | mid |
| `crowbar_hit_wood` | the crowbar hits wood | 6 | 0.2 s |  | World | -4 dB | mid |
| `crowbar_hit_glass` | the crowbar hits glass that holds | 4 | 0.4 s |  | World | -4 dB | mid |
| `crowbar_draw` | the crowbar comes to hand | 3 | 0.4 s |  | World | -6 dB | near |
| `crowbar_stow` | the crowbar goes back to the belt | 3 | 0.4 s |  | World | -6 dB | near |

## Hands

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `flashlight` | the lamp's slide switch | 3 | 0.1 s |  | World | -6 dB | near |
| `button` | a heavy push button, on the lift and the wall panels | 4 | 0.2 s |  | World | -4 dB | near |
| `chair_creak` | a desk chair takes a new weight | 5 | 0.7 s |  | World | -12 dB | near |
| `chair_roll` | castors over stone | 3 | 1.1 s |  | World | -10 dB | near |
| `paper` | a sheet is turned or put down | 6 | 0.7 s |  | World | -12 dB | near |
| `mug` | a mug is put down | 4 | 0.2 s |  | World | -10 dB | near |
| `keys` | a bunch of keys | 3 | 0.7 s |  | World | -14 dB | near |
| `clap` | one clap of someone's hands | 6 | 0.2 s |  | World | -4 dB | near |

## Doors and lift

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `door_open` | a room's blast door parts: bolts, a hiss, rails | 2 | 1.7 s |  | World | -4 dB | far |
| `door_close` | a room's blast door meets in the middle and bolts | 2 | 2.0 s |  | World | -4 dB | far |
| `door_locked` | a door that does not open: the handle rattles | 2 | 0.7 s |  | World | -8 dB | far |
| `gate_open` | the oak leaves of the great gate swing on their hinges | 1 | 2.9 s |  | World | -2 dB | far |
| `gate_close` | the great gate falls shut | 1 | 2.4 s |  | World | -2 dB | far |
| `portcullis` | the iron grille of the gatehouse goes up on its chain | 1 | 3.8 s |  | World | -3 dB | far |
| `shutter` | a steel roller shutter runs down or up | 1 | 3.1 s |  | World | -3 dB | far |
| `blast_open` | the big blast door of the keep: siren-proof, half a metre of steel | 1 | 5.7 s |  | World | -1 dB | far |
| `blast_close` | the big blast door comes home | 1 | 4.7 s |  | World | -1 dB | far |
| `stone_slide` | a slab of the castle moves: walls close, floors come up | 3 | 2.8 s |  | World | -4 dB | far |
| `station_rise` | a workstation comes up out of the floor | 1 | 2.1 s |  | World | -4 dB | far |
| `station_fold` | a workstation folds into the floor | 1 | 2.4 s |  | World | -4 dB | far |
| `lift_start` | the lift's brake lets go and the motor pulls | 1 | 1.9 s |  | World | -6 dB | far |
| `lift_loop` | the lift under way, in the cab | 1 | 6.0 s | yes | World | -6 dB | mid |
| `lift_stop` | the lift settles on a floor and the brake bites | 1 | 1.6 s |  | World | -6 dB | far |
| `lift_ding` | the bell of the lift | 1 | 1.8 s |  | World | -10 dB | mid |
| `chain` | a chain is let down or pulled in | 3 | 1.3 s |  | World | -10 dB | far |

## Telephone

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `phone_ring` | a desk telephone rings: two bells and a clapper, 1.25 s on, 0.95 s off | 1 | 2.2 s | yes | World | -5 dB | far |
| `phone_ring_far` | the same bell two walls away, for the ambience | 1 | 5.0 s |  | World | -12 dB | far |
| `phone_pickup` | a handset leaves its cradle: plastic, the hook springs up, the line opens | 3 | 0.4 s |  | World | -3 dB | near |
| `phone_hangup` | the handset goes down, and the bell answers a little | 3 | 0.6 s |  | World | -1 dB | near |
| `line_click` | the line switches through | 5 | 0.1 s |  | World | -10 dB | near |
| `phone_hum` | what a handset says when nobody speaks: hiss, mains, other people's crosstalk | 1 | 7.0 s | yes | World | -20 dB | near |
| `dial_tone` | a free line | 1 | 4.0 s | yes | World | -14 dB | near |
| `busy_tone` | the other end is taken | 1 | 4.0 s | yes | World | -14 dB | near |
| `ring_back` | what the caller hears while the other phone rings | 1 | 2.2 s | yes | World | -14 dB | near |
| `phone_dial` | one digit on a rotary dial: wound up, let go | 3 | 0.7 s |  | World | -6 dB | near |
| `phone_key` | one push button of a newer set | 4 | 0.1 s |  | World | -10 dB | near |

## Keyboards and terminals

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `typing_slow` | typing with two fingers | 1 | 12.0 s | yes | World | -9 dB | near |
| `typing` | typing at a normal pace | 1 | 14.0 s | yes | World | -9 dB | near |
| `typing_fast` | an agent in full flow | 1 | 12.0 s | yes | World | -9 dB | near |
| `key` | one key | 8 | 0.2 s |  | World | -12 dB | near |
| `key_return` | the Return key | 3 | 0.2 s |  | World | -10 dB | near |
| `mouse_click` | a mouse button | 4 | 0.1 s |  | World | -16 dB | near |
| `teletype` | a teletype prints line after line | 1 | 9.0 s | yes | World | -10 dB | mid |
| `teletype_line` | one short line on the teletype | 3 | 1.4 s |  | World | -8 dB | near |
| `printer` | a dot matrix printer | 1 | 6.0 s | yes | World | -12 dB | mid |
| `tube_message` | a capsule arrives in the pneumatic post | 2 | 1.6 s |  | World | -6 dB | near |

## Tubes, relays and lamps

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `crt_on` | a tube warms up: switch, degauss, the whistle of the lines | 2 | 1.8 s |  | World | -8 dB | near |
| `crt_off` | a tube goes dark: the picture falls into a dot | 2 | 0.8 s |  | World | -10 dB | near |
| `crt_hum` | a tube that is on, close by | 1 | 5.0 s | yes | World | -20 dB | near |
| `relay` | one relay | 6 | 0.1 s |  | World | -12 dB | near |
| `relay_bank` | a rack of relays works through its orders | 1 | 10.0 s | yes | World | -10 dB | near |
| `fluoro_hum` | a fluorescent tube | 1 | 5.0 s | yes | World | -18 dB | near |
| `fluoro_flicker` | a tube tries to start: glass pings, the arc catches and drops | 4 | 0.9 s |  | World | -10 dB | near |
| `neon_on` | a neon sign strikes and settles | 2 | 2.5 s |  | World | -7 dB | near |
| `neon_buzz` | a neon sign that is on | 1 | 6.0 s | yes | World | -20 dB | near |
| `spark` | a short circuit | 5 | 0.9 s |  | World | -8 dB | mid |
| `sparks` | sparks that do not stop: a broken station | 1 | 7.0 s | yes | World | -10 dB | near |

## Machines

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `machine_hum` | the machine at a station while its process runs | 1 | 8.0 s | yes | World | -6 dB | near |
| `machine_start` | a station's machine spins up | 1 | 3.1 s |  | World | -10 dB | far |
| `machine_stop` | a station's machine runs down | 1 | 3.2 s |  | World | -10 dB | far |
| `server_room` | racks full of fans, close | 1 | 9.0 s | yes | World | -10 dB | mid |
| `fan_small` | a desk fan or the fan of a rack | 1 | 6.0 s | yes | World | -12 dB | near |
| `fan_big` | a ventilation shaft fan, taller than a person | 1 | 9.0 s | yes | World | -8 dB | mid |
| `tape_reels` | a tape drive: reels start and stop in fits, vacuum columns sigh | 1 | 12.0 s | yes | World | -10 dB | mid |
| `tape_seek` | the reels spin to another place | 2 | 1.6 s |  | World | -10 dB | near |
| `steam_burst` | a pipe lets off steam | 4 | 2.1 s |  | World | -8 dB | far |
| `steam_hiss` | a valve that never quite closes | 1 | 6.0 s | yes | World | -16 dB | near |
| `core_hum` | the caged reactor core: a slow swell, twice in four seconds | 1 | 4.0 s | yes | World | -6 dB | mid |
| `geiger` | a counter that finds something | 1 | 8.0 s | yes | World | -16 dB | near |
| `orrery` | brass planets on their arms: gears, ratchets, a tired bearing | 1 | 12.0 s | yes | World | -10 dB | mid |
| `telescope` | the dome and the telescope turn by a degree | 2 | 3.6 s |  | World | -10 dB | mid |
| `crane` | the crane of the foundry moves its load | 2 | 4.1 s |  | World | -8 dB | mid |
| `grinder` | a bench grinder bites into steel | 2 | 2.6 s |  | World | -10 dB | mid |
| `weld` | an arc welder: a bright tear in the air | 2 | 2.0 s |  | World | -10 dB | mid |
| `pump` | a pump somewhere under the floor | 1 | 6.0 s | yes | World | -12 dB | mid |

## Drones, beacons and alarms

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `drone_hover` | a brass drone keeps its place in the air | 1 | 6.0 s | yes | World | -14 dB | near |
| `drone_out` | a drone hatches: a click, a chirp of its rotors | 2 | 1.1 s |  | World | -10 dB | near |
| `drone_in` | a drone folds up and is gone | 2 | 0.9 s |  | World | -10 dB | near |
| `beacon_sweep` | the motor of a turning beacon, one turn in two seconds | 1 | 4.0 s | yes | World | -12 dB | near |
| `klaxon` | the door klaxon: a motor drives a steel diaphragm | 1 | 2.4 s | yes | World | -8 dB | far |
| `alarm_error` | a station has failed: an electric buzzer, three short, with its plate | 1 | 1.1 s |  | World | -8 dB | far |
| `sonar` | the big map finds something: one ping in a deep tank | 2 | 2.7 s |  | World | -14 dB | mid |
| `morse` | someone keys morse in the next room | 4 | 2.1 s |  | World | -18 dB | near |
| `radio_static` | a receiver between two stations | 1 | 8.0 s | yes | World | -18 dB | near |

## Water, fire, air

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `drip` | a drop falls into a puddle | 8 | 0.1 s |  | World | -14 dB | near |
| `drip_deep` | a drop in a deep cistern, with its echo | 4 | 2.6 s |  | Ambience | -14 dB | sky |
| `water_trickle` | a thin stream of water, a planter being filled, a leak | 1 | 7.0 s | yes | World | -12 dB | mid |
| `water_run` | the moat, or a sluice | 1 | 9.0 s | yes | World | -10 dB | mid |
| `glass_bubbles` | liquid that boils in a tall glass column | 1 | 8.0 s | yes | World | -10 dB | mid |
| `glass_clink` | glass touches glass on a chemist's bench | 6 | 0.2 s |  | World | -14 dB | near |
| `glass_break` | a flask breaks | 3 | 1.3 s |  | World | -8 dB | mid |
| `fire_crackle` | the hearth of the great hall | 1 | 12.0 s | yes | World | -8 dB | mid |
| `torch` | a torch on the wall | 1 | 8.0 s | yes | World | -14 dB | near |
| `forge` | the forge: a bed of coal under a blower | 1 | 10.0 s | yes | World | -8 dB | mid |
| `forge_hammer` | a smith's hammer on hot iron and the anvil | 6 | 0.8 s |  | World | -6 dB | mid |
| `quench` | hot iron goes into the water | 2 | 2.7 s |  | World | -8 dB | far |
| `wind` | wind in the arrow slits | 1 | 14.0 s | yes | World | -12 dB | mid |
| `wind_gust` | one gust round a tower | 3 | 5.5 s |  | Ambience | -6 dB | sky |
| `thunder` | thunder a few miles off | 4 | 7.5 s |  | Ambience | -8 dB | sky |
| `rain` | rain on the roof of the forecourt | 1 | 9.0 s | yes | World | -14 dB | mid |
| `leaves` | leaves of the glasshouse move | 4 | 1.9 s |  | World | -10 dB | near |
| `mist` | a nozzle sprays mist over the plants | 2 | 2.6 s |  | World | -12 dB | near |

## Bells and calls

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `clock_tick` | the grandfather clock in the archive: tick, tock | 1 | 4.0 s | yes | World | -12 dB | near |
| `clock_chime` | the clock strikes one | 1 | 4.3 s |  | World | -8 dB | mid |
| `clock_quarter` | the quarter: four notes, and the melody stays open | 1 | 6.1 s |  | World | -8 dB | mid |
| `bell_far` | a bell in the valley | 2 | 9.3 s |  | Ambience | -14 dB | sky |
| `pa_chime` | two tones before the room's loudspeaker says something | 1 | 2.4 s |  | World | -6 dB | mid |
| `announcer_chime` | the keep's announcer clears her throat: the motif, quick and dry | 1 | 2.0 s |  | UI | -6 dB | in the head |
| `success` | an agent is done: three warm notes | 2 | 1.9 s |  | UI | -10 dB | in the head |
| `attention` | somebody needs you: a hand bell, twice, politely | 1 | 2.1 s |  | UI | -9 dB | in the head |
| `room_fanfare` | a new room has opened: stone, horns, the motif in bells | 1 | 4.6 s |  | UI | -6 dB | in the head |
| `title_sting` | the title: a deep strike, the four notes, and a quarter of silence | 1 | 9.9 s |  | UI | -3 dB | in the head |
| `build_done` | the keep stands: the last stone falls into place | 1 | 2.9 s |  | UI | -6 dB | in the head |
| `applause` | people clap for one of theirs | 2 | 3.9 s |  | World | -9 dB | far |

## Screen

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `ui_focus` | the crosshair rests on something that can be used | 3 | 0.4 s |  | UI | -8 dB | in the head |
| `ui_move` | the selection moves to the next line | 4 | 0.3 s |  | UI | -8 dB | in the head |
| `ui_select` | yes, this one | 2 | 0.5 s |  | UI | -8 dB | in the head |
| `ui_open` | a panel opens | 1 | 0.5 s |  | UI | -8 dB | in the head |
| `ui_close` | a panel closes | 1 | 0.4 s |  | UI | -8 dB | in the head |
| `ui_cancel` | never mind | 1 | 0.5 s |  | UI | -8 dB | in the head |
| `ui_deny` | that is not allowed: two dull knocks | 1 | 0.6 s |  | UI | -8 dB | in the head |
| `ui_error` | it did not work: the note falls and a relay drops out | 1 | 0.6 s |  | UI | -8 dB | in the head |
| `ui_send` | the message leaves: it drops into the pneumatic post | 1 | 0.5 s |  | UI | -8 dB | in the head |
| `ui_type` | a letter appears in your message | 5 | 0.3 s |  | UI | -8 dB | in the head |
| `ui_toast` | a line comes up at the edge of the screen | 1 | 0.4 s |  | UI | -8 dB | in the head |
| `ui_approve` | you said yes to somebody: a rubber stamp and a clear note | 1 | 0.6 s |  | UI | -8 dB | in the head |
| `rec_start` | the recorder runs: a key goes down, the tape takes hold, a rising note | 1 | 0.5 s |  | UI | -8 dB | in the head |
| `rec_stop` | the key jumps up again: a falling note | 1 | 0.5 s |  | UI | -8 dB | in the head |

## Creatures and sleepers

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `rat_squeak` | a rat has an opinion | 5 | 0.5 s |  | World | -10 dB | near |
| `rat_scurry` | small claws over stone, along the wall | 5 | 1.6 s |  | World | -10 dB | near |
| `crickets` | crickets in the glasshouse and round the forecourt | 1 | 10.0 s | yes | World | -16 dB | near |
| `moth` | a moth beats against a lamp | 3 | 1.2 s |  | World | -20 dB | near |
| `owl` | an owl on the battlements | 2 | 3.7 s |  | Ambience | -16 dB | sky |
| `snore` | somebody whose session is idle sleeps at the desk; three breaths | 3 | 12.3 s | yes | World | -14 dB | near |
| `breath_sleep` | quiet breath of a sleeper who does not snore | 2 | 13.2 s | yes | World | -20 dB | near |
| `bat` | a bat leaves the rafters | 3 | 1.6 s |  | Ambience | -18 dB | sky |

## Rooms that change, the manager, desks

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `desk_bell` | a command has finished well: one ring of the bell on the desk | 2 | 1.2 s |  | World | -10 dB | mid |
| `desk_thud` | a command has failed: a dull thud on the desk | 2 | 0.2 s |  | World | -8 dB | mid |
| `room_change` | a room becomes another one while the light is out: breakers drop, stones turn, breakers return | 1 | 4.2 s |  | World | -4 dB | far |
| `prop_place` | something is put down in a room | 4 | 0.4 s |  | World | -8 dB | far |
| `prop_remove` | something is lifted out of a room | 3 | 0.9 s |  | World | -9 dB | far |
| `radio_in` | the manager comes on the air: a key, a breath of static | 2 | 0.4 s |  | UI | -8 dB | in the head |
| `radio_out` | and leaves it | 2 | 0.3 s |  | UI | -8 dB | in the head |

## Places

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `amb_great_hall` | the great hall: high air, a fire's murmur, wind in the chimney | 1 | 24.0 s | yes | Ambience | -4 dB | in the head |
| `amb_alchemy_lab` | the lab: glass that boils, an extractor hood, tubes on the ceiling | 1 | 24.0 s | yes | Ambience | -4 dB | in the head |
| `amb_reactor_crypt` | the crypt: pipes, pressure, something large that turns below | 1 | 24.0 s | yes | Ambience | -4 dB | in the head |
| `amb_archive` | the archive: paper swallows everything but the lamps | 1 | 24.0 s | yes | Ambience | -4 dB | in the head |
| `amb_signals_room` | the signals room: a dozen receivers, all of them between stations | 1 | 24.0 s | yes | Ambience | -4 dB | in the head |
| `amb_foundry` | the foundry: a furnace draws breath, belts run, steel is struck far off | 1 | 24.0 s | yes | Ambience | -4 dB | in the head |
| `amb_observatory` | the observatory: thin wind on the dome, and the sky, which hums a little | 1 | 24.0 s | yes | Ambience | -4 dB | in the head |
| `amb_glasshouse` | the glasshouse: fans, wet leaves, insects under the lamps | 1 | 24.0 s | yes | Ambience | -4 dB | in the head |
| `amb_office` | the manager's office: a small warm room, a clock, a wireless next door | 1 | 24.0 s | yes | Ambience | -4 dB | in the head |
| `amb_gallery` | the gallery round the shaft: the whole keep, far away | 1 | 30.0 s | yes | Ambience | -4 dB | in the head |
| `amb_forecourt` | outside, at night: wind over grass, crickets, the moat | 1 | 28.0 s | yes | Ambience | -4 dB | in the head |
| `build_loop` | the loading screen: the castle is being put together | 1 | 16.0 s | yes | Ambience | -4 dB | in the head |

## Music

| id | what it is for | files | length | loop | bus | level | carries |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `music_pads` | strings and a drone; always there | 1 | 160.0 s | yes | Music | +0 dB | in the head |
| `music_pulse` | a plucked bass, a heart, a clock; when something is going on | 1 | 160.0 s | yes | Music | +0 dB | in the head |
| `music_bells` | the motif, with much silence; when all is well | 1 | 160.0 s | yes | Music | +0 dB | in the head |
| `music_tense` | strings that rub, low brass, drums, bowed metal; when something is wrong | 1 | 160.0 s | yes | Music | +0 dB | in the head |
