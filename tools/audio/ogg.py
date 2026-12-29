"""Writes Ogg Vorbis with ffmpeg and reads it back. Loops get a lead-in and an exact end, so that a decoder which jumps
from the last sample back to LEAD meets only sound that the encoder saw in one piece."""
import struct
import subprocess

import numpy as np

SR = 44100
LEAD = 11025  # samples before the loop starts: 0.25 s, a number that a float holds exactly
HOP = 1024    # Vorbis codes long blocks this far apart


def _table():
    out = []
    for i in range(256):
        r = i << 24
        for _ in range(8):
            r = ((r << 1) ^ 0x04C11DB7) & 0xFFFFFFFF if r & 0x80000000 else (r << 1) & 0xFFFFFFFF
        out.append(r)
    return out


_CRC = _table()


def _crc(data):
    c = 0
    for v in data:
        c = ((c << 8) & 0xFFFFFFFF) ^ _CRC[(c >> 24) ^ v]
    return c


def _pages(b):
    p = 0
    while p < len(b):
        n = b[p + 26]
        size = 27 + n + sum(b[p + 27:p + 27 + n])
        yield p, size
        p += size


def frames(path):
    """The length in samples, from the last page."""
    b = open(path, "rb").read()
    last = list(_pages(b))[-1][0]
    return struct.unpack_from("<q", b, last + 6)[0]


def _encode(path, x, quality, *more):
    x = np.atleast_2d(x)
    pcm = np.clip(x.T, -1, 1).astype("<f4").tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(x.shape[0]), "-i", "-", "-map_metadata", "-1",
                    "-fflags", "+bitexact", "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", str(quality), *more, path], input=pcm, check=True)


def write(path, x, quality=3.0):
    _encode(path, x, quality)


def _packets(b):
    """(packet, end in samples or -1) from a stream with about one packet on a page."""
    out, part = [], b""
    for p, size in _pages(b):
        n = b[p + 26]
        at = p + 27 + n
        done = []
        for lace in b[p + 27:p + 27 + n]:
            part += b[at:at + lace]
            at += lace
            if lace < 255:
                done.append(part)
                part = b""
        end, = struct.unpack_from("<q", b, p + 6)
        out += [(d, -1) for d in done[:-1]] + [(d, end) for d in done[-1:]]
    return out


def _page(number, packets, end, flags):
    lace = b"".join(b"\xff" * (len(p) // 255) + bytes([len(p) % 255]) for p in packets)
    head = struct.pack("<4sBBqIIIB", b"OggS", 0, flags, end, 25, number, 0, len(lace)) + lace + b"".join(packets)
    return head[:22] + struct.pack("<I", _crc(head)) + head[26:]


def write_loop(path, x, quality=3.0, turn=True):
    """One turn of a loop. The file also holds LEAD samples before it; set loop_offset = LEAD / SR.

    The codec adds a noise of its own, and that noise must not jump at the seam either. So the turn is stretched by a
    hair (6 ms at most) to a whole number of blocks, the encoder sees the next turn too, and the file is then cut at the
    packet that holds the end. Both sides of the seam are coded alike.

    turn: the file may start at another moment of the loop when that gives a better seam."""
    x = np.atleast_2d(x)
    n = round(x.shape[-1] / HOP) * HOP
    spec = np.fft.rfft(x)
    bins = n // 2 + 1
    spec = np.pad(spec, ((0, 0), (0, max(0, bins - spec.shape[-1]))))[:, :bins]
    x = np.fft.irfft(spec, n) * n / x.shape[-1]
    # A blow inside the loop can shift the blocks, so that they do not meet after all. Then start the turn elsewhere.
    tries = []
    for k in range(9 if turn else 1):
        turned = np.roll(x, -(k * n // 9), axis=-1)
        _write_turn(path, turned, quality)
        tries.append(seam(read(path)[:, LEAD:]))
        if tries[-1] < -45:
            return
    _write_turn(path, np.roll(x, -(int(np.argmin(tries)) * n // 9), axis=-1), quality)


def _write_turn(path, x, quality):
    n = x.shape[-1]
    around = np.take(x, np.arange(-LEAD, n + 8 * HOP), axis=-1, mode="wrap")
    _encode(path, around, quality, "-page_duration", "1")
    packets = _packets(open(path, "rb").read())
    cut = next(i for i, (_, end) in enumerate(packets) if end >= LEAD + n)
    out = [_page(0, [packets[0][0]], 0, 2), _page(1, [packets[1][0], packets[2][0]], 0, 0)]
    group, laces = [], 0
    for i in range(3, cut + 1):
        packet, end = packets[i]
        group.append(packet)
        laces += len(packet) // 255 + 1
        if i == cut or (end >= 0 and laces > 60) or laces + len(packets[i + 1][0]) // 255 + 1 > 250:
            out.append(_page(len(out), group, LEAD + n if i == cut else end, 4 if i == cut else 0))
            group, laces = [], 0
    with open(path, "wb") as f:
        f.write(b"".join(out))
    if frames(path) != LEAD + n or read(path).shape[-1] != LEAD + n:
        raise RuntimeError("no exact end for " + path)


def seam(x):
    """The step at the seam of a loop beyond the sharpest bends elsewhere, in dB against the whole sound."""
    bend = np.abs(np.diff(np.concatenate([x[:, -400:], x[:, :400]], axis=-1), 3)).max(0)[390:406].max()
    step = max(0.0, bend - np.percentile(np.abs(np.diff(x, 3)).max(0), 99.9)) / 2
    return float(20 * np.log10(step / np.sqrt(np.mean(x ** 2)) + 1e-5))


def read(path):
    head = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=channels", "-of", "csv=p=0", path], capture_output=True, text=True, check=True)
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").reshape(-1, int(head.stdout.strip().split(",")[0])).T.astype(float)
