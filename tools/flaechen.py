"""Rechnet die Oberflächen für Boden und Fels: python tools/flaechen.py [Name ...]

Alles entsteht als Höhenfeld auf einer endlos kachelnden Fläche: Steine werden einzeln gesetzt, Risse aus Zellen gelegt,
Felsbänke geschichtet. Aus der Höhe folgen Neigung und Verschattung. Je Fläche zwei Bilder:
  NAME_f.png  Farbe (Mittel 0.5 linear, der Farbton kommt im Spiel dazu) und Höhe in der Deckkraft
  NAME_n.png  Neigung x, Neigung y, Verschattung, Rauheit
"""
import os
import struct
import sys
import zlib

import numpy as np

N = 1024
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "flaechen")
fx = np.fft.fftfreq(N)[:, None] * N
fy = np.fft.rfftfreq(N)[None, :] * N
RAD = np.hypot(fx, fy)


def norm(a):
    return (a - a.min()) / (a.max() - a.min())


def noise(seed, lo, hi, slope=1.0, stretch=(1.0, 1.0)):
    """Kachelndes Rauschen mit Wellen zwischen lo und hi je Kachel; mittig, Streuung 1."""
    rnd = np.random.default_rng(seed)
    r = np.hypot(fx * stretch[0], fy * stretch[1])
    amp = np.where((r >= lo) & (r <= hi), 1.0 / np.maximum(r, 1) ** (slope + 0.0), 0.0) / np.sqrt(np.maximum(r, 1))
    f = np.fft.rfft2(rnd.standard_normal((N, N))) * amp
    a = np.fft.irfft2(f, (N, N))
    return a / a.std()


def blur(a, sigma):
    g = np.exp(-2 * (np.pi * RAD * sigma / N) ** 2)
    return np.fft.irfft2(np.fft.rfft2(a) * g, (N, N))


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def cells(seed, count, warp=None, squash=(1.0, 1.0)):
    """Abstand zum nächsten und zweitnächsten Punkt samt Nummer der Zelle, kachelnd."""
    rnd = np.random.default_rng(seed)
    pts = rnd.random((count, 2))
    y, x = np.meshgrid(np.arange(N) / N, np.arange(N) / N, indexing="ij")
    if warp is not None:
        x, y = x + warp[0], y + warp[1]
    d1 = np.full((N, N), 9.0)
    d2 = d1.copy()
    who = np.zeros((N, N), int)
    for i, (px, py) in enumerate(pts):
        dx = (x - px + 0.5) % 1.0 - 0.5
        dy = (y - py + 0.5) % 1.0 - 0.5
        d = np.hypot(dx * squash[0], dy * squash[1])
        new = d < d1
        d2 = np.where(new, d1, np.minimum(d2, d))
        who = np.where(new, i, who)
        d1 = np.where(new, d, d1)
    return d1, d2, who


def stones(h, tone, seed, count, rmin, rmax, power, sink, bump, spread=0.35):
    """Kantige Steine: jeder ist der Schnitt einiger Ebenen über einer Ellipse. rmin/rmax in Bildpunkten."""
    rnd = np.random.default_rng(seed)
    mask = np.zeros_like(h)
    for _ in range(count):
        r = rmin * (rmax / rmin) ** (rnd.random() ** power)
        cx, cy, a = rnd.integers(0, N), rnd.integers(0, N), rnd.random() * 6.283
        w = int(r * 1.5) + 2
        yy, xx = np.mgrid[-w:w + 1, -w:w + 1].astype(float)
        u = (xx * np.cos(a) + yy * np.sin(a)) / r
        v = (-xx * np.sin(a) + yy * np.cos(a)) / (r * rnd.uniform(0.55, 0.95))
        top = np.full_like(u, rnd.uniform(0.55, 0.8))
        k = rnd.integers(6, 10)
        for i in range(k):
            b = 6.283 * (i + rnd.uniform(-0.35, 0.35)) / k
            top = np.minimum(top, (1.0 - (u * np.cos(b) + v * np.sin(b))) * rnd.uniform(0.7, 2.6) * rnd.uniform(0.85, 1.05))
        for i in range(3):
            b = rnd.random() * 6.283
            top = np.minimum(top, 0.62 + 0.3 * (u * np.cos(b) + v * np.sin(b)) + rnd.uniform(0, 0.15))
        iy, ix = (cy + np.arange(-w, w + 1)) % N, (cx + np.arange(-w, w + 1)) % N
        g = np.ix_(iy, ix)
        base = h[cy, cx]
        z = base + (top - sink) * r * bump
        up = (z > h[g]) & (top > 0.0)
        h[g] = np.where(up, z, h[g])
        t = rnd.normal(0, spread)
        c = np.array([t, t * 0.8 + rnd.normal(0, 0.05), t * 0.6 + rnd.normal(0, 0.08)])
        tone[g] = np.where(up[..., None], c, tone[g])
        mask[g] = np.where(up, 1.0, mask[g])
    return mask


