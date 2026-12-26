"""Macht aus den Gittern von sim.py die Bildfolgen in assets/effekte.

    python tools/effects/book.py <Ordner der Simulation> [feuer strahl knall0 knall1 krater rauch blitz]

Farbe ist mit der Deckung verrechnet (premultiplied): Flammen decken kaum, sie leuchten nur.
"""
import os
import subprocess
import sys

import numpy as np
from multiprocessing import Pool

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "assets", "effekte")
FIRE = [(0.0, (0.10, 0.004, 0.0)), (0.22, (0.75, 0.055, 0.003)), (0.45, (1.0, 0.19, 0.012)), (0.70, (1.0, 0.42, 0.045)), (1.0, (1.0, 0.70, 0.19))]


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ramp(x, stops):
    at = np.array([s[0] for s in stops])
    return np.stack([np.interp(x, at, np.array([s[1][c] for s in stops])) for c in range(3)], -1).astype(np.float32)


def resize(img, w, h):
    H, W = img.shape[:2]
    ys = np.clip((np.arange(h) + 0.5) * H / h - 0.5, 0, H - 1)
    xs = np.clip((np.arange(w) + 0.5) * W / w - 0.5, 0, W - 1)
    y0, x0 = np.floor(ys).astype(int), np.floor(xs).astype(int)
    y1, x1 = np.minimum(y0 + 1, H - 1), np.minimum(x0 + 1, W - 1)
    fy, fx = smooth(0, 1, ys - y0)[:, None, None] * 0.5 + (ys - y0)[:, None, None] * 0.5, (xs - x0)[None, :, None]
    top = img[y0][:, x0] * (1 - fx) + img[y0][:, x1] * fx
    low = img[y1][:, x0] * (1 - fx) + img[y1][:, x1] * fx
    return top * (1 - fy) + low * fy


def blur(v, n):
    for _ in range(n):
        for axis in range(3):
            v = (np.roll(v, 1, axis) + v * 2 + np.roll(v, -1, axis)) * 0.25
    return v


def grow(v):
    """Gitter verdoppeln, damit die Bilder nicht weich werden."""
    for axis in range(3):
        v = np.repeat(v, 2, axis)
        v = (np.roll(v, 1, axis) + v * 2 + np.roll(v, -1, axis)) * 0.25
    return v


def noise(shape, seed, cells=6, octaves=4):
    rnd = np.random.default_rng(seed)
    out = np.zeros(shape, np.float32)
    amp = 1.0
    for o in range(octaves):
        n = cells * 2 ** o
        g = rnd.random((n + 1,) * 3).astype(np.float32)
        ax = [np.linspace(0, n - 1e-3, s) for s in shape]
        i = [a.astype(int) for a in ax]
        f = [smooth(0, 1, a - j).astype(np.float32) for a, j in zip(ax, i)]
        fz, fy, fx = f[0][:, None, None], f[1][None, :, None], f[2][None, None, :]
        c = lambda z, y, x: g[np.ix_(i[0] + z, i[1] + y, i[2] + x)]
        a = c(0, 0, 0) * (1 - fx) + c(0, 0, 1) * fx
        b = c(0, 1, 0) * (1 - fx) + c(0, 1, 1) * fx
        d = c(1, 0, 0) * (1 - fx) + c(1, 0, 1) * fx
        e = c(1, 1, 0) * (1 - fx) + c(1, 1, 1) * fx
        out += amp * ((a * (1 - fy) + b * fy) * (1 - fz) + (d * (1 - fy) + e * fy) * fz)
        amp *= 0.5
    return out / (2 - 2 * amp)


def smoke_light(thick, step, dense):
    """Helligkeit im Rauch: Sonne von links oben vorn, Schatten durch den Rauch davor."""
    shade = np.zeros_like(thick)
    above = np.zeros(thick.shape[1:], np.float32)
    for z in range(thick.shape[0] - 1, -1, -1):
        above = np.roll(above, (1, 1), (0, 1))
        above[0], above[:, 0] = 0, 0
        shade[z] = above
        above = above * 0.97 + thick[z]
    lit = np.exp(-shade * step * dense)
    gz, gy, gx = np.gradient(blur(thick, 1))
    length = np.sqrt(gx * gx + gy * gy + gz * gz) + 0.004
    facing = np.clip((gx * 0.50 + gy * 0.45 - gz * 0.74) / length, -1, 1) * 0.5 + 0.5
    return 0.22 + 0.78 * (0.3 + 0.7 * lit) * facing ** 1.3


