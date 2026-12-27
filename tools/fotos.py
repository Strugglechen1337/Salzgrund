"""Macht aus fotografierten Oberflächen (Poly Haven, CC0) die Bilder für Boden, Fels und Bauteile.

python tools/fotos.py QUELLORDNER [Name ...]

Die Vorlagen liegen je in einem Ordner mit _diffuse, _nor_gl, _arm und _displacement. Ergebnis wie bisher zwei Bilder:
  NAME_f.webp  Farbe (Mittel 0.42 linear je Kanal, der Farbton kommt im Spiel dazu) und Höhe in der Deckkraft
  NAME_n.png   Neigung x, Neigung y (nach unten), Verschattung, Rauheit
"""
import os
import shutil
import subprocess
import sys

import numpy as np

from flaechen import png

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "flaechen")
# Name: Vorlage, Kantenlänge Farbe, Glättung großer Helligkeitsflecken, Kontrast, Farbigkeit
LIST = {
    "kies": ("rocky_trail_02", 2048, 0.7, 1.35, 1.0),
    "kruste": ("mud_cracked_dry_03", 2048, 0.6, 1.2, 1.0),
    "sand": ("coast_sand_01", 2048, 0.8, 1.3, 1.0),
    "fels": ("cliff_side", 2048, 0.35, 1.0, 0.75),
    "teer": ("asphalt_04", 1024, 0.6, 1.3, 1.0),
}

# Bauteile: Lagen eines Texturstapels, von oben nach unten. Letzter Wert 1: eigene Farbe behalten (Rost)
STACK = [
    ("green_metal_rust", 0.7, 1.3, 0.6, 0),      # 0 Lack
    ("rusty_metal_02", 0.5, 1.1, 0.9, 1),        # 1 Rost
    ("metal_plate_02", 0.6, 1.5, 0.5, 0),        # 2 blanker Stahl
    ("concrete_wall_003", 0.4, 1.5, 0.8, 0),     # 3 Beton
    ("peeling_painted_wall", 0.2, 1.1, 0.5, 3),  # 4 gestrichener Putz, Deckkraft = wo die Farbe noch hält
    ("red_brick", 0.5, 1.1, 0.9, 0),             # 5 Ziegel
    ("wood_planks_dirt", 0.4, 1.2, 0.8, 0),      # 6 Holz
    ("rusty_metal_04", 0.3, 1.0, 0.6, 2),        # 7 abgeplatzter Lack, Deckkraft = Rostmaske
    ("rock_boulder_dry", 0.5, 1.2, 0.8, 0),      # 8 Stein
]

# Einzelne Modelle (tools/blender/fremd.py): Vorlage, bei Steinen Farbe wie oben vereinheitlichen
PARTS = {
    "stein0": ("boulder_01", True), "stein1": ("namaqualand_boulder_03", True), "stein2": ("namaqualand_boulder_04", True),
    "reifen": ("old_tyre", False), "fass": ("Barrel_01", False), "fass2": ("barrel_03", False), "beton": ("concrete_road_barrier_02", False),
    "plane": ("covered_car", False), "kanister": ("metal_jerrycan", False), "strom": ("portable_generator", False),
    "munition": ("old_military_crate", False), "kiste": ("wooden_crate_02", False), "stamm": ("dead_tree_trunk_02", False),
}


def read(path, size, grey=False):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-vf", f"scale={size}:{size}:flags=area", "-f", "rawvideo",
        "-pix_fmt", "gray" if grey else "rgb24", "-"], stdout=subprocess.PIPE, check=True).stdout
    return np.frombuffer(raw, np.uint8).reshape((size, size) if grey else (size, size, 3)).astype(np.float32) / 255


def blur(a, sigma):
    f = np.exp(-2 * (np.pi * sigma) ** 2 * (np.fft.fftfreq(a.shape[0])[:, None] ** 2 + np.fft.rfftfreq(a.shape[1])[None] ** 2))
    return np.fft.irfft2(np.fft.rfft2(a) * f, a.shape)


def linear(s):
    return np.where(s <= 0.04045, s / 12.92, ((s + 0.055) / 1.055) ** 2.4)


def gamma(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def webp(path, a):
    h, w = a.shape[:2]
    raw = (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8).tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", f"{w}x{h}", "-i", "-", "-c:v", "libwebp",
        "-quality", "86", "-compression_level", "3", path], input=raw, check=True)


