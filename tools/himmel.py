"""Bereitet fotografierte Himmel (Poly Haven, CC0) für shaders/sky.gdshader auf: python tools/himmel.py QUELLORDNER [Name ...]

Übrig bleibt die obere Hälfte, die Sonne in der Bildmitte. Ihr Hof wird gedämpft, damit die Wolken darin Zeichnung behalten;
die Sonnenscheibe selbst malt der Shader, sie steht dann genau dort, wo das Licht herkommt.
"""
import os
import subprocess
import sys

import numpy as np

from fotos import blur, gamma, linear, webp

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "himmel")
W, H = 6144, 1536
# Name: Vorlage, Dämpfung des Hofs, Sonne suchen
LIST = {
    "dunst": ("wasteland_clouds_puresky", 0.75, True),
    "wolken": ("kloofendal_48d_partly_cloudy_puresky", 0.45, True),
    "truebe": ("overcast_soil_puresky", 0.6, True),
    "schleier": ("quarry_04_puresky", 0.75, True),
    "nacht": ("rogland_clear_night", 0.0, False),
}


def make(src, name, ref, even, sun):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(src, ref + ".jpg"), "-vf", f"crop=iw:ih/2:0:0,scale={W}:{H}:flags=area",
        "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], stdout=subprocess.PIPE, check=True).stdout
    c = linear(np.frombuffer(raw, np.uint8).reshape(H, W, 3).astype(np.float32) / 255).astype(np.float32)
    small = c.reshape(H // 16, 16, W // 16, 16, 3).mean((1, 3))
    lum = small.mean(2)
    high = 0.0
    if sun:
        # Mehrfach gespiegelt, damit der Rand oben und unten nicht hereinläuft
        b = blur(np.vstack([lum[::-1], lum, lum[::-1]]), 8)[H // 16:H // 8]
        y, x = np.unravel_index(b.argmax(), b.shape)
        high = 90.0 * (1 - y / b.shape[0])
        c = np.roll(c, W // 2 - x * 16, 1)
        lum = np.roll(lum, W // 32 - x, 1)
    if even:
        b = blur(np.vstack([lum[::-1], lum, lum[::-1]]), 14)[H // 16:H // 8]
        g = (np.median(b) / np.maximum(b, 0.01)) ** even
        ix = np.linspace(0, g.shape[1] - 1, W)
        iy = np.linspace(0, g.shape[0] - 1, H)
        g = np.array([np.interp(ix, np.arange(g.shape[1]), r) for r in g], np.float32)
        g = np.array([np.interp(iy, np.arange(g.shape[0]), g[:, k]) for k in range(0, W, 8)], np.float32).T
        g = np.repeat(g, 8, 1)
        c *= g[..., None]
    a = np.ones((H, W, 1), np.float32)
    os.makedirs(OUT, exist_ok=True)
    webp(f"{OUT}/{name}.webp", np.dstack([gamma(c), a]))
    print(name, "Sonne bei", round(float(high), 1), "Grad, Mittel", c.mean((0, 1)).round(3), os.path.getsize(f"{OUT}/{name}.webp"), flush=True)


if __name__ == "__main__":
    for k in sys.argv[2:] or LIST:
        make(sys.argv[1], k, *LIST[k])
