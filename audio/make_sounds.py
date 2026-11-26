"""Synthesizes every sound in The Tithe as 16-bit mono WAV files next to this script.
Nothing is sampled: it is all noise, filters and tones, so any sound can be retuned here.

    python make_sounds.py
"""
import os, wave
import numpy as np

SR = 44100
OUT = os.path.dirname(os.path.abspath(__file__))
rng = np.random.default_rng(7)


def save(name, x, peak=0.8):
    x = np.asarray(x, float)
    x = x / (np.abs(x).max() + 1e-9) * peak
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


def t(sec):
    return np.arange(int(sec * SR)) / SR


def lowpass(x, cutoff):
    """One-pole low-pass; cutoff may be a number or an array (a sweep)."""
    c = np.broadcast_to(np.asarray(cutoff, float), x.shape)
    a = 1 - np.exp(-2 * np.pi * c / SR)
    y = np.empty_like(x); acc = 0.0
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc); y[i] = acc
    return y


def lp(x, cutoff, n=2):
    for _ in range(n):
        x = lowpass(x, cutoff)
    return x


def hp(x, cutoff):
    return x - lp(x, cutoff, 1)


def env(n, a, d, curve=3.0):
    """Attack then exponential-ish decay, n samples, a and d in seconds."""
    k = np.arange(n) / SR
    e = np.where(k < a, k / max(a, 1e-4), np.exp(-(k - a) / max(d, 1e-4) * curve / 3))
    return e


def seamless(x, fade=1.0):
    """Crossfade the tail into the head so the file loops without a click."""
    f = int(fade * SR)
    head, tail = x[:f], x[-f:]
    r = np.linspace(0, 1, f)
    x = x[: -f].copy()
    x[:f] = head * r + tail * (1 - r)
    return x


# ---- ambience: the sea, swelling slowly, with a hiss of spray on each swell (loops)
d = 24.0
tt = t(d)
swell = 0.55 + 0.45 * np.sin(2 * np.pi * tt / 6.0) * np.sin(2 * np.pi * tt / 11.0 + 1)
body = lp(rng.standard_normal(len(tt)), 180 + 260 * swell, 2) * (0.6 + 0.4 * swell)
hiss = hp(rng.standard_normal(len(tt)), 2500) * np.clip(swell - 0.6, 0, 1) ** 2 * 0.25
lap = lp(rng.standard_normal(len(tt)), 900, 2) * (np.sin(2 * np.pi * tt * 0.55) > 0.92) * 0.6   # water slapping the planks
save("sea_loop", seamless(body + hiss + lp(lap, 600, 1)), 0.6)

# ---- drone under the sea; the game raises its volume with the debt (loops)
d = 20.0
tt = t(d)
beat = 0.5 + 0.5 * np.sin(2 * np.pi * tt / 10.0)
drone = (np.sin(2 * np.pi * 41.2 * tt) + 0.7 * np.sin(2 * np.pi * 41.9 * tt) + 0.35 * np.sin(2 * np.pi * 61.8 * tt + 0.3)
         + 0.25 * np.sin(2 * np.pi * 82.4 * tt) * beat)
drone += lp(rng.standard_normal(len(tt)), 70, 2) * 1.5
save("drone_loop", seamless(drone * (0.75 + 0.25 * beat)), 0.6)

# ---- night: a thin, wavering high tone and very sparse ticks (loops)
d = 16.0
tt = t(d)
whine = np.sin(2 * np.pi * (1320 + 9 * np.sin(2 * np.pi * tt * 0.13)) * tt) * (0.5 + 0.5 * np.sin(2 * np.pi * tt / 8))
save("night_loop", seamless(whine * 0.15 + lp(rng.standard_normal(len(tt)), 120, 2) * 0.5), 0.35)

# ---- raft creak: a sticky, pitch-bending rasp of wood
def creak(dur, f0, f1, seed):
    r = np.random.default_rng(seed)
    tt = t(dur)
    f = np.linspace(f0, f1, len(tt)) * (1 + 0.04 * r.standard_normal(len(tt)).cumsum() / np.sqrt(len(tt)))
    phase = np.cumsum(f) / SR
    pulses = (np.mod(phase, 1.0) < 0.08).astype(float) * (0.6 + 0.4 * r.random(len(tt)))
    x = lp(pulses, 1600, 1) - lp(pulses, 220, 1)
    return x * np.sin(np.pi * np.linspace(0, 1, len(tt))) ** 0.6

