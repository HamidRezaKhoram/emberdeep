"""0.12.0 T4: generated stand-in ambience beds, one seamless loop per biome (docs/ASSETS.md,
"Biome sound"). Standard library only; the output is the same on every run. Used by
scripts/make-placeholders.py (its audio() adds ambience_files(), so the manifest records them
as generated and the script never overwrites a file of the owner's).

Each bed is LOOP_SECS long at RATE Hz, mono 16-bit: continuous layers (noise beds, wind,
water) are generated a little longer and their tail is faded into their head, drones have a
whole number of cycles, and every short event (a drip, a pick, a bird) wraps around the end,
so the loop has no seam. Then the bed is set to BED_RMS_DB (whole-file RMS) under a peak of
PEAK_DB. Short and small on purpose: the owner's own files replace them, by file name.

    python3 -I scripts/biome_sounds.py --write   write the missing beds (never overwrites)
"""
import io
import math
import random
import struct
import sys
import wave
from pathlib import Path

RATE = 11025          # Hz: a bed has nothing above ~5 kHz worth the bytes
LOOP_SECS = 8
N = RATE * LOOP_SECS
FADE = RATE // 2      # samples of the tail faded into the head
BED_RMS_DB = -27.0    # a little under the room ambiences (about -25.6 dB), since it plays under them
PEAK_DB = -3.0

# The biomes of the 0.12.0 contract (/home/claude/briefs/biome-contract.md). `crypt` has no bed
# of its own: ambience/crypt.wav, the crypt room's hum and drips, already is one (the game plays
# it once, as the bed). Biome ids match Biomes.info(id)["ambience"].
SHARED = ["cellars", "overgrown", "mines", "crypt", "fungal_deep"]
WORLD = {
    "hollow_hill": ["root_hollows", "barrows", "under_court"],
    "merehall": ["howes", "sea_caves", "drowned_hall"],
    "saltmill": ["ice_graves", "black_river", "mill_deeps"],
    "spindlefell": ["old_workings", "warrens", "sump"],
}
SHARES_ROOM_FILE = {"crypt"}


# --- building blocks -------------------------------------------------------------------------

def rng(name):
    return random.Random("biome:" + name)


def silence(n=N):
    return [0.0] * n


def white(r, n):
    return [r.uniform(-1, 1) for _ in range(n)]


def lowpass(x, a):
    """One-pole low-pass; `a` near 1 is duller."""
    out, y = [], 0.0
    for s in x:
        y = y * a + s * (1 - a)
        out.append(y)
    return out


def highpass(x, a):
    lp = lowpass(x, a)
    return [s - l for s, l in zip(x, lp)]


def resonate(x, freq, r=0.97, glide=None):
    """Two-pole resonator: a band of `x` around `freq` Hz (glide(i) -> Hz moves it)."""
    out, y1, y2 = [], 0.0, 0.0
    c = 2 * r * math.cos(2 * math.pi * freq / RATE)
    gain = (1 - r) * 2
    for i, s in enumerate(x):
        if glide is not None and i % 32 == 0:
            c = 2 * r * math.cos(2 * math.pi * glide(i) / RATE)
        y = s * gain + c * y1 - r * r * y2
        y2, y1 = y1, y
        out.append(y)
    return out


def seamless(x):
    """A layer generated N + FADE long, its tail faded into its head: a loop with no seam."""
    out = x[:N]
    for i in range(FADE):
        k = i / FADE
        out[i] = x[i] * k + x[N + i] * (1 - k)
    return out


def cycles(freq):
    """The nearest frequency with a whole number of cycles in the loop."""
    return max(1, round(freq * LOOP_SECS)) / LOOP_SECS


def drone(*parts):
    """Sines (freq, vol), each a whole number of cycles in the loop, gently swelling."""
    out = silence()
    for k, (f, v) in enumerate(parts):
        f = cycles(f)
        for i in range(N):
            sw = 0.75 + 0.25 * math.sin(2 * math.pi * (k + 1) * i / N + k)
            out[i] += v * sw * math.sin(2 * math.pi * f * i / RATE)
    return out


def swell(times, depth=0.5, phase=0.0):
    """An amplitude curve with `times` whole cycles in the loop (1 - depth .. 1)."""
    return [1 - depth * (0.5 + 0.5 * math.sin(2 * math.pi * times * i / N + phase)) for i in range(N)]


