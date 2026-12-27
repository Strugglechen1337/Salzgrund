"""Zerbrochener Frachter für den Schiffsfriedhof: Bug- und Heckhälfte. Maße passen zu den Kollisionen in scripts/arenas/hafen.gd:
Durchfahrt 13 m breit entlang x, Wände bei |z| 6,6 bis 9, Deck bei y 9,2. Der Bug zeigt nach -x, gebrochen ist der Rumpf in der Mitte."""
import math
import random

from mathutils import Vector, noise

DECK = 9.68


def wob(x, y, z, size=0.35, amount=0.14):
    """Beulen in den Platten, nur vom Ort abhängig."""
    return noise.noise(Vector((x * size, y * size, z * size + 7.0))) * amount


def tear(y, side, seed):
    """Wie weit die Platte an der Bruchkante stehen geblieben ist."""
    return 1.5 * noise.noise(Vector((y * 0.55, side * 9.0, seed))) + 0.8 * noise.noise(Vector((y * 1.9, side * 5.0, seed + 3.0)))


def frange(a, b, n):
    return [a + (b - a) * i / n for i in range(n + 1)]


def skin(k, m, side, xs, half, y0, y1, rows, broken=None, seed=0.0, inset=0.0, thick=0.12):
    """Plattengang: half(x, y) ist die halbe Breite, y0/y1 Zahl oder Funktion von x, broken das x der Bruchkante."""
    f0 = y0 if callable(y0) else lambda _x: y0
    f1 = y1 if callable(y1) else lambda _x: y1
    out = []
    for x in xs:
        row = []
        for i in range(rows + 1):
            y = f0(x) + (f1(x) - f0(x)) * i / rows
            q = x
            if broken is not None:
                q += tear(y, side, seed) * max(0.0, 1.0 - abs(x - broken) / 3.0)
            row.append((q, y, side * (half(x, y) - inset + wob(x, y, side))))
        out.append(row)
    k.loft(m, out, thick, 40)


def ribs(k, side, xs, z, y0=0.2, y1=8.7):
    for x in xs:
        k.box("rost", (0.16, y1 - y0, 0.5), (x, (y0 + y1) / 2, side * (z + 0.1)), bev=0.02, seg=1)
        k.box("rost", (0.4, y1 - y0, 0.08), (x, (y0 + y1) / 2, side * (z - 0.16)), bev=0.02, seg=1)


def broken_edge(k, x, way, seed):
    """Verbogene Spanten, Stringer und Decksbalken an der Bruchkante."""
    r = random.Random(seed)
    for side in (-1, 1):
        for y in (1.0, 2.6, 4.4, 6.2, 7.8):
            n = r.uniform(0.9, 2.6)
            k.tube("rost", [(x - way * 1.5, y, side * 7.4), (x + way * n * 0.4, y + r.uniform(-0.1, 0.2), side * 7.4), (x + way * n, y + r.uniform(-0.7, 0.7), side * (7.4 + r.uniform(-0.4, 0.9)))], 0.09, 5, steps=2)
    for z in (-5.6, -3.4, -1.1, 1.2, 3.5, 5.7):
        n = r.uniform(0.6, 2.4)
        k.tube("rost", [(x - way * 2.0, 8.75, z), (x + way * n * 0.4, 8.7, z), (x + way * n, 8.7 - r.uniform(0.0, 0.9), z + r.uniform(-0.4, 0.4))], 0.12, 5, steps=2)
        if r.random() < 0.6:
            k.tube("dunkel", [(x - way * 0.2, 8.6, z + 0.6), (x + way * 0.2, 7.6, z + 0.7), (x + way * 0.1, r.uniform(5.6, 6.6), z + r.uniform(0.2, 1.1))], 0.035, 5, steps=3)


