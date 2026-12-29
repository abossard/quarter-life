"""The list of sounds: every recipe registers itself here with what the game needs to know to play it."""
from dataclasses import dataclass, field

# kind: (loudness in LUFS as measured by loudness(): the loudest `window` seconds for one-shots, the whole for loops;
#        window; bus; default level in dB; how far it carries; spread of pitch; spread of level in dB)
KINDS = {
    "step":    (-24.0, 0.10, "World", -8.0, "near", 0.05, 2.0),
    "touch":   (-24.0, 0.10, "World", -6.0, "near", 0.04, 1.5),
    "blow":    (-17.0, 0.10, "World", -4.0, "mid", 0.04, 1.0),
    "door":    (-20.0, 0.40, "World", -4.0, "far", 0.02, 0.5),
    "alarm":   (-18.0, 0.40, "World", -6.0, "far", 0.0, 0.0),
    "hum":     (-28.0, 0.40, "World", -8.0, "near", 0.0, 0.0),
    "engine":  (-24.0, 0.40, "World", -6.0, "mid", 0.0, 0.0),
    "creature": (-24.0, 0.20, "World", -10.0, "near", 0.06, 2.0),
    "ui":      (-24.0, 0.10, "UI", -8.0, "", 0.0, 0.0),
    "cue":     (-18.0, 0.40, "UI", -4.0, "", 0.0, 0.0),
    "chime":   (-18.0, 0.40, "World", -4.0, "mid", 0.0, 0.0),
    "sky":     (-20.0, 0.40, "Ambience", -6.0, "sky", 0.03, 2.0),
    "bed":     (-27.0, 0.40, "Ambience", -4.0, "", 0.0, 0.0),
    "stem":    (-22.0, 0.40, "Music", 0.0, "", 0.0, 0.0),
}


@dataclass
class Sound:
    id: str
    make: object
    kind: str
    use: str
    group: str
    count: int = 1
    loop: bool = False
    level: float = None          # default level in dB; the kind's when None
    loud: float = None           # target loudness; the kind's when None
    quality: float = None        # of the ogg; hums need more, or the seam ticks
    tags: tuple = field(default_factory=tuple)  # AudioSet labels that a listener should hear in it


ALL = {}
_group = ""


def group(name):
    global _group
    _group = name


def sound(id, kind, use, count=1, **more):
    """Registers make(r, i): r is a generator that belongs to this sound, i the number of the variation."""
    def deco(fn):
        assert id not in ALL, id
        ALL[id] = Sound(id, fn, kind, use, _group, count, **more)
        return fn
    return deco
