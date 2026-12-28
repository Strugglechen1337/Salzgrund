"""Zeichnet alle Symbole der Oberfläche als SVG nach assets/icons (weiß, eingefärbt wird im Spiel)."""
import math, os
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "icons")
S = 'fill="none" stroke="#fff" stroke-linecap="round" stroke-linejoin="round" stroke-width='


def pts(l): return " ".join("%.1f,%.1f" % p for p in l)
def poly(l, extra=""): return f'<polygon points="{pts(l)}" {extra}/>'
def line(l, w=5): return f'<polyline points="{pts(l)}" {S}"{w}"/>'
def circ(x, y, r, w=0): return f'<circle cx="{x}" cy="{y}" r="{r}" ' + (f'{S}"{w}"' if w else "") + "/>"
def path(d, w=0): return f'<path d="{d}" ' + (f'{S}"{w}"' if w else 'fill-rule="evenodd"') + "/>"
def rot(s, a, x=32, y=32): return f'<g transform="rotate({a} {x} {y})">{s}</g>'
def move(s, x, y, k=1.0): return f'<g transform="translate({x} {y}) scale({k})">{s}</g>'


def star(n, r1, r2, x=32, y=32, a0=-90):
    return [(x + (r1 if i % 2 == 0 else r2) * math.cos(math.radians(a0 + 180 * i / n)), y + (r1 if i % 2 == 0 else r2) * math.sin(math.radians(a0 + 180 * i / n))) for i in range(n * 2)]


def saw(n, r1, r2):
    out = []
    for i in range(n):
        a = 2 * math.pi * i / n
        b = a + 2 * math.pi / n * 0.78
        out += [(32 + r2 * math.cos(a), 32 + r2 * math.sin(a)), (32 + r1 * math.cos(b), 32 + r1 * math.sin(b))]
    return out


