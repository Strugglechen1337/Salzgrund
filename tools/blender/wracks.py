"""Schrottwagen aus denselben Vorlagen wie die Wagen der Spieler (siehe QUELLEN.md): ausgeschlachtet, verbeult, Hauben und Türen offen,
Scheiben zerbrochen. Ursprung am Boden, vorne -z."""
import bmesh
import bpy
import math
import random
from mathutils import Matrix, Vector, noise

import wagen

# Vorlage: Radius, Achsen, Breite der Spur, Türen (z von, bis), Schweller, Fensterlinie, ab welchem x eine Tür beginnt, Gürtellinie für die Dachbeule
CARS = {
    "wespe2": (0.285, (-1.325, 1.135), 0.72, ((-0.66, 0.16), (0.17, 0.82)), 0.37, 0.84, 0.58),
    "keiler": (0.305, (-1.415, 1.235), 0.73, ((-0.84, 0.22), (0.23, 0.97)), 0.36, 0.86, 0.58),
    "dromedar2": (0.35, (-1.585, 1.315), 0.78, ((-0.87, -0.03),), 0.56, 1.16, 0.60),
    "natter2": (0.285, (-1.405, 1.325), 0.725, ((-0.62, 0.52),), 0.35, 0.86, 0.60),
}
RULES = (("numberplate", None), ("badge", None), ("suspension", None), ("headlights_glass", None), ("taillights_glass", None), ("rollcage", None), ("extra_a", None), ("steering", "dunkel"),
         ("lifted_trim", None), ("brakelight", "rueck"), ("blinker", "warn"), ("reverse", "weiss"), ("headlight", "weiss"), ("bullbar", "stahl"), ("grand_trim", "stahl"))


def edit(o, fn):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    out = fn(bm)
    bm.to_mesh(o.data)
    bm.free()
    return out


def finer(o, longest):
    def fn(bm):
        for _ in range(2):
            far = [e for e in bm.edges if e.calc_length() > longest]
            if not far:
                break
            bmesh.ops.subdivide_edges(bm, edges=far, cuts=1, use_grid_fill=True)
            bmesh.ops.triangulate(bm, faces=bm.faces)
    edit(o, fn)


def thick(o, t=0.022):
    """Blech bekommt eine Rückseite, sonst sieht man durch offene Türen und Hauben hindurch."""
    mod = o.modifiers.new("s", "SOLIDIFY")
    mod.thickness = t
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    o.modifiers.clear()
    o.data = me


def shatter(k, o, seedv, keep):
    """Von der Scheibe bleiben nur Zacken am Rahmen."""
    finer(o, 0.16)
    rnd = random.Random(seedv)
    lo = [min(v.co[i] for v in o.data.vertices) for i in range(3)]
    hi = [max(v.co[i] for v in o.data.vertices) for i in range(3)]

    def fn(bm):
        gone = []
        for f in bm.faces:
            c = f.calc_center_median()
            q = [min(c[i] - lo[i], hi[i] - c[i]) / max(hi[i] - lo[i], 0.01) for i in range(3) if hi[i] - lo[i] > 0.25]
            if min(q) + noise.noise(c * 5 + Vector((seedv, 0, 0))) * 0.16 + rnd.uniform(-0.05, 0.05) > keep:
                gone.append(f)
        bmesh.ops.delete(bm, geom=gone, context="FACES")
    edit(o, fn)


def hinge(k, o, at, r):
    """Um einen Punkt (Spielkoordinaten) drehen."""
    p = k.V(*at)
    o.data.transform(Matrix.Translation(p) @ k.rot(*r) @ Matrix.Translation(-p))


def less(o, faces):
    n = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if n > faces:
        mod = o.modifiers.new("d", "DECIMATE")
        mod.ratio = faces / n
        me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        lo = [min(v.co[i] for v in o.data.vertices) for i in range(3)]
        hi = [max(v.co[i] for v in o.data.vertices) for i in range(3)]
        o.modifiers.clear()
        o.data = me
        for v in me.vertices:  # Beim Vereinfachen offener Bleche springt sonst mal eine Ecke weit hinaus
            v.co = Vector([min(hi[i], max(lo[i], v.co[i])) for i in range(3)])


