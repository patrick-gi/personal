#!/usr/bin/env python3
"""Synthesizes LoveQuest's two original sound effects (no third-party samples, so no licensing needed).
Usage: python3 Tools/generate_audio.py
"""
import math, pathlib, struct, wave

OUT = pathlib.Path(__file__).resolve().parent.parent / "LoveQuest" / "Resources" / "Audio"
RATE = 44100

def write(name, samples):
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767 * 0.6)) for s in samples))

def chime():
    # Soft two-note bell: E5 then B5, exponential decay with a gentle overtone.
    out = []
    for i in range(int(RATE * 1.2)):
        t = i / RATE
        s = 0.0
        for start, f in ((0.0, 659.25), (0.18, 987.77)):
            if t >= start:
                tt = t - start
                env = math.exp(-tt * 3.5) * min(1, tt * 200)
                s += env * (math.sin(2 * math.pi * f * tt) + 0.25 * math.sin(2 * math.pi * 2 * f * tt))
        out.append(s * 0.5)
    return out

def card_flip():
    # Short filtered "whoosh": noise burst shaped by a fast envelope plus a soft low thump.
    import random
    random.seed(7)
    out, prev = [], 0.0
    n = int(RATE * 0.18)
    for i in range(n):
        t = i / RATE
        env = math.sin(math.pi * i / n) ** 2
        prev = prev * 0.85 + random.uniform(-1, 1) * 0.15  # one-pole low-pass
        thump = math.exp(-t * 40) * math.sin(2 * math.pi * 140 * t)
        out.append(env * prev * 2.5 + 0.3 * thump)
    return out

write("chime.wav", chime())
write("card_flip.wav", card_flip())
print("wrote", sorted(p.name for p in OUT.glob("*.wav")))