def png(path, a):
    """PNG ohne fremde Bibliothek; Zeilenfilter „oben“ hält die Dateien klein."""
    a = (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
    rows = a.reshape(a.shape[0], -1)
    diff = np.vstack([rows[:1], rows[1:] - rows[:-1]])
    raw = np.hstack([np.full((a.shape[0], 1), 2, np.uint8), diff]).tobytes()
    part = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", a.shape[1], a.shape[0], 8, {3: 2, 4: 6}[a.shape[2]], 0, 0, 0)) + part(b"IDAT", zlib.compress(raw, 9)) + part(b"IEND", b""))


def save(name, col, h, rough, metres, relief, ao_power=1.0):
    """h in Bildpunkten."""
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * relief
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * relief
    il = 1.0 / np.sqrt(gx * gx + gy * gy + 1.0)
    ao = np.ones_like(h)
    for s in (2, 5, 12, 28):
        ao -= np.clip((blur(h, s) - h) / s, 0, 1.2) * 0.42 * ao_power
    ao = np.clip(ao, 0.12, 1)
    col = np.clip(col, 0.02, None)
    col = col / col.mean((0, 1)) .mean() * 0.42
    srgb = np.where(col <= 0.0031308, col * 12.92, 1.055 * np.clip(col, 0, 1) ** (1 / 2.4) - 0.055)
    lo, hi = np.percentile(h, [0.2, 99.8])
    a = np.clip((h - lo) / (hi - lo), 0, 1)
    png(f"{OUT}/{name}_f.png", np.dstack([srgb, a]))
    png(f"{OUT}/{name}_n.png", np.dstack([-gx * il * 0.5 + 0.5, -gy * il * 0.5 + 0.5, ao, rough]))
    print(name, metres, "m, fertig", flush=True)


def kies():
    """Festgefahrene Erde mit Splitt und Steinen, 5 m je Kachel."""
    h = noise(1, 2, 40, 1.4) * 5 + noise(2, 20, 400, 1.1) * 0.9
    tone = np.zeros((N, N, 3))
    clod = noise(3, 6, 60, 1.0)
    fine = stones(h, tone, 11, 9000, 1.2, 4.0, 1.6, 0.25, 0.75, 0.30)
    mid = stones(h, tone, 12, 900, 4.0, 13.0, 2.4, 0.3, 0.65, 0.26)
    big = stones(h, tone, 13, 46, 13.0, 34.0, 2.0, 0.35, 0.55, 0.22)
    h += noise(4, 120, 512, 0.6) * 0.16
    any_ = np.maximum(np.maximum(fine, mid), big)
    base = 0.42 + 0.05 * clod + 0.035 * noise(5, 60, 500, 0.5)
    col = np.dstack([base * (1.0 + 0.03 * clod), base * 0.99, base * (0.97 - 0.03 * clod)])
    col = np.where(any_[..., None] > 0, 0.44 * np.exp(tone) * (1 + 0.06 * noise(6, 60, 500, 0.4))[..., None], col)
    # Staub in den Mulden
    dust = step(0.4, -0.6, (h - blur(h, 6)) / 2.0)[..., None]
    col = col * (1 - 0.35 * dust) + 0.46 * 0.35 * dust
    save("kies", col, h, 0.9 - 0.12 * any_, 5, 0.8)


def kruste():
    """Aufgeplatzte, trockene Kruste: große Schollen mit hochgebogenen Rändern, darin feine Risse, 6 m je Kachel."""
    wx, wy = noise(21, 2, 50, 1.2) * 0.009, noise(22, 2, 50, 1.2) * 0.009
    d1, d2, who = cells(23, 110, (wx, wy))
    e1, e2, _ = cells(24, 620, (wx * 1.4, wy * 1.4))
    gap = (d2 - d1) * N
    sub = (e2 - e1) * N
    wide = 2.6 + 1.3 * noise(25, 2, 9, 1.0)
    crack = step(wide + 3.5, np.maximum(wide - 1.0, 0.4), gap)
    hair = step(2.6, 0.5, sub) * step(-0.2, 0.9, noise(26, 2, 8, 1.0))
    rnd = np.random.default_rng(27)
    tilt = rnd.normal(0, 1.0, 110)[who]
    curl = np.exp(-gap / 16.0) * 4.5
    h = tilt * 1.6 + curl + noise(28, 8, 420, 1.0) * 0.75 - crack * 13.0 - hair * 3.0
    pop = noise(29, 30, 220, 0.6)
    h -= step(1.1, 1.8, pop) * 1.6
    tone = np.zeros((N, N, 3))
    grit = stones(h, tone, 30, 1500, 1.0, 3.6, 2.2, 0.3, 0.7, 0.35)
    shade = 0.5 + 0.045 * rnd.normal(0, 1, 110)[who] + 0.03 * noise(31, 3, 300, 0.8)
    col = np.dstack([shade * 1.02, shade, shade * 0.96])
    col *= (1 - 0.72 * crack - 0.35 * hair * (1 - crack))[..., None]
    col = np.where(grit[..., None] > 0, 0.42 * np.exp(tone), col)
    col *= (1 + 0.10 * step(0, 14, gap) - 0.05)[..., None]
    save("kruste", col, h, 0.82 + 0.1 * crack, 6, 0.8)


def sand():
    """Lockerer Sand mit Windrippeln, ein paar Körnern und Halmen, 4 m je Kachel."""
    y, x = np.mgrid[0:N, 0:N] / N
    bend = noise(41, 1, 7, 1.4) * 0.045 + noise(42, 5, 24, 1.3) * 0.006
    p = (x * 2 + y * 13 + bend * 13) % 1.0
    p2 = (x * 1 + y * 21 + bend * 17 + 0.3) % 1.0
    prof = np.where(p < 0.68, p / 0.68, (1 - p) / 0.32)
    prof2 = np.where(p2 < 0.6, p2 / 0.6, (1 - p2) / 0.4)
    k = step(-0.9, 1.1, noise(43, 1, 5, 1.0))
    ripple = blur(prof * k + prof2 * (1 - k) * 0.7, 2.2)
    h = ripple * 11 * (0.55 + 0.45 * step(-1.2, 0.8, noise(44, 1, 6, 1.0))) + noise(45, 3, 60, 1.4) * 2.2 + noise(46, 160, 512, 0.3) * 0.34
    tone = np.zeros((N, N, 3))
    grit = stones(h, tone, 47, 1300, 0.9, 3.4, 3.0, 0.2, 0.7, 0.4)
    base = 0.46 + 0.05 * (ripple - ripple.mean()) + 0.022 * noise(48, 100, 512, 0.2) + 0.02 * noise(49, 3, 30, 1.0)
    # Schweres, dunkles Korn sammelt sich in den Tälern
    base *= 1 - 0.16 * step(0.25, 0.02, ripple)
    col = np.dstack([base * 1.01, base, base * 0.98])
    col = np.where(grit[..., None] > 0, 0.40 * np.exp(tone), col)
    save("sand", col, h, np.full_like(h, 0.93), 4, 0.75, 0.8)


def facets(seed, count, warp, squash, tilt):
    """Gebrochene Flächen: jede Zelle ist eine eigene, leicht gekippte Ebene. Liefert Höhe, Abstand zum Bruch und Zellnummer."""
    rnd = np.random.default_rng(seed)
    pts = rnd.random((count, 2))
    y, x = np.meshgrid(np.arange(N) / N, np.arange(N) / N, indexing="ij")
    x, y = x + warp[0], y + warp[1]
    d1 = np.full((N, N), 9.0)
    d2 = d1.copy()
    h = np.zeros((N, N))
    who = np.zeros((N, N), int)
    for i, (px, py) in enumerate(pts):
        dx, dy = (x - px + 0.5) % 1.0 - 0.5, (y - py + 0.5) % 1.0 - 0.5
        d = np.hypot(dx * squash[0], dy * squash[1])
        new = d < d1
        d2 = np.where(new, d1, np.minimum(d2, d))
        d1 = np.where(new, d, d1)
        t = rnd.normal(0, tilt, 2)
        h = np.where(new, rnd.normal(0, 1) * 5 + (dx * t[0] + dy * t[1]) * N, h)
        who = np.where(new, i, who)
    return h, (d2 - d1) * N, who


def fels():
    """Verwitterte Sandsteinwand: dünne Lagen, ausgewaschene Fugen, schräge Brüche und Wüstenlack, 9 m je Kachel."""
    y, x = np.mgrid[0:N, 0:N] / N
    rnd = np.random.default_rng(60)
    warp = noise(61, 1, 9, 1.5) * 0.010 + noise(62, 6, 90, 1.1) * 0.0022
    v = ((y + warp) % 1.0) * N
    # Schichtung als Höhenprofil: weiche Lagen sind ausgewaschen, harte stehen vor
    k = np.fft.rfftfreq(N) * N
    def profile(seed, lo, hi, slope):
        q = np.random.default_rng(seed)
        amp = np.where((k >= lo) & (k <= hi), 1 / np.maximum(k, 1) ** slope, 0)
        a = np.fft.irfft((q.standard_normal(k.size) + 1j * q.standard_normal(k.size)) * amp, N)
        a = a / a.std()
        i = np.floor(v).astype(int) % N
        return a[i] * (1 - v % 1) + a[(i + 1) % N] * (v % 1)
    coarse, thin, tone1 = profile(71, 3, 26, 0.6), profile(72, 20, 150, 0.5), profile(73, 2, 60, 0.7)
    part = step(-1.0, 0.8, noise(74, 1, 8, 1.1))
    ledge = np.tanh(coarse * 1.7) * 9 + thin * 1.9 * (0.35 + 0.65 * part)
    w = (noise(75, 2, 70, 1.25) * 0.016, noise(76, 2, 70, 1.25) * 0.016)
    big, gap1, who = facets(77, 46, w, (1.0, 1.5), 0.085)
    small, gap2, _ = facets(78, 330, (w[1] * 0.7, w[0] * 0.7), (1.0, 1.9), 0.13)
    open1 = step(-0.5, 0.9, noise(79, 2, 12, 1.0))
    open2 = step(0.0, 1.2, noise(80, 2, 18, 1.0))
    h = ledge + big * 1.5 + small * 0.42 + noise(64, 5, 420, 1.2) * 3.0
    h -= np.exp(-gap1 / 3.2) * 13 * open1 + np.exp(-gap2 / 2.0) * 4.5 * open2
    hole = step(1.6, 2.5, noise(66, 9, 60, 1.0)) * step(0.4, -0.6, coarse)
    h -= hole * 9
    h = blur(h, 0.7) + noise(67, 110, 512, 0.4) * 0.62
    base = 0.42 * np.exp(0.12 * tone1 + 0.055 * thin + 0.05 * rnd.normal(0, 1, 46)[who] + 0.06 * noise(68, 3, 400, 0.85))
    red = profile(81, 2, 20, 0.6)
    col = np.dstack([base * (1.03 + 0.02 * red), base * (0.98 - 0.015 * red), base * (0.94 - 0.05 * red)])
    run = step(0.5, 2.0, noise(69, 2, 220, 0.75, (0.35, 3.2)))
    col *= (1 - 0.30 * run * step(-14, 6, h))[..., None] * np.array([1.0, 0.98, 0.96])
    col *= (1 + 0.12 * hole)[..., None]
    save("fels", col, h, 0.88 + 0.06 * run, 9, 0.7)


def wolken():
    """Ersatz für assets/koernung.png: Rot grobe Wolken, Grün feines Korn, Blau Abstand zum Zellrand."""
    r = 0.5 + 0.105 * noise(81, 3, 400, 0.95)
    g = 0.5 + 0.105 * noise(82, 12, 512, 0.75)
    w = noise(83, 4, 90, 1.2) * 0.0035
    d1, d2, _ = cells(84, 150, (w, noise(85, 4, 90, 1.2) * 0.0035))
    b = np.clip((d2 - d1) * 12.0, 0, 1)
    png(os.path.join(OUT, "..", "koernung.png"), np.dstack([r, g, b]))
    print("koernung fertig", flush=True)


if __name__ == "__main__":
    for n in sys.argv[1:] or ["kies", "kruste", "sand", "fels", "wolken"]:
        globals()[n]()
