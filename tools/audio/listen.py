"""An ear for a machine that has none: python listen.py MODEL_DIR [id ...]

Plays each sound to a neural tagger that was trained on AudioSet (527 kinds of real recordings) and prints what it
hears. Not needed to build the game. One of these does, unpacked anywhere:
  https://github.com/k2-fsa/sherpa-onnx/releases/tag/audio-tagging-models   (pip install sherpa-onnx)
Short sounds are laid out as they come in life, all variations in turn, over the faint hiss of a recording."""
import json
import os
import sys

os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")

import numpy as np
import sherpa_onnx

import dsp
import ogg
from render import ALL, AUDIO

EVERY = {"step": 0.55, "touch": 1.1, "blow": 1.3, "ui": 1.2, "creature": 1.6}


def scene(id, files, seconds=9.0):
    s = ALL[id]
    r = dsp.rng("listen/" + id)
    n = dsp.samples(seconds)
    out = np.zeros(n)
    takes = [ogg.read(os.path.join(AUDIO, "sounds", f + ".ogg")).mean(0) for f in files]
    if s.loop:
        x = takes[0][ogg.LEAD:]
        out = np.resize(x, n)
    else:
        gap = max(EVERY.get(s.kind, 2.2), max(len(t) for t in takes) / dsp.SR + (0.25 if s.kind != "step" else 0))
        if s.kind == "step":
            gap = 0.55
        at, k = 0.15, 0
        while at < seconds - 0.2:
            dsp.add(out, takes[k % len(takes)], at)
            at += gap * r.normal(1.0, 0.06)
            k += 1
    out *= 0.5 / np.abs(out).max()
    return out + dsp.noise(n, r, -4) * 10 ** (-52 / 20)  # no recording is silent


def main():
    folder = sys.argv[1]
    config = sherpa_onnx.AudioTaggingConfig(model=sherpa_onnx.AudioTaggingModelConfig(ced=os.path.join(folder, "model.int8.onnx"), num_threads=1), labels=os.path.join(folder, "class_labels_indices.csv"), top_k=527)
    ear = sherpa_onnx.AudioTagging(config)
    cat = json.load(open(os.path.join(AUDIO, "sounds.json")))
    score = [0, 0]
    for id in sys.argv[2:] or cat:
        stream = ear.create_stream()
        stream.accept_waveform(dsp.SR, scene(id, cat[id]["files"]).astype(np.float32))
        heard = ear.compute(stream)
        want = ALL[id].tags
        place = {e.name: (i + 1, e.prob) for i, e in enumerate(heard)}
        best = min((place[t] for t in want if t in place), default=None)
        if want:
            score[1] += 1
            score[0] += best is not None and best[0] <= 10
        print("%-20s %-9s %s" % (id, "#%d" % best[0] if best else "-", ", ".join("%s %.2f" % (e.name, e.prob) for e in heard[:6])), flush=True)
    print("%d of %d are heard as what they should be (one of their labels among the first ten of 527)" % tuple(score))


if __name__ == "__main__":
    main()
