"""Sichtbare Teile des Ausbaus: Dachgeschütze, Raketenrohre, Rammen, Lader, Turboflaschen.

Ursprung ist der Befestigungspunkt aus Garage.MOUNTS, gebaut für einen 1,9 m breiten Wagen. Jede Stufe ersetzt die vorige.
"""
import math

from mathutils import Vector


def rack(k, w=0.56, z=0.3):
    """Grundträger auf dem Dach."""
    for s in (-1, 1):
        k.tube("stahl", [(s * w, -0.05, -z), (s * w * 0.96, 0.05, -z), (s * w * 0.96, 0.05, z), (s * w, -0.05, z)], 0.02, 8)
    for q in (-z * 0.7, z * 0.7):
        k.tube("stahl", [(-w * 0.96, 0.05, q), (w * 0.96, 0.05, q)], 0.022, 8)


def barrel(k, x, y, z, L, r=0.026, m="dunkel"):
    k.cyl(m, r, L, (x, y, z - L / 2), (90, 0, 0), 12, 0.006)


def belt(k, x, y, z, s):
    """Patronengurt vom Kasten zur Waffe."""
    for i in range(11):
        t = i / 10
        a = t * 1.9
        px, py = x + s * (0.10 + 0.15 * math.sin(a * 1.25)), y - 0.02 - 0.26 * t + 0.05 * math.sin(a)
        k.cyl("messing", 0.0105, 0.11, (px, py, z), (90, 0, 0), 7, 0.003)


def lamps(k, y, z, xs):
    """Scheinwerfer an der Vorderkante des Dachs."""
    for x in xs:
        k.box("dunkel", (0.17, 0.11, 0.09), (x, y, z), bev=0.015)
        k.box("licht", (0.14, 0.08, 0.02), (x, y, z - 0.045), bev=0.004)
        k.tube("stahl", [(x, y - 0.12, z + 0.02), (x, y - 0.03, z)], 0.014, 6)


def dorn(k):
    """Stachelkranz für die Nabe, Rad mit Halbmesser 1, außen ist +x."""
    k.lathe("stahl", [(0.3, 0.0), (0.34, 0.06), (0.2, 0.1), (0, 0.12)], (0.36, 0, 0), (0, 0, -90), 20)
    for i in range(6):
        a = math.tau * i / 6
        k.lathe("stahl", [(0.05, 0), (0.04, 0.08), (0, 0.42)], (0.38, math.cos(a) * 0.24, math.sin(a) * 0.24), (0, 0, -90), 8)
    k.lathe("rost", [(0.09, 0), (0.07, 0.12), (0, 0.6)], (0.42, 0, 0), (0, 0, -90), 10)


def dach1(k):
    rack(k)
    for s in (-1, 1):
        x = s * 0.3
        k.cyl("stahl", 0.045, 0.14, (x, 0.12, 0.05), n_(0), 12)
        k.box("stahl", (0.1, 0.13, 0.46), (x, 0.24, 0.05), bev=0.02)
        k.box("dunkel", (0.11, 0.05, 0.2), (x, 0.31, 0.1), bev=0.01)
        barrel(k, x, 0.25, -0.16, 0.62, 0.02)
        k.cyl("dunkel", 0.036, 0.34, (x, 0.25, -0.3), (90, 0, 0), 12)
        k.cyl("dunkel", 0.032, 0.09, (x, 0.25, -0.76), (90, 0, 0), 12)
        k.box("lack2", (0.12, 0.16, 0.2), (x + s * 0.13, 0.2, 0.08), bev=0.015)
        k.tube("dunkel", [(x - 0.04, 0.24, 0.28), (x - 0.04, 0.2, 0.36), (x - 0.04, 0.13, 0.36)], 0.012, 6)


def n_(a):
    return (0, a, 0)


