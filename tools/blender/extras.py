"""Anbauteile zum Freischalten. Ursprung ist der Punkt, an dem sie am Wagen sitzen; für einen 1,9 m breiten Wagen gebaut."""
import math
import random

from mathutils import Vector


def taper(k, m, pts, r0, r1, seg=9):
    """Spitz zulaufendes Horn aus kurzen Stücken entlang der Punkte."""
    n = len(pts) - 1
    for i in range(n):
        a, b = Vector(pts[i]), Vector(pts[i + 1])
        d = b - a
        L = d.length
        ra, rb = r0 + (r1 - r0) * i / n, r0 + (r1 - r0) * (i + 1) / n
        # Drehung der Hochachse auf die Richtung
        pitch = math.degrees(math.atan2(math.hypot(d.x, d.z), d.y))
        yaw = math.degrees(math.atan2(d.x, d.z))
        c = (a + b) / 2
        k.lathe(m, [(ra, -L * 0.53), (rb, L * 0.53)], tuple(c), (pitch, yaw, 0), seg, 60, True)


def horns(k):
    k.box("weiss", (0.34, 0.26, 0.30), (0, 0.10, -0.12), (-12, 0, 0), 0.09, (0.86, 0.8), seg=3)
    k.box("weiss", (0.24, 0.2, 0.36), (0, -0.06, -0.34), (-32, 0, 0), 0.07, (0.8, 0.9), seg=3)
    k.box("weiss", (0.16, 0.1, 0.16), (0, -0.2, -0.50), (-32, 0, 0), 0.04, seg=2)
    for s in (-1, 1):
        k.cyl("dunkel", 0.062, 0.05, (s * 0.115, 0.07, -0.285), (62, 0, 20 * s), 14)
        k.cyl("dunkel", 0.026, 0.04, (s * 0.04, -0.16, -0.555), (50, 0, 0), 8)
        pts = [(s * (0.14 + 0.62 * math.sin(t * 1.35)), 0.17 + 0.05 * t + 0.42 * t * t, -0.10 - 0.26 * t * t) for t in [i / 8 for i in range(9)]]
        taper(k, "holz", pts, 0.075, 0.012)
        k.ring("rost", 0.08, 0.016, (s * 0.2, 0.18, -0.1), (0, 0, 90), 12)
    k.box("rost", (0.5, 0.06, 0.05), (0, -0.02, 0.05), bev=0.01)
    k.tube("seil", [(-0.2, 0.2, -0.02), (0, 0.24, -0.2), (0.2, 0.2, -0.02)], 0.018, 6)


def spikes(k):
    rnd = random.Random(3)
    k.tube("stahl", [(-0.92, 0.02, 0.12), (-0.8, 0, -0.06), (0, 0, -0.12), (0.8, 0, -0.06), (0.92, 0.02, 0.12)], 0.05, 9)
    k.tube("rost", [(-0.8, -0.2, 0.02), (0, -0.2, -0.05), (0.8, -0.2, 0.02)], 0.035, 8)
    for i in range(9):
        x = -0.8 + i * 0.2
        L = rnd.uniform(0.34, 0.52) + (0.12 if i in (0, 8) else 0)
        z = -0.12 + 0.07 * abs(x)
        k.lathe("stahl", [(0.042, 0), (0.034, L * 0.4), (0.0, L)], (x, rnd.uniform(-0.02, 0.02), z), (-90 + rnd.uniform(-6, 6), 0, 0) if abs(x) < 0.7 else (-90, -22 * (1 if x > 0 else -1), 0), 7, 30)
        k.box("rost", (0.05, 0.24, 0.03), (x, -0.1, z + 0.02), bev=0.0, seg=1)


def flag(k):
    rnd = random.Random(5)
    k.cyl("stahl", 0.05, 0.16, (0, 0.06, 0), (0, 0, 0), 10)
    k.tube("dunkel", [(0, 0, 0), (0, 1.0, 0.03), (0, 2.25, 0.16)], 0.02, 7)
    rows = []
    n = 12
    for i in range(n + 1):
        t = i / n
        tear = 0.0 if i < n - 3 else rnd.uniform(0.0, 0.16)
        row = []
        for j in range(7):
            v = j / 6
            z = 0.16 + 0.98 * t - (0.14 * abs(math.sin(v * 9.4)) if i == n else 0)
            y = 2.2 - 0.62 * v - 0.16 * t * t - (tear if j == 6 else 0)
            row.append((0.085 * math.sin(t * 8.0 + v * 1.3) * (0.3 + t), y, z - 0.05 * v))
        rows.append(row)
    k.loft("lack2", rows, 0.012, 70)
    k.loft("plane", [[(0.02 * math.sin(i * 1.6), 1.42 - 0.14 * (1 - i / 6) * v + 0.0 * i, 0.08 + 0.09 * i) for v in (0, 1)] for i in range(7)], 0.01, 70)