for i, (f0, f1) in enumerate([(60, 38), (90, 70), (45, 55)]):
    save("creak_%d" % i, creak(0.9 + 0.3 * i, f0, f1, i), 0.5)

# ---- casting: a whip of line, then a plop
tt = t(0.7)
whoosh = hp(rng.standard_normal(len(tt)), 1200) * env(len(tt), 0.08, 0.15)
plop_t = t(0.35)
plop = np.sin(2 * np.pi * (380 - 260 * np.minimum(plop_t / 0.12, 1)) * plop_t) * env(len(plop_t), 0.002, 0.08)
x = whoosh * 0.5
x[int(0.32 * SR): int(0.32 * SR) + len(plop)] += plop
save("cast", x, 0.7)

# ---- a bite: two quick tugs on the line, a small splash
tt = t(0.55)
tug = np.zeros(len(tt))
for s in (0.0, 0.18):
    i = int(s * SR); n = int(0.09 * SR)
    tug[i:i + n] += np.sin(2 * np.pi * 95 * t(0.09)) * env(n, 0.003, 0.03)
splash = lp(rng.standard_normal(len(tt)), 2600, 1) * env(len(tt), 0.005, 0.12) * 0.35
save("bite", tug + splash, 0.8)

# ---- catch landed: a wet slap on the planks, a short low thud
tt = t(0.6)
slap = lp(rng.standard_normal(len(tt)), 3500, 1) * env(len(tt), 0.001, 0.05)
thud = np.sin(2 * np.pi * 70 * tt) * env(len(tt), 0.002, 0.12)
save("catch", slap * 0.6 + thud, 0.8)

# ---- a missed strike: line going slack, a soft descending whistle
tt = t(0.5)
save("miss", np.sin(2 * np.pi * np.cumsum(np.linspace(520, 260, len(tt))) / SR) * env(len(tt), 0.01, 0.15) * 0.6
     + lp(rng.standard_normal(len(tt)), 900, 1) * env(len(tt), 0.01, 0.1) * 0.2, 0.5)

# ---- hook thrown at salvage, and salvage pulled aboard
tt = t(0.35)
save("hook", hp(rng.standard_normal(len(tt)), 1800) * env(len(tt), 0.04, 0.08) * 0.6
     + np.sin(2 * np.pi * 1900 * tt) * env(len(tt), 0.001, 0.02) * 0.4, 0.6)
tt = t(0.5)
save("salvage", lp(rng.standard_normal(len(tt)), 1200, 1) * env(len(tt), 0.002, 0.06)
     + np.sin(2 * np.pi * 140 * tt) * env(len(tt), 0.002, 0.08) * 0.6, 0.6)

# ---- building: three hammer knocks on wood
x = np.zeros(int(0.8 * SR))
for k, s in enumerate((0.0, 0.22, 0.44)):
    n = int(0.16 * SR); i = int(s * SR)
    knock = (np.sin(2 * np.pi * (210 + 20 * k) * t(0.16)) + 0.6 * lp(rng.standard_normal(n), 2500, 1)) * env(n, 0.001, 0.035)
    x[i:i + n] += knock
save("build", x, 0.8)

# ---- crafting: a short rasp of a file on metal
tt = t(0.45)
rasp = hp(rng.standard_normal(len(tt)), 3000) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 18 * tt))) * env(len(tt), 0.02, 0.25)
save("craft", rasp, 0.5)

# ---- drinking and eating
tt = t(0.6)
gulp = sum(np.sin(2 * np.pi * (300 - 120 * ((tt - s) / 0.12).clip(0, 1)) * tt) * ((tt > s) & (tt < s + 0.12)) for s in (0.0, 0.25))
save("drink", lp(gulp, 900, 1), 0.6)
tt = t(0.4)
save("eat", lp(rng.standard_normal(len(tt)), 1800, 1) * (np.sin(2 * np.pi * 9 * tt) > 0.2) * env(len(tt), 0.01, 0.3), 0.5)