def see(light, solid):
    """Von vorn nach hinten aufsummieren. light: Licht je Zelle (vier Achsen), solid: Deckung je Zelle."""
    clear = np.cumprod(1 - solid, 1)
    clear = np.concatenate([np.ones_like(clear[:, :1]), clear[:, :-1]], 1)
    return (light * clear[..., None]).sum(1), 1 - np.prod(1 - solid, 1)


def flames(path, thrown):
    data = np.load(path)
    flame, soot = np.clip(data["flame"].astype(np.float32), 0, 1), np.clip(data["density"].astype(np.float32), 0, 2)
    nz, ny, nx = flame.shape
    burn = smooth(0.04, 0.55, flame)
    if not thrown:
        burn *= smooth(0.025, 0.17, np.linspace(0, 1, nz))[:, None, None]
    step = (3.4 if thrown else 1.9) / nx * 9.0
    dark = np.array([0.020, 0.017, 0.015], np.float32)
    solid = 1 - np.exp(-(burn * 0.34 + soot * (0.5 if thrown else 0.22)) * step)
    light, alpha = see(ramp(flame, FIRE) * (burn * step)[..., None] + dark * solid[..., None], solid)
    keep = 1 - smooth(0.90, 1.0, np.linspace(0, 1, nz))[:, None]
    light = 1.0 - np.exp(-light * keep[..., None] * (0.8 if thrown else 1.7))
    return np.concatenate([light, (alpha * keep)[..., None]], -1)[::-1]


