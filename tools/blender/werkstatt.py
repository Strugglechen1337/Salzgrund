"""Halle für den Ausbau: Backstein, Fachwerkbinder, Werkbank, Regale, Hebebühne. Der Wagen steht im Ursprung, man schaut von -z nach +z."""
import math
import random

from ruins import frame, slab, wall
from wasteland import corrugated, tyre

W, D0, D1, HIGH = 7.6, -14.0, 7.2, 5.6


def shelf(k, x, y, z, ry, w, rnd):
    """Schwerlastregal voller Kram."""
    c, s = math.cos(math.radians(ry)), math.sin(math.radians(ry))

    def at(a, h, b):
        return (x + a * c + b * s, y + h, z - a * s + b * c)
    for a in (-w / 2, w / 2):
        for b in (-0.26, 0.26):
            k.box("stahl", (0.05, 2.5, 0.05), at(a, 1.25, b), (0, ry, 0), 0.004, seg=1)
    for h in (0.25, 0.95, 1.65, 2.35):
        k.box("holz", (w, 0.04, 0.58), at(0, h, 0), (0, ry, 0), 0.006, seg=1)
        k.box("stahl", (w, 0.07, 0.02), at(0, h - 0.03, -0.29), (0, ry, 0), 0.003, seg=1)
        a = -w / 2 + 0.2
        while a < w / 2 - 0.15 and h < 2.4:
            q = rnd.random()
            m = rnd.choice(("lack", "lack2", "rost", "stahl", "plane", "weiss", "warn"))
            if q < 0.35:
                r = rnd.uniform(0.07, 0.12)
                t = rnd.uniform(0.16, 0.34)
                k.cyl(m, r, t, at(a, h + 0.02 + t / 2, rnd.uniform(-0.12, 0.12)), (0, 0, 0), 14, 0.012)
                a += r * 2.4
            elif q < 0.75:
                sx, sy = rnd.uniform(0.18, 0.4), rnd.uniform(0.14, 0.36)
                k.box(m, (sx, sy, 0.36), at(a + sx / 2 - 0.08, h + 0.02 + sy / 2, 0), (0, ry + rnd.uniform(-9, 9), 0), 0.012, seg=1)
                a += sx + 0.05
            else:
                k.tube(rnd.choice(("stahl", "rost", "messing")), [at(a, h + 0.06, -0.2), at(a + 0.06, h + 0.12, 0), at(a + 0.02, h + 0.06, 0.22)], rnd.uniform(0.03, 0.05), 8)
                a += 0.16


def wrench(k, x, y, z, L, m="stahl"):
    k.box(m, (0.028, L, 0.014), (x, y, z), bev=0.004, seg=1)
    for s in (-1, 1):
        k.ring(m, 0.034, 0.013, (x, y + s * (L / 2 + 0.02), z), (90, 0, 0), 10)