def dach2(k):
    rack(k, 0.58, 0.36)
    lamps(k, 0.12, -0.42, (-0.42, 0.42))
    k.lathe("stahl", [(0.0, 0.05), (0.3, 0.05), (0.32, 0.08), (0.3, 0.11), (0, 0.12)], (0, 0, 0.02), seg=26)
    k.box("stahl", (0.62, 0.05, 0.3), (0, 0.15, 0.05), bev=0.015)
    for s in (-1, 1):
        x = s * 0.24
        k.box("stahl", (0.15, 0.2, 0.62), (x, 0.29, 0.08), bev=0.025)
        k.box("dunkel", (0.16, 0.05, 0.26), (x, 0.40, 0.05), bev=0.01)
        barrel(k, x, 0.30, -0.2, 0.95, 0.03)
        k.cyl("stahl", 0.052, 0.5, (x, 0.30, -0.45), (90, 0, 0), 14)
        for i in range(7):
            k.ring("dunkel", 0.053, 0.008, (x, 0.30, -0.26 - i * 0.06), (90, 0, 0), 12)
        k.lathe("dunkel", [(0.03, -0.08), (0.05, -0.05), (0.05, 0.07), (0.035, 0.08)], (x, 0.30, -1.14), (90, 0, 0), 12)
        k.box("lack2", (0.17, 0.24, 0.32), (s * 0.44, 0.24, 0.12), bev=0.02)
        belt(k, s * 0.31, 0.40, 0.06, s)
        k.loft("rost", [[(s * 0.02, 0.16, -0.22), (s * 0.02, 0.52, -0.16)], [(s * 0.13, 0.16, -0.24), (s * 0.13, 0.52, -0.18)]], 0.02)


def dach3(k):
    """Zwei sechsläufige Drehkanonen mit Gurtzuführung."""
    rack(k, 0.6, 0.4)
    lamps(k, 0.12, -0.46, (-0.5, -0.17, 0.17, 0.5))
    k.lathe("stahl", [(0.0, 0.05), (0.34, 0.05), (0.36, 0.09), (0.32, 0.13), (0, 0.14)], (0, 0, 0.05), seg=28)
    k.box("dunkel", (0.8, 0.07, 0.24), (0, 0.18, 0.08), bev=0.02)
    for s in (-1, 1):
        x = s * 0.33
        k.lathe("stahl", [(0, -0.36), (0.09, -0.35), (0.12, -0.28), (0.125, 0.1), (0.1, 0.18), (0.105, 0.2), (0.105, 0.27), (0, 0.27)], (x, 0.36, 0.12), (-90, 0, 0), 20)
        k.box("dunkel", (0.12, 0.09, 0.2), (x, 0.49, 0.16), bev=0.02)
        for i in range(6):
            a = math.tau * i / 6
            barrel(k, x + math.cos(a) * 0.058, 0.36 + math.sin(a) * 0.058, -0.12, 0.98, 0.0185, "stahl")
        for z in (-0.42, -0.72, -1.04):
            k.lathe("dunkel", [(0.03, -0.018), (0.088, -0.018), (0.088, 0.018), (0.03, 0.018)], (x, 0.36, z), (90, 0, 0), 18)
        k.tube("stahl", [(x, 0.18, 0.08), (x, 0.26, 0.1)], 0.06, 12)
        k.box("lack2", (0.22, 0.26, 0.36), (s * 0.62, 0.22, 0.18), bev=0.025)
        for q in (0.06, 0.12):
            belt(k, s * 0.42, 0.44, q, s)


def rohre(k, rows, cols):
    """Raketenrohre in Bündeln an beiden Flanken."""
    r = 0.068
    for s in (-1, 1):
        x0 = s * 1.03
        for i in range(rows):
            for j in range(cols):
                x, y = x0 + s * j * r * 2.1, 0.02 + (i - (rows - 1) / 2) * r * 2.12
                k.cyl("stahl", r, 0.82, (x, y, 0), (90, 0, 0), 16, 0.008)
                k.lathe("dunkel", [(r * 1.08, -0.03), (r * 1.1, 0.03), (r * 0.8, 0.03), (r * 0.78, -0.02), (0, -0.02)], (x, y, -0.41), (-90, 0, 0), 16)
                k.lathe("lack2", [(r * 0.7, -0.12), (r * 0.62, 0.0), (r * 0.34, 0.08), (0, 0.115)], (x, y, -0.44), (-90, 0, 0), 14)
                k.lathe("rost", [(r * 0.9, 0), (r * 1.05, 0.05), (r * 0.7, 0.05), (r * 0.5, 0.0), (0, 0)], (x, y, 0.41), (90, 0, 0), 14)
        h = rows * r * 2.12 + 0.05
        for z in (-0.24, 0.22):
            k.box("stahl", (r * 2.1 * cols + 0.04, 0.02, 0.05), (x0 + s * (cols - 1) * r * 1.05, 0.02 + h / 2, z), bev=0.004, seg=1)
            k.box("stahl", (r * 2.1 * cols + 0.04, 0.02, 0.05), (x0 + s * (cols - 1) * r * 1.05, 0.02 - h / 2, z), bev=0.004, seg=1)
            k.box("stahl", (0.09, h, 0.05), (x0 - s * (r + 0.03), 0.02, z), bev=0.006, seg=1)


