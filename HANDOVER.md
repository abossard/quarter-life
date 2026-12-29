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
2. `go test ./...` and `tools/check.sh`
3. `bin/quarterlife demo --windowed` and walk around: bridge, hall, lift, a room of every kind.
4. **Frame rate.** The target is 60 at 1080p on an M1. Look at the hall, the glasshouse and the signals room first: they have the
   most triangles (about 250,000 each) and the great hall the most lights.
5. **Shaders on Metal**: core, water, screens, fog, skin. Look for black or pink surfaces.
6. **Microphone**: hold `V`. macOS asks on behalf of the terminal app. The microphone was only ever tested with made-up signals.
7. **Listen.** No human has heard any of it: the voices, the announcer, steps, doors, music. `docs/DESIGN.md` says what it should feel like.
8. Then your own TUIOS with real agents. All tests used scripted stand-ins for Claude Code and the others. Watch closely:
   reading a question of a real agent, approving and denying, and the first answer that is read out.
9. Last, if you want it: hire a real agent as the manager (menu, manager). It works on your account.