def deck(k, x0, x1, half, broken, seed):
    rows = []
    for x in frange(x0, x1, 14):
        row = []
        for i in range(13):
            z = -1 + 2 * i / 12
            q = x + (tear(z * 8.0, 2, seed) * max(0.0, 1.0 - abs(x - broken) / 3.0))
            row.append((q, DECK + wob(x, 3, z * 7, 0.3, 0.10), z * (half(x, DECK) - 0.25)))
        rows.append(row)
    k.loft("stahl", rows, 0.14, 40)
    # Unterseite über der Durchfahrt
    for x in frange(min(x0, x1) + 1.4, max(x0, x1) - 1.4, 9):
        w = half(x, 5.0) - 1.6
        k.box("rost", (0.14, 0.62, w * 2), (x, 9.2, 0), bev=0.02, seg=1)
        k.box("rost", (0.42, 0.08, w * 2), (x, 8.88, 0), bev=0.02, seg=1)
    for z in (-3.2, 3.2):
        k.box("rost", (abs(x1 - x0) - 2.0, 0.4, 0.14), ((x0 + x1) / 2, 9.35, z), bev=0.02, seg=1)


def rail(k, pts, high=1.05):
    for h in (high, high * 0.55):
        k.tube("stahl", [(x, y + h, z) for x, y, z in pts], 0.035, 5, steps=1)
    for a, b in zip(pts, pts[1:]):
        n = max(1, int(math.dist(a, b) / 1.6))
        for i in range(n + 1):
            p = [a[q] + (b[q] - a[q]) * i / n for q in range(3)]
            k.cyl("stahl", 0.035, high, (p[0], p[1] + high / 2, p[2]), seg=5, bev=0.0)


def seams(k, side, xs, half, y0, y1, m):
    """Schweißnähte quer über die Plattengänge."""
    for x in xs:
        k.tube(m, [(x, y, side * (half(x, y) + 0.03 + wob(x, y, side))) for y in frange(y0, y1, 6)], 0.045, 4, steps=1)


def hatch(k, x, w=5.0, l=4.6, open_=False):
    for s in (-1, 1):
        k.box("lack2", (l, 0.9, 0.14), (x, DECK + 0.45, s * w / 2), bev=0.02, seg=1)
        k.box("lack2", (0.14, 0.9, w), (x + s * l / 2, DECK + 0.45, 0), bev=0.02, seg=1)
    if open_:
        k.box("dunkel", (l - 0.2, 0.1, w - 0.2), (x, DECK + 0.12, 0), bev=0.0, seg=1)
        k.box("rost", (l * 0.5, 0.12, w + 0.2), (x + l * 0.36, DECK + 1.15, 0.2), (0, 3, 14), 0.03, seg=1)
    else:
        for i in range(4):
            k.box("rost", (l / 4 - 0.05, 0.16, w + 0.24), (x - l / 2 + (i + 0.5) * l / 4, DECK + 0.98 + 0.03 * (i % 2), 0), (0, 0, 2 * (i % 3 - 1)), 0.03, seg=1)


def bollard(k, x, z):
    for d in (-0.35, 0.35):
        k.cyl("dunkel", 0.16, 0.7, (x + d, DECK + 0.35, z), seg=10)
        k.cyl("dunkel", 0.22, 0.1, (x + d, DECK + 0.72, z), seg=10)


