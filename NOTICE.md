# What is in here and whose it is

Each folder with outside parts has a `CREDITS.txt` with addresses, versions and full texts. This is the overview.

| What | By | Licence | Where |
| --- | --- | --- | --- |
| People and their movements | Microsoft Rocketbox Avatar Library | MIT | `game/characters`, `game/player/assets` |
| Props, stone, wood, metal, skies | Poly Haven | CC0 | `game/assets` |
| Fonts Cinzel, Rajdhani, VT323, JetBrains Mono Nerd Font, Kalam | their authors | SIL OFL 1.1 | `game/assets/fonts`, `game/level/fonts`, `game/station/fonts` |
| Outline of the continents | Natural Earth, through world-atlas | public domain, ISC | `game/rooms/themes/signals_room.gd` |
| Sounds and music | made for this project by the recipes in `tools/audio` | MIT, as the project | `game/audio` |
| Spoken lines of the films and of the demo | made for this project with the voices below: Piper, trained on LibriTTS-R and on the CSTR VCTK Corpus | CC BY 4.0 | `game/dev/film/voices` |

Linked into the program, with the full texts in [licences](licences):

| What | Licence |
| --- | --- |
| sherpa-onnx and its Go bindings, with ONNX Runtime (MIT) and piper-phonemize (MIT) | Apache-2.0 |
| espeak-ng, inside sherpa-onnx | GPL-3.0-or-later |
| CMU Pronouncing Dictionary, `internal/voice/cmudict.gz` | BSD-2-Clause style, full text in `game/voice/CREDITS.txt` |
| github.com/coder/websocket | ISC |
| golang.org/x/term, golang.org/x/sys | BSD-3-Clause |

Downloaded on the first start, not in this repository:

| What | Licence |
| --- | --- |
| Godot Engine 4.8 | MIT |
| Voices: Piper `en_US-libritts_r-medium`, trained on LibriTTS-R | CC BY 4.0 |
| Voices with more accents: Piper `en_GB-vctk-medium`, trained on the CSTR VCTK Corpus | CC BY 4.0 |
| Speech recognition: Parakeet Ultra by Moondream, from NVIDIA's Parakeet TDT | CC BY 4.0 |
| Silero VAD | MIT |

**About the voices:** the models and what is spoken with them are given under CC BY 4.0, as their model cards say. Both models were trained further from
Piper's English "lessac" voice, and the recordings of that one are licensed for research only. Whether that reaches a model that was trained further, or
its speech, is an open question. If you want to use the voices or the spoken lines commercially, look into it first, or use other voices.

**Before you publish a finished program:** because of espeak-ng, a binary that contains the voices has to be passed on under
the terms of the GPL-3.0. The source code here stays under MIT. A build with the tag `novoice` has no such part.