def make(src, name, spec):
    ref, size, even, contrast, hue = spec
    base = os.path.join(src, ref, ref)
    col = linear(read(base + "_diffuse.jpg", size))
    lum = col.mean(2)
    big = blur(lum, size / 10)
    col = col * ((lum.mean() / np.maximum(big, 0.01)) ** even)[..., None]
    col = np.maximum(col, 0.0) / col.mean((0, 1)) * 0.42
    grey = col.mean(2, keepdims=True)
    col = grey + (col - grey) * hue
    col = 0.42 * (np.maximum(col, 0.004) / 0.42) ** contrast
    col = np.clip(col / col.mean((0, 1)) * 0.42, 0.01, 1)
    h = read(base + "_displacement.jpg", size, True)
    lo, hi = np.percentile(h, [0.2, 99.8])
    webp(f"{OUT}/{name}_f.webp", np.dstack([gamma(col), np.clip((h - lo) / max(hi - lo, 0.01), 0, 1)]))
    n = read(base + "_nor_gl.jpg", 1024) * 2 - 1
    n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 0.01)
    arm = read(base + "_arm.jpg", 1024)
    png(f"{OUT}/{name}_n.png", np.dstack([n[..., 0] * 0.5 + 0.5, -n[..., 1] * 0.5 + 0.5, arm[..., 0], arm[..., 1]]))
    print(name, "aus", ref, "Neigung", round(float(np.abs(n[..., :2]).mean()), 3), "Rauheit", round(float(arm[..., 1].mean()), 2), flush=True)


def stack(src, size=1024):
    cols, norms = [], []
    for ref, even, contrast, hue, kind in STACK:
        base = os.path.join(src, ref, ref)
        raw = linear(read(base + "_diffuse.jpg", size))
        big = blur(raw.mean(2), size / 10)
        col = np.maximum(raw * ((raw.mean() / np.maximum(big, 0.01)) ** even)[..., None], 0.0)
        level = np.float32(0.42) if kind != 1 else col.mean((0, 1))
        col = col / col.mean((0, 1)) * 0.42
        grey = col.mean(2, keepdims=True)
        col = 0.42 * (np.maximum(grey + (col - grey) * hue, 0.004) / 0.42) ** contrast
        col = np.clip(col / col.mean((0, 1)) * level, 0.005, 1)
        if kind == 2:
            red = blur(raw[..., 0] - raw[..., 2], 1.2)
            lo, hi = np.percentile(red, [4, 96])
            a = np.clip((red - lo) / (hi - lo), 0, 1)
        elif kind == 3:
            red = blur(raw[..., 0] / np.maximum(raw.sum(2), 0.01), 0.8)
            lo, hi = np.percentile(red, [1, 60])
            a = np.clip((red - lo) / (hi - lo) * 1.6 - 0.4, 0, 1)
            col = np.clip(col / (col * a[..., None]).sum((0, 1)) * a.sum() * 0.42, 0.005, 1)
        else:
            h = read(base + "_displacement.jpg", size, True)
            lo, hi = np.percentile(h, [0.2, 99.8])
            a = np.clip((h - lo) / max(hi - lo, 0.01), 0, 1)
        cols.append(np.dstack([gamma(col), a]))
        n = read(base + "_nor_gl.jpg", size) * 2 - 1
        n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 0.01)
        arm = read(base + "_arm.jpg", size)
        norms.append(np.dstack([n[..., 0] * 0.5 + 0.5, -n[..., 1] * 0.5 + 0.5, arm[..., 0], arm[..., 1]]))
        print(ref, "Rauheit", round(float(arm[..., 1].mean()), 2), "Farbe", col.mean((0, 1)).round(3), flush=True)
    webp(f"{OUT}/stoff_f.webp", np.vstack(cols))
    png(f"{OUT}/stoff_n.png", np.vstack(norms))


