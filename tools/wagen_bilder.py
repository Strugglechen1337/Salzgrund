"""Bereitet die Bilder der fremden Wagen (CC BY 4.0 und CC0, siehe QUELLEN.md) für shaders/surface.gdshader auf.

python tools/wagen_bilder.py ORDNER [Name ...]      ORDNER enthält NAME/0.png, NAME/1.png ... wie in der GLB

  assets/fotos/wagen_NAME_f.webp  Farbe, Deckkraft = Lack (dort Mittel 0.42 linear, der Farbton kommt vom Spieler)
  assets/fotos/wagen_NAME_n.png   Relief x, Relief y, Metall, Rauheit
"""
import os
import sys

import numpy as np

from flaechen import png
from fotos import linear, gamma, read, webp

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "fotos")


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def paint(rgb, mask, power=1.0, lo=0.25, hi=2.2):
    """Lackflächen auf einheitliche Helligkeit bringen, ihre Flecken und Kratzer bleiben."""
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    mean = (lum * mask).sum() / max(mask.sum(), 1)
    tone = np.clip((lum / mean) ** power, lo, hi)
    tone /= (tone * mask).sum() / max(mask.sum(), 1)
    return rgb * (1 - mask[..., None]) + (tone * 0.42 * mask)[..., None]


def save(name, rgb, mask, nor, metal, rough):
    # Deckkraft nie ganz 0, sonst wirft der Packer die Farbe darunter weg
    webp(f"{OUT}/wagen_{name}_f.webp", np.dstack([gamma(rgb), 0.1 + 0.9 * mask]))
    png(f"{OUT}/wagen_{name}_n.png", (np.clip(np.dstack([nor[..., 0], nor[..., 1], metal, rough]), 0, 1) * 255 + 0.5).astype(np.uint8))
    print("BILD", name, rgb.shape, f"Lack {mask.mean():.2f}")


def glutofen(d):
    c = read(d + "/0.png", 1024)
    m, n = read(d + "/1.png", 1024), read(d + "/2.png", 1024)
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    # Lack ist oliv und gelbgrün, Rost deutlich röter, Chrom und Gummi ohne Farbe
    mask = step(0.70, 0.86, g / (r + 0.01)) * step(0.16, 0.34, (np.maximum(r, g) - b) / (np.maximum(r, g) + 0.01)) * step(0.10, 0.22, g)
    save("glutofen", paint(linear(c), mask, 0.8), mask, n, m[..., 2], m[..., 1])


def yellow(name, d):
    """Baumaschinen: gelber Lack, der Rest bleibt; Scheiben und Lampen werden von Weiß zu dunklem Glas."""
    c = read(d + "/0.png", 1024)
    m, n = read(d + "/1.png", 1024), read(d + "/2.png", 1024)
    top, low = c.max(2), c.min(2)
    sat = (top - low) / (top + 0.01)
    mask = step(0.36, 0.50, sat) * step(0.34, 0.50, top)
    pale = step(0.42, 0.62, top) * (1 - step(0.12, 0.22, sat))
    rgb = linear(c) * (1 - 0.86 * pale)[..., None]
    rough = m[..., 1] * (1 - pale) + 0.12 * pale
    save(name, paint(rgb, mask, 1.25), mask, n, m[..., 2] * (1 - pale), rough)


def mammut(d):
    yellow("mammut", d)


def maulwurf(d):
    yellow("maulwurf", d)


def geier(d):
    """Zwei Bilder nebeneinander: Lack (zwei Drittel der Breite) und Chrom."""
    c, m = read(d + "/0.png", 1024), read(d + "/1.png", 1024)
    e, q = read(d + "/2.png", 1024), read(d + "/3.png", 1024)
    empty = c.max(2) < 0.03
    mask = step(1.02, 1.30, c[..., 1] / (c[..., 0] + 0.01))
    rgb = linear(c)
    # Rand der Kacheln mit Lack füllen, sonst blutet aus der Ferne Schwarz herein
    rgb[empty] = (rgb * mask[..., None]).sum((0, 1)) / mask.sum()
    mask[empty] = 1.0
    grey = linear(e)
    void = e.max(2) < 0.03
    grey[void] = grey[~void].mean(0)
    flat = np.full(c.shape, 0.5, np.float32)
    rough = m[..., 1].copy()
    rough[empty] = np.median(rough[~empty])
    half = lambda a: (a[:, 0::2] + a[:, 1::2]) / 2
    left, right = paint(rgb, mask, 0.9), half(grey)
    metal, shine = q[..., 2].copy(), q[..., 1].copy()
    metal[void], shine[void] = metal[~void].mean(), shine[~void].mean()
    save("geier", np.hstack([left, right]), np.hstack([mask, right[..., 0] * 0]), np.hstack([flat, flat[:, ::2]]), np.hstack([rough * 0, half(metal)]), np.hstack([rough, half(shine)]))


if __name__ == "__main__":
    for n in sys.argv[2:] or ["glutofen", "mammut", "geier", "maulwurf"]:
        globals()[n](os.path.join(sys.argv[1], n))