def dent(k, obs, seedv, amount, nose=0.0, tail=0.0, roof=0.0, belt=0.9, side=0.0):
    """Alles gemeinsam verbeulen: weiche Dellen überall, Bug und Heck gestaucht, Dach eingedrückt, eine Flanke eingefahren."""
    off = Vector((seedv * 3.17, seedv * 1.71, seedv * 0.93))
    for o in obs:
        for v in o.data.vertices:
            x, y, z = v.co.x, v.co.z, -v.co.y
            n = noise.noise_vector(Vector((x, y, z)) * 1.5 + off) * amount + noise.noise_vector(Vector((x, y, z)) * 4.3 + off) * amount * 0.45
            if nose and z < -1.05:
                d = -1.05 - z
                f = 0.55 + 0.45 * noise.noise(Vector((x * 1.4, y * 1.2, 0)) + off) + 0.35 * x * (1 if seedv % 2 else -1)
                z += d * nose * f
                y += math.sin(d * 5.2 + x * 2) * nose * 0.16 * min(1, d * 2)
                x *= 1 + nose * 0.10 * min(1, d)
            if tail and z > 1.2:
                d = z - 1.2
                z -= d * tail * (0.6 + 0.4 * noise.noise(Vector((x * 1.5, y, 3)) + off))
                y += math.sin(d * 5.0) * tail * 0.12
            if roof and y > belt:
                q = min(1, (y - belt) / 0.35)
                y -= q * roof * (0.55 + 0.45 * math.exp(-((x - 0.15) / 0.5) ** 2) + 0.3 * noise.noise(Vector((x * 2, z * 1.5, 7)) + off))
            if side:
                s = math.copysign(1, side)
                if x * s > 0.3:
                    x -= side * math.exp(-((z - 0.1) / 0.55) ** 2) * min(1, (x * s - 0.3) / 0.4)
            v.co = Vector((x + n.x, -(z + n.z), max(0.02, y + n.y * 0.7)))