def times(a, b):
    return [x * y for x, y in zip(a, b)]


def add(out, ev, at, vol=1.0):
    """Adds a short event at sample `at`, wrapping around the loop's end."""
    for i, s in enumerate(ev):
        out[(at + i) % N] += s * vol


def scatter(out, r, make, count, vol=1.0):
    for _ in range(count):
        add(out, make(r), r.randrange(N), vol)


def echo(ev, delays=((0.15, 0.35), (0.31, 0.12))):
    longest = int(max(d for d, _ in delays) * RATE) + len(ev)
    out = [0.0] * longest
    for i, s in enumerate(ev):
        out[i] += s
    for d, g in delays:
        k = int(d * RATE)
        for i, s in enumerate(ev):
            out[k + i] += s * g
    return out


def sweep(f0, f1, secs, vol=1.0, attack=0.004, decay=None, vibrato=0.0, vib_rate=30.0):
    n = int(secs * RATE)
    out, ph = [], 0.0
    for i in range(n):
        t = i / n
        f = f0 * (f1 / f0) ** t * (1 + vibrato * math.sin(2 * math.pi * vib_rate * i / RATE))
        ph += f / RATE
        env = min(1.0, i / max(1, attack * RATE)) * ((1 - t) ** 2 if decay is None else math.exp(-i / (decay * RATE)))
        out.append(math.sin(2 * math.pi * ph) * env * vol)
    return out


def burst(r, secs, a=0.5, attack=0.002, hp=None):
    n = int(secs * RATE)
    x = lowpass(white(r, n), a)
    if hp is not None:
        x = highpass(x, hp)
    return [s * min(1.0, i / max(1, attack * RATE)) * (1 - i / n) ** 2 for i, s in enumerate(x)]


# --- the sounds a bed is made of ---------------------------------------------------------------

def drip(r):
    f = r.uniform(900, 1700)
    return echo(sweep(f, f * 1.7, 0.05, 0.5, 0.001, 0.018))


def pick(r):
    """A distant pick on stone: a dull knock and a short metallic ring, far off and echoing."""
    f = r.uniform(1500, 2300)
    ring = [a + b for a, b in zip(sweep(f, f * 0.99, 0.18, 0.35, 0.0005, 0.04),
                                  sweep(f * 2.76, f * 2.7, 0.18, 0.12, 0.0005, 0.02))]
    knock = burst(r, 0.04, 0.6)
    hit = [a + (knock[i] * 0.5 if i < len(knock) else 0.0) for i, a in enumerate(ring)]
    return echo(lowpass(hit, 0.35), ((0.12, 0.45), (0.26, 0.2), (0.41, 0.08)))


def picks(r):
    """Two or three blows in a working rhythm."""
    out = []
    for _ in range(r.randint(2, 3)):
        out += pick(r)[:int(0.55 * RATE)] + [0.0] * int(r.uniform(0.15, 0.35) * RATE)
    return out


def creak(r):
    """Old wood under weight: irregular grains through a resonance that slides."""
    secs = r.uniform(0.5, 0.9)
    n = int(secs * RATE)
    x = [0.0] * n
    at = 0.0
    rate = r.uniform(25, 45)
    while at < secs:
        i = int(at * RATE)
        if i < n:
            x[i] = r.uniform(0.6, 1.0)
        at += 1 / rate * r.uniform(0.7, 1.3)
    f0, f1 = r.uniform(280, 420), r.uniform(380, 560)
    y = resonate(x, f0, 0.985, lambda i: f0 + (f1 - f0) * i / n)
    return [s * math.sin(math.pi * i / n) * 3.0 for i, s in enumerate(y)]


def squeak(r):
    out = []
    for _ in range(r.randint(1, 3)):
        f = r.uniform(2800, 4200)
        out += sweep(f, f * r.uniform(0.85, 1.15), r.uniform(0.05, 0.11), 0.35, 0.005, vibrato=0.03, vib_rate=40) \
            + [0.0] * int(r.uniform(0.04, 0.12) * RATE)
    return out