def page(job):
    """Eine Seite der Explosion, für mehrere Prozesse."""
    path, age = job
    if path is None:
        return np.zeros((320, 320, 4), np.float32)
    s = blast(path, age)
    H, W = s.shape[:2]
    side = max(H, W)
    pad = np.zeros((side, side, 4), np.float32)
    pad[side - H:, (side - W) // 2:(side - W) // 2 + W] = s
    return resize(pad, 320, 320)


def fountain(i):
    """Einschlag im Sand: Strahlen aus Erde, die hochschießen, zurückfallen und Staub hinterlassen."""
    rnd = np.random.default_rng(17)
    side, t = 480, (i / 35.0) ** 1.25 * 1.9 + 0.03
    img = np.zeros((side, side, 4), np.float32)
    sprites = read("rauch", 3)
    fire = read("glut", 3)
    todo = []
    for jet in range(34):
        lean = rnd.normal() * 0.46
        fast = rnd.uniform(1.3, 4.1) * (1.0 - 0.5 * min(abs(lean), 1.0))
        depth, dark = rnd.uniform(-1, 1), rnd.uniform(0.62, 1.12)
        for k in range(34):
            v = fast * (0.22 + 0.78 * (k + rnd.uniform(0, 1)) / 34)
            drag = 0.75
            way = (1 - np.exp(-drag * t)) / drag
            x = np.sin(lean) * v * way + rnd.normal() * 0.010 * (1 + 2.0 * t)
            y = np.cos(lean) * v * way - 0.95 * t * t + rnd.normal() * 0.018
            size = (0.045 + 0.085 * t ** 0.7) * rnd.uniform(0.7, 1.5) * (1.3 - 0.95 * k / 34)
            gone = 1.0 if y > -0.02 else max(0.0, 1.0 + (y + 0.02) * 9.0)
            a = gone * min(1.0, 1.15 - 0.45 * t) * (1 - smooth(1.25, 1.93, t))
            todo.append((depth, x, max(y, 0.0), size, a, dark, int(rnd.integers(0, 9)), 0))
    for k in range(26):  # Feuer im Kern
        x, y = rnd.normal() * 0.10 * (1 + 2 * t), abs(rnd.normal()) * 0.34 * min(1, t * 5)
        todo.append((rnd.uniform(-0.6, 0.4), x, y, 0.20 + 0.2 * t, 1.0 - smooth(0.10, 0.42, t), 1.0, int(rnd.integers(0, 9)), 1))
    for k in range(40):  # Staub am Boden
        far = rnd.uniform(-1, 1)
        todo.append((rnd.uniform(-1, 1), far * 0.75 * (1 - np.exp(-3.2 * t)), 0.03 + abs(rnd.normal()) * 0.05 * (1 + t), 0.10 + 0.16 * t ** 0.6, 0.6 * (1 - smooth(0.7, 1.9, t)), 1.1, int(rnd.integers(0, 9)), 0))
    sand = np.array([0.47, 0.325, 0.20], np.float32)
    for depth, x, y, size, a, dark, n, hot in sorted(todo):
        w = max(4, int(size * side * 0.62))
        if a <= 0.01:
            continue
        h = w if hot else int(w * 1.5)
        s = resize((fire if hot else sprites)[n], w, h) * a
        if not hot:
            # Weniger Einzelschatten, sonst sieht jede Wolke wie eine Perle aus
            s[..., :3] = s[..., :3] * 0.45 + s[..., 3:] * 0.42
            s = s * np.append(sand * dark, 1.0).astype(np.float32)
        px, py = int(side * (0.5 + x * 0.42) - w / 2), int(side * (0.955 - y * 0.50) - h / 2)
        x0, y0, x1, y1 = max(px, 0), max(py, 0), min(px + w, side), min(py + h, side)
        if x1 <= x0 or y1 <= y0:
            continue
        part = s[y0 - py:y1 - py, x0 - px:x1 - px]
        img[y0:y1, x0:x1] = part + img[y0:y1, x0:x1] * (1 - part[..., 3:])
    e = np.abs(np.linspace(-1, 1, side))
    img *= (1 - smooth(0.9, 0.995, e))[None, :, None] * smooth(0.0, 0.08, np.linspace(0, 1, side))[:, None, None] * (1 - smooth(0.965, 1.0, np.linspace(0, 1, side)))[:, None, None]
    return resize(img, 320, 320)


def read(name, across):
    """Fertige Bildfolge zurückholen, wieder linear."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(OUT, name + ".png"), "-f", "rawvideo", "-pix_fmt", "rgba", "-"], capture_output=True, check=True).stdout
    n = int(round((len(raw) // 4) ** 0.5))
    a = np.frombuffer(raw, np.uint8).reshape(n, n, 4).astype(np.float32) / 255
    whole = np.maximum(a.max(-1), 0.004)[..., None]
    a[..., :3] = np.power(a[..., :3] / whole, 2.2) * whole
    c = n // across
    return [a[y * c:(y + 1) * c, x * c:(x + 1) * c] for y in range(across) for x in range(across)]


_NOISE = {}


def blast(path, age):
    data = np.load(path)
    flame, thick = grow(np.clip(data["flame"].astype(np.float32), 0, 1.5)), grow(np.clip(data["density"].astype(np.float32), 0, 4))
    nz, ny, nx = flame.shape
    step = 4.4 / nx
    if flame.shape not in _NOISE:
        _NOISE[flame.shape] = noise(flame.shape, 5, 11, 3)
    n = _NOISE[flame.shape]
    thick = np.clip(thick * (0.45 + 1.1 * n) - 0.02, 0, 4)
    flame = np.clip(flame * (0.72 + 0.56 * n), 0, 1)
    burn = smooth(0.05, 0.6, flame)
    base = np.array([0.105, 0.094, 0.086], np.float32)
    tone = smoke_light(thick, step, 5.0)
    # Das Feuer beleuchtet den Rauch von innen.
    inner = blur(burn, 7)
    solid = 1 - np.exp(-(thick * 17.0 + burn * 7.0) * step)
    light = base * (tone * solid)[..., None]
    light += np.array([1.0, 0.24, 0.035], np.float32) * (inner * solid * 0.85)[..., None]
    light += ramp(flame, FIRE) * (burn * step * 30.0)[..., None]
    light, alpha = see(light, solid)
    img = np.concatenate([light, alpha[..., None]], -1)[::-1]
    img[..., :3] = 1.0 - np.exp(-img[..., :3] * 1.15)
    H, W = img.shape[:2]
    y, x = np.linspace(0, 1, H)[:, None], np.abs(np.linspace(-1, 1, W))[None]
    img *= (smooth(0.0, 0.09, y) * (1 - smooth(0.90, 0.995, x)) * (1 - smooth(0.955, 0.985, y)) * (1 - smooth(0.80, 1.0, age)))[..., None]
    return img


def pack(sheet):
    whole = np.maximum(sheet[..., 3], sheet[..., :3].max(-1))[..., None]
    sheet[..., :3] = np.power(np.clip(sheet[..., :3] / np.maximum(whole, 1e-5), 0, 1), 1 / 2.2) * whole
    return sheet


def write(name, shots, across):
    h, w = shots[0].shape[:2]
    rows = -(-len(shots) // across)
    sheet = np.zeros((rows * h, across * w, 4), np.float32)
    for i, s in enumerate(shots):
        y, x = divmod(i, across)
        sheet[y * h:(y + 1) * h, x * w:(x + 1) * w] = s
    raw = (np.clip(pack(sheet), 0, 1) * 255 + 0.5).astype(np.uint8)
    os.makedirs(OUT, exist_ok=True)
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", "%dx%d" % (sheet.shape[1], sheet.shape[0]), "-i", "-", os.path.join(OUT, name + ".png")], input=raw.tobytes(), check=True)
    print(name, sheet.shape, flush=True)


def loop(shots, count, overlap=10):
    out = []
    for i in range(count):
        w = (i + 0.5) / overlap if i < overlap else 1.0
        out.append(shots[i] * w + shots[i + count] * (1 - w) if i < overlap else shots[i])
    return out


def many(job, args):
    with Pool(int(os.environ.get("KERNE", "4"))) as pool:
        return pool.starmap(job, args, 2)


def main(kind, folder):
    files = sorted(n for n in os.listdir(folder) if n.startswith(kind + "_") and n.endswith(".npz"))
    path = lambda i: os.path.join(folder, files[i])
    if kind == "feuer":
        shots = []
        for s in many(flames, [(path(i), False) for i in range(len(files))]):
            H, W = s.shape[:2]
            s = s * (1 - smooth(0.86, 0.99, np.abs(np.linspace(-1, 1, W))))[None, :, None]
            side = int(W * 1.22)
            s = s[max(H - side, 0):]
            pad = np.zeros((side, side, 4), np.float32)
            pad[side - s.shape[0]:, (side - W) // 2:(side - W) // 2 + W] = s
            shots.append(resize(pad, 192, 192))
        write(kind, loop(shots, 64), 8)
    elif kind == "strahl":
        shots = []
        for s in many(flames, [(path(i), True) for i in range(len(files))]):
            H, W = s.shape[:2]
            s = s * (1 - smooth(0.90, 1.0, np.linspace(0, 1, W)))[None, :, None] * (1 - smooth(0.80, 1.0, np.abs(np.linspace(-1, 1, H))))[:, None, None]
            # An der Düse ist der Strahl schmal, darüber staut die Simulation am Rand
            off = np.abs(np.linspace(1, 0, H) - 0.8 / 1.8)[:, None]
            reach = 0.085 + 0.62 * smooth(0.02, 0.75, np.linspace(0, 1, W))[None]
            s = s * (1 - smooth(reach * 0.8, reach * 1.15, off))[..., None]
            shots.append(resize(s, 384, 192))
        write(kind, loop(shots, 32), 4)
    elif kind in ("knall0", "knall1"):
        jobs = []
        for i in range(36):
            t = int(round((i / 35.0) ** 1.35 * 56))
            jobs.append((path(t) if t < len(files) else None, i / 35.0))
        if "--seiten" in sys.argv:  # nur ein paar Seiten, zum Einstellen
            jobs = [jobs[i] for i in (3, 7, 12, 18, 25, 31)]
        with Pool(int(os.environ.get("KERNE", "4"))) as pool:
            shots = pool.map(page, jobs, 1)
        write(kind, shots, 6)
    elif kind == "krater":  # braucht rauch und glut
        write(kind, many(fountain, [(i,) for i in range(36)]), 6)
    elif kind in ("rauch", "glut"):
        shots = []
        n = 96
        a = np.linspace(-1, 1, n, dtype=np.float32)
        z, y, x = np.meshgrid(a, a, a, indexing="ij")
        for k in range(9):
            f = noise((n, n, n), 40 + k, 7, 4) - 0.5
            rnd = np.random.default_rng(60 + k)
            thick = np.zeros_like(x)
            for j in range(16):
                d = rnd.normal(size=3)
                d *= rnd.uniform(0.0, 0.46) / np.linalg.norm(d)
                big = rnd.uniform(0.24, 0.44)
                r = np.sqrt((x - d[0]) ** 2 + (y - d[1]) ** 2 + (z - d[2]) ** 2) + f * 0.42
                thick = np.maximum(thick, smooth(big * 1.15, big * 0.45, r))
            thick = thick * (0.75 + f)
            if kind == "glut":
                # Feuerballen: innen gelb, in den Falten dunkelrot, außen Ruß
                heat = np.clip(blur(thick, 1) * (0.9 + f * 2.6), 0, 1)
                burn = smooth(0.05, 0.6, heat)
                solid = 1 - np.exp(-(burn * 5.0 + thick * 3.0) * 2.0 / n)
                light = ramp(heat, FIRE) * (burn * 26.0 / n)[..., None] + 0.03 * solid[..., None]
                light, alpha = see(light, solid)
                s = np.concatenate([1 - np.exp(-light * 1.1), alpha[..., None]], -1)[::-1]
                shots.append(resize(s * (1 - smooth(0.88, 1.0, np.sqrt(a[None] ** 2 + a[:, None] ** 2)))[..., None], 192, 192))
                continue
            tone = smoke_light(thick, 2.0 / n, 2.6)
            solid = 1 - np.exp(-thick * 5.0 * 2.0 / n)
            light, alpha = see(np.repeat((tone * solid)[..., None], 3, -1), solid)
            s = np.concatenate([light * 1.15, alpha[..., None]], -1)[::-1]
            shots.append(resize(s * (1 - smooth(0.88, 1.0, np.sqrt(a[None] ** 2 + a[:, None] ** 2)))[..., None], 192, 192))
        write(kind, shots, 3)
    elif kind == "blitz":
        # Mündungsfeuer: oben vier von der Seite (Mündung links), unten vier Sterne von vorn
        shots = []
        rnd = np.random.default_rng(9)
        n = 192
        for k in range(8):
            star = k >= 4
            v = np.zeros((n, n), np.float32)
            gy, gx = np.meshgrid(np.linspace(-1, 1, n), np.linspace(-1, 1, n) if star else np.linspace(-0.06, 1, n), indexing="ij")
            f = noise((3, n, n), 80 + k, 7, 4)[1] - 0.5
            if star:
                ang, r = np.arctan2(gy, gx), np.hypot(gx, gy)
                v += 1.6 * np.exp(-(r / 0.24) ** 2)
                for _ in range(9):
                    d = np.angle(np.exp(1j * (ang - rnd.uniform(0, 6.28))))
                    long = rnd.uniform(0.45, 0.95)
                    v += np.exp(-(d / (0.17 * (1.02 - np.clip(r / long, 0, 1)))) ** 2) * np.clip(1 - r / long, 0, 1) * 1.5
            else:
                for j in range(6):
                    lean = 0 if j == 0 else rnd.uniform(-0.55, 0.55)
                    long = rnd.uniform(0.8, 0.96) if j == 0 else rnd.uniform(0.3, 0.62)
                    t = np.clip(gx / long, 0, 1)
                    wide = (0.30 if j == 0 else 0.12) * np.sqrt(t + 0.02) * (1 - t) ** 0.8 * 1.7 + 0.004
                    v += np.exp(-((gy - lean * gx) / wide) ** 2) * (1 - t) ** 0.55 * (1.7 if j == 0 else 0.9) * (gx < long) * smooth(-0.05, 0.03, gx)
            v = np.clip(v * (1 + f * 1.7) + f * 0.25 * (v > 0.02), 0, 3)
            edge = 1 - smooth(0.86, 1.0, np.maximum(np.abs(gy), np.abs(gx)))
            v *= edge
            light = 1 - np.exp(-ramp(np.clip(v * 0.62, 0, 1), FIRE + [(1.2, (1, .8, .3))]) * (v * 2.6)[..., None])
            s = np.concatenate([light, (np.clip(v, 0, 1) * 0.25)[..., None]], -1)
            shots.append(s)
        write(kind, shots, 4)


def look(target, names):
    """Vorschau: die Bildfolgen auf Wüstensand, so verrechnet wie im Spiel."""
    row = []
    for name in names:
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(OUT, name + ".png"), "-vf", "scale=960:-1:flags=area", "-f", "rawvideo", "-pix_fmt", "rgba", "-"], capture_output=True, check=True).stdout
        a = np.frombuffer(raw, np.uint8).reshape(-1, 960, 4).astype(np.float32) / 255
        whole = np.maximum(a.max(-1), 0.004)[..., None]
        light = np.power(a[..., :3] / whole, 2.2) * whole
        pad = np.zeros((960, 960, 3), np.float32) + np.array([0.20, 0.145, 0.09])
        h = min(960, a.shape[0])
        pad[:h] = light[:h] + pad[:h] * (1 - a[:h, :, 3:])
        row.append(np.power(np.clip(pad, 0, 1), 1 / 2.2))
    img = (np.concatenate(row, 1) * 255).astype(np.uint8)
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "%dx%d" % (img.shape[1], img.shape[0]), "-i", "-", target], input=img.tobytes(), check=True)


if __name__ == "__main__":
    if sys.argv[1] == "--zeig":
        look(sys.argv[2], sys.argv[3:])
        sys.exit()
    for kind in [a for a in sys.argv[2:] if a[0] != "-"]:
        main(kind, sys.argv[1])