def bow(k):
    end = -23.6
    tip = -31.5

    def half(x, y):
        if x > -13.0:
            w = 8.85
        elif x > end:
            w = 8.85 - (-13.0 - x) * 0.235
        else:
            t = (end - x) / (end - tip)
            w = (8.85 - (-13.0 - end) * 0.235) * math.sqrt(max(0.0, 1 - t ** 1.7))
        flare = max(0.0, -10.0 - x) / 20.0
        return max(0.1, w + flare * (y - 5.0) * 0.16 * min(1.0, w / 3.0) - 0.5 * max(0.0, 1.4 - y) ** 1.5)

    top = lambda x: 10.8 + max(0.0, -14.0 - x) * 0.17
    low = lambda x: 6.9 + (end - x) * 0.34 if x < end else 6.9
    xs = frange(15.0, end, 26)
    front = frange(end, tip, 9)
    for s in (-1, 1):
        skin(k, "lack2", s, xs, half, -0.4, 4.3, 6, 15.0, 1.0)
        skin(k, "weiss", s, xs, half, 4.3, 4.62, 1, 15.0, 1.0)
        skin(k, "lack", s, xs, half, 4.62, 6.9, 3, 15.0, 1.0)
        skin(k, "lack", s, xs, half, 6.9, lambda x: DECK, 3, 15.0, 1.0)
        skin(k, "lack", s, xs, half, DECK, top, 2, 15.0, 1.0, thick=0.08)
        skin(k, "lack", s, front, half, low, top, 6)
        k.tube("rost", [(x, top(x) + 0.03, s * half(x, top(x))) for x in frange(14.0, tip, 24)], 0.11, 6, steps=1)
        k.tube("rost", [(x, 4.46, s * (half(x, 4.46) + 0.06)) for x in frange(13.5, end, 16)], 0.10, 6, steps=1)
        seams(k, s, (10.5, 6.0, 1.5, -3.0, -7.5, -12.0, -16.5, -20.5), half, 0.2, DECK, "lack")
        # Innenhaut und Spanten der Durchfahrt
        skin(k, "rost", s, frange(14.0, end + 0.4, 14), lambda x, y: (6.95 if x > -13 else 6.95 - (-13 - x) * 0.235), -0.3, 8.9, 5, 15.0, 5.0, thick=0.06)
        ribs(k, s, (11.5, 8.0, 4.5, 1.0, -2.5, -6.0, -9.5, -13.0), 6.85)
        # Ausgefranste Öffnung, wo der untere Bug abgerissen ist
        r = random.Random(20 + s)
        for i in range(6):
            y = 0.8 + i * 1.1
            z = half(end, y) - 0.5
            k.tube("rost", [(end + 1.0, y, s * z), (end - r.uniform(0.3, 1.5), y + r.uniform(-0.3, 0.5), s * (z + r.uniform(-0.2, 0.9)))], 0.08, 5, steps=1)
        # Anker mit Klüse und Kette
        ax, ay = -26.4, 9.4
        az = half(ax, ay)
        k.lathe("dunkel", [(0.42, -0.1), (0.55, 0.0), (0.42, 0.12), (0.3, 0.02)], (ax, ay, s * (az + 0.04)), (90, 0, 0), 14)
        k.box("dunkel", (0.2, 2.0, 0.2), (ax, ay - 1.1, s * (az + 0.28)), bev=0.03)
        for t in (-1, 1):
            k.box("dunkel", (0.9, 0.26, 0.24), (ax + t * 0.42, ay - 1.95, s * (az + 0.30)), (0, 0, t * 34), 0.05, top=(0.5, 0.6))
    # Steven
    k.tube("rost", [(tip - 0.02, y, 0) for y in frange(low(tip), top(tip) + 0.1, 4)], 0.16, 7, steps=1)
    deck(k, 15.0, end, half, 15.0, 1.0)
    fc = lambda x: DECK + 0.02 + max(0.0, -14.0 - x) * 0.05
    k.loft("stahl", [[(x, fc(x), z * max(0.05, half(x, fc(x)) - 0.12)) for z in frange(-1, 1, 6)] for x in frange(end + 0.2, tip + 0.3, 6)], 0.12)
    # Unterseite des Überhangs
    k.loft("rost", [[(x, low(x) + 0.05, z * max(0.05, half(x, low(x)) - 0.05)) for z in frange(-1, 1, 4)] for x in frange(end + 0.3, tip + 0.1, 6)], 0.1)
    broken_edge(k, 15.0, 1, 4)
    hatch(k, 9.6, open_=True)
    # Ladegeschirr: zwei Pfosten mit Querhaupt und gesenktem Baum
    for s in (-1, 1):
        k.cyl("lack2", 0.34, 9.0, (-9.6, DECK + 4.5, s * 3.0), seg=12, rad2=0.24)
        k.cyl("rost", 0.12, 11.0, (-4.6, DECK + 3.4, s * 2.3), (0, 0, 66 + s * 3), 10)
        k.tube("dunkel", [(-9.6, DECK + 8.7, s * 3.0), (-4.0, DECK + 7.0, s * 2.6), (0.4, DECK + 5.4, s * 2.2)], 0.03, 4, steps=2)
        k.tube("dunkel", [(-9.6, DECK + 8.7, s * 3.0), (-15.0, DECK + 1.0, s * 6.0)], 0.03, 4, steps=1)
    k.box("lack2", (0.5, 0.5, 7.0), (-9.6, DECK + 8.8, 0), bev=0.06)
    # Ankerwinde, Vormast und Poller
    for s in (-1, 1):
        k.cyl("dunkel", 0.62, 0.7, (-19.0, DECK + 1.0, s * 1.4), (90, 0, 0), 16)
        k.box("rost", (1.5, 1.0, 0.2), (-19.0, DECK + 0.6, s * 0.9), bev=0.05)
        k.tube("dunkel", [(-19.6, DECK + 1.2, s * 1.4), (-23.0, DECK + 0.7, s * 1.8), (-26.0, DECK + 0.7, s * 2.2)], 0.09, 5, steps=2)
        bollard(k, -16.0, s * 6.3)
        bollard(k, 3.2, s * 7.6)
    k.box("rost", (0.9, 0.8, 1.2), (-19.2, DECK + 0.6, 0), bev=0.06)
    k.cyl("stahl", 0.22, 9.0, (-22.6, DECK + 4.8, 0), (0, 0, 4), 10, rad2=0.11)
    k.box("stahl", (0.12, 0.12, 2.6), (-22.9, DECK + 7.6, 0), bev=0.02)
    k.lamp(-23.1, DECK + 6.4, 0.0, 0.2)
    k.box("holz", (2.4, 0.1, 1.6), (-14.0, DECK + 0.2, 3.6), (0, 24, 3), 0.02)
    k.cyl("lack2", 0.34, 0.95, (-13.2, DECK + 0.5, -4.6), seg=14)
    k.cyl("lack", 0.34, 0.95, (-12.3, DECK + 0.4, -5.2), (0, 30, 90), 14)


