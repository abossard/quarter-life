# Quarter-Life

*It is like half a life, but a quarter.*

Quarter-Life turns your running [TUIOS](https://github.com/Gaurav-Gosain/tuios) into a castle that you walk through in
first person. Every session is a room, every agent is a person at a desk, and when agents write to each other, they pick up
the phone and you hear them talk. Walk up to anybody and speak: your words go to that agent as a real prompt.

<!-- When the page is online (Settings, Pages, Source: GitHub Actions):
**[Play the demo in your browser](https://abossard.github.io/quarter-life/)**: a recorded evening with made-up sessions, nothing to install.
It needs a computer with a graphics card and Chrome or Edge (nobody has tried Firefox and Safari yet), and loads about 200 MB the first time. With your own TUIOS: [start it on your machine](#start-it-on-a-mac).
-->

[![Over the bridge and through the gate](docs/media/arrival.webp)](docs/media/arrival.mp4)

| | |
| --- | --- |
| [![Two agents on the phone](docs/media/call.webp)](docs/media/call.mp4) One agent writes to another: the phone rings, and you hear both. | [![A library becomes a greenhouse](docs/media/restyle.webp)](docs/media/restyle.mp4) Ask the manager by radio for a greenhouse, and the library turns into one. |

**Click a picture for the film with sound.** The voices are the game's own text to speech. More scenes are being filmed.

![Four of the eight kinds of rooms: a reactor, a library, an alchemist's laboratory and a foundry, each with somebody at a desk](docs/images/rooms_a.webp)

TUIOS stays in charge. The castle shows only what TUIOS says, and everything you do goes back through TUIOS.
[docs/DESIGN.md](docs/DESIGN.md) lists what stands for what.

## Pictures

| | |
| --- | --- |
| ![The core, seen through an arch of the hall](docs/images/core.webp) The core of the keep. It beats with what your agents do. | ![The gate hall](docs/images/hall.webp) The way in. Declare all forks. |
| ![A radio room, a greenhouse, a great hall and an observatory](docs/images/rooms_b.webp) The other four kinds. Rooms look different, so that you find them again. | ![The keep at night](docs/images/castle.webp) The keep at night. |
| ![Looking at Mateo at his desk](docs/images/desk.webp) Look at somebody, and the visor says who they are and what they work on. | ![Speaking to Priya in the observatory](docs/images/speak.webp) Hold `V` and speak. What you say becomes their prompt. |
| ![At the terminal of Priya](docs/images/terminal.webp) `E` sits you down at their terminal. It is the real pane. | ![The directory](docs/images/directory.webp) `Tab` finds everybody and walks you there. |
| ![The manager in their office](docs/images/office.webp) The manager, their switchboard with a lamp for every room, and the cat. | ![Finding a place for a chest behind Farida's chair](docs/images/build.webp) `B` changes the room you are in, while everybody works on. |

All pictures and films are from the game itself, with made-up sessions.

## Start it on a Mac

**This is an early version.** It was built on Linux, and tested there and on GitHub's virtual Macs with an Apple chip. Nobody has tried it on a real Mac yet, with a real
microphone or with real agents. [Tell us what you see](#something-is-broken).

You need macOS 14 or newer (15.5 on a Mac with an Intel processor) and about 3 GB of free disk space. [On Linux](#on-linux) only the first two lines are different.

```sh
xcode-select --install          # Apple's command line tools, for the voices
brew install go tuios
git clone https://github.com/abossard/quarter-life && cd quarter-life
go build -o bin/quarterlife ./cmd/quarterlife
bin/quarterlife doctor          # says what is missing; a "note" is no fault
bin/quarterlife demo            # a made-up crew, touches nothing of yours
```

<details><summary>macOS 14 and older, or an Intel processor</summary>

- Homebrew has `go` and `tuios` ready only for Macs with an Apple chip, from macOS 15 on. For all others it has to build both first. It is quicker to take Go from [go.dev](https://go.dev/dl/) and TUIOS in one of [its other ways](https://github.com/Gaurav-Gosain/tuios#installation).
- From macOS 13 on, where the voices are too new, build with `go build -tags novoice -o bin/quarterlife ./cmd/quarterlife`: macOS then speaks with its own voice, and you type instead of speaking.

</details>

Then the real thing: have TUIOS running, open **another, ordinary terminal window** and start

```sh
bin/quarterlife
```

- **Read before you press `Y`.** The panel shows what TUIOS says about the prompt, and answers only that one. It was tried with scripted agents,
  not yet with real ones, so compare the first few with the agent's own terminal (`E`). When the bridge cannot show a prompt whole, you can only deny it here.
- Any TUIOS from 0.13.3 on works. With 0.13.3 itself a few details are missing; `bin/quarterlife doctor` names them.
- **Not inside a TUIOS pane.** TUIOS takes a program in one of its panes for an agent, not for you. You could then look
  around and talk, but not approve anything.
- **The first start takes a few minutes.** It downloads Godot 4.8 (66 MB, from its official release) and prepares the
  pictures. The voices and the speech recognition (about 830 MB) come in the background; until then there are subtitles.
  Every download is checked against a fixed checksum.
- **macOS asks for the microphone** the first time, on behalf of your terminal app. Without it you can still type.
- It finds out by itself how sharp it can draw and stay fluid. `--quality low` keeps it low, `--graphics plain` is for old machines, `--windowed` for a window, `--no-voice` for silence and without the voices to download.
- When the graphics card gives up and the window stays black, the castle opens again by itself with plainer graphics. `--graphics full` tries the full ones again.
- **To get rid of all of it**, delete this folder (a little over 1 GB with the prepared pictures) and `~/.cache/quarterlife` (Godot and the voices, almost 1 GB more; on a Mac the voices are in `~/Library/Caches/quarterlife`).
  Your settings, names and rooms are in `~/.config/quarterlife`, in `~/.local/state/quarterlife`, and in Godot's folder under `app_userdata/Quarter-Life`: that is in `~/Library/Application Support/Godot` on a Mac and in `~/.local/share/godot` on Linux.
  Godot itself leaves about 4 MB there and in `~/Library/Caches/Godot`, on Linux in `~/.config/godot` and `~/.cache/godot`. Keep those if you use Godot for something else.
- **To move or copy it**, use `tools/dist.sh`. It fills `dist/quarterlife` with the program, the voice libraries and the game. What `go build` makes
  finds those libraries only in Go's module cache, and does not start without them. The voices in it contain espeak-ng, so whoever gives that folder to others
  does so under the GPL-3.0, see [NOTICE.md](NOTICE.md).

### On Linux

```sh
sudo apt install git gcc golang-go   # on Ubuntu and Debian. Any Go from 1.21 on will do: it fetches the newer one that it needs
brew install tuios                   # without Homebrew: https://github.com/Gaurav-Gosain/tuios#installation
```

Then go on with `git clone` as above. The program for Windows is prepared but was never tried.

### In the browser instead

```sh
tools/web.sh                    # once: makes the web pack in build/web, for this step alone it needs Godot
bin/quarterlife demo --browser  # or without demo, for your own TUIOS
```

The castle then opens as a page in your browser, and nobody needs Godot who has a finished pack (`--pack FOLDER`, or a folder `web` beside the program).
Leave the terminal open: `Ctrl+C` there ends it, closing the tab does not, and `Enter` gives a new address when you closed the tab or want another browser.
The newest tab plays, an older one steps back. The address works once and only on this computer, so there is no use in sending it to anybody.
Tried in Chromium and Firefox on Linux, and the recorded evening also in Chrome on virtual Macs and Windows machines, all without a real graphics card. There the castle took two to three minutes to open.
Whether Safari can do it, how a real microphone does, and whether macOS opens the page by itself, nobody has seen yet.

## Keys

| Key | Does |
| --- | --- |
| `W` `A` `S` `D`, mouse | walk and look (the arrow keys look too); `Shift` runs, `Space` jumps, `C` crouches |
| hold `V` | speak to whoever you look at. Let go to send |
| `T` | type to them instead |
| `L` | hear their last answer again |
| `E` | use: doors, the lift, somebody's terminal. Hold `Esc` to get up from there |
| `Y` / `N` | approve or deny what an agent asks for |
| `P` | in an open prompt: always allow this. Shows what that covers and asks once more |
| `X` | interrupt an agent |
| `G` | call the manager, from anywhere |
| `B` | change the room you are in; `Ctrl+Z`, on a Mac `Cmd+Z`, takes a change back |
| `Tab` | directory of all rooms and people |
| `F`, `1`, `Esc` | flashlight, crowbar, menu |

The letters are places on a US keyboard. On another one, a German or Swiss one for example, the game shows the letters that are printed there.

## The manager

Somebody runs the place. The manager gives everyone a name, changes rooms when asked ("make this a greenhouse") and tells you
who needs you. At first that is a built-in manager that uses no AI. If you like, hire one of your own agents
for the job: that agent then works on **your** account and costs what your agents cost, so the game asks first.
Everything about it is in [docs/MANAGER.md](docs/MANAGER.md).

## What leaves your computer

Nothing that you say or that your agents write goes anywhere but to your own TUIOS. Speech and speech recognition run on your
computer. The bridge listens on 127.0.0.1 only, with a new password for every start. With `--browser` other users of the machine and other web pages
stay out, but programs that run as you, and extensions of your browser that may read every page, could get in. The only connections to the
outside are the first downloads, from GitHub and Hugging Face. What your agents send to their providers is up to them, as always.

## Something is broken?

[Open an issue](https://github.com/abossard/quarter-life/issues) with what you did, what you saw, what `bin/quarterlife doctor` says, and the end of
`~/.cache/quarterlife/logs/game.log`. Look through both first: names of your sessions and folders can stand in them.
A way past the password or into somebody's agents does not belong into an open issue: [SECURITY.md](SECURITY.md).

## Work on it

[CONTRIBUTING.md](CONTRIBUTING.md) is the short way in: how to build and test, and the few rules. [HANDOVER.md](HANDOVER.md) says how far it is and what is open.

## Licence

The code is under the MIT licence. Models, pictures, fonts and voices have their own free licences: [NOTICE.md](NOTICE.md).
Quarter-Life is not made, endorsed or sponsored by Valve, and has none of their material in it.
