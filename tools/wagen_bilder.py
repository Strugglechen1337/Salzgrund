"""Bereitet die Bilder der fremden Wagen (CC BY 4.0, siehe QUELLEN.md) für shaders/surface.gdshader auf.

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


def amboss(d):
    """Aufbau links, rechts oben Kabine, darunter Räder und Gitter."""
    big = np.zeros((1024, 2048, 3), np.float32)
    nor = np.full((1024, 2048, 3), 0.5, np.float32)
    rough = np.full((1024, 2048), 0.7, np.float32)
    body = read(d + "/0.png", 1024)
    # Truppenzeichen der Vorlage mit dem Lack daneben überdecken
    body[350:470, 520:620] = body[350:470, 100:200]
    big[:, :1024], nor[:, :1024] = body, read(d + "/1.png", 1024)
    for i, x, y, w, h in ((7, 1024, 0, 1024, 512), (2, 1024, 512, 512, 512), (5, 1536, 512, 512, 512)):
        for src, dst in ((i, big), (i + 1, nor)):
            a = read(f"{d}/{src}.png", 1024)
            dst[y:y + h, x:x + w] = a.reshape(h, 1024 // h, w, 1024 // w, 3).mean((1, 3))
    nor[350:470, 520:620] = 0.5
    r, g, b = body[..., 0], body[..., 1], body[..., 2]
    top = body.max(-1)
    odd = np.maximum(step(0.35, 0.5, (top - body.min(-1)) / (top + 0.01)) * step(0.3, 0.4, r), step(0.5, 0.6, top))
    mask = np.zeros((1024, 2048), np.float32)
    mask[:, :1024] = 1 - odd
    lin = linear(big)
    lin[:512, 1024:] *= 0.8
    # Gummi dunkler als der braune Staub der Vorlage
    lin[512:, 1024:1536] *= 0.55
    save("amboss", paint(lin, mask, 0.55, 0.45, 1.5), mask, nor, np.zeros_like(rough), rough)


if __name__ == "__main__":
    for n in sys.argv[2:] or ["glutofen", "amboss"]:
        globals()[n](os.path.join(sys.argv[1], n))