def ramme1(k):
    """Gerader Rammbalken mit Rohrbügel."""
    k.box("rost", (1.72, 0.17, 0.12), (0, -0.12, -0.28), bev=0.025)
    k.rivets([(x, -0.12 + y, -0.345) for x in (-0.78, -0.4, 0, 0.4, 0.78) for y in (-0.05, 0.05)], 0.016)
    for s in (-1, 1):
        k.tube("stahl", [(s * 0.42, -0.1, 0.05), (s * 0.42, -0.1, -0.24)], 0.045, 9)
        k.tube("stahl", [(s * 0.62, -0.08, -0.3), (s * 0.6, 0.24, -0.26), (0, 0.27, -0.29)], 0.032, 9)


def ramme2(k):
    """Kuhfänger aus schrägen Stahlrippen."""
    k.box("stahl", (1.8, 0.1, 0.12), (0, 0.02, -0.2), bev=0.02)
    for i in range(9):
        x = -0.84 + i * 0.21
        z = -0.5 - 0.24 * (1 - abs(x) / 0.9)
        k.loft("rost", [[(x - 0.022, 0.02, -0.24), (x - 0.022, -0.34, z)], [(x + 0.022, 0.02, -0.24), (x + 0.022, -0.34, z)]], 0.035)
    for s in (-1, 1):
        k.box("stahl", (0.96, 0.07, 0.05), (s * 0.44, -0.33, -0.60), (0, s * -14, 0), 0.012)
        k.tube("stahl", [(s * 0.42, -0.04, 0.08), (s * 0.42, -0.02, -0.2)], 0.05, 9)
        k.tube("stahl", [(s * 0.55, 0.05, -0.22), (s * 0.55, 0.34, -0.17), (0, 0.38, -0.2)], 0.034, 9)


def ramme3(k):
    """Pflug aus dicken Platten mit Reißzähnen."""
    for s in (-1, 1):
        rows = []
        for x in (0.0, 0.3, 0.6, 0.95):
            q = 0.34 * (1 - x / 0.95)
            rows.append([(s * x, y, -0.3 - q - b) for y, b in ((-0.38, 0.16), (-0.2, 0.05), (0.0, 0.0), (0.16, 0.05), (0.24, 0.1))])
        k.loft("stahl", rows, 0.045, 40)
        for i, x in enumerate((0.1, 0.33, 0.56, 0.8)):
            q = 0.34 * (1 - x / 0.95)
            k.lathe("rost", [(0.055, 0), (0.045, 0.1), (0, 0.34)], (s * x, -0.3, -0.42 - q), (-74, s * -16, 0), 9)
            k.lathe("rost", [(0.04, 0), (0.03, 0.08), (0, 0.24)], (s * x, 0.14, -0.34 - q), (-80, s * -14, 0), 9)
            k.tube("dunkel", [(s * x, -0.34, -0.42 - q), (s * x, 0.2, -0.34 - q)], 0.022, 6)
        k.tube("stahl", [(s * 0.42, -0.04, 0.1), (s * 0.42, -0.05, -0.4)], 0.06, 10)
        k.tube("stahl", [(s * 0.62, 0.22, -0.4), (s * 0.58, 0.42, -0.2), (0, 0.45, -0.23)], 0.036, 9)