def body(k, name, seedv, m="lack", bent=0.035, hood=None, doors=(), windows=0.10, wheels=(0, 0, 0, 0), detail=1.0, patch=True, **crash):
    """hood: Öffnungswinkel, None = zu, "fehlt" = weg. doors: je Tür (l0, r0, l1, r1) 0 zu, >0 Winkel, -1 fehlt.
    windows: was am Rahmen stehen bleibt (0,5 = heil). wheels: vl, vr, hl, hr: 0 fehlt, 1 platt, 2 nur Felge."""
    n0 = len(k.parts)
    r, axles, track, gaps, sill, belt, x_door = CARS[name]
    src = wagen.Vorlage(k, name, lambda p: (-p.y, p.z, -p.x))
    rnd = random.Random(seedv)
    all_, swing = [], []
    for o in list(src.obs.values()):
        key, stuff = o.name.lower(), o["stoff"].lower()
        rule = next((q for q in RULES if q[0] in key), ("", ""))
        if "wheel" in key and "steering" not in key:
            where = src.pos(sum((v.co for v in o.data.vertices), Vector()) / len(o.data.vertices))
            state = wheels[(2 if where[2] > 0 else 0) + (1 if where[0] > 0 else 0)]
            cx, cz = where[0], where[2]
            if state:
                less(o, 460 * detail)
                for part, mat in ((src.split(o, lambda x, y, z, *_: math.hypot(y - r, z - cz) < r * 0.66), "felge"), (o, "gummi")):
                    if mat == "gummi" and state == 2:
                        bpy.data.objects.remove(part)
                        continue
                    for v in part.data.vertices:
                        if mat == "gummi" and v.co.z < r * 0.5:
                            v.co.z = max(v.co.z, r * 0.24) if state == 1 else v.co.z
                            v.co.x += math.copysign(0.05, cx) * (1 - v.co.z / (r * 0.5))
                    src.take(part, mat)
            else:
                bpy.data.objects.remove(o)
                k.lathe("rost", [(0.0, -0.05), (0.13, -0.05), (0.14, 0.05), (0.05, 0.06), (0.04, 0.1), (0, 0.1)], (math.copysign(track - 0.06, cx), r, cz), (0, 0, -90 if cx > 0 else 90), 14)
            continue
        if rule[1] is None or detail < 0.5 and "body" not in stuff and rule[1] != "rueck" and ("bumper" not in key or "inner" in key):
            bpy.data.objects.remove(o)
            continue
        paint = "body" in stuff
        glass = "glass" in stuff and "transper" in stuff
        mat = rule[1] or ("glas" if glass else m if paint else "stahl" if "bumper" in key and "inner" not in key else "dunkel")
        lid = "hood" in key
        if lid and hood == "fehlt":
            bpy.data.objects.remove(o)
            continue
        if ("interior" in key or "bottom" in stuff) and not lid:
            less(o, (700 if "interior" in key else 1100 if "bottom_" in key else 260) * detail)
        if glass:
            if windows < 0.5:
                shatter(k, o, seedv + len(all_), windows * rnd.choice((0.3, 1.0, 1.6)))
            if not len(o.data.polygons):
                bpy.data.objects.remove(o)
                continue
        elif paint:
            if "body" in key and "hood" not in key and doors:
                for z0, z1 in gaps:
                    for z in (z0, z1):
                        src.slice(o, (0, 0, z), (0, 0, 1))
                for y in (sill, belt):
                    src.slice(o, (0, y, 0), (0, 1, 0))
                for i, (z0, z1) in enumerate(gaps):
                    for s in (-1, 1):
                        turn = doors[i * 2 + (s > 0)] if len(doors) > i * 2 + (s > 0) else 0
                        if not turn:
                            continue
                        d = src.split(o, lambda x, y, z, nx, ny, nz: x * s > x_door and sill < y < belt and z0 < z < z1 and nx * s > 0.3)
                        if turn < 0 or not len(d.data.polygons):
                            bpy.data.objects.remove(d)
                            continue
                        finer(d, 0.3)
                        thick(d, 0.05)
                        swing.append((d, (s * track * 1.1, 0.6, z0), (0, -s * turn, s * 5)))
                        src.take(d, "lack2" if patch and rnd.random() < 0.5 else m)
                        all_.append(d)
            if detail >= 1:
                finer(o, 0.34)
        if lid:
            if paint:
                thick(o)
            if hood:
                zs = [-v.co.y for v in o.data.vertices]
                top = max(v.co.z for v in o.data.vertices)
                swing.append((o, (0, top - 0.03, max(zs)), (hood, 0, rnd.uniform(-5, 5))))
        o = src.take(o, "lack2" if lid and patch and paint else mat)
        all_.append(o)
    if detail < 0.5:
        # Aus der Ferne reicht statt der Einrichtung ein dunkler Kern
        long = axles[1] - axles[0]
        all_ += [k.box("dunkel", (track * 1.75, belt - sill, long - 0.8), (0, (belt + sill) / 2 - 0.08, sum(axles) / 2), bev=0.0, seg=1),
                 k.box("dunkel", (track * 1.3, belt - sill - 0.22, long + 1.0), (0, (belt + sill) / 2 - 0.12, sum(axles) / 2), bev=0.0, seg=1)]
    if hood:
        # Motorraum: Block, Ventildeckel, Luftfilter, Kühler
        y, z = belt - 0.25, axles[0] - 0.02
        all_ += [k.box("dunkel", (1.15, 0.05, 1.0), (0, y - 0.14, z), bev=0.0, seg=1), k.box("rost", (0.36, 0.26, 0.56), (0, y, z), bev=0.03), k.box("stahl", (0.2, 0.1, 0.5), (0.13, y + 0.15, z), (0, 0, -14), 0.02),
                 k.cyl("lack2", 0.17, 0.08, (-0.1, y + 0.18, z), seg=16), k.box("dunkel", (0.9, 0.34, 0.06), (0, y, z - 0.48), bev=0.01), k.box("dunkel", (0.2, 0.17, 0.26), (-0.46, y + 0.02, z + 0.22), bev=0.02),
                 k.tube("gummi", [(0.1, y + 0.1, z - 0.3), (0.25, y + 0.2, z - 0.4), (0.3, y + 0.05, z - 0.48)], 0.028, 7)]
    dent(k, all_, seedv, bent, belt=belt, **crash)
    for o, at, rr in swing:
        hinge(k, o, at, rr)
    return n0


def settle(k, n0, drop, lean=(0, 0, 0)):
    M = Matrix.Translation((0, 0, -drop)) @ k.rot(*lean)
    for o in k.parts[n0:]:
        o.data.transform(M)


def wreck0(k):
    """Limousine, Frontschaden, Haube steht offen."""
    settle(k, body(k, "wespe2", 3, hood=52, doors=(0, 0, 0, 58), windows=0.14, wheels=(1, 0, 1, 2), nose=0.30), 0.03, (0.5, 0, 2.2))


def wreck1(k):
    """Straßenkreuzer mit eingedrücktem Dach, ohne Räder auf dem Boden."""
    settle(k, body(k, "keiler", 6, doors=(-1, 0, 0, 0), windows=0.10, wheels=(0, 0, 0, 1), roof=0.22, tail=0.22), 0.17, (-0.8, 0, -1.5))


def wreck2(k):
    """Geländewagen, ausgeweidet: Haube weg, Türen offen."""
    settle(k, body(k, "dromedar2", 8, hood="fehlt", doors=(62, 0), windows=0.12, wheels=(2, 1, 1, 0), side=0.16), 0.06, (0.6, 0, 2.6))