def build(k):
    rnd = random.Random(12)
    # Boden mit Fugen, Markierung und Ablaufrinne
    for i in range(4):
        for j in range(6):
            slab(k, "beton", (W / 2 - 0.02, 0.2, 3.5), (-W + W / 4 + i * W / 2, -0.1, D0 + 1.8 + j * 3.54))
    for s in (-1, 1):
        k.box("warn", (0.09, 0.006, 7.0), (s * 2.0, 0.003, 0.0), bev=0.0, seg=1)
    k.box("warn", (4.09, 0.006, 0.09), (0, 0.003, 3.5), bev=0.0, seg=1)
    for i in range(24):
        k.box("dunkel", (0.03, 0.012, 0.26), (-3.3 + i * 0.29, 0.004, 4.6), bev=0.0, seg=1)
    # Hebebühne: zwei Fahrschienen aus Riffelblech, knapp über dem Boden
    for s in (-1, 1):
        k.box("stahl", (0.62, 0.05, 5.4), (s * 0.84, 0.03, 0), bev=0.01)
        k.box("warn", (0.03, 0.055, 5.4), (s * 1.17, 0.032, 0), bev=0.004, seg=1)
        for i in range(27):
            for j in range(3):
                k.box("stahl", (0.10, 0.008, 0.02), (s * 0.84 + (j - 1) * 0.18, 0.058, -2.6 + i * 0.2), (0, 45 if (i + j) % 2 else -45, 0), 0.0, seg=1)
        k.box("stahl", (0.3, 2.9, 0.34), (s * 2.65, 1.45, 1.1), bev=0.02)
        k.box("lack2", (0.36, 0.5, 0.42), (s * 2.65, 0.9, 1.1), bev=0.03)
        k.box("warn", (0.5, 0.08, 0.6), (s * 2.65, 0.04, 1.1), bev=0.01)
        k.cyl("stahl", 0.05, 2.7, (s * 2.46, 1.45, 1.1), (0, 0, 0), 14)
    k.box("stahl", (5.6, 0.22, 0.26), (0, 2.98, 1.1), bev=0.02)
    k.box("lack2", (0.5, 0.36, 0.34), (2.4, 2.7, 0.95), bev=0.03)
    # Rückwand mit Fenstern und Rolltor
    wall(k, "ziegel", W * 2, HIGH, (0, 0, D1), 0, ((-6.4, -4.4, 2.5, 4.3), (-3.7, -1.7, 2.5, 4.3), (2.2, 6.2, 0.0, 3.6)), t=0.4)
    for x in (-5.4, -2.7):
        slab(k, "weiss", (2.0, 1.8, 0.03), (x, 3.4, D1 + 0.12))
        for i in range(5):
            k.box("dunkel", (0.035, 1.8, 0.05), (x - 1 + i * 0.5, 3.4, D1 - 0.02), bev=0.0, seg=1)
        for i in range(4):
            k.box("dunkel", (2.0, 0.035, 0.05), (x, 2.5 + i * 0.6, D1 - 0.02), bev=0.0, seg=1)
        k.box("beton", (2.2, 0.1, 0.5), (x, 2.46, D1 - 0.1), bev=0.015)
    for i in range(26):
        k.box("lack", (4.0, 0.132, 0.05), (4.2, 0.07 + i * 0.137, D1 + 0.02), bev=0.018, seg=1)
    for x in (2.15, 6.25):
        k.box("stahl", (0.12, 3.7, 0.16), (x, 1.85, D1 - 0.22), bev=0.01)
    k.cyl("stahl", 0.22, 4.3, (4.2, 3.85, D1 - 0.35), (0, 0, 90), 18)
    for i in range(9):
        k.box("warn" if i % 2 else "dunkel", (0.445, 0.14, 0.02), (2.42 + i * 0.445, 0.08, D1 - 0.02), bev=0.0, seg=1)
    # Seitenwände mit Mauervorlagen, unten gekalkt
    for s in (-1, 1):
        wall(k, "ziegel", D1 - D0, HIGH, (s * W, 0, (D0 + D1) / 2), 90, t=0.4)
        for z in (-9.4, -5.2, -1.0, 3.2):
            k.box("ziegel", (0.5, HIGH, 0.62), (s * (W - 0.3), HIGH / 2, z), bev=0.0, seg=1)
            k.box("beton", (0.62, 0.3, 0.74), (s * (W - 0.3), 0.15, z), bev=0.02)
    wall(k, "ziegel", W * 2, HIGH, (0, 0, D0), 0, ((-3, 3, 0, 4.2),), t=0.4)
    corrugated(k, "rost", 6.2, 4.3, (0, 0, D0 + 0.1), (0, 0, 0), 26)
    # Dach: Wellblech auf Fachwerkbindern
    for i in range(6):
        z = D0 + 1.8 + i * 3.9
        k.box("stahl", (W * 2, 0.14, 0.14), (0, 4.5, z), bev=0.01, seg=1)
        for s in (-1, 1):
            k.tube("stahl", [(s * W, 4.7, z), (0, HIGH + 1.0, z)], 0.07, 6)
            for j in range(5):
                x0, x1 = s * j * W / 5, s * (j + 1) * W / 5
                top = lambda x: HIGH + 1.0 - (HIGH + 1.0 - 4.7) * abs(x) / W
                k.tube("stahl", [(x0, 4.5, z), (x0, top(x0), z)], 0.035, 5)
                k.tube("stahl", [(x0, 4.5, z), (x1, top(x1), z)], 0.032, 5)
    for s in (-1, 1):
        k.box("dunkel", (W * 1.05, 0.04, D1 - D0), (s * W / 2, (4.75 + HIGH + 1.0) / 2 + 0.12, (D0 + D1) / 2), (0, 0, s * -14), 0.0, seg=1)
    # Werkbank links hinten mit Lochwand
    x, z = -4.6, D1 - 0.75
    k.box("holz", (3.6, 0.09, 0.85), (x, 0.95, z), bev=0.015)
    for a in (-1.7, 0, 1.7):
        k.box("stahl", (0.08, 0.9, 0.7), (x + a, 0.45, z), bev=0.01, seg=1)
    k.box("holz", (3.4, 0.05, 0.6), (x, 0.3, z), bev=0.01, seg=1)
    for a in (-1.2, 0.8):
        for i in range(3):
            k.box("lack2", (0.7, 0.2, 0.72), (x + a, 0.86 - i * 0.22, z - 0.02), bev=0.012)
            k.tube("stahl", [(x + a - 0.16, 0.86 - i * 0.22, z - 0.4), (x + a + 0.16, 0.86 - i * 0.22, z - 0.4)], 0.012, 6)
    k.box("holz", (3.6, 1.1, 0.03), (x, 1.75, D1 - 0.24), bev=0.0, seg=1)
    for i in range(9):
        wrench(k, x - 1.55 + i * 0.13, 1.9 - i * 0.012, D1 - 0.28, 0.42 - i * 0.03)
    for i in range(4):
        a = x - 0.2 + i * 0.22
        k.box("holz", (0.03, 0.34, 0.03), (a, 1.72, D1 - 0.29), bev=0.006, seg=1)
        k.box("dunkel", (0.15, 0.06, 0.06), (a, 1.92, D1 - 0.29), bev=0.012)
    k.lathe("stahl", [(0.02, 0), (0.17, 0), (0.17, 0.01), (0.02, 0.01)], (x + 0.95, 1.85, D1 - 0.29), (90, 0, 0), 24)
    k.box("lack2", (0.34, 0.12, 0.05), (x + 1.42, 1.98, D1 - 0.29), (0, 0, 20), 0.02)
    k.box("stahl", (0.5, 0.1, 0.006), (x + 1.35, 1.82, D1 - 0.28), (0, 0, 20), 0.0, seg=1)
    # Schraubstock, Schleifbock, Radio, Lampe
    k.box("lack", (0.2, 0.16, 0.26), (x - 1.2, 1.09, z - 0.2), bev=0.03)
    k.box("stahl", (0.22, 0.09, 0.05), (x - 1.2, 1.2, z - 0.26), bev=0.01)
    k.box("stahl", (0.22, 0.09, 0.05), (x - 1.2, 1.2, z - 0.4), bev=0.01)
    k.tube("stahl", [(x - 1.32, 1.1, z - 0.52), (x - 1.08, 1.1, z - 0.52)], 0.012, 6)
    k.cyl("lack2", 0.1, 0.26, (x + 0.3, 1.16, z), (0, 0, 90), 18)
    for s in (-1, 1):
        k.cyl("beton", 0.12, 0.05, (x + 0.3 + s * 0.2, 1.16, z), (0, 0, 90), 22)
    k.box("holz", (0.4, 0.24, 0.16), (x + 1.2, 1.12, z + 0.1), bev=0.02)
    k.cyl("messing", 0.03, 0.02, (x + 1.32, 1.14, z + 0.01), (90, 0, 0), 12)
    k.ring("dunkel", 0.075, 0.012, (x + 1.12, 1.12, z + 0.015), (90, 0, 0), 16)
    # Regale an den Seiten, Fässer, Reifen, Gasflaschen, Werkzeugwagen
    shelf(k, -W + 0.75, 0, 1.0, 90, 3.2, rnd)
    shelf(k, W - 0.75, 0, 1.2, -90, 3.2, rnd)
    shelf(k, W - 0.75, 0, -3.1, -90, 3.2, rnd)
    for x0, z0, n in ((5.9, 4.6, 5), (4.9, 5.2, 3), (6.5, 5.5, 4)):
        for i in range(n):
            tyre(k, x0 + rnd.uniform(-0.05, 0.05), 0.15 + i * 0.28, z0 + rnd.uniform(-0.05, 0.05), 0.5, 0.28, rnd.uniform(-3, 3))
    tyre(k, 4.0, 0.47, 5.9, 0.5, 0.28, 74)
    for x0, z0, m in ((-6.6, 4.0, "warn"), (-6.0, 3.6, "lack2"), (6.6, -5.9, "rost"), (6.0, -6.3, "lack")):
        k.lathe(m, [(0, 0), (0.3, 0), (0.315, 0.02), (0.3, 0.05), (0.3, 0.29), (0.318, 0.31), (0.3, 0.33), (0.3, 0.6), (0.318, 0.62), (0.3, 0.64), (0.3, 0.88), (0.315, 0.92), (0.29, 0.93), (0.28, 0.9), (0, 0.9)], (x0, 0, z0), (0, rnd.uniform(0, 90), 0), 26)
    for i, m in enumerate(("lack", "warn")):
        k.lathe(m, [(0, 0), (0.13, 0), (0.14, 0.03), (0.14, 1.2), (0.1, 1.34), (0.05, 1.4), (0.05, 1.5), (0, 1.5)], (0.7 + i * 0.32, 0.04, D1 - 0.55), seg=20)
    k.box("stahl", (0.8, 0.04, 0.4), (0.86, 0.03, D1 - 0.55), bev=0.008, seg=1)
    k.ring("stahl", 0.4, 0.014, (0.86, 1.0, D1 - 0.55), (0, 0, 0), 14)
    x0, z0 = 3.4, -1.2
    k.box("lack2", (0.75, 0.78, 0.5), (x0, 0.52, z0), (0, -28, 0), 0.02)
    for i in range(5):
        k.box("dunkel", (0.68, 0.008, 0.012), (x0 - 0.12, 0.26 + i * 0.14, z0 - 0.225), (0, -28, 0), 0.0, seg=1)
    k.box("gummi", (0.7, 0.02, 0.46), (x0, 0.92, z0), (0, -28, 0), 0.006, seg=1)
    for a, b in ((-0.3, -0.18), (0.3, -0.18), (-0.3, 0.18), (0.3, 0.18)):
        k.cyl("gummi", 0.06, 0.04, (x0 + a, 0.07, z0 + b), (0, 0, 90), 12)
    for i in range(3):
        k.box("stahl", (0.03, 0.02, 0.3), (x0 - 0.18 + i * 0.13, 0.945, z0), (0, -20 - i * 9, 0), 0.006, seg=1)
    # Kettenzug, Rohre, Kabel, Lüfter
    k.box("warn", (0.34, 0.3, 0.3), (-1.4, 4.2, 3.6), bev=0.03)
    k.tube("stahl", [(-1.4, 4.05, 3.6), (-1.4, 2.6, 3.6)], 0.014, 5)
    k.tube("stahl", [(-1.4, 2.6, 3.6), (-1.32, 2.52, 3.6), (-1.36, 2.42, 3.6), (-1.46, 2.46, 3.6)], 0.022, 7)
    for y0 in (4.05, 4.2):
        k.tube("rost", [(-W + 0.3, y0, D0 + 1), (-W + 0.3, y0, D1 - 0.35), (-W + 1.2, y0, D1 - 0.3), (1.6, y0, D1 - 0.3), (1.6, 0.4, D1 - 0.3)], 0.045, 8, steps=2)
    k.box("stahl", (0.5, 0.7, 0.16), (1.3, 1.6, D1 - 0.28), bev=0.015)
    k.box("warn", (0.12, 0.12, 0.01), (1.3, 1.72, D1 - 0.37), (0, 0, 45), 0.0, seg=1)
    # Lampen an Kabeln, mit Schutzkorb
    for x0, z0 in ((-2.6, -1.8), (2.6, -1.8), (0, 2.6), (-5.0, 5.0), (4.6, 4.9)):
        k.tube("dunkel", [(x0, 4.5, z0), (x0, 3.75, z0)], 0.012, 5)
        k.lathe("lack", [(0.05, 0.16), (0.08, 0.12), (0.30, -0.06), (0.31, -0.09), (0.28, -0.07), (0.06, 0.09)], (x0, 3.7, z0), seg=24)
        k.lathe("licht", [(0, -0.12), (0.06, -0.10), (0.075, -0.04), (0.05, 0.05), (0, 0.06)], (x0, 3.68, z0), seg=14)
        for i in range(6):
            a = math.tau * i / 6
            k.tube("stahl", [(x0 + math.cos(a) * 0.26, 3.63, z0 + math.sin(a) * 0.26), (x0 + math.cos(a) * 0.16, 3.52, z0 + math.sin(a) * 0.16), (x0, 3.49, z0)], 0.006, 4)


ALL = {"werkstatt": build}
