"""Rechnet Musik und Klänge nach assets/audio. Braucht numpy (steckt in Blenders Python) und ffmpeg:
blender -b --factory-startup -P tools/audio.py -- [Gruppe ...]     Gruppen: effekte, schleifen, menue, kampf
"""
import os, subprocess, sys, tempfile, wave
import numpy as np

SR = 44100
OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "assets", "audio"))
TAU = 2 * np.pi
rng = np.random.default_rng(4)


# --- Werkzeug ---------------------------------------------------------------

def T(sec): return np.arange(int(SR * sec)) / SR
def noise(n): return rng.uniform(-1, 1, n)
def env(t, attack, decay): return np.minimum(t / max(attack, 1e-5), 1.0) * np.exp(-np.maximum(t - attack, 0) / decay)
def sweep(f): return np.sin(TAU * np.cumsum(f) / SR)
def norm(x, peak=0.89): return x / (np.max(np.abs(x)) + 1e-9) * peak
def drive(x, k): return np.tanh(x * k) / np.tanh(k)


def band(x, lo=0.0, hi=1e9, soft=0.35):
    """Bandpass über die FFT. Rechnet im Kreis, Schleifen bleiben dadurch nahtlos."""
    n = x.shape[-1]
    f = np.fft.rfftfreq(n, 1 / SR) + 1e-3
    g = np.ones_like(f)
    if lo > 0: g *= 1 / (1 + (lo / f) ** (2 / soft))
    if hi < 1e8: g *= 1 / (1 + (f / hi) ** (2 / soft))
    return np.fft.irfft(np.fft.rfft(x) * g, n)


def peak(x, f0, q, gain):
    n = x.shape[-1]
    f = np.fft.rfftfreq(n, 1 / SR)
    return np.fft.irfft(np.fft.rfft(x) * (1 + gain * np.exp(-((f - f0) / (f0 / q)) ** 2)), n)


def room(x, sec, mix, lo=150, hi=5000, wrap=False):
    n = x.shape[-1]
    t = T(sec)
    ir = band(noise(len(t)) * np.exp(-t * 6.9 / sec), lo, hi)
    ir /= np.sqrt(np.sum(ir ** 2))
    if wrap:
        k = np.zeros(n); k[:min(n, len(ir))] = ir[:n]
        wet = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(k), n)
        return x + wet * mix
    m = n + len(ir)
    wet = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)
    out = np.zeros(m); out[:n] = x
    return out + wet * mix


def metal(sec, base, count=9, decay=0.25, bright=1.0):
    t = T(sec); x = np.zeros(len(t))
    for i in range(count):
        f = base * (1 + i * 0.83 + rng.uniform(-0.2, 0.3)) ** 1.12
        if f < 15000:
            x += np.sin(TAU * f * t + rng.uniform(0, TAU)) * np.exp(-t / (decay / (1 + i * 0.35))) * (0.6 + 0.4 * rng.random()) * bright ** i
    return x / count * 2.2


def put(x, y, at, g=1.0):
    i = int(at * SR); n = min(len(y), len(x) - i)
    if n > 0: x[i:i + n] += y[:n] * g


