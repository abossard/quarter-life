# Handover

For the person who owns this, and for the Claude session that continues on their Mac. State of 29 December 2026.
How to build, test and take pictures is in [CLAUDE.md](CLAUDE.md).

## What the owner asked for, in their words made short

1. "Like Half-Life, but Quarter-Life": a 3D world on an open source engine, with TUIOS behind it. Sessions are rooms, agents are people.
2. Agents' messages are phone calls that you hear. TUIOS carries the real message.
3. Walk up to anybody and talk: your voice becomes a prompt to that agent. Other interactions too.
4. Levels are made by rules, with lots of free models, and look "really super cool, with lots of creativity".
5. A manager who is a configurable agent, gives everyone a fitting name, changes rooms on the fly (as you can yourself),
   and talks with you by voice.
6. Lots of women. Diversity matters: represent everybody, and everything that is in TUIOS.
7. Age follows the length of the session. When a session idles, the person sleeps.

## First hour on the Mac

Nothing here ever ran on a Mac or on a real graphics card. Everything was built and seen on a Linux server that draws in software.
So do this first, in this order, and write down what you see:

1. `go build -o bin/quarterlife ./cmd/quarterlife && bin/quarterlife doctor`
2. `bin/quarterlife demo --windowed` and walk around: bridge, hall, lift, a room of every kind. This also downloads Godot.
3. `go test ./...` and `tools/check.sh`
4. **Frame rate.** The target is 60 at 1080p on an M1. Look at the hall, the glasshouse and the signals room first: they have the
   most triangles (about 250,000 each) and the great hall the most lights.
5. **Shaders on Metal**: core, water, screens, fog, skin. Look for black or pink surfaces.
6. **Microphone**: hold `V`. macOS asks on behalf of the terminal app. The microphone was only ever tested with made-up signals.
7. **Listen.** No human has heard any of it: the voices, the announcer, steps, doors, music. `docs/DESIGN.md` says what it should feel like.
8. Then your own TUIOS with real agents. All tests used scripted stand-ins for Claude Code and the others. Watch closely:
   reading a question of a real agent, approving and denying, and the first answer that is read out.
9. Last, if you want it: hire a real agent as the manager (menu, manager). It works on your account.

## State

**Works, and was seen working** against a live TUIOS with scripted agents: the castle with floors, lift and eight kinds of rooms;
people at their desks with a live terminal; phone calls, loudspeaker and announcer; speaking or typing to somebody and getting
the answer read out; approving and denying; the manager in the bridge with names, looks and plain requests. 174 tests of the game and all Go tests pass.

**Being built right now** in the cloud session that wrote this. It arrives on `main` in the next pushes, so please do not start on it:

- More kinds of people, ageing, sleeping, accents, everything TUIOS knows on the desks.
- Changing rooms in the game (`B`), and the manager in person: office, `G`, settings, first conversation. The bridge has all of this already, the game does not show it yet.
- Fixes from a review of safety, reliability and Mac matters.

**With TUIOS 0.13.3 (Homebrew)** instead of a newer build these are missing: who asked the others to wait, a desk on another branch than its room, own words as an
answer to a question of Claude Code (pick "Type something else" and type into the terminal), a page of its own for approving a change to a file, and the exact moment
when a program in a plain shell starts.

**Known faults**

- **Approving is not safe yet.** One press of `A` allows something for good, `A` is also "walk left"; words typed as an answer turn into key presses when the question
  changes meanwhile; a question that TUIOS could not read whole looks like any other. Answer real agents in TUIOS itself until this line is gone.
- On a German or Swiss keyboard the letters on the glass are those of a US keyboard: `Y` and `Z` are swapped.
- The game sometimes does not end after a real room was drawn, and a few renders on the server hung in Godot's thread pool. The cause is not known. If it hangs on
  the Mac, `sample Godot` in a terminal shows where.
- `"harness": "claude"` in `config.json` instead of `"claude-code"` starts the manager without our permission flag and tools.
- While nobody has answered the question whom to hire as manager, the bridge asks TUIOS once a minute who is ready, and TUIOS then runs `claude auth status`
  by itself. It sends no prompt, but it is a program of yours that nobody asked for. Choose the built-in manager in the game, and it stops.
- Name tags show the technical name ("builder") and not the person's name.
- Some people in the recorded world (`--fixture keep`) do not fit their pronouns. The live game does not have this.
- A door's sound is longer than its movement. The hair of the people looks blocky from very near.
- TUIOS lets any pane type into any other, also into the pane of a hired manager. `mode = "strict"` under `[agents.permissions]` in TUIOS's config should stop that; this was not tried.
- Sessions of linked TUIOS hosts are not shown.

## For the owner to decide

- **Licence of a finished program**: with the voices inside it falls under the GPL-3.0 because of espeak-ng ([NOTICE.md](NOTICE.md)). For your own use this does not matter.
