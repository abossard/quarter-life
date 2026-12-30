# Quarter-Life: design

*It is like half a life, but a quarter.* You run TUIOS. You start `quarterlife`. It looks at your live
TUIOS daemon and builds a castle out of it. You walk through that castle in first person.
TUIOS stays the fabric: every fact in the game comes from the daemon and every action you take goes
back to it. The game invents nothing about what your agents do. Names, faces and rooms are its own, and the real name is always shown.

## The place

**The Multiplex**: a medieval keep that a 1990s research programme moved into and never left.
Vaulted stone, torches and iron on one side. CRTs, conduit, hazard stripes, relay racks and
fluorescent tubes on the other. The mood is an after-hours research facility: warm pools of light in
cold blue dark, dust in the beams, machines humming, someone's radio on two rooms away.

| TUIOS | In the castle |
| --- | --- |
| daemon | the keep |
| session space (`set-session-space`), or linked host | a floor. Sessions with no space fill floors in rank order |
| session | a room off that floor's gallery, with its name over the door |
| workspace 1-9 | a bay (cluster of desks) in the room |
| window (pane) | a workstation: desk, CRT that shows the pane live, telephone, beacon |
| agent in a window | a person who works at that station |
| foreground process without an agent | a machine at the station that runs while the process runs |
| shell at its prompt | a dormant station: dim screen, blinking cursor, empty chair |
| subagents | small brass drones that hover around their agent, one each |
| agent state | posture, animation, beacon colour (table below) |
| agent mail | a phone call: sender lifts the handset, the other phone rings, they talk, you hear it |
| session notice | the room's PA speaker |
| Inbox item (`attention`) | beacon, waving, and the keep's announcer |
| queued prompts | sheets in the in-tray on the desk |
| unread mail | envelopes on the desk, message lamp on the phone |
| context used | a candle on the desk that burns down as the context fills |
| parent and child agents | team colours on the badge; a child reports to the parent's desk when done |
| task cards | the cork board in the room, one card each |
| hold on a pane (`take-hold`) | a rope and a "hands off" sign at the desk |
| worktree and branch | the brass plate under the pane's name |
| a line that a pane just wrote | the brightest on the CRT, seen from the door; it cools down within two seconds |
| command finished | a desk bell: one ring for success, a dull thud for a failure |
| recording of a pane | a tape machine that turns, with a red lamp |
| listening port | a brass speaking tube at the desk with the number on its lid, open and lit while the port is |
| checkpoints | a rack of floppy disks on the desk, one for each |
| attempts of one fan (`group`) | the same guild banner over their doors, and a tally board of who is ahead |
| idle for a while | asleep at the desk ([MANAGER.md](MANAGER.md)) |
| length of the agent's session | the person's age ([MANAGER.md](MANAGER.md)) |
| the keep itself | the manager, an agent who names people, changes rooms and talks to you ([MANAGER.md](MANAGER.md)) |
| you | the person. Prompts you speak or type go in as `human`, verified by the daemon |

What TUIOS knows, the castle shows. If something in TUIOS has no counterpart here, that is a gap to close, not a detail to hide.

| State | Person | Beacon |
| --- | --- | --- |
| working | seated, typing; sometimes reads papers, scratches head, stands at the bench | steady green, low |
| needs_input | stands up, looks around for you, waves, then waits impatiently | rotating amber, the loud one |
| idle | leans back, yawns, stretches, drinks coffee; after three minutes sleeps at the desk | off |
| done | cheers or claps once, then as idle until you have seen it | slow blue pulse |
| errored | angry gesture, shakes arms; smoke and sparks from the station | flashing red |
| limit_reached | slumped, waiting, headphones on | dim violet |
| unknown | still, looking at the screen | grey |

## Look

Reference points: the lived-in industrial realism of late-1990s and mid-2000s first-person shooters,
crossed with a real castle. Not cartoonish, not clean sci-fi, not empty. **Everything must read at a
glance as a game someone made with love.** Rules that hold everywhere:

- 1 unit = 1 m. Y up. A node's forward is -Z. Eye height 1.65.
- **Light carries the scene.** Key (warm: lantern, chandelier, desk lamp), fill (cold: blue ambient,
  moon through tall windows), accent (session colour: neon sign, screens, core). Avoid flat ambient.
  Every room needs at least one bright focal point, one dark corner and visible light shafts (volumetric fog).
- Stone below, technology on top: conduit runs, cable trays, pipes, vents and signs are bolted onto
  masonry. Hazard stripes (orange/black) mark thresholds. Orange `#FF8A1E` is the brand colour.
- The mark is **¼ inside a ring**, orange on dark. Never use any other game's logo, names, characters or assets.
- Materials come from `Mats` (PBR, world-space triplanar, so no stretched UVs). Props come from `Props`.
  Do not leave a default grey or untextured primitive in view.
- Text in the world: Cinzel for engraved stone and brass, Rajdhani for facility signs and HUD, VT323 for
  old terminals, JetBrains Mono Nerd Font for pane contents.