def save(name, x, peak_=0.89, q=4):
    x = np.asarray(x, dtype=float)
    if x.ndim == 1: x = x[None, :]
    if peak_: x = norm(x, peak_)
    d = (np.clip(x, -1, 1) * 32767).astype("<i2").T.copy(order="C")
    tmp = os.path.join(tempfile.gettempdir(), "salzgrund_%s.wav" % name)
    with wave.open(tmp, "wb") as w:
        w.setnchannels(x.shape[0]); w.setsampwidth(2); w.setframerate(SR); w.writeframes(d.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", str(q), os.path.join(OUT, name + ".ogg")], check=True)
    os.remove(tmp)
    print("KLANG %s %.2f s" % (name, x.shape[1] / SR))


def fade(x, sec=0.03):
    n = int(sec * SR); x = x.copy(); x[-n:] *= np.linspace(1, 0, n); return x


# --- Effekte ----------------------------------------------------------------

def shot(sec, thump, hiss, body, k=3.0, tail=0.5):
    t = T(sec)
    x = sweep(thump[0] * np.exp(-t * 26) + thump[1]) * np.exp(-t / thump[2]) * 1.1
    x += band(noise(len(t)), 700, hiss[0]) * np.exp(-t / hiss[1]) * 1.3
    x += band(noise(len(t)), 120, 1100) * np.exp(-t / body) * 1.2
    x[:40] += np.linspace(1, 0, 40) * 1.4
    return fade(room(drive(x, k), tail, 0.28))


def explosion(sec, size):
    t = T(sec); n = len(t)
    x = sweep(110 / size * np.exp(-t * 9) + 34 / size ** 0.5) * np.exp(-t / (0.28 * size)) * 1.7
    x += band(noise(n), 30, 420) * np.exp(-t / (0.3 * size)) * 2.0
    x += band(noise(n), 300, 6000) * np.exp(-t / (0.09 * size)) * 1.4
    x[:60] += np.linspace(1.5, 0, 60)
    crumble = np.zeros(n)
    for _ in range(int(26 * size)):
        put(crumble, band(noise(int(SR * 0.05)), 600, 5200) * np.exp(-T(0.05) / 0.011), 0.15 + rng.random() ** 1.6 * (sec - 0.3), rng.uniform(0.05, 0.3))
    return fade(room(drive(x, 2.6) + crumble * np.exp(-t / (0.5 * size)), 1.5 * size, 0.4, 60, 2600), 0.2)


def effects():
    save("mg", shot(0.2, (240, 70, 0.035), (7000, 0.022), 0.04, 3.4, 0.35), 0.8)
    save("dreh", shot(0.13, (320, 90, 0.02), (9000, 0.014), 0.022, 3.0, 0.2), 0.75)
    save("schrot", room(shot(0.5, (260, 48, 0.10), (6500, 0.07), 0.12, 5.0, 0.9), 0.4, 0.1))
    save("boom_klein", explosion(1.3, 0.8)); save("boom_gross", explosion(2.4, 1.5))
    t = T(1.0); n = len(t)
    r = band(noise(n), 500, 5200) * env(t, 0.03, 0.32) + band(noise(n), 60, 420) * env(t, 0.01, 0.22) * 1.8 + sweep(520 - 330 * t) * env(t, 0.02, 0.2) * 0.18
    save("rakete", fade(room(drive(r, 2.2), 0.7, 0.2)))
    t = T(0.6)
    save("moerser", fade(room(drive(sweep(210 * np.exp(-t * 18) + 62) * np.exp(-t / 0.12) * 1.6 + band(noise(len(t)), 200, 1800) * np.exp(-t / 0.03), 2.4), 0.8, 0.35)))
    t = T(0.8)
    save("saege", fade(room(metal(0.8, 1150, 8, 0.4) * (0.65 + 0.35 * np.sin(TAU * 46 * t)) + band(noise(len(t)), 2500, 9000) * env(t, 0.01, 0.12) * 0.6, 0.5, 0.2)))
    t = T(0.55); n = len(t)
    crack = np.zeros(n)
    for _ in range(46): put(crack, band(noise(700), 1200, 12000) * np.exp(-np.arange(700) / 90), rng.random() ** 1.5 * 0.42, rng.uniform(0.3, 1))
    buzz = np.sign(np.sin(TAU * 100 * t)) * band(noise(n), 700, 7000)
    save("blitz", fade(room(drive(crack + buzz * np.exp(-t / 0.13) * 0.9, 2.5), 0.6, 0.25)))
    t = T(0.6)
    save("harpune", fade(room(shot(0.25, (380, 90, 0.05), (4200, 0.05), 0.05, 2.0, 0.2)[:int(SR * 0.25)], 0.3, 0.1)) )
    t = T(1.1); n = len(t)
    save("schiene", fade(room(drive(sweep(2600 * np.exp(-t * 9) + 55) * np.exp(-t / 0.22) * 1.2 + np.sin(TAU * 1760 * t + 5 * np.sin(TAU * 220 * t)) * np.exp(-t / 0.09) * 0.6 + band(noise(n), 60, 900) * np.exp(-t / 0.12) * 1.5, 3), 1.4, 0.45)))
    x = np.zeros(int(SR * 0.4)); put(x, metal(0.2, 420, 7, 0.05), 0); put(x, metal(0.25, 300, 7, 0.06), 0.09, 0.8); put(x, band(noise(2000), 200, 2500) * np.exp(-np.arange(2000) / 300), 0.09, 0.6)
    save("ablegen", fade(x))
    x = np.zeros(int(SR * 1.0))
    for i, a in enumerate([0, 0.26, 0.46, 0.6, 0.7, 0.78, 0.84]): put(x, np.sin(TAU * 1900 * T(0.05)) * np.sin(np.pi * T(0.05) / 0.05), a)
    save("zuender", x, 0.5)
    for name, base, dec in [("blech", 260, 0.22), ("kling", 2100, 0.16)]:
        x = metal(0.6, base, 11, dec) + band(noise(int(SR * 0.6)), 1500, 8000) * np.exp(-T(0.6) / 0.02) * 0.7
        save(name, fade(room(x, 0.6, 0.25)))
    x = np.zeros(int(SR * 0.8))
    for i in range(15): put(x, metal(0.12, rng.uniform(1300, 2600), 6, 0.035), i * 0.042 + rng.uniform(0, 0.02), rng.uniform(0.4, 1))
    save("kette", fade(x))
    t = T(1.0); save("feuer", fade(band(noise(len(t)), 60, 900) * env(t, 0.09, 0.28) * 1.6 + band(noise(len(t)), 900, 4000) * env(t, 0.05, 0.12)))
    t = T(1.15); save("pfeifen", fade(sweep(2300 - 1250 * (t / 1.15) ** 1.4) * np.minimum(t * 5, 1) * (0.8 + 0.2 * np.sin(TAU * 17 * t)) + band(noise(len(t)), 1500, 5000) * 0.12), 0.5)
    t = T(3.0); n = len(t)
    roll = sum(np.exp(-np.maximum(t - a, 0) / 0.35) * (t > a) * g for a, g in [(0.0, 1.4), (0.28, 0.6), (0.6, 0.8), (1.05, 0.45), (1.6, 0.3)])
    save("donner", fade(room(drive(band(noise(n), 28, 230) * roll * 2.2 + band(noise(n), 600, 9000) * np.exp(-t / 0.07) * 1.8, 2.4), 2.0, 0.4, 40, 1500), 0.3))
    t = T(1.2); n = len(t)
    save("impuls", fade(room(drive(sweep(1500 * np.exp(-t * 4.5) + 40) * np.exp(-t / 0.4) + np.sign(np.sin(TAU * 60 * t)) * band(noise(n), 400, 5000) * np.exp(-t / 0.25) * 0.7, 2), 1.2, 0.4)))
    t = T(1.3); n = len(t)
    save("welle", fade(room(drive(sweep(150 * np.exp(-t * 6) + 30) * np.exp(-t / 0.42) * 2 + band(noise(n), 100, 1500) * env(t, 0.05, 0.2) * 1.3, 3), 1.2, 0.35, 40, 2000)))
    t = T(0.9); n = len(t)
    save("sprung", fade(drive(band(noise(n), 300, 3800) * np.sin(np.pi * np.minimum(t / 0.9, 1)) ** 1.5 * 1.2 + np.sign(sweep(70 + 190 * t)) * env(t, 0.05, 0.4) * 0.4, 2)))
    t = T(0.8); n = len(t)
    save("crash", fade(room(drive(metal(0.8, 190, 14, 0.2, 0.97) * 1.4 + band(noise(n), 150, 5000) * np.exp(-t / 0.07) * 1.6 + sweep(120 * np.exp(-t * 20) + 50) * np.exp(-t / 0.08), 2.6), 0.7, 0.25)))
    t = T(2.6)
    f = 330 + 330 * np.sin(np.pi * np.minimum(t / 2.6, 1)) ** 0.8
    save("sirene", fade(room(band(drive(sweep(f) + 0.6 * sweep(f * 1.007), 2.5), 250, 2600) * np.minimum(t * 4, 1) * np.minimum((2.6 - t) * 3, 1), 2.0, 0.6)), 0.7)
    t = T(0.35); save("zahl", fade(drive(np.sin(TAU * 220 * t) + 0.5 * np.sin(TAU * 440 * t), 2) * np.exp(-t / 0.09)), 0.7)
    t = T(0.9); save("los", fade(room(drive(np.sin(TAU * 440 * t) + 0.6 * np.sin(TAU * 660 * t), 2.5) * np.exp(-t / 0.26), 0.8, 0.3)), 0.8)
    click = lambda b, d: metal(0.09, b, 6, d) + band(noise(int(SR * 0.09)), 900, 6000) * np.exp(-T(0.09) / 0.006)
    x = np.zeros(int(SR * 0.2)); put(x, click(900, 0.015), 0); put(x, click(700, 0.02), 0.05); save("wechsel", x, 0.7)
    x = np.zeros(int(SR * 0.55)); put(x, click(600, 0.03), 0); put(x, band(noise(int(SR * 0.09)), 900, 4500) * np.sin(np.pi * T(0.09) / 0.09), 0.07, 0.35); put(x, click(420, 0.04), 0.17, 1.3); save("waffe", fade(room(x, 0.3, 0.15)))
    x = np.zeros(int(SR * 0.7))
    for i, f in enumerate([330, 494, 659]):
        tt = T(0.4); put(x, band(drive(np.sin(TAU * f * tt) + 0.4 * np.sin(TAU * f * 2.01 * tt), 1.6), 100, 4000) * env(tt, 0.004, 0.12), i * 0.065)
    save("fund", fade(room(x, 0.5, 0.25)), 0.7)
    tt = T(0.35); save("combo", fade(room(band(drive(sum(np.sign(np.sin(TAU * f * tt)) for f in (165, 247, 330)) / 3, 2), 120, 2600) * env(tt, 0.004, 0.09), 0.5, 0.25)), 0.7)
    x = np.zeros(int(SR * 1.2)); put(x, metal(1.0, 150, 12, 0.35), 0, 1.2); tt = T(1.0); put(x, band(drive(sum(np.sign(np.sin(TAU * f * tt)) for f in (82.4, 123.5, 164.8)) / 3, 3), 60, 1800) * env(tt, 0.01, 0.3), 0, 0.9)
    save("abschuss", fade(room(x, 1.0, 0.3)))
    for name, chords in [("sieg", [(0, 0), (0.3, 3), (0.6, 5), (0.9, 12)]), ("aus", [(0, 0), (0.45, -2), (0.9, -4)])]:
        di = np.zeros(int(SR * 3.2))
        for a, s in chords:
            for iv in (0, 7, 12): put(di, pluck(82.41 * 2 ** ((s + iv) / 12), 2.2 if a >= 0.9 else 0.5, 0.996), a)
        save(name, fade(room(amp(di, 14), 1.6, 0.3), 0.4))
    x = np.zeros(int(SR * 0.03)); x[:] = np.sin(TAU * 1500 * T(0.03)) * np.exp(-T(0.03) / 0.005); save("tick", x, 0.4)
    save("klick", click(500, 0.02), 0.6)
    x = np.zeros(int(SR * 0.3)); put(x, np.sign(np.sin(TAU * 880 * T(0.05))) * 0.5, 0); put(x, np.sign(np.sin(TAU * 1175 * T(0.07))) * 0.5, 0.07); save("nachricht", band(x, 500, 3000) + band(noise(len(x)), 800, 3500) * 0.05 * np.exp(-T(0.3) / 0.12), 0.5)


# --- Schleifen --------------------------------------------------------------

def motor(rpm, cyl, growl, bright, lump):
    sec = 1.2
    n = int(SR * sec); t = np.arange(n) / SR
    base = round(rpm / 120 * sec) / sec  # Arbeitsspiel je Sekunde, ganze Zahl von Umläufen in der Schleife
    x = np.zeros(n)
    amps = rng.uniform(1 - lump, 1, cyl)
    pulse = np.zeros(n)
    for c in range(cyl):
        ph = (t * base + c / cyl + rng.uniform(-0.012, 0.012) * lump) % 1.0
        pulse += amps[c] * np.exp(-ph * cyl * 5.0)
    pulse -= pulse.mean()
    x = band(pulse, 35, 340 + 900 * bright) * 2 + band(pulse, 500, 3200) * bright
    x += band(noise(n), 200, 3000) * (0.2 + np.clip(pulse, 0, 2)) * growl
    x = peak(peak(x, 95, 2.0, 1.6), 420, 2.5, 0.8)
    return drive(norm(x), 2.6)


def loops():
    save("motor0", motor(3300, 4, 0.22, 0.75, 0.25), 0.7)
    save("motor1", motor(2300, 6, 0.28, 0.45, 0.35), 0.75)
    save("motor2", motor(1500, 6, 0.5, 0.3, 0.45), 0.8)
    save("motor3", motor(2500, 8, 0.24, 0.6, 0.6), 0.78)
    n = int(SR * 2.0); t = np.arange(n) / SR
    save("flamme", drive(band(noise(n), 70, 1400) * (0.8 + 0.2 * band(noise(n), 0, 9) * 8) + band(noise(n), 1500, 6000) * 0.25, 1.6), 0.7)
    w = 14 * np.sin(TAU * 3 * t) + 9 * np.sin(TAU * 7.5 * t)
    sq = sum(np.sin(TAU * f * t + w * k) * g for f, k, g in [(930, 1, 1), (1244, 1.3, 0.7), (1861, 2, 0.4), (2790, 3, 0.2)])
    save("quietschen", band(sq * (0.75 + 0.25 * np.sin(TAU * 11 * t)) * 0.5 + band(noise(n), 700, 3500) * 0.8, 500, 5200), 0.55)
    save("turbo", drive(band(noise(n), 250, 3200) + band(noise(n), 40, 180) * 1.6 + 0.1 * np.sin(TAU * 1450 * t + 3 * np.sin(TAU * 5 * t)), 1.8), 0.65)
    n = int(SR * 8.0); t = np.arange(n) / SR
    L = []
    for side in range(2):
        a = 0.5 + 0.5 * np.sin(TAU * (t / 8 + side * 0.2)); b = 0.5 + 0.5 * np.sin(TAU * (3 * t / 8 + side * 0.35))
        L.append(band(noise(n), 60, 420) * 1.3 + band(noise(n), 420, 900) * a * 1.6 + band(noise(n), 900, 1700) * b * a * 1.5 + band(noise(n), 3500, 9000) * 0.16)
    save("sturm", np.array(L), 0.75)


# --- Instrumente ------------------------------------------------------------

def pluck(f, sec, damp=0.996, bright=0.5):
    """Gezupfte Saite nach Karplus und Strong, blockweise je Schwingung gerechnet."""
    N = max(2, int(round(SR / f)))
    n = int(round(sec * SR))
    b = band(noise(N * 8), 0, 9000 * bright + 1500)[:N]
    b -= b.mean()
    out = np.empty((n // N + 1, N))
    for i in range(out.shape[0]):
        out[i] = b
        b = damp * (0.5 * b + 0.5 * np.roll(b, 1))
    y = out.ravel()[:n]
    y[-400:] *= np.linspace(1, 0, 400)
    return y / (np.max(np.abs(y)) + 1e-9)


def amp(di, k=16, dark=4600):
    """Verzerrer mit Lautsprecherbox."""
    x = band(di, 90, 7000)
    x = drive(x * 0.8, k)
    x = band(x, 85, dark, 0.22)
    return peak(peak(x, 130, 1.6, 0.5), 2300, 1.6, 0.6) * 0.5


def kick(p=1.0):
    t = T(0.42); x = sweep(150 * p * np.exp(-t * 34) + 46 * p) * np.exp(-t / 0.13) * 1.3
    x[:120] += band(noise(120), 1500, 8000) * np.linspace(1, 0, 120)
    return fade(drive(x, 1.9))


def snare():
    t = T(0.3); return fade(drive(sweep(120 * np.exp(-t * 40) + 185) * np.exp(-t / 0.05) + band(noise(len(t)), 900, 9000) * np.exp(-t / 0.075) * 1.2, 1.7))


def hat(d=0.03):
    t = T(d * 6); return band(noise(len(t)), 7000, 15000) * np.exp(-t / d)


def tom(f):
    t = T(0.5); return fade(drive(sweep(f * 0.9 * np.exp(-t * 18) + f) * np.exp(-t / 0.16) + band(noise(len(t)), 300, 2500) * np.exp(-t / 0.02) * 0.4, 1.6))


def cymbal():
    t = T(2.2); return band(noise(len(t)), 3500, 14000) * np.exp(-t / 0.55) + metal(2.2, 620, 12, 0.5) * 0.25


class Song:
    """Zeitraster in Sechzehnteln; was über das Ende hinausklingt, landet wieder am Anfang."""
    def __init__(self, bpm, bars):
        self.step = 60 / bpm / 4
        self.n = int(round(self.step * 16 * bars * SR)); self.bars = bars
    def track(self): return np.zeros(self.n)
    def hit(self, tr, y, step, g=1.0, slop=0.0):
        i = int((step * self.step + rng.uniform(-slop, slop)) * SR) % self.n
        while len(y):
            m = min(len(y), self.n - i); tr[i:i + m] += y[:m] * g; y = y[m:]; i = 0


def wide(l, r, g=1.0): return np.array([l, r]) * g
def mono(x, g=1.0, pan=0.0): return np.array([x * (1 - max(pan, 0)), x * (1 + min(pan, 0))]) * g


def master(name, mix, level=0.17, q=5):
    mix = np.array([band(c, 32) for c in mix])
    mix *= level / np.sqrt(np.mean(mix ** 2))
    mix = np.tanh(mix * 1.15)
    save(name, mix, None if np.max(np.abs(mix)) < 0.96 else 0.96, q)
    print("PEGEL %s rms %.3f spitze %.2f" % (name, np.sqrt(np.mean(mix ** 2)), np.max(np.abs(mix))))


def E(s): return 41.203 * 2 ** (s / 12)  # tiefes E als Null


# --- Kampfmusik: zwei Spuren gleicher Länge ----------------------------------

A = [(0, 0, 1, 1), (2, 0, 1, 1), (3, 0, 1, 1), (4, 1, 2, 0), (6, 0, 1, 1), (8, 0, 1, 1), (9, 0, 1, 1), (10, 3, 2, 0), (12, 1, 2, 0), (14, 0, 1, 1), (15, 0, 1, 1)]
A2 = A[:7] + [(10, 6, 2, 0), (12, 5, 2, 0), (14, 3, 2, 0)]
B = [[(0, 0, 8, 0), (8, 0, 1, 1), (10, 0, 1, 1), (12, 1, 4, 0)], [(0, 3, 8, 0), (8, 0, 1, 1), (10, 0, 1, 1), (12, -2, 4, 0)]]
C = [[(0, 0, 6, 0), (6, 0, 2, 1), (8, 0, 8, 0)], [(0, -4, 6, 0), (6, -4, 2, 1), (8, -4, 8, 0)], [(0, -2, 6, 0), (6, -2, 2, 1), (8, -2, 8, 0)], [(0, 1, 8, 0), (8, 3, 4, 0), (12, 1, 4, 0)]]
LEAD = [(0, 24, 6), (6, 27, 2), (8, 29, 8), (16, 24, 6), (22, 20, 2), (24, 22, 8), (32, 26, 6), (38, 27, 2), (40, 22, 8), (48, 25, 8), (56, 27, 4), (60, 25, 4)]


def part(bar):
    s = bar // 8
    if s in (0, 2): return A2 if bar % 4 == 3 else A
    if s == 1: return B[bar % 2]
    return C[bar % 4]


def battle():
    s = Song(132, 32)
    # Ruhige Spur: Bass, halbes Schlagzeug, Blech, Dröhnen
    bass, dr, clank, room_ = s.track(), s.track(), s.track(), s.track()
    K, S, H, HO = kick(), snare(), hat(), hat(0.09)
    toms = [tom(f) for f in (74, 98, 130)]
    for bar in range(32):
        o = bar * 16
        for st, note, ln, _m in part(bar):
            f = E(note)
            t = T(s.step * ln * 0.96)
            y = np.zeros(len(t))
            for h in range(1, 9): y += np.sin(TAU * f * h * t) / h
            s.hit(bass, fade(y * env(t, 0.004, 0.35 if ln > 1 else 0.12), 0.008), o + st, 0.5)
        for st in (0, 6, 10): s.hit(dr, K, o + st, 1.0)
        s.hit(dr, S, o + 8, 0.6)
        for st in range(0, 16, 2): s.hit(dr, H, o + st, 0.3 if st % 4 else 0.45, 0.002)
        if bar % 8 == 7:
            for i, st in enumerate((8, 9, 10, 11, 12, 13, 14, 15)): s.hit(dr, toms[2 - i // 3], o + st, 0.8)
        for st, b in ((3, 640), (11, 410)) if bar % 2 else ((14, 520),): s.hit(clank, metal(0.5, b, 9, 0.12), o + st, 0.3)
    t = np.arange(s.n) / SR
    cyc = s.n / SR
    drone = sum(np.sin(TAU * round(f * cyc) / cyc * t + 2 * np.sin(TAU * k * t / cyc)) for f, k in [(41.2, 2), (61.7, 3), (82.6, 5), (123.8, 4)])
    drone = band(drive(drone * 0.5, 2), 60, 900) * (0.7 + 0.3 * np.sin(TAU * 4 * t / cyc))
    bass = band(drive(bass, 3.0), 38, 1100)
    wind = band(noise(s.n), 500, 1300) * (0.5 + 0.5 * np.sin(TAU * 3 * t / cyc))
    calm = mono(bass, 0.62) + mono(room(dr, 0.6, 0.10, wrap=True), 0.62) + wide(room(clank, 1.6, 0.7, wrap=True), room(np.roll(clank, 700), 1.6, 0.7, wrap=True), 0.36) + mono(drone, 0.13) + wide(wind, np.roll(wind, 9000), 0.05)
    master("musik_kampf", calm, 0.15)
    # Harte Spur: zwei Gitarren, volles Schlagzeug, Melodie
    gl, gr, dr, lead = s.track(), s.track(), s.track(), s.track()
    CY = cymbal()
    for bar in range(32):
        o = bar * 16; sec = bar // 8
        for st, note, ln, mute in part(bar):
            for g in (gl, gr):
                y = np.zeros(int(SR * s.step * ln * (0.8 if mute else 1.0)))
                for iv in (0, 7, 12):
                    y += pluck(E(note + 12 + iv) * rng.uniform(0.998, 1.002), len(y) / SR, 0.93 if mute else 0.9975, 0.35 if mute else 0.6)[:len(y)] * (0.75 if iv else 1)
                s.hit(g, fade(y, 0.006), o + st, 0.42, 0.003)
        fast = sec in (0, 2)
        for st in ((0, 2, 3, 6, 8, 10, 11, 14) if fast else (0, 3, 6, 8, 10, 14)): s.hit(dr, K, o + st, 0.9)
        for st in (4, 12): s.hit(dr, S, o + st, 1.0)
        for st in range(0, 16, 2): s.hit(dr, HO if sec == 3 else H, o + st, 0.35, 0.002)
        if bar % 4 == 3:
            for st in (13, 14, 15): s.hit(dr, S, o + st, 0.55 + 0.15 * (st - 13))
        if bar % 8 == 0 or (sec == 3 and bar % 2 == 0): s.hit(dr, CY, o, 0.5)
        if sec == 1:
            for st in (4, 12): s.hit(dr, metal(0.6, 330, 12, 0.16), o + st, 0.5)
    for rep in range(2):
        for st, note, ln in LEAD:
            for i in range(ln * 2 if ln > 2 else ln):  # Tremolo
                st2 = st + (i * 0.5 if ln > 2 else i)
                s.hit(lead, fade(pluck(E(note + 12), s.step * 0.9, 0.99, 0.7), 0.004), (24 + rep * 4) * 16 + st2, 0.4)
    lead = room(amp(lead, 9, 5200), 1.4, 0.5, wrap=True)
    hard = wide(amp(gl), amp(gr), 0.78) + mono(room(dr, 0.7, 0.14, wrap=True), 0.5) + wide(lead, np.roll(lead, 1300), 0.36)
    hard[0] += np.roll(amp(gr), 500) * 0.12; hard[1] += np.roll(amp(gl), 500) * 0.12
    master("musik_kampf_hart", hard, 0.17)


# --- Menü: einsame Gitarre über Dröhnen und Wind ------------------------------

def menu():
    s = Song(76, 16)
    g1, g2, low, hits = s.track(), s.track(), s.track(), s.track()
    line = [(0, 24, 10), (10, 27, 2), (12, 25, 4), (16, 24, 14), (32, 19, 8), (40, 22, 4), (44, 20, 4), (48, 19, 14), (64, 24, 8), (72, 29, 4), (76, 27, 4), (80, 25, 14), (96, 20, 6), (102, 22, 2), (104, 19, 6), (112, 12, 16)]
    for rep in range(2):
        for st, note, ln in line:
            y = pluck(E(note + (0 if rep == 0 else 0)), s.step * ln * 1.5, 0.9985, 0.45)
            bend = 1 + 0.004 * np.sin(TAU * 4.6 * T(len(y) / SR)[:len(y)]) * np.minimum(T(len(y) / SR)[:len(y)] * 1.2, 1)
            pos = np.cumsum(bend); y = np.interp(pos, np.arange(len(y)), y, right=0.0)
            s.hit(g1, y, rep * 128 + st, 0.8)
            if rep: s.hit(g2, pluck(E(note + 7), s.step * ln * 1.3, 0.998, 0.35), 128 + st, 0.4)
    for bar, note in enumerate([0, 0, -4, -4, -2, -2, 1, 0] * 2):
        for iv in (0, 7, 12): s.hit(low, pluck(E(note + 12 + iv), s.step * 17, 0.9988, 0.3), bar * 16 + iv * 0.02, 0.5)
        if bar % 2 == 0: s.hit(hits, tom(52), bar * 16, 1.0); s.hit(hits, tom(52), bar * 16 + 3, 0.5)
        if bar % 4 == 3: s.hit(hits, metal(1.6, 180, 12, 0.6), bar * 16 + 8, 0.5)
    t = np.arange(s.n) / SR; cyc = s.n / SR
    drone = sum(np.sin(TAU * round(f * cyc) / cyc * t + 3 * np.sin(TAU * k * t / cyc)) for f, k in [(41.2, 1), (61.8, 2), (82.3, 3), (164.8, 5)])
    drone = band(drive(drone * 0.4, 1.8), 40, 700)
    wind = band(noise(s.n), 350, 1100) * (0.55 + 0.45 * np.sin(TAU * 2 * t / cyc))
    a = room(drive(g1, 2.0), 3.2, 1.0, 200, 4200, True); b = room(drive(g2, 1.6), 3.2, 1.2, 200, 4200, True)
    l = room(amp(low, 5, 2600), 2.4, 0.5, 100, 2500, True); h = room(hits, 3.0, 0.8, 50, 2500, True)
    mix = mono(a, 0.4, -0.25) + mono(b, 0.34, 0.35) + wide(l, np.roll(l, 900), 0.42) + mono(h, 0.45) + mono(drone, 0.15) + wide(wind, np.roll(wind, 20000), 0.10)
    master("musik_menue", mix, 0.13)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for name, f in {"effekte": effects, "schleifen": loops, "menue": menu, "kampf": battle}.items():
        if not args or name in args: f()
