# How the films are made

The films in the readme are the game itself: nothing is painted in, and ffmpeg only cuts, fades from one scene to the next and sets the loudness.
What is made up is the tape: the sessions, the people, what they say, and the voice of the visitor.

A film runs on game time. Godot's movie maker draws frame after frame and mixes the sound that belongs to each, however long that takes,
and `game/net/fixture.gd` plays a tape on the same clock. So picture and sound fit also when a machine without a GPU needs seconds for a frame.

```sh
tools/film.sh -v                  # once, and after each change of a line: speaks everything that the scenes ask for
tools/film.sh                     # shoots all scenes into films/, and joins them as showcase.mp4
SIZE=1920x1080 FPS=60 tools/film.sh call talk
```

| Part | What it is |
| --- | --- |
| `tools/film/make_show.py` | writes `game/dev/fixtures/show.json`: rooms, people, screens, and the acts that the scenes play. Lines are written here |
| `tools/film/voices` | speaks lines with the voices of the bridge, into `game/dev/film/voices/`, and listens whether the words are clear. Needs their models, which `quarterlife` downloads. What it makes is committed, so that neither GitHub nor the demo in a browser needs a voice of its own |
| `game/dev/film/film.gd` | the studio: starts the game, sets the stage without drawing it, and prints which frames belong to the film |
| `game/dev/film/film_scene.gd`, `film_camera.gd` | what scenes share: a camera on rails, the eyes and keys of the visitor, waiting for somebody to speak |
| `game/dev/film/film_recorder.gd` | a microphone for films: the visitor's line, heard and put into the talk panel at the same time |
| `game/dev/film/scenes/*.gd` | one file for each scene |
| `tools/film/listen.py` | measures a film: whether every line is there, louder than what is around it, and not over another one |

Without pictures a scene takes seconds. Do that first after a change; it prints who speaks when, and complains when it waits in vain:

```sh
. tools/env.sh
"$GODOT" --headless --path game --fixed-fps 24 res://dev/film/film.tscn -- --scene=call --fixture=res://dev/fixtures/show.json
```

**On GitHub**: Actions, Films, Run workflow. A job for each scene, one that joins them, and the clips lie in the artifacts of the run. The
machines there have no GPU, so they draw with `RENDERER=gl_compatibility`, the renderer of the browser version. A Mac or a PC with a GPU
films with the full one, with mist and light that bounces: leave `RENDERER` away.

Then rehearse small: `SIZE=640x360 FPS=8 QUALITY=low OUT=/tmp/rehearsal tools/film.sh call`.
