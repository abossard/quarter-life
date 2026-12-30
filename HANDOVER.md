# Handover

For whoever works on this next. State of 30 December 2026.
How to build, test and take pictures is in [CLAUDE.md](CLAUDE.md).

## What it should be

1. A 3D world on an open source engine, with TUIOS behind it. Sessions are rooms, agents are people.
2. Agents' messages are phone calls that you hear. TUIOS carries the real message.
3. Walk up to anybody and talk: your voice becomes a prompt to that agent. Other interactions too.
4. Levels are made by rules, with lots of free models, and look good and full of ideas.
5. A manager who is a configurable agent, gives everyone a fitting name, changes rooms on the fly (as you can yourself),
   and talks with you by voice.
6. Lots of women. Diversity matters: represent everybody, and everything that is in TUIOS.
7. Age follows the length of the session. When a session idles, the person sleeps.

## First hour on the Mac

Nobody has seen this on a real Mac or a real graphics card yet. It was built on a Linux server that draws in software, and GitHub runs the tests, the demo and
a tour on a virtual Mac for every change (run "Mac", artifact `mac`). That one draws every place rightly with Metal, the great hall in 16 to 23 milliseconds a picture. But its screen has only 1024x656
pixels, so nothing is known about larger ones. Slow are the first seconds: all materials, shadows and mirrors of the hall at once keep its graphics card busy for longer than macOS waits ("timeout waiting for fence", 25 times, about 20 seconds in all).
So the castle looks at every place once in a tiny picture while it loads (`Level.warm_up`). Without that, everything after the hall stayed black.
`Pace` then finds out how many pixels and which quality the machine can do. If a real Mac gets stuck, the bridge starts the game again with the plainer renderer and says so in the terminal (`internal/engine/graphics.go`); then please keep
`~/.cache/quarterlife/logs/game.log`. `tools/metal.sh` measures it. So do this first, in this order, and write down what you see:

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
10. Two things that only Linux has shown: `kill -9` on `quarterlife` during a demo leaves none of its processes (`pgrep -fl quarterlife-`), and the
    folder that `tools/dist.sh` makes runs from another place.

## State

**Works, and was seen working** against a live TUIOS with scripted agents: the castle with floors, lift and eight kinds of rooms;
people at their desks with a live terminal; phone calls, loudspeaker and announcer; speaking or typing to somebody and getting
the answer read out; approving and denying; the manager in the bridge with names, looks and plain requests. More than 300 tests of the game and all Go tests pass.

**In the browser** the same game runs with Godot's plainer renderer. As a demo on any web server: `tools/web.sh` makes it, and
`.github/workflows/pages.yml` puts it on the project's page, after a visit with Chrome on Linux and, when GitHub has one free, on a virtual Mac: the castle opens there, people are at their desks, talk and answer. That Mac is slow
(1 to 6 pictures a second), so the speed on a real one is open.
Live with your own TUIOS: `quarterlife --browser`, also with `demo` or `--fixture NAME`, serves the web pack and opens it. The code is in `internal/web` and `cmd/quarterlife/browser.go`, the contract in
[docs/PROTOCOL.md](docs/PROTOCOL.md#in-a-browser). Proven on Linux: 33 checks in a real Chromium with a stand-in page, attacks of foreign pages included (`go test -run Chromium ./internal/web`, needs Playwright);
a real other user of the machine who has read the key; and a tiny Godot game with the real `net.gd` against the demo (reload, a second tab, the end of the bridge, sound made, a pretend microphone heard).
All that was Chromium without a window. The page of the tiny game had a `play.js` that asks `/enter` on every load, as the contract says.
The whole game stopped there after a while. The cause is found: Godot tells the page the position of every sound 344 times a second, and those letters piled up while the
page was busy, until the browser gave up. `tools/webpack` mends that (`mends` in `main.go`); the memory of the page then stayed the same for six minutes.
On Macs, and probably on most graphics cards, the people were invisible in the browser, all but their glasses and chairs: their material had two pictures too many
(docs/DESIGN.md, Pictures). That is mended.
The opening took 215 seconds there, and for 118 of them the page waited for the graphics card to make its programs, one after the other. Now they are written down once for each version of the
game and made side by side during the download (`web/programs.js`, docs/PROTOCOL.md, "The web pack"). At first all of them at once: the virtual Mac then lost the picture before the first one
was drawn, and the visit did not notice. Now a dozen at a time, the last visit on Linux sees the very pack that goes online, and black pictures are a fault.

**Not proven**, please look at it on the Mac:

- That macOS opens the page by itself. The address goes to `osascript` over stdin, so that nobody sees it in `ps`. If nothing opens, press Enter in the terminal and open the address yourself.
- Safari: whether it takes `http://127.0.0.1` for safe enough for the microphone, keeps files of 20 MB for a reload, and lets WebAssembly run under our policy. Firefox 140 does all that on Linux; there its sound and a real microphone are open.
- The program itself on Windows, and in a Linux inside of Windows. The page was opened there in Chrome, on virtual machines without a graphics card.
- That holding `V` in the browser with a real microphone brings your words over. Everything up to the browser's question and its answer was seen, but these machines have no microphone.
- That settings and the permission for the microphone survive a new start of the bridge. The port stays the same for that, and the test sees it do so.
- On macOS the bridge cannot ask the system who knocks, as it does on Linux. There only the key keeps other users out. That is enough as long as it is on no command line.

**Still being worked on** in the cloud session that wrote this: the look and the speed in the browser, films for the README.

**With TUIOS 0.13.3 (Homebrew)** instead of a newer build these are missing: who asked the others to wait, a desk on another branch than its room, own words as an
answer to a question of Claude Code (pick "Type something else" and type into the terminal), a page of its own for approving a change to a file, and the exact moment
when a program in a plain shell starts.

**Known faults**

- Approving, denying and answering were only tried with scripted agents. With 0.13.3 a dialog whose beginning the bridge does not find on the screen can only be denied
  from the game: that holds for one that is higher than its pane, and for agents other than Claude Code, Codex and those that draw a frame around it.
- Two ways in which the game could hang, at its end and before its first picture, are found and out of the way (docs/DESIGN.md, Performance). If it hangs on the
  Mac, `sample Godot` in a terminal shows where.
- A room without a look of its own takes its kind and its colour from the name of the session, so both change when the session is renamed.
- A prompt or an answer with some 10,000 different rare characters stops the game for some seconds, once. An agent could do that on purpose.
- A door's sound is longer than its movement. The hair of the people looks blocky from very near.
- TUIOS lets any pane type into any other, also into the pane of a hired manager. `mode = "strict"` under `[agents.permissions]` in TUIOS's config should stop that; this was not tried.
- Sessions of linked TUIOS hosts are not shown.

## For the owner to decide

- **Licence of a finished program**: with the voices inside it falls under the GPL-3.0 because of espeak-ng ([NOTICE.md](NOTICE.md)). For your own use this does not matter.