# Fassadenteile (tools/blender/fassaden.py): Ordner, Bildname, Art. Vier Einträge teilen sich eine Lage.
# grau: auf mittleres Grau gebracht, die Farbe gibt das Spiel; zwei: dasselbe für zwei verschieden helle Bereiche; echt: Farbe bleibt
APART, WORK = "modular_urban_apartments_facade", "modular_factory_facade"
FASSADE = [
    [(APART, APART + "_objects", "grau")], [(APART, APART + "_trim_02", "grau")], [(APART, APART + "_trim_01", "zwei")], [(WORK, WORK + "_windows", "echt")],
    [("utility_box_01", "utility_box_01", "echt"), ("exterior_aircon_unit", "exterior_aircon_unit_rusted_01", "echt"), ("modular_fire_escape", "modular_fire_escape_01", "grau"), ("modular_fire_escape", "modular_fire_escape_02", "grau")],
    [("rollershutter_door", "rollershutter_door_graffiti", "echt")], [("rollershutter_window_01", "rollershutter_window_01_graffiti", "echt")],
    [("rollershutter_window_03", "rollershutter_window_03", "echt"), ("rollershutter_door", "rollershutter_door", "echt"), (WORK, WORK + "_doors", "echt"), ("rollershutter_window_03", "rollershutter_window_03_graffiti", "echt")],
    [(WORK, WORK + "_trim_01", "grau")],
]


def fassade(src, size=1024):
    """fassade_f.webp: Farbe, Rauheit; fassade_n.png: Neigung x, y, Verschattung, Metall."""
    cols, norms = [], []
    for sheet in FASSADE:
        s = size if len(sheet) == 1 else size // 2
        f, n4 = [], []
        for ref, pic, kind in sheet:
            d = os.path.join(src, ref, "textures")

            def find(key):
                for stem in (pic, pic.replace("_graffiti", ""), pic.replace("_rusted", "")):
                    p = os.path.join(d, f"{stem}_{key}_1k.jpg")
                    if os.path.exists(p):
                        return p
                raise SystemExit(f"{pic}: kein Bild {key}")
            col = linear(read(find("diff"), s))
            grey = col.mean(2)
            if kind == "grau":
                g = grey / max(np.median(grey), 0.001) * 0.42
                col = np.clip(0.42 * (np.maximum(g, 0.004) / 0.42) ** 0.8, 0.01, 1)[..., None].repeat(3, 2)
            elif kind == "zwei":
                red = col[..., 0] / np.maximum(col.sum(2), 0.001) > 0.42
                g = np.zeros_like(grey)
                for m in (red, ~red):
                    g[m] = grey[m] / np.median(grey[m]) * 0.42
                col = np.clip(g, 0.01, 1)[..., None].repeat(3, 2)
            arm = read(find("arm"), s)
            n = read(find("nor_gl"), s) * 2 - 1
            n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 0.01)
            f.append(np.dstack([gamma(col), arm[..., 1]]))
            n4.append(np.dstack([n[..., 0] * 0.5 + 0.5, -n[..., 1] * 0.5 + 0.5, arm[..., 0], arm[..., 2]]))
            print(pic, kind, "Farbe", col.mean((0, 1)).round(2), "Metall", round(float(arm[..., 2].mean()), 2), flush=True)
        for a, out in ((f, cols), (n4, norms)):
            out.append(a[0] if len(a) == 1 else np.vstack([np.hstack(a[:2]), np.hstack(a[2:])]))
    webp(f"{OUT}/fassade_f.webp", np.vstack(cols))
    png(f"{OUT}/fassade_n.png", np.vstack(norms))


def part(src, name, ref, even):
    out = os.path.join(OUT, "..", "fotos")
    os.makedirs(out, exist_ok=True)
    for d, _, files in os.walk(os.path.join(src, ref)):
        for f in files:
            for key, end in (("_nor_gl_", "n"), ("_arm_", "r"), ("_diff_", "f")):
                if key not in f:
                    continue
                if end != "f" or not even:
                    shutil.copy(os.path.join(d, f), f"{out}/{name}_{end}.jpg")
                    continue
                c = linear(read(os.path.join(d, f), 1024))
                c = np.clip(c / c.mean((0, 1)) * 0.42, 0.01, 1)
                raw = (gamma(c) * 255 + 0.5).astype(np.uint8).tobytes()
                subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "1024x1024", "-i", "-", "-q:v", "2", f"{out}/{name}_f.jpg"], input=raw, check=True)
    print(name, "aus", ref, flush=True)


if __name__ == "__main__":
    for k in sys.argv[2:] or [*LIST, "stoff", "fassade", *PARTS]:
        if k == "stoff":
            stack(sys.argv[1])
        elif k == "fassade":
            fassade(sys.argv[1])
        elif k in PARTS:
            part(sys.argv[1], k, *PARTS[k])
        else:
            make(sys.argv[1], k, LIST[k])
