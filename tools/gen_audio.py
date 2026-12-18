#!/usr/bin/env python3
"""Generate Runegrinder's sound effects as WAV files (assets/audio/).

All sounds are synthesized from noise/sine primitives so no samples are
needed. Usage: python3 tools/gen_audio.py
"""
import math
import os
import random
import struct
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")
SR = 22050


def write_wav(name, samples):
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        frames = b"".join(
            struct.pack("<h", max(-32767, min(32767, int(s * 32767)))) for s in samples
        )
        w.writeframes(frames)
    print("wrote", path, len(samples), "samples")


def env(i, n, attack=0.005, decay=None):
    t = i / n
    a = min(1.0, (i / SR) / attack) if attack > 0 else 1.0
    d = math.exp(-3.0 * t) if decay is None else math.exp(-decay * t)
    return a * d


def tone(freq, dur, sweep=1.0, wave_fn=math.sin, attack=0.005, decay=6.0, vol=0.6):
    n = int(SR * dur)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / n
        f = freq * (sweep ** t)
        phase += 2 * math.pi * f / SR
        out.append(wave_fn(phase) * env(i, n, attack, decay) * vol)
    return out


def noise(dur, attack=0.002, decay=8.0, vol=0.6, lp=0.4, seed=1):
    rng = random.Random(seed)
    n = int(SR * dur)
    out = []
    prev = 0.0
    for i in range(n):
        x = rng.uniform(-1, 1)
        prev = prev + lp * (x - prev)  # one-pole lowpass
        out.append(prev * env(i, n, attack, decay) * vol)
    return out


def mix(*tracks):
    n = max(len(t) for t in tracks)
    out = [0.0] * n
    for t in tracks:
        for i, v in enumerate(t):
            out[i] += v
    lim = max(0.95, max(abs(v) for v in out))
    return [v / lim for v in out]


def concat(*tracks):
    out = []
    for t in tracks:
        out.extend(t)
    return out


def silence(dur):
    return [0.0] * int(SR * dur)


def main():
    os.makedirs(OUT, exist_ok=True)
    rnd = random.Random(7)

    # melee slash: filtered noise sweep down
    write_wav("slash", mix(noise(0.16, decay=14, vol=0.7, lp=0.55, seed=3),
                           tone(900, 0.14, sweep=0.35, vol=0.25, decay=10)))
    # hit flesh: low thud + noise burst
    write_wav("hit", mix(tone(140, 0.12, sweep=0.4, vol=0.9, decay=12),
                         noise(0.09, decay=22, vol=0.5, lp=0.3, seed=11)))
    # crit: heavier hit + metallic ring
    write_wav("crit", mix(tone(90, 0.2, sweep=0.35, vol=1.0, decay=9),
                          noise(0.14, decay=18, vol=0.6, lp=0.35, seed=12),
                          tone(2400, 0.3, sweep=0.97, vol=0.18, decay=4)))
    # spell cast: rising sine shimmer
    write_wav("cast", mix(tone(300, 0.28, sweep=3.2, vol=0.5, decay=5),
                          tone(620, 0.24, sweep=2.6, vol=0.3, decay=6, wave_fn=math.cos)))
    # fireball whoosh
    write_wav("fire", mix(noise(0.35, decay=5, vol=0.7, lp=0.7, seed=21),
                          tone(180, 0.3, sweep=1.8, vol=0.4, decay=4)))
    # ice: brittle high chimes
    write_wav("ice", mix(tone(1800, 0.2, sweep=1.4, vol=0.35, decay=9),
                         tone(2600, 0.16, sweep=0.7, vol=0.25, decay=11),
                         noise(0.1, decay=20, vol=0.2, lp=0.9, seed=31)))
    # lightning zap
    write_wav("zap", mix(noise(0.12, decay=30, vol=0.8, lp=0.95, seed=41),
                         tone(1200, 0.1, sweep=0.3, vol=0.3, decay=20)))
    # explosion (grenade / death burst)
    write_wav("boom", mix(tone(70, 0.5, sweep=0.3, vol=1.0, decay=6),
                          noise(0.45, decay=6, vol=0.8, lp=0.25, seed=51)))
    # monster death squelch
    write_wav("death", mix(tone(220, 0.3, sweep=0.25, vol=0.7, decay=7),
                           noise(0.25, decay=9, vol=0.5, lp=0.35, seed=61)))
    # player hurt
    write_wav("hurt", mix(tone(330, 0.18, sweep=0.5, vol=0.6, decay=9),
                          noise(0.1, decay=16, vol=0.3, lp=0.4, seed=71)))
    # level up: rising arpeggio
    arpeggio = []
    for k, f in enumerate((392, 523, 659, 784)):
        arpeggio.append(concat(silence(0.06 * k),
                               tone(f, 0.3, vol=0.5, decay=4)))
    write_wav("levelup", mix(*[t for t in arpeggio]))
    # ui click
    write_wav("click", tone(1200, 0.05, sweep=0.6, vol=0.4, decay=14))
    # flask drink
    write_wav("flask", mix(tone(500, 0.25, sweep=1.5, vol=0.3, decay=6),
                           noise(0.2, decay=8, vol=0.2, lp=0.6, seed=81)))
    # arrow shot
    write_wav("bow", mix(noise(0.1, decay=18, vol=0.5, lp=0.75, seed=91),
                         tone(500, 0.08, sweep=0.4, vol=0.3, decay=14)))
    # coin/xp tick
    write_wav("tick", tone(980, 0.04, vol=0.3, decay=16))
    # portal / floor descend
    write_wav("portal", mix(tone(200, 0.6, sweep=2.0, vol=0.5, decay=3),
                            tone(300, 0.5, sweep=0.5, vol=0.3, decay=4)))
    # empty / whiff
    write_wav("whiff", noise(0.12, decay=14, vol=0.35, lp=0.5, seed=101))
    # block / armor clang
    write_wav("clang", mix(tone(1500, 0.25, sweep=0.9, vol=0.4, decay=8),
                           tone(2100, 0.2, sweep=0.95, vol=0.3, decay=10),
                           noise(0.08, decay=24, vol=0.4, lp=0.9, seed=111)))
    print("done", len(os.listdir(OUT)), "files")


if __name__ == "__main__":
    main()
