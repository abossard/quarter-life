# Quarter-Life

*It is like half a life, but a quarter.*

Quarter-Life turns your running [TUIOS](https://github.com/Gaurav-Gosain/tuios) into a castle that you walk through in
first person. Every session is a room, every agent is a person at a desk, and when agents write to each other, they pick up
the phone and you hear them talk. Walk up to anybody and speak: your words go to that agent as a real prompt.

![The keep at night](docs/images/castle.webp)
![Four of the eight kinds of rooms](docs/images/rooms_a.webp)

TUIOS stays in charge. The castle shows only what TUIOS says, and everything you do goes back through TUIOS.
[docs/DESIGN.md](docs/DESIGN.md) lists what stands for what.

## Start it on a Mac

You need macOS 13 or newer and about 3 GB of free disk space.

```sh
xcode-select --install          # Apple's command line tools, for the voices
brew install go tuios
git clone <this repository> && cd quarter-life
go build -o bin/quarterlife ./cmd/quarterlife
bin/quarterlife doctor          # says what is missing
bin/quarterlife demo            # a made-up crew, touches nothing of yours
```

Then the real thing: have TUIOS running, open **another, ordinary terminal window** and start

```sh
bin/quarterlife
```

- **With TUIOS 0.13.3 from Homebrew the rooms stay empty for now.** See the state in [HANDOVER.md](HANDOVER.md). `demo` needs a newer TUIOS, too.
- **Not inside a TUIOS pane.** TUIOS takes a program in one of its panes for an agent, not for you. You could then look
  around and talk, but not approve anything.
- **The first start takes a few minutes.** It downloads Godot 4.8 (66 MB, from its official release) and prepares the
  pictures. The voices and the speech recognition (about 750 MB) come in the background; until then there are subtitles.
  Every download is checked against a fixed checksum.
- **macOS asks for the microphone** the first time, on behalf of your terminal app. Without it you can still type.
- `--quality low` if it runs slowly, `--windowed` for a window, `--no-voice` for silence.

Linux works the same way with a C compiler in place of Apple's tools. Windows is prepared but was never tried.

## Keys

| Key | Does |
| --- | --- |
| `W` `A` `S` `D`, mouse | walk and look; `Shift` runs, `Space` jumps, `Ctrl` or `C` crouches |
| hold `V` | speak to whoever you look at. Let go to send |
| `T` | type to them instead |
| `L` | hear their last answer again |
| `E` | use: doors, the lift, somebody's terminal |
| `Y` / `N` | approve or deny what an agent asks for |
| `X` | interrupt an agent |
| `G` | call the manager, from anywhere (coming) |
| `B` | change the room you are in; `Z` takes a change back (coming) |
| `Tab` | directory of all rooms and people |
| `F`, `1`, `Esc` | flashlight, crowbar, menu |

The letters are places on a US keyboard. The game shows the letter that your own keyboard has there.

## The manager

Somebody runs the place. The manager gives everyone a name, changes rooms when asked ("make this a greenhouse") and tells you
who needs you. At first that is a built-in manager that uses no AI. If you like, hire one of your own agents
for the job: that agent then works on **your** account and costs what your agents cost, so the game asks first.
Everything about it is in [docs/MANAGER.md](docs/MANAGER.md).

## What leaves your computer

Nothing that you say or that your agents write goes anywhere but to your own TUIOS. Speech and speech recognition run on your
computer. The bridge listens on 127.0.0.1 only, with a new password for every start. The only connections to the
outside are the first downloads, from GitHub and Hugging Face. What your agents send to their providers is up to them, as always.

## Work on it

[HANDOVER.md](HANDOVER.md) says how far it is and what is open, [CLAUDE.md](CLAUDE.md) how to build, test and take pictures.

## Licence

The code is under the MIT licence. Models, pictures, fonts and voices have their own free licences: [NOTICE.md](NOTICE.md).
Quarter-Life is not made, endorsed or sponsored by Valve, and has none of their material in it.
