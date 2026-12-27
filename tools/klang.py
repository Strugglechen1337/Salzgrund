"""Mischt Geräusche und Musik aus freien Aufnahmen (alle CC0, siehe QUELLEN.md) mit den gerechneten Klängen aus tools/audio.py.

python tools/klang.py QUELLORDNER [Name ...]     ohne Namen: alles; "musik" nur die Stücke
Mehrere Fassungen eines Geräuschs heißen NAME_2, NAME_3 ... und werden im Spiel ausgelost.
"""
import os
import subprocess
import sys

import numpy as np

import audio
from audio import SR, band, drive, fade, room

SRC = sys.argv[1]
OUT = audio.OUT
_real = audio.save
_made = {}


def made(name):
    """Der gerechnete Klang gleichen Namens."""
    if not _made:
        audio.save = lambda n, x, peak_=0.89, q=4: _made.__setitem__(n, np.asarray(x, float) / (np.max(np.abs(x)) + 1e-9))
        audio.effects()
        audio.save = _real
    x = _made[name]
    return x if x.ndim == 1 else x.mean(0)


def take(path, pitch=1.0, start=0.0, sec=None):
    """Aufnahme holen, Stille vorn abschneiden, auf Spitze 1."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(SRC, path), "-ac", "1", "-ar", str(int(SR / pitch)), "-f", "f32le", "-"], stdout=subprocess.PIPE, check=True).stdout
    x = np.frombuffer(raw, np.float32).astype(float)[int(start * SR):]
    on = int(np.argmax(np.abs(x) > np.max(np.abs(x)) * 0.06))
    x = x[max(0, on - 60):]
    if sec:
        x = x[:int(sec * SR)]
        x = fade(x, min(0.25, sec * 0.4))
    return x / (np.max(np.abs(x)) + 1e-9)


def mix(*layers):
    """Je [Klang, Lautstärke, Beginn in Sekunden]."""
    n = max(len(x) + int(at * SR) for x, _, at in layers)
    y = np.zeros(n)
    for x, g, at in layers:
        i = int(at * SR)
        y[i:i + len(x)] += x * g
    return y


def put(name, versions, peak=0.89, q=4):
    for i, x in enumerate(versions):
        audio.save(name if i == 0 else f"{name}_{i + 1}", fade(x), peak, q)


def boom_klein():
    thump = band(take("synth.flac", 1.15), 30, 220)
    put("boom_klein", [drive(mix((take(f"knall/{a}.ogg", p), 1.0, 0), (thump, 0.45, 0), (take(f"bruch/{b}.ogg", 0.9), 0.3, 0.16), (made("boom_klein"), 0.3, 0)), 1.7)[:int(SR * 1.9)]
        for a, p, b in (("cannon_01", 0.85, "bfh1_rock_falling_03"), ("cannon_04", 0.9, "bfh1_metal_falling_02"), ("cannon_02", 1.0, "bfh1_rock_breaking_01"))])


def boom_gross():
    deep = band(take("fern.wav", 1.0, sec=2.6), 25, 200)
    put("boom_gross", [drive(mix((take("chunky.mp3", p, sec=3.2), 1.0, 0), (take(f"knall/{a}.ogg", 0.7), 0.75, 0), (deep, 0.8, 0.01), (take(f"bruch/{b}.ogg", 0.8), 0.25, 0.45), (take(f"bruch/{c}.ogg", 0.85), 0.2, 0.8)), 1.9)
        for p, a, b, c in ((1.0, "bang_06", "bfh1_metal_falling_01", "bfh1_rock_falling_05"), (0.86, "cannon_02", "bfh1_glass_breaking_04", "bfh1_metal_falling_02"), (1.12, "bang_01", "bfh1_rock_falling_02", "bfh1_metal_falling_01"))], q=5)


def crash():
    put("crash", [drive(mix((take("metall/metal_slam_01.ogg", p), 1.0, 0), (take(f"bruch/{a}.ogg", 0.8), 0.8, 0.0), (take(f"metall/{b}.ogg", 0.75), 0.7, 0.02), (take(f"bruch/{c}.ogg"), 0.3, 0.09), (made("crash"), 0.3, 0)), 1.6)
        for p, a, b, c in ((0.8, "bfh1_metal_hit_05", "metal_sheet_03", "bfh1_glass_breaking_01"), (0.95, "bfh1_metal_hit_04", "metal_sheet_06", "bfh1_metal_falling_02"), (0.7, "bfh1_metal_hit_02", "metal_sheet_01", "bfh1_glass_breaking_03"), (1.05, "bfh1_metal_hit_03", "metal_sheet_03", "bfh1_metal_falling_01"))])


def blech():
    put("blech", [mix((take(f"metall/{a}.ogg", p), 1.0, 0), (take(f"bruch/{b}.ogg"), 0.45, 0.01)) for a, p, b in (("metal_sheet_01", 0.9, "bfh1_metal_hit_02"), ("metal_sheet_02", 0.8, "bfh1_metal_hit_04"), ("metal_hit_03", 0.9, "bfh1_metal_hit_06"))])


def kling():
    put("kling", [mix((take(f"{a}.ogg", p), 1.0, 0), (made("kling"), g, 0)) for a, p, g in (("bruch/bfh1_metal_hit_01", 1.0, 0.45), ("metall/metal_hit_05", 1.1, 0.3), ("bruch/bfh1_metal_falling_04", 1.0, 0.25), ("metall/metal_hit_01", 1.2, 0.35))])


def holz():
    put("holz", [mix((take(f"bruch/{a}.ogg", 0.85), 1.0, 0), (take(f"metall/{b}.ogg", 0.9), 0.8, 0.02), (take(f"metall/{c}.ogg"), 0.4, 0.12)) for a, b, c in (("bfh1_wood_breaking_03", "wood_breaking_01", "wood_falling_02"), ("bfh1_wood_breaking_04", "wood_breaking_02", "wood_falling_04"))])


def glas():
    put("glas", [mix((take(f"bruch/{a}.ogg"), 1.0, 0), (take(f"bruch/{b}.ogg"), 0.4, 0.15)) for a, b in (("bfh1_glass_breaking_01", "bfh1_glass_falling_01"), ("bfh1_glass_breaking_03", "bfh1_glass_falling_03"), ("bfh1_glass_breaking_04", "bfh1_glass_falling_02"))], 0.8)


def fels():
    put("fels", [mix((take(f"bruch/{a}.ogg", 0.8), 1.0, 0), (take(f"bruch/{b}.ogg", 0.8), 0.6, 0.1)) for a, b in (("bfh1_rock_breaking_01", "bfh1_rock_falling_01"), ("bfh1_rock_breaking_02", "bfh1_rock_falling_06"))])


def waffen():
    # Echte Schüsse, einzeln aus den Aufnahmen geschnitten; etwas vom gerechneten Klang gibt dem Bord-MG sein Metall
    put("mg", [drive(mix((take("w_gewehr.wav", 0.95 + 0.03 * i, t, 0.42), 1.0, 0), (made("mg"), 0.35, 0)), 1.7) for i, t in enumerate((0.58, 3.22, 5.99, 9.12))])
    put("dreh", [drive(mix((take("w_schnell.wav", 1.12 + 0.03 * i, t, 0.26), 1.0, 0), (made("dreh"), 0.4, 0)), 1.7) for i, t in enumerate((0.93, 4.35, 8.21))])
    put("schrot", [drive(mix((take(f, 0.86, t, 1.3), 1.0, 0), (made("schrot"), 0.45, 0)), 1.9) for f, t in (("w_schrot1.wav", 0.75), ("w_schrot1.wav", 4.54), ("w_schrot2.wav", 0.66))])
    put("moerser", [drive(mix((take("knall/cannon_02.ogg", 0.8), 0.8, 0), (made("moerser"), 0.8, 0)), 1.6)])
    put("rakete", [mix((made("rakete"), 1.0, 0), (band(take("rakete.wav", 1.6, sec=0.9), 40, 900), 0.6, 0))])
    put("donner", [drive(mix((take("chunky.mp3", 0.75, sec=4.2), 1.0, 0), (band(take("fern.wav", 0.8, sec=4.0), 25, 180), 1.0, 0), (made("donner"), 0.5, 0)), 1.8)], q=5)
    put("kette", [mix((take("metall/metal_spring_02.ogg", 0.7), 0.7, 0), (take("winde/winch - Marker #7.wav", sec=0.9), 1.0, 0.03))])
    put("harpune", [mix((made("harpune"), 0.8, 0), (take("metall/metal_spring_01.ogg", 0.9), 0.7, 0))])
    put("waffe", [mix((take("metall/lock_open_01.ogg", 1.15), 0.8, 0), (take("metall/metal_close_01.ogg", 1.2), 0.7, 0.24))], 0.8)
    put("wechsel", [take("metall/tools_02.ogg", 1.25, sec=0.4)], 0.6)


def wind():
    # Eine Minute echter Wind, Anfang und Ende überblendet
    x = band(take("wind1.wav"), 60, 9000)[:SR * 44]
    n = SR * 4
    y = x[:-n].copy()
    k = np.linspace(0, 1, n)
    y[:n] = x[:n] * np.sqrt(k) + x[-n:] * np.sqrt(1 - k)
    y = np.tanh(y / (np.percentile(np.abs(y), 99) + 1e-9) * 0.7)
    r = np.roll(y, SR * 13)
    audio.save("wind", np.array([y, r * 0.7 + y * 0.3]), 0.6, 2)
    old = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(OUT, "sturm.ogg"), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], stdout=subprocess.PIPE, check=True).stdout
    print("Sturm bleibt", len(old) // 4 / SR, "s")


SONGS = {
    "musik_menue": ("m_siedlung.mp3", 0, 188, -17), "musik_kampf1": ("m_flee.flac", 0, 0, -15), "musik_kampf2": ("m_untitled.ogg", 0, 0, -15), "musik_kampf3": ("m_once.wav", 0, 0, -15),
    "musik_kampf4": ("m_boss8.wav", 0, 0, -15), "musik_kampf5": ("m_future.wav", 0, 0, -15), "musik_kampf6": ("m_kohle.ogg", 0, 0, -15),
}


def musik():
    for name, (f, a, sec, level) in SONGS.items():
        cut = ["-t", str(sec)] if sec else []
        af = f"loudnorm=I={level}:TP=-1.5:LRA=11" + (f",afade=t=out:st={sec - 6}:d=6" if sec else "")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", os.path.join(SRC, f), "-map", "0:a", "-map_metadata", "-1", *cut, "-af", af, "-ar", str(SR), "-c:a", "libvorbis", "-q:a", "4", f"{OUT}/{name}.ogg"], check=True)
        print("MUSIK", name, os.path.getsize(f"{OUT}/{name}.ogg"), flush=True)


ALL = [boom_klein, boom_gross, crash, blech, kling, holz, glas, fels, waffen, wind, musik]
if __name__ == "__main__":
    for f in ALL:
        if len(sys.argv) < 3 or f.__name__ in sys.argv[2:]:
            f()