def scurry(r):
    secs = r.uniform(0.4, 0.8)
    out = [0.0] * int(secs * RATE)
    for _ in range(r.randint(10, 20)):
        c = burst(r, 0.004, 0.1, hp=0.6)
        i = r.randrange(len(out) - len(c))
        for j, s in enumerate(c):
            out[i + j] += s * 0.6
    return out


def bird(r):
    """A small bird's phrase: a few quick chirps rising or falling."""
    out = []
    f = r.uniform(2300, 3600)
    up = r.random() < 0.5
    for _ in range(r.randint(3, 6)):
        f2 = f * (1.25 if up else 0.8)
        out += sweep(f, f2, r.uniform(0.04, 0.08), 0.3, 0.003, vibrato=0.02, vib_rate=55) + [0.0] * int(r.uniform(0.03, 0.08) * RATE)
        f *= r.uniform(0.95, 1.06)
    return out


def bubble(r):
    f = r.uniform(220, 520)
    return sweep(f, f * r.uniform(1.8, 2.6), r.uniform(0.03, 0.06), 0.35, 0.002, 0.015)


def bubbles(r):
    out = []
    for _ in range(r.randint(2, 5)):
        out += bubble(r) + [0.0] * int(r.uniform(0.03, 0.15) * RATE)
    return out


def puff(r):
    """A soft puff of spores: high, breathy, slow to rise."""
    n = int(r.uniform(0.3, 0.6) * RATE)
    x = highpass(white(r, n), 0.7)
    return [s * 0.25 * math.sin(math.pi * i / n) ** 2 for i, s in enumerate(x)]


def crack(r):
    """Ice settling: a sharp tick and a short high ring."""
    f = r.uniform(2600, 3800)
    tick = burst(r, 0.006, 0.05, hp=0.5)
    ring = sweep(f, f * 0.97, 0.12, 0.2, 0.0005, 0.03)
    return echo([(tick[i] if i < len(tick) else 0.0) + s for i, s in enumerate(ring)], ((0.09, 0.3), (0.2, 0.1)))


def chime(r, scale):
    """A fair-folk bell, far away: inharmonic partials and a long tail."""
    f = r.choice(scale)
    secs = 2.2
    parts = [(1.0, 0.3, 0.7), (2.4, 0.12, 0.4), (3.9, 0.06, 0.25)]
    out = [0.0] * int(secs * RATE)
    for m, v, d in parts:
        for i, s in enumerate(sweep(f * m, f * m, secs, v, 0.003, d)):
            out[i] += s
    return out


def knock(r, freq=None):
    """A heavy, far knock (stone on stone, a millwheel's beat)."""
    f = freq or r.uniform(55, 80)
    low = sweep(f * 1.3, f, 0.35, 0.6, 0.002, 0.09)
    thud = burst(r, 0.06, 0.8)
    return [s + (thud[i] * 0.5 if i < len(thud) else 0.0) for i, s in enumerate(low)]


def caw(r):
    """A crow far off over the mounds: a rough, nasal call, twice or thrice."""
    out = []
    for _ in range(r.randint(2, 3)):
        n = int(0.22 * RATE)
        f = r.uniform(520, 640)
        tone = [math.copysign(1.0, math.sin(2 * math.pi * f * (1 - 0.15 * i / n) * i / RATE)) for i in range(n)]
        x = resonate([t * 0.5 + w * 0.3 for t, w in zip(tone, white(r, n))], 1100, 0.95)
        out += [s * math.sin(math.pi * i / n) * 2.5 for i, s in enumerate(x)] + [0.0] * int(0.18 * RATE)
    return out


def groan(r):
    """Something huge settling in deep water: a slow low bend."""
    secs = r.uniform(1.4, 2.0)
    f = r.uniform(62, 80)
    return sweep(f, f * r.uniform(0.82, 0.9), secs, 0.5, 0.4)


def chitter(r):
    """Something small and many-legged talking in the walls: a fast run of clicks with a voice."""
    out = []
    for _ in range(r.randint(6, 12)):
        f = r.uniform(1800, 2600)
        out += sweep(f, f * 1.1, 0.012, 0.3, 0.0005) + [0.0] * int(r.uniform(0.015, 0.04) * RATE)
    return out


