#!/usr/bin/env python3
"""Measures the sound of films that tools/film.sh shot: tools/film/listen.py films call talk

For every line that the game says was spoken: when it begins, how long after that the sound begins, how loud it is, and how loud
the seconds without any words are. It complains about lines that are not there, too quiet, late, or over one another.
"""
import array, math, re, subprocess, sys

RATE = 8000
STEP = 0.02

def loudness(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-map", "0:a", "-ac", "1", "-ar", str(RATE), "-af", "highpass=f=150", "-f", "s16le", "-"], capture_output=True, check=True).stdout
    a = array.array("h", raw)
    n = int(RATE * STEP)
    return [math.sqrt(sum(x * x for x in a[i:i + n]) / n) / 32768 for i in range(0, len(a) - n, n)]

def db(x):
    return 20 * math.log10(max(x, 1e-6))

def mean(part):
    return math.sqrt(sum(x * x for x in part) / len(part)) if part else 0.0

def main():
    folder, bad = sys.argv[1], 0
    for scene in sys.argv[2:]:
        log = open(f"{folder}/raw/{scene}.log", errors="replace").read()
        fps = int(re.search(r"@ (\d+) FPS", log).group(1))
        first = int(re.search(r"^FILM start (\d+)", log, re.M).group(1))
        lines = sorted(((int(f) - first) / fps, float(s), who, text) for f, s, who, text in re.findall(r"^FILM says (\d+) ([\d.]+) ([^:]+): (.*)$", log, re.M))
        level = loudness(f"{folder}/raw/{scene}.mkv")
        spoken = [False] * len(level)
        for t, s, _, _ in lines:
            for i in range(int(max(t - 0.1, 0) / STEP), min(int((t + s + 0.3) / STEP), len(level))):
                spoken[i] = True
        # The usual moment without words: a bell may be louder than anybody.
        quiet = sorted(x for x, on in zip(level, spoken) if not on) or [0.0]
        rest = quiet[len(quiet) // 2]
        print(f"{scene}: {len(level) * STEP:.1f} s, without words {db(rest):.0f} dB, loudest {db(max(level)):.0f} dB")
        for k, (t, s, who, text) in enumerate(lines):
            part = level[int(max(t, 0) / STEP):int((t + s) / STEP)]
            loud = mean(part)
            floor = max(loud * 0.25, 1e-5)
            begins = next((i * STEP for i, x in enumerate(part) if x > floor), 9.0)
            faults = []
            if db(loud) < db(rest) + 6 or db(loud) < -45:
                faults.append("TOO QUIET")
            if begins > 0.35:
                faults.append("LATE")
            if k and t < lines[k - 1][0] + lines[k - 1][1] - 0.15:
                faults.append("OVER THE LINE BEFORE")
            if t + s > len(level) * STEP + 0.05:
                faults.append("CUT OFF")
            bad += len(faults)
            print(f"  {t:5.1f} s +{begins:.2f}  {s:4.1f} s  {db(loud):4.0f} dB  {who}: {text}  {' '.join(faults)}")
        if "no recording" in log:
            bad += 1
            print("  SOMEBODY BABBLES")
    sys.exit(1 if bad else 0)

if __name__ == "__main__":
    main()