- Clutter tells stories: mugs, crates, chalkboards, a rubber duck near a debugger, a cat statue, a rat.
- Tone: dry, warm, slightly absurd. Bureaucratic signs. "RELAY ROOM 4: DO NOT FEED THE DAEMON".

### Room themes

Picked per session, stable for a given name (`Palette.theme_for`), neighbours differ. Each has its own
focal piece, floor, light palette and props.

| id | Focal piece | Light |
| --- | --- | --- |
| `great_hall` | long hall, chandeliers, banners in the session colour, hearth | warm gold, blue windows |
| `alchemy_lab` | glass columns with glowing liquid and floating shapes, chemistry benches | acid green, warm lamps |
| `reactor_crypt` | caged core that pulses with the session's activity, pipes, grates | cyan core, sodium orange |
| `archive` | two-storey bookcases, ladder, grandfather clock, green reading lamps | amber, deep brown |
| `signals_room` | wall of radios, teleprinters, a world map with blinking links, payphone | red darkroom with work lights, CRT blue |
| `foundry` | crane, forge, machine tools, sparks | ember orange, cold steel |
| `observatory` | brass orrery and telescope under a star dome, walls painted as a star atlas in gold on blue, a giant quadrant and astrolabe | midnight blue, brass |
| `glasshouse` | overgrown greenhouse under grow lights, planters, mist | magenta grow light, moon |

## Geometry contract

- Storey height 7.0 m. The keep is a square hall 28 x 28 m around an open shaft 16 x 16 m with a 6 m gallery.
- 8 room slots a floor (N1 N2 E1 E2 S1 S2 W1 W2), 14 m apart. The ground floor gives S1 and S2 to the gatehouse.
- A **Room** has its origin at the middle of its doorway threshold, on the floor. It extends to local **-Z**.
  It must stay inside x in [-6.5, 6.5], z in [-20, 0], y in [-0.2, 5.8]. The room builds its own floor, walls and
  ceiling, and leaves the wall at z = 0 open for a doorway 2.4 wide and 3.0 high. The level builds the outer
  wall, the door as the hall sees it, the sign over it and everything outside. The back of the door belongs to the room
  (`RoomDoor`, one design a theme), because the hall is not drawn while the door is shut. `RoomPortal.moved` keeps both sides together.
- A **Workstation** has its origin on the floor under the front edge of the desk, where the sitter's knees are.
  The desk extends to -Z, the sitter is at +Z and faces -Z. Footprint 2.0 wide, 2.6 deep including the chair.
  Its marker `visitor` is beside the sitter, on the side from which one comes: face and screen are seen together from there.
- **Whoever comes in sees a face.** In every room some desks are *open*: the person has the wall behind them and looks over the
  aisle, a little past the door. They alternate with desks at the wall or in rows, so nobody stares at the door in rank and
  file, and `RoomLayout` gives them to agents first. Which side begins is a matter of the session's id.
- A **Character** has its origin on the floor between the feet, and faces -Z.

## Code map and ownership

Godot 4.8, GDScript with static types, Forward+. Go 1.27 for the bridge.

| Path | What |
| --- | --- |
| `cmd/quarterlife`, `internal/tuios`, `internal/world`, `internal/hub`, `internal/engine` | launcher and bridge (Go) |
| `internal/web` | the web server for the game in a browser: pack, keys, tabs, port (Go) |
| `internal/voice` | speech out and speech in, offline (Go) |
| `internal/manager` | the manager: config, names, looks, built-in manager, `quarterlife ctl` and `quarterlife mcp` (Go) |
| `demo/` | a crew of scripted agents that drive a real, private TUIOS daemon |
| `game/core` | shared autoloads and tables: `Bus`, `Store`, `Settings`, `Palette`, `Props`, `Mats` |
| `game/net`, `game/director`, `game/boot` | bridge client, fixtures, choreography, loading sequence, main scene |
| `game/level` | keep, galleries, doors, lift, stairs, gatehouse, sky, floors, visibility |
| `game/rooms` | room shells and the eight themes |
| `game/station` | workstation, terminal renderer, phone, beacon, PA speaker, drones |
| `game/characters` | cast, animation, state behaviour, speech, lip sync |
| `game/player`, `game/ui` | controller, interaction, HUD, dialogue, menus, crowbar |
| `game/keeper` | the manager's office behind the hall, with the switchboard, the keys and the cat; the guide drone; how the manager is spoken with |
| `game/studio` | build mode: changing rooms in the game |
| `game/audio` | sounds, ambience, buses, music, announcer processing |
| `game/dev` | fixtures, films, the screenshot harness and the test runner. A script error while a test runs is a fault, whatever the test answers |

Modules talk through `Bus` signals, `Store` reads and the public methods in the class stubs. Do not reach into
another module's children. Do not rename or remove a public method or signal; adding is fine.

## Performance

Target 60 fps at 1080p on an Apple M1 or a GTX 1060 at the default preset. Only the player's floor and rooms
with an open door in view are drawn. Per room at most 3 shadow-casting lights and about 10 lights in all.
Share materials and meshes. No per-frame allocation in hot paths. `Settings.quality` is 0 low, 1 medium, 2 high.