def trickle(r):
    """Dust or soil running a short way: a thin hiss of grains."""
    n = int(r.uniform(0.6, 1.2) * RATE)
    x = highpass(white(r, n), 0.5)
    out = []
    for i, s in enumerate(x):
        grain = 1.0 if r.random() < 0.08 else 0.25
        out.append(s * grain * 0.3 * math.sin(math.pi * i / n))
    return out


# --- continuous layers (seamless) ------------------------------------------------------------

def bed_noise(r, a=0.995, vol=1.0):
    """A low room rumble (brown-ish noise)."""
    return [s * vol * 8 for s in seamless(lowpass(white(r, N + FADE), a))]


def wind(r, centre, spread, gusts=2, r_q=0.985, vol=1.0):
    """Wind: noise through a resonance whose centre drifts, swelling `gusts` times a loop."""
    x = white(r, N + FADE)
    ph = r.uniform(0, 6.28)
    w = resonate(x, centre, r_q, lambda i: centre + spread * math.sin(2 * math.pi * gusts * i / N + ph))
    return times([s * vol * 2.5 for s in seamless(w)], swell(gusts, 0.6, ph))


def leaves(r, vol=1.0):
    """Wind in leaves: bright noise, gusting, with a flutter of rustles inside each gust."""
    x = highpass(lowpass(white(r, N + FADE), 0.3), 0.85)
    flutter = [0.6 + 0.4 * math.sin(2 * math.pi * cycles(9.0) * i / RATE) * math.sin(2 * math.pi * cycles(2.3) * i / RATE)
               for i in range(N)]
    return times(times([s * vol for s in seamless(x)], swell(2, 0.75, 1.0)), flutter)


def surf(r, vol=1.0):
    """The sea in a cave mouth: two slow waves a loop, a wash of low noise."""
    x = seamless(lowpass(white(r, N + FADE), 0.93))
    wave = [(0.5 - 0.5 * math.cos(2 * math.pi * 2 * i / N)) ** 1.5 for i in range(N)]
    return [s * w * vol * 4 for s, w in zip(x, wave)]


def river(r, vol=1.0):
    """Dark water running: a steady band of noise with a slow gurgle in it."""
    x = seamless(resonate(white(r, N + FADE), 480, 0.9))
    return times([s * vol * 2 for s in x], swell(3, 0.35))


def grind(r, vol=1.0):
    """A great stone turning: low noise that rises and falls with the wheel."""
    x = seamless(lowpass(white(r, N + FADE), 0.97))
    return times([s * vol * 5 for s in x], swell(4, 0.7))


def muffled(r, vol=1.0):
    """Under water: everything dull and close."""
    return [s * vol * 10 for s in seamless(lowpass(lowpass(white(r, N + FADE), 0.995), 0.9))]


# --- the beds --------------------------------------------------------------------------------

def bg(layer, rms_db):
    """A continuous layer set to `rms_db` (whole-file RMS), so the events stand out above it."""
    rms = math.sqrt(sum(v * v for v in layer) / len(layer)) or 1e-9
    g = 10 ** (rms_db / 20) / rms
    return [v * g for v in layer]


def mix(*layers):
    out = silence()
    for layer in layers:
        for i, s in enumerate(layer):
            out[i] += s
    return out


def events(r, *specs):
    """(make, count, vol) events scattered on one layer."""
    out = silence()
    for make, count, vol in specs:
        scatter(out, r, make, count, vol)
    return out


