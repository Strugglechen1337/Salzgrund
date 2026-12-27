"""Setzt Einzelbilder einer Explosion (Unity Labs, CC0) zu einem Bogen für shaders/folge.gdshader zusammen.

python tools/effects/folgen.py BILDERORDNER ZIEL.webp [Bildnummer am Ende] [Kante je Bild]
Am Anfang liegen die Bilder dichter: dort ändert sich am meisten. Farbe wird mit der Deckung verrechnet.
"""
import glob
import os
import subprocess
import sys

import numpy as np

src, out = sys.argv[1:3]
last = int(sys.argv[3]) if len(sys.argv) > 3 else 100
cell = int(sys.argv[4]) if len(sys.argv) > 4 else 320
files = sorted(glob.glob(os.path.join(glob.escape(src), "*.tga")))
sheet = np.zeros((cell * 8, cell * 8, 4), np.float32)
for i in range(64):
    f = files[round((min(len(files), last) - 1) * (i / 63) ** 1.25)]
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", f, "-vf", f"scale={cell}:{cell}:flags=area", "-f", "rawvideo", "-pix_fmt", "rgba", "-"], stdout=subprocess.PIPE, check=True).stdout
    p = np.frombuffer(raw, np.uint8).reshape(cell, cell, 4).astype(np.float32) / 255
    p = np.dstack([p[..., :3] * p[..., 3:], p[..., 3]])
    p[:2] = p[-2:] = 0
    p[:, :2] = p[:, -2:] = 0
    y, x = i // 8 * cell, i % 8 * cell
    sheet[y:y + cell, x:x + cell] = p
h, w = sheet.shape[:2]
subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", f"{w}x{h}", "-i", "-", "-c:v", "libwebp", "-quality", "90", "-compression_level", "3", out],
    input=(sheet * 255 + 0.5).astype(np.uint8).tobytes(), check=True)
print(os.path.basename(out), w, h, os.path.getsize(out))