Behind the loading screen every place is seen once, in a tiny picture (`Level.warm_up()`): what is made at first sight, shadows, mirror pictures and shaders, is then done.
Without it the first look into the hall is so much work at once that macOS took the graphics card away from the game on GitHub's virtual Mac.

Two things can hang Godot 4.8 for good. `game/boot/tests/test_engine_traps.gd` looks for both:

- No subsurface scattering or transmittance, lightmaps, VoxelGI, SDFGI, TAA, FSR 2, MetalFX temporal or compositor effects. Each of them switches a second group of
  shaders on in the first frame that needs it, and when all worker threads wait for the same shader then, that frame never ends.
- The game ends only through `Leave.game()`, never with `get_tree().quit()`: that hangs as long as low-priority tasks (pipelines, threaded loads, our own voices) are queued.

### The renderer of browsers

A browser has only the Compatibility renderer (OpenGL). The same castle is drawn with it, and `Moods.plain()` says so. Ask that
one function; ask nothing else, and ask it before anything that only browsers need: the desktop must stay as it is. What everybody who adds something has to know:

- **Colours.** There a shader works with colours as the screen has them, and Godot turns ALBEDO and EMISSION into light at the
  end. So every `spatial` shader includes `res://core/plain.gdshaderinc`, puts `to_light()` around each colour that comes in and
  `to_screen()` around what goes to ALBEDO and EMISSION. With `blend_add` it writes `added(light, FRAGCOORD.xy)`. A material with
  `emission_energy_multiplier` gets `Mats.energy(times)`. With the other renderers all of these change nothing.
- **Misty light.** There is no fog that light can hang in. `Haze` draws a thin cone or ball for each lamp with
  `light_volumetric_fog_energy`. Nobody has to do anything for it, except where many lamps shine into each other's mist: there it
  adds up to milk, and the mood takes a smaller `fog_density` when `Moods.plain()`.
- **Light from the walls.** Nothing comes back from them either. A mood with `"stone": 0.4` gets some warm light all round instead, as
  the keep does.
- **Shadows.** Every lamp with a shadow draws the room once more, and burns what it falls on. Only the moon outside has one. Say `Shades.wish(lamp)` and never `shadow_enabled = true`.
  `Contact.under()` puts a soft dark spot under a thing that would seem to float, `Contact.spread()` under much furniture at once.
- **Draw calls.** Each lamp, letter and small thing costs one for each of its materials. `Thrift` leaves out what is too small to
  be made out. `Props.make()` and `KitTech.Build` weld what stands still into one mesh. Look at the table before and after:
  `RENDERER=gl_compatibility tools/shot.sh res://boot/main.tscn OUT --cost=1 --shots=tour --only=hall --fixture=…`, or in seconds and
  without pictures `$GODOT --headless … --plain=1 --cost=only --parts=1`. Aim at 700 calls and 700 000 triangles.
- **Classes.** The engine for browsers is smaller. `RenderingDevice` and all that belongs to it are not there, and one script that says
  such a name keeps every script that needs it from loading. Use `ClassDB` and `call()`. `tools/web/visit.js` opens the finished page in a
  browser and fails then; GitHub puts nothing online that did not pass it.
- **Pictures.** A material can read 16 pictures at once, and the engine takes some of them: the two reflections of a room lie on places 7 and 8,
  depth on 9, the screen on 10, shadows on 13, the sky on 14. So a material may have **7 of its own**. With one more the browser leaves out the
  whole thing and says so only in its console ("Two textures of different types use the same sampler location"). A machine that draws
  with its processor has 32 places and shows nothing of this. `core/tests/test_plain.gd` counts them, and the visit counts like a graphics card.
- **Sounds.** `tools/webpack` mends two things in the engine's own sound code (`mends`). If a new Godot changes that code, the pack is not made: look
  whether it still needs mending.
- **Behind walls.** This engine does not know what hides what. Out of a room or the hall one sees the storeys through an opening, and
  `Peephole` picks the walls, doors and things of a `KeepFloor` that show through it. So nothing directly below `KeepFloor.near` may
  set its own `visible`; put it into a node of its own if it has to.
- **Building.** One thread does everything, so whatever builds the castle calls `await Breath.take()` between two pieces.
- **Quality.** `Pace` picks it by the time that frames take, from all pixels with smooth edges down to 0.4 megapixels, and the settings say
  what it picked. With a graphics card and the full renderer it does the same on a ladder of its own, from 8 megapixels down to 0.8. A single long frame and a tab that nobody looks at count for nothing. When a step up was too much it waits longer
  before the next try, up to five minutes, so the picture does not swing. When the lowest step is no faster than a better one (a
  display that shows 30 pictures a second to save power), it goes back to the better one.
- **Colours of a MultiMesh.** With `use_custom_data` alone the colours of its mesh are black here. Set `use_colors` and give every
  instance white.

`PLAIN=1 tools/check.sh level rooms` runs the tests with what is built for this renderer.