def lamps(k):
    k.tube("stahl", [(-0.66, 0.0, 0.02), (-0.66, 0.16, 0), (0.66, 0.16, 0), (0.66, 0.0, 0.02)], 0.026, 8, False, 3)
    for i in range(4):
        x = -0.48 + 0.32 * i
        y, z, r = 0.24, -0.06, 0.125
        k.lathe("dunkel", [(r * 0.5, 0.15), (r * 1.05, 0.02), (r * 1.16, 0.0), (r * 1.16, -0.05), (r, -0.05), (r * 0.9, 0.0)], (x, y, z), (90, 0, 0), 18)
        k.lathe("licht", [(r, -0.03), (r * 0.7, -0.07), (0, -0.09)], (x, y, z), (90, 0, 0), 18)
        k.box("rost", (0.05, 0.12, 0.05), (x, 0.13, 0.05), bev=0.0, seg=1)


def stacks(k):
    for s in (-1, 1):
        x = s * 0.86
        k.lathe("rost", [(0.055, 0), (0.055, 0.2), (0.095, 0.26), (0.095, 0.92), (0.06, 0.98), (0.06, 1.28), (0.05, 1.28), (0.05, 1.0)], (x, 0, 0), seg=14)
        k.lathe("stahl", [(0.108, 0.34), (0.112, 0.35), (0.112, 0.84), (0.108, 0.85)], (x, 0, 0), seg=16)
        for y in (0.42, 0.56, 0.70):
            k.ring("dunkel", 0.112, 0.012, (x, y, 0), (0, 0, 0), 14)
        k.lathe("dunkel", [(0.066, 0), (0.066, 0.02), (0, 0.03)], (x, 1.30, 0.03), (38, 0, 0), 12)
        k.box("rost", (0.2, 0.05, 0.06), (x - s * 0.12, 0.3, 0), bev=0.01)
        k.box("rost", (0.2, 0.05, 0.06), (x - s * 0.12, 0.82, 0), bev=0.01)


def speakers(k):
    k.box("dunkel", (0.62, 0.3, 0.4), (0, 0.17, 0.06), bev=0.03)
    k.tube("rost", [(-0.42, 0.0, 0.0), (-0.42, 0.44, 0.0), (0.42, 0.44, 0.0), (0.42, 0.0, 0.0)], 0.026, 7, False, 3)
    for x, y, yaw, r in ((-0.38, 0.56, 24, 0.2), (0.02, 0.62, 0, 0.24), (0.42, 0.55, -26, 0.19)):
        k.lathe("lack2" if x else "weiss", [(0.05, 0.16), (0.055, 0.04), (r * 0.45, -0.1), (r, -0.26), (r * 1.04, -0.25), (r * 0.5, -0.07), (0.07, 0.06), (0.06, 0.18)], (x, y, -0.02), (90, yaw, 0), 18)
        k.cyl("dunkel", 0.085, 0.14, (x + 0.2 * math.sin(math.radians(yaw)), y, 0.2), (90, yaw, 0), 12)
        k.lathe("dunkel", [(0.05, 0), (0.03, -0.1), (0, -0.12)], (x, y, -0.06), (90, yaw, 0), 10)
    for x in (-0.16, 0.16):
        k.ring("stahl", 0.1, 0.014, (x, 0.18, -0.15), (90, 0, 0), 14)
        k.lathe("gummi", [(0.095, 0), (0.05, 0.03), (0, 0.0)], (x, 0.18, -0.145), (-90, 0, 0), 14)
    k.tube("gummi", [(0.28, 0.2, 0.26), (0.5, 0.1, 0.4), (0.44, -0.1, 0.5)], 0.016, 6)


ALL = {"extra1": horns, "extra2": flag, "extra3": spikes, "extra4": lamps, "extra5": stacks, "extra6": speakers}
