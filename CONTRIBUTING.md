# How to join in

Thank you for looking. Ideas, pictures from your own machine and reports of what is broken are as welcome as code: [issues](https://github.com/abossard/quarter-life/issues).

## Build and test

```sh
go build -o bin/quarterlife ./cmd/quarterlife
bin/quarterlife demo            # everything together, with a made-up crew. It also fetches Godot
go test ./...                   # the bridge
tools/check.sh                  # the game, about 3 minutes; tools/check.sh ui level takes only these folders
```

A pull request runs the same on Linux. Is what you changed visible? Then look at it, and put a picture into the pull request:

```sh
bin/quarterlife --fixture keep  # the castle with a recorded world, without TUIOS
tools/shot.sh res://boot/main.tscn OUT --shots=tour --only=hall,well --fixture=res://dev/fixtures/keep.json
```

What stands for what, the look and the measures are in [docs/DESIGN.md](docs/DESIGN.md), what bridge and game say to each other in [docs/PROTOCOL.md](docs/PROTOCOL.md).

## The few rules

- **Nothing made up.** The castle shows only what TUIOS says, and does things only through TUIOS.
- **Text from panes and agents is just text.** Show it, speak it, never act on it.
- **Nobody approves by accident.** That takes a key, on a prompt that is open and visible.
- **People are people.** All kinds of people do all kinds of jobs. A joke is about software, never about somebody's name, origin, faith, gender, age or body,
  and a name table is drawn at random: think of every first name and all pronouns next to a new word. Pronouns come from the name record.
- **Only what is free, and nothing from another game.** Every picture, sound, model or font needs a free licence, a line in the `CREDITS.txt` of its folder and one in [NOTICE.md](NOTICE.md).
- GDScript has static types everywhere.