# ---- the thing beneath settles: a sub-bass swell and a long groan
tt = t(3.5)
sub = np.sin(2 * np.pi * (34 + 6 * np.sin(2 * np.pi * tt / 3.5)) * tt) * np.sin(np.pi * tt / 3.5) ** 2
groan = lp(rng.standard_normal(len(tt)) * (0.5 + 0.5 * np.sin(2 * np.pi * (2.5 + tt) * tt)), 260, 2)
save("beneath", sub + groan * 2.5 * np.sin(np.pi * tt / 3.5), 0.9)

# ---- a bite into the raft: a crunch of splintering wood
tt = t(0.5)
crunch = lp(rng.standard_normal(len(tt)) * (rng.random(len(tt)) < 0.05), 3000, 1) * env(len(tt), 0.002, 0.18)
save("gnaw", crunch + np.sin(2 * np.pi * 55 * tt) * env(len(tt), 0.003, 0.15) * 0.8, 0.9)

# ---- a tile lost: a long splintering crack, then water closing over it
tt = t(2.2)
crack = lp(rng.standard_normal(len(tt)) * (rng.random(len(tt)) < 0.08), 2500, 1) * env(len(tt), 0.002, 0.5)
glug = sum(np.sin(2 * np.pi * (180 + 40 * k) * tt) * env(len(tt), 0.01, 0.06) * ((tt > 0.6 + 0.18 * k)) for k in range(4))
save("tile_lost", crack + lp(rng.standard_normal(len(tt)), 400, 2) * np.sin(np.pi * tt / 2.2) * 1.5 + glug * 0.3, 0.9)

# ---- driving it off (E): a hard knock on the hull, the water churning away
tt = t(0.6)
save("repel", np.sin(2 * np.pi * 90 * tt) * env(len(tt), 0.001, 0.08) + lp(rng.standard_normal(len(tt)), 700, 2) * env(len(tt), 0.05, 0.3) * 1.5, 0.8)

# ---- something new for the bestiary: a cold, slightly wrong chime
tt = t(2.0)
chime = sum(np.sin(2 * np.pi * f * tt) * np.exp(-tt * (1.5 + i)) for i, f in enumerate((587.3, 622.3, 880.0, 1244.5)))
save("discover", chime, 0.5)

# ---- the tithe comes due: everything drops away into a vast low chord
tt = t(6.0)
chord = sum(np.sin(2 * np.pi * f * tt) for f in (32.7, 38.9, 49.0, 65.4, 77.8))
swell = np.minimum(tt / 2.0, 1) * np.exp(-np.maximum(tt - 3, 0) / 2)
save("tithe", chord * swell + lp(rng.standard_normal(len(tt)), 90, 2) * 3 * swell, 0.95)

# ---- day breaks: a gull far off; night falls: a deep bell
tt = t(1.4)
gull = np.sin(2 * np.pi * np.cumsum(1500 + 500 * np.sin(2 * np.pi * 3.2 * tt) * np.exp(-tt * 1.5)) / SR) * env(len(tt), 0.05, 0.4)
save("dawn", hp(gull, 600) * 0.4, 0.35)
tt = t(5.0)
bell = sum(a * np.sin(2 * np.pi * f * tt) * np.exp(-tt * k) for f, a, k in ((110, 1, 0.6), (220.6, 0.6, 0.9), (331.8, 0.4, 1.3), (551, 0.25, 2)))
save("dusk", bell, 0.5)

# ---- interface: a soft wooden click, and a dull "can't" knock
tt = t(0.08)
save("ui_click", np.sin(2 * np.pi * 900 * tt) * env(len(tt), 0.001, 0.012), 0.3)
tt = t(0.18)
save("ui_deny", np.sin(2 * np.pi * 140 * tt) * env(len(tt), 0.002, 0.05), 0.4)

# ---- death
tt = t(4.0)
save("death", sum(np.sin(2 * np.pi * f * tt * (1 - 0.06 * tt)) for f in (110, 130.8, 164.8)) * np.exp(-tt * 0.7)
     + lp(rng.standard_normal(len(tt)), 300, 2) * np.exp(-tt * 0.5) * 2, 0.7)

print(sorted(f for f in os.listdir(OUT) if f.endswith(".wav")))