def windows(k, x, y, zs, w=0.8, h=0.62, face=-1):
    """Fensterreihe an einer Querwand."""
    for z in zs:
        k.box("stahl", (0.1, h + 0.16, w + 0.16), (x, y, z), bev=0.03, seg=1)
        k.box("glas", (0.12, h, w), (x + face * 0.02, y, z), bev=0.02, seg=1)


def portholes(k, xs, y, z, side):
    for x in xs:
        k.lathe("stahl", [(0.34, 0.0), (0.34, 0.08), (0.25, 0.08), (0.25, 0.02)], (x, y, side * z), (side * 90, 0, 0), 14)
        k.lathe("glas", [(0.26, 0.03), (0, 0.04)], (x, y, side * z), (side * 90, 0, 0), 14)


def stern(k):
    end = 15.4

    def half(x, y):
        w = 8.85 - max(0.0, x - 9.0) * 0.05
        if x > end:
            w *= math.sqrt(max(0.05, 1 - ((x - end) / 5.4) ** 2.2))
        return w - 0.5 * max(0.0, 1.4 - y) ** 1.5

    top = lambda x: 10.8 + max(0.0, x - 8.0) * 0.06
    low = lambda x: 6.7 + max(0.0, x - end) * 0.45
    xs = frange(-15.0, end, 22)
    back = frange(end, 20.4, 7)
    for s in (-1, 1):
        skin(k, "lack2", s, xs, half, -0.4, 4.3, 6, -15.0, 11.0)
        skin(k, "weiss", s, xs, half, 4.3, 4.62, 1, -15.0, 11.0)
        skin(k, "lack", s, xs, half, 4.62, 6.7, 3, -15.0, 11.0)
        skin(k, "lack", s, xs, half, 6.7, lambda x: DECK, 3, -15.0, 11.0)
        skin(k, "lack", s, frange(-15.0, 0.5, 11), half, DECK, top, 2, -15.0, 11.0, thick=0.08)
        skin(k, "lack", s, back, half, low, top, 5)
        k.tube("rost", [(x, top(x) + 0.03, s * half(x, top(x))) for x in frange(-14.0, 0.4, 12)], 0.11, 6, steps=1)
        k.tube("rost", [(x, 4.46, s * (half(x, 4.46) + 0.06)) for x in frange(-13.5, end, 14)], 0.10, 6, steps=1)
        seams(k, s, (-10.5, -6.0, -1.5, 3.0, 7.5, 12.0), half, 0.2, DECK, "lack")
        skin(k, "rost", s, frange(-14.0, end - 0.3, 12), lambda x, y: 6.95, -0.3, 8.9, 5, -15.0, 15.0, thick=0.06)
        ribs(k, s, (-11.5, -8.0, -4.5, -1.0, 2.5, 6.0, 9.5, 13.0), 6.85)
        rail(k, [(0.8, DECK, s * 8.6), (14.8, DECK, s * 8.2)])
        r = random.Random(40 + s)
        for i in range(6):
            y = 0.8 + i * 1.05
            k.tube("rost", [(end - 1.0, y, s * 7.9), (end + r.uniform(0.3, 1.3), y + r.uniform(-0.4, 0.4), s * (7.9 + r.uniform(-0.5, 0.6)))], 0.08, 5, steps=1)
        bollard(k, -7.0, s * 7.6)
        # Rettungsboot in den Davits, eines fehlt
        for x in (8.4, 12.2):
            k.tube("stahl", [(x, DECK + 0.1, s * 7.6), (x, DECK + 2.6, s * 7.7), (x, DECK + 3.7, s * 8.4), (x, DECK + 3.5, s * 9.2)], 0.10, 6, steps=3)
        if s > 0:
            boat = []
            for i in range(9):
                t = i / 8 * 2 - 1
                w = 0.95 * math.sqrt(max(0.02, 1 - abs(t) ** 2.4))
                boat.append([(10.3 + t * 2.9, DECK + 1.5 + math.sin(math.radians(a)) * 0.95 + 0.22 * t * t + 0.9, s * 8.9 + math.cos(math.radians(a)) * w) for a in (180, 205, 235, 270, 305, 335, 360)])
            k.loft("warn", boat, 0.05)
            k.box("plane", (4.6, 0.12, 1.5), (10.3, DECK + 2.5, s * 8.9), (2, 0, 1), 0.05)
    k.loft("rost", [[(x, low(x) + 0.05, z * max(0.05, half(x, low(x)) - 0.05)) for z in frange(-1, 1, 4)] for x in frange(end - 0.4, 20.2, 5)], 0.1)
    k.loft("stahl", [[(x, DECK, z * max(0.05, half(x, DECK) - 0.12)) for z in frange(-1, 1, 6)] for x in frange(end - 0.2, 20.2, 5)], 0.12)
    deck(k, -15.0, end, half, -15.0, 11.0)
    broken_edge(k, -15.0, -1, 14)
    hatch(k, -5.4)
    # Aufbau in drei Stufen, vorn die Brücke mit ihren Nocken
    y = DECK
    for i, (x, l, w, h) in enumerate(((6.8, 11.0, 13.2, 3.0), (7.2, 9.4, 11.6, 2.8), (7.0, 8.0, 10.4, 2.7))):
        k.box("weiss", (l, h, w), (x, y + h / 2, 0), bev=0.08)
        k.box("weiss", (l + 0.9, 0.16, w + 1.3), (x, y + h, 0), bev=0.04, seg=1)
        k.box("rost", (l + 0.94, 0.07, w + 1.34), (x, y + h - 0.12, 0), bev=0.02, seg=1)
        front = x - l / 2
        windows(k, front - 0.02, y + h * 0.60, [z for z in frange(-w / 2 + 1.2, w / 2 - 1.2, 6 - i)])
        for s in (-1, 1):
            portholes(k, frange(front + 1.4, x + l / 2 - 1.4, 4), y + h * 0.60, w / 2 + 0.01, s)
            rail(k, [(front - 0.35, y + h + 0.08, s * (w / 2 + 0.55)), (x + l / 2 + 0.35, y + h + 0.08, s * (w / 2 + 0.55))])
            k.box("lack2", (0.9, 1.9, 0.1), (x + l / 2 - 1.0, y + 1.05, s * (w / 2 + 0.04)), bev=0.05)
        rail(k, [(front - 0.4, y + h + 0.08, -w / 2 - 0.5), (front - 0.4, y + h + 0.08, w / 2 + 0.5)])
        y += h + 0.08
    x = 5.6
    k.box("weiss", (5.2, 1.1, 15.8), (x, y + 0.55, 0), bev=0.06)
    k.box("glas", (4.9, 1.05, 10.6), (x, y + 1.6, 0), bev=0.05, top=(1.05, 1.02), seg=1)
    for z in frange(-5.3, 5.3, 8):
        for q in (-2.52, 2.52):
            k.box("weiss", (0.14, 1.15, 0.14), (x + q, y + 1.62, z), bev=0.02, seg=1)
    k.box("weiss", (6.0, 0.22, 11.8), (x, y + 2.25, 0), bev=0.06)
    rail(k, [(x - 2.4, y + 1.1, -7.8), (x - 2.4, y + 1.1, 7.8)], 0.5)
    roof = y + 2.35
    # Radarmast mit Gitter, Antenne und Scheinwerfern
    for a in (-0.5, 0.5):
        for b in (-0.5, 0.5):
            k.cyl("stahl", 0.06, 5.0, (x + a * 0.75, roof + 2.5, b * 0.75), (b * 5, 0, -a * -5), 6)
    for h in frange(0.6, 4.4, 5):
        q = 0.42 - h * 0.05
        k.box("stahl", (q * 2, 0.06, q * 2), (x, roof + h, 0), bev=0.0, seg=1)
    k.box("stahl", (0.25, 0.22, 3.4), (x, roof + 5.1, 0), (0, 32, 0), 0.05)
    k.cyl("stahl", 0.05, 3.0, (x, roof + 6.6, 0), seg=6)
    k.box("stahl", (0.08, 0.08, 3.0), (x, roof + 6.4, 0), bev=0.0, seg=1)
    for z in (-3.6, 3.6):
        k.lamp(x - 2.6, roof + 0.4, z, 0.22)
    # Schornstein: oval, schräg nach achtern, mit Farbring und Rohren
    rows = []
    for h, g in ((0.0, 1.0), (1.6, 0.98), (1.62, 1.0), (2.7, 0.97), (2.72, 0.94), (4.6, 0.88), (4.9, 0.94), (5.1, 0.94)):
        rows.append([(12.4 + h * 0.16 + math.cos(math.tau * i / 20) * 1.75 * g, y - 2.9 + h, math.sin(math.tau * i / 20) * 1.15 * g) for i in range(21)])
    k.loft("lack2", rows[:2], 0.05)
    k.loft("weiss", rows[2:4], 0.05)
    k.loft("lack2", rows[4:6], 0.05)
    k.loft("dunkel", rows[5:], 0.05)
    for dx, dz, h in ((-0.6, 0.3, 5.9), (0.2, -0.3, 5.6), (0.7, 0.25, 6.1)):
        k.cyl("dunkel", 0.2, 1.6, (13.2 + dx, y - 2.9 + h - 0.6, dz), (0, 0, -9), 10)
    # Niedergang außen am Aufbau
    for i in range(10):
        k.box("stahl", (0.28, 0.05, 0.9), (13.3 - i * 0.27, DECK + 0.3 + i * 0.29, -7.3), bev=0.0, seg=1)
    for z in (-7.75, -6.85):
        k.tube("stahl", [(13.5, DECK + 0.1, z), (10.8, DECK + 3.0, z)], 0.05, 5, steps=1)
    k.cyl("lack2", 0.34, 0.95, (-9.8, DECK + 0.5, 4.6), seg=14)
    k.box("holz", (2.2, 0.1, 1.5), (-9.0, DECK + 0.2, -2.6), (0, -18, 2), 0.02)


ALL = {"schiff_bug": bow, "schiff_heck": stern}