def bed(name):
    r = rng(name)
    hollow = (220.0, 247.5, 293.3, 330.0, 370.0)   # the Fair Court's chimes: a soft pentatonic
    recipes = {
        # shared biomes (the classic dungeon's, and every world's deep levels)
        "cellars": lambda: mix(bg(bed_noise(r, 0.996), -31), drone((55, 0.02)),
                               events(r, (creak, 2, 0.5), (squeak, 2, 0.35), (scurry, 2, 0.5), (drip, 1, 0.3))),
        "overgrown": lambda: mix(bg(leaves(r), -31), events(r, (bird, 5, 0.5), (drip, 1, 0.2))),
        "mines": lambda: mix(bg(bed_noise(r, 0.997), -30), drone((41, 0.02)),
                             events(r, (drip, 6, 0.5), (picks, 2, 0.35), (trickle, 1, 0.3))),
        "fungal_deep": lambda: mix(drone((49, 0.025), (73.5, 0.012)), bg(bed_noise(r, 0.995), -33),
                                   events(r, (bubbles, 5, 0.5), (puff, 4, 0.6), (drip, 2, 0.25))),
        # the Hollow Hill: mystic, courteous, uncanny, warm-lit
        "root_hollows": lambda: mix(bg(bed_noise(r, 0.997), -31), drone((65.4, 0.02)),
                                    events(r, (creak, 2, 0.35), (trickle, 3, 0.4), (lambda q: chime(q, hollow), 1, 0.3))),
        "barrows": lambda: mix(bg(wind(r, 340, 80, 2, 0.99), -28), drone((58, 0.015)), events(r, (knock, 1, 0.3), (trickle, 1, 0.25))),
        "under_court": lambda: mix(drone((110, 0.02), (165, 0.012), (220, 0.006)),
                                   events(r, (lambda q: chime(q, hollow), 3, 0.35), (drip, 1, 0.2))),
        # Hearthmere: grim, hearth-warm, heroic, fated
        "howes": lambda: mix(bg(wind(r, 420, 120, 2, 0.985), -28), drone((52, 0.015)), events(r, (caw, 1, 0.3))),
        "sea_caves": lambda: mix(bg(surf(r), -26), events(r, (drip, 4, 0.4))),
        "drowned_hall": lambda: mix(bg(muffled(r), -30), drone((46, 0.02)), events(r, (bubbles, 3, 0.35), (groan, 1, 0.4))),
        # the Saltmill: old, rhythmic, frost and hearth
        "ice_graves": lambda: mix(bg(wind(r, 900, 250, 2, 0.992), -31), events(r, (crack, 4, 0.45))),
        "black_river": lambda: mix(bg(river(r), -28), drone((44, 0.015)), events(r, (bubbles, 3, 0.3))),
        "mill_deeps": lambda: mix(bg(grind(r), -31), drone((36.75, 0.02)),
                                  _beats(r, 4, 0.45), events(r, (creak, 2, 0.3))),
        # Spindlefell: cozy, wry, bedtime-story, rising danger
        "old_workings": lambda: mix(bg(bed_noise(r, 0.997), -31), events(r, (drip, 3, 0.4), (trickle, 3, 0.35), (picks, 1, 0.25))),
        "warrens": lambda: mix(bg(bed_noise(r, 0.995), -33), events(r, (scurry, 3, 0.55), (chitter, 3, 0.4), (drip, 2, 0.3))),
        "sump": lambda: mix(bg(muffled(r), -32), drone((43, 0.015)), events(r, (bubbles, 4, 0.45), (drip, 4, 0.4))),
    }
    return level(recipes[name]())


def _beats(r, count, vol):
    """A millwheel's beat: `count` heavy knocks spaced evenly round the loop (the Saltmill's rhythm)."""
    out = silence()
    f = r.uniform(50, 60)
    for k in range(count):
        add(out, knock(r, f), k * N // count, vol)
    return out


def level(x):
    rms = math.sqrt(sum(s * s for s in x) / len(x)) or 1e-9
    peak = max(abs(s) for s in x) or 1e-9
    g = min(10 ** (BED_RMS_DB / 20) / rms, 10 ** (PEAK_DB / 20) / peak)
    return [s * g for s in x]


def wav(samples):
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(round(max(-1.0, min(1.0, s)) * 32767))) for s in samples))
    return buf.getvalue()


def biomes():
    out = list(SHARED)
    for own in WORLD.values():
        out += own
    return [b for b in out if b not in SHARES_ROOM_FILE]


def ambience_files():
    """{"audio/ambience/<biome>.wav": bytes} for make-placeholders.py's audio()."""
    return {"audio/ambience/%s.wav" % b: wav(bed(b)) for b in biomes()}


if __name__ == "__main__":
    if "--write" in sys.argv:
        game = Path(__file__).resolve().parent.parent / "game"
        for rel, data in ambience_files().items():
            p = game / rel
            if not any(p.with_suffix(e).is_file() for e in (".wav", ".ogg")):
                p.write_bytes(data)
                print("wrote", rel)
    else:
        print(__doc__)