def wreck3(k):
    """Flacher Pritschenwagen, Heckschaden."""
    settle(k, body(k, "natter2", 11, hood=34, doors=(0, -1), windows=0.2, wheels=(1, 1, 0, 0), tail=0.34), 0.05, (2.4, 0, 0.6))


def wreck4(k):
    """Alter Pick-up mit seinen eigenen Bildern, Türen und Haube offen."""
    src = wagen.Vorlage(k, "glutofen", lambda p: (-p.x * 0.158, p.z * 0.16, p.y * 0.169 + 0.31))
    obs, swing = [], []
    for key, mat in (("KUZA_15", "lack"), ("SALON", "dunkel"), ("ENGINE", "stahl"), ("ROL_9", "dunkel"), ("KUZA.001", "stahl"), ("QAPI.001", "lack"), ("QAPI_7", "lack"), ("KAPOT", "lack"),
                     ("BAQAJ", "lack"), ("ON-BUFER.001", "stahl"), ("ARXA", "stahl"), ("TEKER.001", "gummi"), ("TEKER.004", "gummi")):
        for o in src.by(key):
            if key.startswith("QAPI") or key == "KAPOT":
                thick(o, 0.03)
            obs.append(src.take(o, mat, tile=(0, 0, 1, 1)))
            zs = [-v.co.y for v in o.data.vertices]
            if key == "QAPI_7":
                swing.append((o, (-0.92, 0.9, min(zs)), (0, 48, 3)))
            if key == "KAPOT":
                swing.append((o, (0, max(v.co.z for v in o.data.vertices) - 0.03, max(zs)), (44, 0, 3)))
    dent(k, obs, 5, 0.03, side=0.10)
    for q in swing:
        hinge(k, *q)
    settle(k, 0, 0.12, (1.2, 0, -2.4))


def wreck5(k):
    """Ausgebrannte Limousine, nur noch Blech."""
    settle(k, body(k, "wespe2", 14, bent=0.05, hood="fehlt", doors=(-1, 40, 0, -1), windows=0.0, wheels=(0, 0, 0, 0), roof=0.12, patch=False), 0.18, (0.4, 0, 1.0))


def far(name, seedv, **kw):
    """Schlichte Fassung für die Schrottberge hinter dem Zaun."""
    def build(k):
        settle(k, body(k, name, seedv, bent=0.07, windows=0.0, detail=0.22, roof=0.25, patch=False, **kw), 0.2)
        for o in k.parts:
            less(o, max(40, int(sum(len(p.vertices) - 2 for p in o.data.polygons) * 0.42)))
    return build


def stack(order, keep=0.36):
    """Gepresste Wagen übereinander. order: je (Vorlage, Lack, Stauchung, Drehung)."""
    def build(k):
        y = 0.0
        for i, (name, m, sy, turn) in enumerate(order):
            n0 = body(k, name, 20 + i * 3 + len(name), m, 0.06, windows=0.0, detail=0.22, roof=0.26, patch=False, nose=0.12 * (i % 2), tail=0.12)
            for o in k.parts[n0:]:
                less(o, max(40, int(sum(len(p.vertices) - 2 for p in o.data.polygons) * keep)))
                for v in o.data.vertices:
                    v.co.z = max(0.0, (v.co.z - 0.2) * sy)
            top = max(v.co.z for o in k.parts[n0:] for v in o.data.vertices)
            M = Matrix.Translation((0.07 * (-1) ** i, 0.08 * (i - 1), y)) @ k.rot(1.2 * (-1) ** i, turn, 1.0 * (i - 1))
            for o in k.parts[n0:]:
                o.data.transform(M)
            y += top * 0.86
    return build


ALL = {
    "wrack0": wreck0, "wrack1": wreck1, "wrack2": wreck2, "wrack3": wreck3, "wrack4": wreck4, "wrack5": wreck5,
    "wrack_fern0": far("keiler", 31, nose=0.2), "wrack_fern1": far("wespe2", 33, tail=0.2),
    "schrottstapel": stack((("keiler", "lack", 0.62, 2), ("wespe2", "lack2", 0.66, 177), ("natter2", "weiss", 0.72, 6))),
    "schrottstapel2": stack((("wespe2", "lack2", 0.6, -3), ("dromedar2", "lack", 0.55, 4), ("keiler", "warn", 0.74, 184))),
    "schrottstapel_fern": stack((("keiler", "lack", 0.62, 2), ("wespe2", "lack2", 0.66, 177), ("natter2", "weiss", 0.72, 6)), 0.15),
}