def motor1(k):
    """Offene Ansaughutze."""
    k.box("dunkel", (0.42, 0.05, 0.5), (0, 0.01, 0), bev=0.015)
    k.loft("lack2", [[(-0.17, 0.02, z), (-0.19, h, z), (0, h + 0.025, z), (0.19, h, z), (0.17, 0.02, z)] for z, h in ((-0.24, 0.17), (0.0, 0.17), (0.26, 0.05))], 0.014, 40)
    k.box("dunkel", (0.33, 0.11, 0.02), (0, 0.09, -0.21), bev=0.004)
    for i in range(3):
        k.box("stahl", (0.33, 0.008, 0.02), (0, 0.055 + i * 0.035, -0.225), bev=0.002, seg=1)


def motor2(k):
    """Rootsgebläse mit Vergasern und Riemen."""
    k.box("stahl", (0.36, 0.2, 0.46), (0, 0.1, 0.02), bev=0.03)
    for i in range(8):
        k.box("dunkel", (0.37, 0.14, 0.014), (0, 0.11, -0.16 + i * 0.05), bev=0.003, seg=1)
    k.box("stahl", (0.42, 0.03, 0.5), (0, 0.215, 0.02), bev=0.01)
    for z in (-0.1, 0.13):
        k.box("messing", (0.26, 0.07, 0.17), (0, 0.265, z), bev=0.02)
        for x in (-0.075, 0.075):
            k.lathe("stahl", [(0.045, 0), (0.05, 0.08), (0.075, 0.12), (0.066, 0.12), (0.035, 0.05), (0, 0.05)], (x, 0.29, z), seg=16)
    for y, r in ((0.12, 0.085), (-0.06, 0.07)):
        k.cyl("stahl", r, 0.05, (0, y, -0.27), (90, 0, 0), 20)
    k.tube("gummi", [(-0.085, 0.12, -0.27), (0, 0.21, -0.27), (0.085, 0.12, -0.27), (0.07, -0.06, -0.27), (0, -0.13, -0.27), (-0.07, -0.06, -0.27)], 0.02, 7, True)
    for s in (-1, 1):
        for i in range(4):
            z = -0.14 + i * 0.11
            k.tube("rost", [(s * 0.17, 0.03, z), (s * 0.32, 0.05, z + 0.02), (s * 0.40, 0.17, z + 0.06), (s * 0.42, 0.27, z + 0.10)], 0.03, 9)


def flaschen(k, xs):
    """Liegende Druckflaschen für den Turbo."""
    for x in xs:
        k.lathe("lack2", [(0, -0.31), (0.07, -0.3), (0.092, -0.26), (0.092, 0.2), (0.07, 0.26), (0.03, 0.29), (0.03, 0.33), (0, 0.33)], (x, 0.1, 0), (-90, 0, 0), 20)
        k.lathe("messing", [(0.022, 0.0), (0.026, 0.05), (0.04, 0.055), (0.04, 0.08), (0, 0.08)], (x, 0.1, -0.33), (-90, 0, 0), 12)
        k.tube("messing", [(x, 0.12, -0.38), (x * 0.6, 0.18, -0.42), (0, 0.08, -0.5)], 0.011, 6)
        for z in (-0.16, 0.14):
            k.ring("stahl", 0.098, 0.011, (x, 0.1, z), (90, 0, 0), 18)
    w = max(xs) - min(xs) + 0.26
    for z in (-0.16, 0.14):
        k.box("stahl", (w, 0.025, 0.05), (sum(xs) / len(xs), -0.0, z), bev=0.006, seg=1)


ALL = {
    "ausbau_dorn": dorn,
    "ausbau_dach1": dach1, "ausbau_dach2": dach2, "ausbau_dach3": dach3,
    "ausbau_rohre1": lambda k: rohre(k, 2, 1), "ausbau_rohre2": lambda k: rohre(k, 2, 2), "ausbau_rohre3": lambda k: rohre(k, 3, 2),
    "ausbau_ramme1": ramme1, "ausbau_ramme2": ramme2, "ausbau_ramme3": ramme3,
    "ausbau_motor1": motor1, "ausbau_motor2": motor2,
    "ausbau_turbo1": lambda k: flaschen(k, (0.0,)), "ausbau_turbo2": lambda k: flaschen(k, (-0.11, 0.11)),
}