ROCKET = '<path d="M32 3c7 7 9 14 9 22v18H23V25c0-8 2-15 9-22zM20 32v16l-8 7V42zM44 32v16l8 7V42zM26 47h12l-6 14z"/>'
BULLET = '<path d="M27 8c5 5 6 10 6 15H21c0-5 1-10 6-15zM21 27h12v24H21zM19 54h16v5H19z"/>'
WRENCH = path("M45 5a15 15 0 0 0-13.5 21.500L7 51a5.500 5.500 0 0 0 8 8l24.500-24.500A15 15 0 0 0 59 15l-9 8-8-2-2-8 8-8z")
SKULL = path("M32 5C17 5 8 15 8 28c0 8 4 13 9 17v9h7v-6h5v6h6v-6h5v6h7v-9c5-4 9-9 9-17C56 15 47 5 32 5zM22 24a6 6 0 1 1 0 12 6 6 0 0 1 0-12zM42 24a6 6 0 1 1 0 12 6 6 0 0 1 0-12zM32 37l4 7h-8z")
FLAME = path("M34 3c3 11 17 17 17 35 0 13-9 22-19 22S13 52 13 40c0-9 5-14 8-21 3 4 4 7 4 10 6-6 10-14 9-26zM32 54c5 0 9-4 9-10 0-7-6-9-8-15-2 6-10 9-10 16 0 5 4 9 9 9z")
BOLT = poly([(37, 2), (12, 36), (29, 36), (24, 62), (52, 25), (34, 25)])
GEAR = [(32 + (27 if (i // 2) % 2 == 0 else 21) * math.cos(math.pi * i / 16 + 0.05), 32 + (27 if (i // 2) % 2 == 0 else 21) * math.sin(math.pi * i / 16 + 0.05)) for i in range(32)]

SEG = {"a": ((16, 8), (48, 8)), "b": ((50, 11), (50, 29)), "c": ((50, 35), (50, 53)), "d": ((16, 56), (48, 56)), "e": ((14, 35), (14, 53)), "f": ((14, 11), (14, 29)), "g": ((17, 32), (47, 32))}
DIGITS = ("abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd", "afgedc", "abc", "abcdefg", "abcdfg")


ICONS = {
    **{"z%d" % i: "".join(line([*SEG[c]], 11).replace('stroke-linecap="round"', 'stroke-linecap="square"') for c in d) for i, d in enumerate(DIGITS)},
    "stern": poly(star(5, 30, 12, 32, 34)),
    "herz": path("M32 58C12 42 5 32 5 21 5 11 12 5 20 5c5 0 9 3 12 8 3-5 7-8 12-8 8 0 15 6 15 16 0 11-7 21-27 37z"),
    "mikro": path("M32 4a10 10 0 0 1 10 10v16a10 10 0 0 1-20 0V14A10 10 0 0 1 32 4z") + path("M14 28v3a18 18 0 0 0 36 0v-3M32 49v10M21 59h22", 5),
    "mikro_aus": path("M32 4a10 10 0 0 1 10 10v16a10 10 0 0 1-20 0V14A10 10 0 0 1 32 4z") + path("M14 28v3a18 18 0 0 0 36 0v-3M32 49v10M21 59h22", 5) + '<path d="M8 6l50 52" fill="none" stroke="#000" stroke-width="11"/>' + path("M8 6l50 52", 5),
    "laut": path("M5 23h12L33 9v46L17 41H5z") + path("M42 22a14 14 0 0 1 0 20M49 13a27 27 0 0 1 0 38", 5),
    "leise": path("M5 23h12L33 9v46L17 41H5z") + path("M43 24l16 16M59 24L43 40", 5),
    "pinsel": path("M58 5c3 3 1 7-2 11L36 40l-8-8L52 8c2-2 4-5 6-3zM25 35l8 8c1 12-9 17-27 16 6-4 6-8 7-13 1-6 6-11 12-11z"),
    "salve": "".join(move(rot(BULLET, 90), x, y, 0.8) for x, y in ((-2, -8), (14, 8), (-2, 24))),
    "motor": path("M16 22h6v-7h-7v-6h22v6h-7v7h12l7 8h5v-6h6v26h-6v-7h-5v9H23l-8-8h-6v7H3V25h6v9h7z"),
    "reifen": path("M32 3a29 29 0 1 1 0 58 29 29 0 0 1 0-58zM32 14a18 18 0 1 0 0 36 18 18 0 0 0 0-36z") + "".join(rot(poly([(29, 17), (35, 17), (34.5, 28), (29.5, 28)]), a) for a in range(0, 360, 72)) + circ(32, 32, 6),
    "schrott": poly(GEAR[:1] + GEAR[1:], 'opacity="0"') + path("M32 6l7 2 1 6 6 3 5-3 5 6-3 5 3 6 6 1v8l-6 1-3 6 3 5-5 5-6-3-5 3-1 6h-9l-1-6-6-3-5 3-5-5 3-6-3-5-6-1v-8l6-2 3-5-3-6 5-5 6 3 6-3 1-6zM32 22a10 10 0 1 0 0 20 10 10 0 0 0 0-20z"),
    "mg": move(BULLET, -14, 2, 0.95) + move(BULLET, 7, 2, 0.95) + move(BULLET, 28, 2, 0.95),
    "rakete": rot(ROCKET, 45),
    "lenkrakete": move(rot(ROCKET, 45), -4, 12, 0.8) + circ(47, 17, 11, 4) + line([(47, 2), (47, 9)], 4) + line([(62, 17), (55, 17)], 4),
    "moerser": path("M8 52 24 26l12 8-14 24zM6 58h36v5H6z") + path("M34 22C42 8 52 10 58 26", 4) + circ(57, 34, 5),
    "mine": path("M10 46a22 22 0 0 1 44 0zM5 49h54v7H5z") + line([(32, 22), (32, 11)], 6) + line([(16, 28), (9, 20)], 6) + line([(48, 28), (55, 20)], 6),
    "schrot": poly([(4, 24), (22, 27), (22, 37), (4, 40)]) + "".join(circ(x, y, r) for x, y, r in [(32, 32, 3.6), (40, 23, 3.6), (41, 40, 3.6), (50, 14, 4), (52, 28, 4), (51, 43, 4), (45, 53, 3.4), (60, 20, 3.2), (60, 37, 3.2)]),
    "spezial": poly(star(5, 30, 13)),
    "flamme": FLAME,
    "saege": f'<path fill-rule="evenodd" d="M{" L".join("%.1f %.1f" % p for p in saw(12, 30, 22))}Z M32 24a8 8 0 1 0 0.010 0z"/>',
    "blitz": BOLT,
    "drehkanone": '<path fill-rule="evenodd" d="M32 3a29 29 0 1 0 .01 0z' + "".join(f'M{32 + 17 * math.cos(math.pi * i / 3):.1f} {32 + 17 * math.sin(math.pi * i / 3) - 6:.1f}a6 6 0 1 0 .01 0z' for i in range(6)) + 'M32 28a4 4 0 1 0 .01 0z"/>',
    "harpune": rot(line([(32, 60), (32, 20)], 5) + poly([(32, 2), (42, 22), (32, 18), (22, 22)]) + line([(32, 30), (22, 37)], 4) + line([(32, 30), (42, 37)], 4), 45),
    "hagel": move(rot(ROCKET, 180), 0, 0, 0.5) + move(rot(ROCKET, 180), 17, 26, 0.5) + move(rot(ROCKET, 180), 33, 4, 0.5),
    "schiene": '<path d="M3 20h38v7H3zM3 37h38v7H3z"/>' + line([(8, 32), (60, 32)], 5) + poly([(48, 22), (63, 32), (48, 42)]),
    "turm": path("M14 14h26v14H14zM40 17h21v7H40zM24 28h6v8h-6z") + line([(27, 36), (11, 58)], 6) + line([(27, 36), (43, 58)], 6) + line([(27, 36), (27, 55)], 6),
    "kraehe": poly([(28, 34), (32, 3), (36, 34)]) + poly([(30, 30), (4, 52), (34, 38)]) + poly([(34, 30), (60, 52), (30, 38)]) + poly([(28, 34), (32, 62), (36, 34)]),
    "haft": circ(32, 36, 23, 6) + line([(32, 36), (32, 22)], 5) + line([(32, 36), (42, 40)], 5) + '<path d="M24 3h16v7H24z"/>',
    "schwarm": "".join(move(rot(ROCKET, 45), x, y, 0.42) for x, y in [(2, 34), (18, 18), (36, 2), (34, 34), (4, 4)]),
    "netz": path("M8 8h48v48H8zM8 24h48M8 40h48M24 8v48M40 8v48", 4) + "".join(circ(x, y, 6) for x in (8, 56) for y in (8, 56)),
    "welle": path("M10 24v16M20 17c5 9 5 21 0 30M32 11c9 13 9 29 0 42M45 5c12 17 12 37 0 54", 6),
    "ramme": poly([(4, 8), (18, 8), (34, 32), (18, 56), (4, 56), (20, 32)]) + poly([(30, 8), (44, 8), (60, 32), (44, 56), (30, 56), (46, 32)]),
    "haken": path("M32 4a7 7 0 1 0 .01 0z", 5) + path("M32 19v25a12 12 0 0 1-24 0v-4M32 44a12 12 0 0 0 24 0v-4", 6) + poly([(2, 42), (8, 30), (14, 42)]) + poly([(50, 42), (56, 30), (62, 42)]),
    "reparatur": WRENCH,
    "voll": f'<path fill-rule="evenodd" d="M{" L".join("%.1f %.1f" % p for p in GEAR)}Z M27 18h10v9h9v10h-9v9H27v-9h-9V27h9z"/>',
    "schild": path("M32 3 57 12v19c0 15-10 25-25 31C17 56 7 46 7 31V12zM32 11v43c10-5 17-12 17-23V18z"),
    "wut": SKULL,
    "nebel": path("M18 44a12 12 0 0 1 0-24 16 16 0 0 1 30-2 13 13 0 0 1-1 26z") + line([(12, 52), (44, 52)], 5) + line([(24, 60), (54, 60)], 5),
    "nitro": path("M26 3h12v7h-3v5c8 3 11 8 11 15v27c0 3-2 5-5 5H23c-3 0-5-2-5-5V30c0-7 3-12 11-15v-5h-3zM35 27 24 43h7l-3 13 12-17h-7z"),
    "stachel": f'<path fill-rule="evenodd" d="M{" L".join("%.1f %.1f" % p for p in star(10, 31, 18))}Z M32 21a11 11 0 1 0 .010 0z"/>',
    "stoer": move(BOLT, 16, 16, 0.5) + path("M17 47a21 21 0 0 1 0-30M47 47a21 21 0 0 0 0-30M8 56a34 34 0 0 1 0-48M56 56a34 34 0 0 0 0-48", 5),
    "magnet": path("M8 4h15v30a9 9 0 0 0 18 0V4h15v30a24 24 0 0 1-48 0zM8 14h15v5H8zM41 14h15v5H41z"),
    "lader": move(BULLET, 14, 6, 0.8) + path("M14 50A26 26 0 0 1 14 14M50 14a26 26 0 0 1 0 36", 5) + poly([(6, 14), (21, 4), (22, 20)]) + poly([(58, 50), (43, 60), (42, 44)]),
    "luft": path("M32 2l5 8v13l24 14v7l-24-7v14l8 6v5l-13-4-13 4v-5l8-6V37L3 44v-7l24-14V10z"),
    "zapfer": path("M32 3c10 15 19 25 19 37a19 19 0 0 1-38 0C13 28 22 18 32 3zM28 32v7h-7v7h7v7h8v-7h7v-7h-7v-7z"),
    "drohne": '<path d="M23 25h18v14H23z"/>' + line([(12, 14), (52, 50)], 5) + line([(52, 14), (12, 50)], 5) + "".join(circ(x, y, 9, 4) for x in (12, 52) for y in (13, 51)),
    "frage": path("M18 22c0-9 6-15 15-15s14 6 14 14c0 10-13 11-13 21", 8) + circ(34, 55, 5.5),
    "explosion": poly(star(9, 31, 15, a0=-80)),
    "schaedel": SKULL,
    "krone": path("M5 16l13 13L32 8l14 21 13-13-5 38H10z"),
    "ok": line([(9, 34), (25, 50), (56, 14)], 9),
    "chat": path("M6 8h52v36H30L16 58V44H6zM17 21h30v5H17zM17 31h20v5H17z"),
    "pc": path("M4 8h56v38H4zM10 14v26h44V14zM24 50h16v5h7v5H17v-5h7z"),
    "winde": circ(20, 40, 15, 6) + circ(20, 40, 4) + line([(20, 25), (48, 13)], 4) + path("M46 4l16 4-9 13z") + line([(6, 58), (34, 58)], 6),
    "oel": path("M36 4c7 11 13 17 13 26a13 13 0 0 1-26 0c0-9 6-15 13-26z") + path("M4 54c4-7 14-4 20-7 7-3 12 0 18-1 9-1 18 1 18 7 0 7-13 7-28 7S0 61 4 54z"),
    "handy": path("M18 3h28a4 4 0 0 1 4 4v50a4 4 0 0 1-4 4H18a4 4 0 0 1-4-4V7a4 4 0 0 1 4-4zM20 10v38h24V10zM32 52a3 3 0 1 0 .010 0z"),
    "pause": '<path d="M16 10h11v44H16zM37 10h11v44H37z"/>',
}
os.makedirs(OUT, exist_ok=True)
for name, body in ICONS.items():
    with open(os.path.join(OUT, name + ".svg"), "w", encoding="utf-8", newline="\n") as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 64 64" fill="#fff">{body}</svg>\n')

# App-Symbol: Totenschädel im Zahnrad vor glühender Sonne
def badge(size, inner):
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 64 64">
<defs><radialGradient id="g" cx="0.5" cy="0.42" r="0.75"><stop offset="0" stop-color="#ffb64a"/><stop offset="0.45" stop-color="#d9611e"/><stop offset="1" stop-color="#3a140a"/></radialGradient></defs>{inner}</svg>
'''
back = '<path d="M0 0h64v64H0z" fill="url(#g)"/><path d="M0 46l10-3 9 2 12-4 14 4 19-4v23H0z" fill="#2a120b"/>'
front = f'<g fill="#17110e">{poly(GEAR)}</g><g fill="#efe3c8">{move(SKULL, 13.5, 13, 0.58)}</g>'
root = os.path.join(OUT, "..", "..")
def save(n, s): open(os.path.join(root, n), "w", encoding="utf-8", newline="\n").write(s)
save("icon.svg", badge(256, '<clipPath id="c"><rect width="64" height="64" rx="12"/></clipPath><g clip-path="url(#c)">' + back + move(front, 3.2, 3.2, 0.9) + "</g>"))
save("assets/icon_vorne.svg", badge(432, move(front, 12.8, 12.8, 0.6)))
save("assets/icon_hinten.svg", badge(432, back))
