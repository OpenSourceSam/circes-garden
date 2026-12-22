"""Synthesises the brewing sounds: a stir swish, a bubble pop and the potion fanfare (original)."""
import math, random, struct, wave
from pathlib import Path
SR = 22050; OUT = Path(__file__).resolve().parents[1] / "assets/audio/sfx"
def save(name, x):
    m = max(abs(v) for v in x) or 1
    with wave.open(str(OUT / name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(b"".join(struct.pack("<h", int(v / m * 21000)) for v in x))
def swish():
    rng = random.Random(1); lp = 0; out = []
    for i in range(int(.2 * SR)):
        t = i / (.2 * SR); lp += (.06 + .16 * math.sin(math.pi * t)) * (rng.uniform(-1, 1) - lp); out.append(lp * math.sin(math.pi * t) ** 1.5)
    return out
def pop():
    ph = 0; out = []
    for i in range(int(.12 * SR)):
        t = i / SR; ph += 2 * math.pi * (260 + 5200 * t) / SR; out.append(math.sin(ph) * math.exp(-t * 34))
    return out
def fanfare():
    buf = [0.0] * int(3.4 * SR)
    def note(f, at, dur, vol, soft=False):
        n = int(dur * SR); s = int(at * SR)
        for i in range(n):
            t = i / SR; env = min(1, t / (.05 if soft else .008)) * (math.exp(-t * (1.0 if soft else 2.6))) * min(1, (n - i) / (.08 * SR))
            v = math.sin(2 * math.pi * f * t) + .45 * math.sin(4 * math.pi * f * t) * math.exp(-t * 3) + .2 * math.sin(6 * math.pi * f * t) * math.exp(-t * 6)
            if s + i < len(buf): buf[s + i] += v * env * vol
    N = lambda k: 440 * 2 ** ((k - 69) / 12)
    for i, k in enumerate((62, 66, 69, 73, 74, 78, 81)): note(N(k), i * .085, .7, .5)      # a harp run up
    for k in (62, 69, 74, 78, 81): note(N(k), .68, 2.6, .42, True)                         # and a held D chord
    for i, k in enumerate((86, 90, 93, 98, 93, 98, 102)): note(N(k), .85 + i * .13, .8, .16)   # sparkle on top
    return buf
save("brew_swish.wav", swish()); save("brew_pop.wav", pop()); save("brew_fanfare.wav", fanfare())
