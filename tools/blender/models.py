"""Baut alle Modelle von Salzgrund. Aufruf: blender -b --factory-startup -P models.py -- ZIEL [Name ...]

Koordinaten wie im Spiel: x rechts, y hoch, vorne ist -z. V() rechnet nach Blender um.
Eckfarben: Rot = Verschattung, Grün = Kantenabrieb. Das Material im Spiel macht daraus Lackschäden und Schmutz.
"""
import bmesh
import bpy
import math
import os
import random
import sys
from mathutils import Matrix, Vector, noise

args = sys.argv[sys.argv.index("--") + 1:]
OUT, ONLY = args[0], args[1:]
# Reihenfolge wie in scripts/models.gd: die Nummer steckt in den UV-Koordinaten, so reicht ein Material je Modell
IDS = ["lack", "lack2", "weiss", "stahl", "dunkel", "messing", "gummi", "felge", "glas", "holz", "seil", "rost", "stein", "plane", "beton", "asphalt", "licht", "rueck", "gras", "warn", "putz", "ziegel"]
parts = []
GROUP = "rumpf"  # Name des Bauteils; "v2_haube" fällt ab, wenn die Zone vorn Stufe 2 erreicht


OFF = 0.0  # Höhe des Spielursprungs über der Fahrbahn, nur für die Autos


def V(x, y, z):
    return Vector((x, -z, y - OFF))


def ground(height):
    global OFF
    OFF = height


def on(name, fn, *a, **kw):
    """fn ausführen und alles daraus dem Bauteil name zuordnen."""
    global GROUP
    old, GROUP = GROUP, name
    out = fn(*a, **kw)
    GROUP = old
    return out


def add(bm, material, smooth=40.0, recalc=True):
    me = bpy.data.meshes.new("teil")
    if recalc:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("teil", me)
    bpy.context.collection.objects.link(ob)
    ob["mat"] = IDS.index(material)
    ob["teil"] = GROUP
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(smooth))
    parts.append(ob)
    return ob


def rot(rx=0, ry=0, rz=0):
    """Drehung um die Spielachsen, in Grad."""
    r = math.radians
    return Matrix.Rotation(r(ry), 4, "Z") @ Matrix.Rotation(r(rx), 4, "X") @ Matrix.Rotation(r(-rz), 4, "Y")


def bevel(bm, width, seg=2, angle=30):
    if width > 0:
        ed = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(angle)]
        bmesh.ops.bevel(bm, geom=ed, offset=width, segments=seg, profile=0.6, affect="EDGES", clamp_overlap=True)


def box(m, size, pos, r=(0, 0, 0), bev=0.03, top=(1, 1), shift=0.0, seg=2):
    """Quader (Breite, Höhe, Länge); top verjüngt die Oberseite, shift versetzt sie nach vorn (-) oder hinten (+)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        up = v.co.z > 0
        v.co = Vector((v.co.x * size[0] * (top[0] if up else 1), v.co.y * size[2] * (top[1] if up else 1) - (shift if up else 0), v.co.z * size[1]))
    bevel(bm, min(bev, min(size) * 0.45), seg)
    bm.transform(Matrix.Translation(V(*pos)) @ rot(*r))
    return add(bm, m)


def lathe(m, profile, pos, r=(0, 0, 0), seg=24, smooth=40, cap=False):
    """Drehkörper um die Hochachse; profile = [(Radius, Höhe), ...]. Offene Enden bleiben offen, außer mit cap."""
    bm = bmesh.new()
    rings = []
    for rad, h in profile:
        if rad < 1e-4:
            rings.append([bm.verts.new((0, 0, h))])
        else:
            rings.append([bm.verts.new((rad * math.cos(math.tau * i / seg), rad * math.sin(math.tau * i / seg), h)) for i in range(seg)])
    for a, b in zip(rings, rings[1:]):
        for i in range(seg):
            j = (i + 1) % seg
            if len(a) == 1 and len(b) > 1:
                bm.faces.new((a[0], b[i], b[j]))
            elif len(b) == 1 and len(a) > 1:
                bm.faces.new((a[i], a[j], b[0]))
            elif len(a) > 1:
                bm.faces.new((a[i], a[j], b[j], b[i]))
    for ring in (rings[0], rings[-1]):
        if cap and len(ring) > 1:
            bm.faces.new(ring)
    bm.transform(Matrix.Translation(V(*pos)) @ rot(*r))
    return add(bm, m, smooth)


def cyl(m, rad, length, pos, r=(0, 0, 0), seg=20, bev=0.02, rad2=None):
    b = min(bev, rad * 0.4, length * 0.3)
    q = rad if rad2 is None else rad2
    h = length / 2
    return lathe(m, [(rad - b, -h), (rad, -h + b), (q, h - b), (max(q - b, 0.001), h)], pos, r, seg, 40, True)


def tube(m, pts, rad, seg=10, close=False, steps=4):
    """Rohr durch Punkte mit weichen Bögen."""
    p = [V(*q) for q in pts]
    path = []
    n = len(p)
    for i in range(n if close else n - 1):
        a, b, c, d = p[i - 1] if (i or close) else p[0], p[i], p[(i + 1) % n], p[(i + 2) % n] if (close or i + 2 < n) else p[-1]
        for s in range(steps if n > 2 else 1):
            t = s / steps
            path.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    if not close:
        path.append(p[-1])
    bm = bmesh.new()
    rings = []
    ref = None
    for i, q in enumerate(path):
        t = (path[(i + 1) % len(path)] - path[i - 1]) if close else (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)])
        t.normalize()
        if ref is None:
            ref = t.orthogonal().normalized()
        ref = (ref - t * ref.dot(t)).normalized()
        o = t.cross(ref)
        rings.append([bm.verts.new(q + (ref * math.cos(math.tau * k / seg) + o * math.sin(math.tau * k / seg)) * rad) for k in range(seg)])
    for i in range(len(rings) if close else len(rings) - 1):
        a, b = rings[i], rings[(i + 1) % len(rings)]
        for k in range(seg):
            bm.faces.new((a[k], a[(k + 1) % seg], b[(k + 1) % seg], b[k]))
    if not close:
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
    return add(bm, m, 60)


def ring(m, rad, thick, pos, r=(0, 0, 0), n=20):
    M = Matrix.Translation(V(*pos)) @ rot(*r)
    pts = []
    for i in range(n):
        q = M @ Vector((rad * math.cos(math.tau * i / n), rad * math.sin(math.tau * i / n), 0))
        pts.append((q.x, q.z + OFF, -q.y))  # tube zieht OFF noch einmal ab
    return tube(m, pts, thick, 8, True, 1)


def rivets(pts, size=0.025, m="stahl", up=None):
    bm = bmesh.new()
    for q in pts:
        t = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=size)["verts"]
        bmesh.ops.translate(bm, verts=t, vec=V(*q))
    return add(bm, m, 80)


def loft(m, stations, thick=0.0, smooth=35, cap=False, outward=False):
    """Haut über Spantlinien; jede Station ist eine Liste von Punkten in Spielkoordinaten."""
    bm = bmesh.new()
    rows = [[bm.verts.new(V(*q)) for q in s] for s in stations]
    for a, b in zip(rows, rows[1:]):
        for i in range(len(a) - 1):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    if cap:
        bm.faces.new(rows[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    if outward:
        # Offene Bleche: Vorderseite von der Mitte weg
        bm.normal_update()
        for f in bm.faces:
            if f.normal.dot(f.calc_center_median()) < 0:
                f.normal_flip()
        return add(bm, m, smooth, False)
    if thick:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=thick)
    return add(bm, m, smooth)


def mirror_x(f):
    for s in (-1, 1):
        f(s)


# ------------------------------------------------------------ Baugruppen

def lamp(x, y, z, r=0.15, m="stahl"):
    lathe(m, [(r * 0.55, -0.16), (r * 1.05, -0.02), (r * 1.18, 0.0), (r * 1.18, 0.05), (r, 0.05), (r * 0.9, 0.0)], (x, y, z), (90, 0, 0), 18)
    lathe("licht", [(r, 0.03), (r * 0.7, 0.07), (0, 0.09)], (x, y, z), (90, 0, 0), 18)


def gun(x, y, z):
    box("stahl", (0.2, 0.22, 0.62), (x, y, z), bev=0.03)
    box("lack2", (0.2, 0.2, 0.26), (x + (0.2 if x > 0 else -0.2), y - 0.02, z + 0.05), bev=0.02)
    cyl("stahl", 0.055, 0.85, (x, y + 0.03, z - 0.7), (90, 0, 0), 12)
    cyl("dunkel", 0.075, 0.5, (x, y + 0.03, z - 0.58), (90, 0, 0), 12)
    for i in range(4):
        ring("stahl", 0.078, 0.012, (x, y + 0.03, z - 0.4 - i * 0.12), (90, 0, 0), 10)
    cyl("dunkel", 0.075, 0.13, (x, y + 0.03, z - 1.13), (90, 0, 0), 12)
    box("stahl", (0.1, 0.24, 0.14), (x, y - 0.2, z), bev=0.02)


def chassis(width, length, axles, y=-0.75, wheel_y=-0.8, bumper=True):
    """Leiterrahmen mit Achsen, Blattfedern, Kardanwelle und Tanks."""
    w = width * 0.32
    mirror_x(lambda s: box("stahl", (0.12, 0.2, length), (s * w, y, 0), bev=0.015))
    for i in range(5):
        box("stahl", (w * 2, 0.12, 0.12), (0, y, -length * 0.45 + i * length * 0.225), bev=0.015)
    for z in axles:
        cyl("dunkel", 0.085, width * 0.92, (0, wheel_y, z), (0, 0, 90), 14)
        lathe("dunkel", [(0, -0.2), (0.16, -0.14), (0.21, 0), (0.16, 0.14), (0, 0.2)], (0, wheel_y, z), (0, 0, 90), 14)
        for s in (-1, 1):
            for k in range(4):
                L = 1.05 - k * 0.2
                tube("stahl", [(s * w, y - 0.1 - k * 0.028, z - L / 2), (s * w, y - 0.2 - k * 0.028, z), (s * w, y - 0.1 - k * 0.028, z + L / 2)], 0.022, 6)
            cyl("lack2", 0.05, 0.5, (s * w * 1.35, wheel_y + 0.3, z + 0.12), (12, 0, 0), 10)
    tube("dunkel", [(0, wheel_y + 0.02, axles[0]), (0, y - 0.04, 0.1), (0, wheel_y + 0.02, axles[-1])], 0.05, 8)
    if bumper:
        z = -length / 2 - 0.12
        box("stahl", (width * 0.96, 0.26, 0.16), (0, y + 0.05, z), bev=0.04)
        for s in (-1, 1):
            box("stahl", (0.1, 0.12, 0.3), (s * w, y + 0.02, z + 0.2))
            ring("rost", 0.09, 0.025, (s * w, y - 0.02, z - 0.12), (0, 90, 0), 10)


def fender(x, z, r, width, m="lack", y=-0.8):
    """Kotflügel als Bogen über dem Rad."""
    rows = []
    for i in range(11):
        a = math.radians(8 + i * 16.4)
        rows.append([(x - width / 2, y + math.sin(a) * r, z + math.cos(a) * r), (x - width / 2 + 0.03, y + math.sin(a) * (r + 0.05), z + math.cos(a) * (r + 0.05)),
                     (x + width / 2 - 0.03, y + math.sin(a) * (r + 0.05), z + math.cos(a) * (r + 0.05)), (x + width / 2, y + math.sin(a) * r, z + math.cos(a) * r)])
    loft(m, rows, 0.025, 30)


def window_box(size, pos, top, shift=0.0, frame="lack", post=0.09):
    """Führerhaus: Glaskörper mit echten Holmen davor und Dach."""
    w, h, l = size
    x, y, z = pos
    box("glas", (w * 0.97, h, l * 0.97), pos, bev=0.03, top=top, shift=shift)
    for sx in (-1, 1):
        for sz in (-1, 1):
            tube(frame, [(x + sx * w * 0.49, y - h / 2, z + sz * l * 0.49), (x + sx * w * 0.49 * top[0], y + h / 2, z + shift + sz * l * 0.49 * top[1])], post / 2, 8)
        tube(frame, [(x + sx * w * 0.495, y - h / 2, z + l * 0.05), (x + sx * w * 0.495 * top[0], y + h / 2, z + shift + l * 0.05)], post * 0.4, 8)
    box(frame, (w * top[0] + 0.12, 0.1, l * top[1] + 0.14), (x, y + h / 2 + 0.04, z + shift), bev=0.04, seg=3)


def wheel():
    """Geländereifen, Radius 1, Breite 0,8, Achse entlang x."""
    side = (0, 0, 90)
    lathe("gummi", [(0.60, -0.33), (0.66, -0.39), (0.80, -0.41), (0.91, -0.37), (0.955, -0.28), (0.96, 0), (0.955, 0.28), (0.91, 0.37), (0.80, 0.41), (0.66, 0.39), (0.60, 0.33)], (0, 0, 0), side, 40, 50)
    bm = bmesh.new()
    n = 20
    for i in range(n):
        for s in (-1, 1):
            for k, (px, wx, lz, off) in enumerate([(0.13, 0.2, 0.15, 0.0), (0.31, 0.16, 0.13, 0.5)]):
                a = math.tau * (i + off + (0.25 if s > 0 else 0)) / n
                g = bmesh.ops.create_cube(bm, size=1)["verts"]
                for v in g:
                    v.co = Vector((v.co.x * wx, v.co.y * lz * (0.85 if v.co.z > 0 else 1), v.co.z * 0.1))
                M = Matrix.Rotation(a, 4, "X") @ Matrix.Translation((s * px, 0, 0.965 - (0.035 if k else 0))) @ Matrix.Rotation(s * math.radians(22), 4, "Z")
                bmesh.ops.transform(bm, matrix=M, verts=g)
            if s > 0:
                for t in (-1, 1):
                    a = math.tau * (i + 0.3) / n
                    g = bmesh.ops.create_cube(bm, size=1)["verts"]
                    for v in g:
                        v.co = Vector((v.co.x * 0.06, v.co.y * 0.09, v.co.z * 0.16))
                    bmesh.ops.transform(bm, matrix=Matrix.Rotation(a, 4, "X") @ Matrix.Translation((t * 0.375, 0, 0.86)), verts=g)
    bevel(bm, 0.012, 1)
    add(bm, "gummi", 30)
    lathe("felge", [(0.60, -0.34), (0.625, -0.36), (0.625, -0.32), (0.55, -0.28), (0.52, -0.1), (0.52, 0.1), (0.55, 0.28), (0.625, 0.32), (0.625, 0.36), (0.60, 0.34)], (0, 0, 0), side, 32)
    lathe("stahl", [(0.62, -0.34), (0.62, 0.34), (0.585, 0.34), (0.57, 0.1), (0.57, -0.1), (0.585, -0.34), (0.62, -0.34)], (0, 0, 0), side, 32)
    cyl("dunkel", 0.55, 0.16, (0, 0, 0), side, 24, 0.02)
    for s in (-1, 1):
        lathe("felge", [(0.53, 0), (0.46, 0.05), (0.40, 0.02), (0.24, 0.09), (0.2, 0.14), (0.12, 0.16), (0, 0.17)], (s * 0.16, 0, 0), (0, 0, -90 * s), 28)
        for i in range(8):
            a = math.tau * i / 8
            cyl("dunkel", 0.055, 0.03, (s * 0.2, math.sin(a) * 0.41, math.cos(a) * 0.41), (0, 0, 90), 10)
            b = a + 0.39
            cyl("stahl", 0.026, 0.07, (s * 0.27, math.sin(b) * 0.27, math.cos(b) * 0.27), (0, 0, 90), 6)


def wheel_wide():
    """Breiter Straßenreifen auf einer Fünfspeichenfelge mit tiefem Bett."""
    side = (0, 0, 90)
    lathe("gummi", [(0.64, -0.36), (0.70, -0.405), (0.80, -0.42), (0.90, -0.405), (0.96, -0.35), (0.992, -0.26), (1.0, -0.1), (1.0, 0.1), (0.992, 0.26), (0.96, 0.35), (0.90, 0.405), (0.80, 0.42), (0.70, 0.405), (0.64, 0.36)], (0, 0, 0), side, 48, 50)
    bm = bmesh.new()
    n = 36
    for i in range(n):
        for s in (-1, 1):
            for px, wx, lz, tilt, off in ((0.10, 0.13, 0.115, 28, 0.0), (0.27, 0.13, 0.12, 14, 0.5)):
                g = bmesh.ops.create_cube(bm, size=1)["verts"]
                for v in g:
                    v.co = Vector((v.co.x * wx, v.co.y * lz, v.co.z * 0.03))
                M = Matrix.Rotation(math.tau * (i + off) / n, 4, "X") @ Matrix.Translation((s * px, 0, 1.004 - 0.05 * abs(px))) @ Matrix.Rotation(s * math.radians(tilt), 4, "Z")
                bmesh.ops.transform(bm, matrix=M, verts=g)
    add(bm, "gummi", 30)
    for s in (-1, 1):
        ring("gummi", 0.80, 0.012, (s * 0.42, 0, 0), side, 40)
    lathe("stahl", [(0.655, -0.39), (0.655, 0.39), (0.63, 0.38), (0.58, 0.30), (0.56, 0.1), (0.56, -0.1), (0.58, -0.30), (0.63, -0.38), (0.655, -0.39)], (0, 0, 0), side, 40)
    cyl("dunkel", 0.54, 0.1, (0, 0, 0), side, 24, 0.02)
    for s in (-1, 1):
        lathe("stahl", [(0.42, -0.02), (0.40, 0.0), (0.0, 0.0)], (s * 0.07, 0, 0), (0, 0, -90 * s), 28)
        for i in range(5):
            a = math.tau * i / 5
            rows = []
            for rad, w, x in ((0.13, 0.085, 0.25), (0.26, 0.075, 0.235), (0.42, 0.095, 0.20), (0.565, 0.155, 0.22)):
                c, d = math.cos(a), math.sin(a)
                rows.append([(s * (x - 0.05), d * rad - c * w, c * rad + d * w), (s * x, d * rad - c * w * 0.62, c * rad + d * w * 0.62), (s * (x + 0.012), d * rad, c * rad), (s * x, d * rad + c * w * 0.62, c * rad - d * w * 0.62), (s * (x - 0.05), d * rad + c * w, c * rad - d * w)])
            loft("felge", rows, 0.03, 40)
            b = a + math.tau / 10
            cyl("stahl", 0.024, 0.05, (s * 0.27, math.sin(b) * 0.11, math.cos(b) * 0.11), side, 6)
        lathe("felge", [(0.16, -0.02), (0.15, 0.02), (0.07, 0.045), (0.06, 0.07), (0, 0.075)], (s * 0.235, 0, 0), (0, 0, -90 * s), 24)


# ------------------------------------------------------------ Modelle

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cars  # noqa: E402
import wasteland  # noqa: E402
import ruins  # noqa: E402
import extras  # noqa: E402
import ausbau  # noqa: E402
import werkstatt  # noqa: E402
import felsen  # noqa: E402
import schiff  # noqa: E402
import wracks  # noqa: E402
KIT = sys.modules[__name__]
OWN_PICTURE = ("fahrzeug2", "fahrzeug3", "rad_amboss", "wrack4", "haus0", "haus1", "haus2", "kirche", "fabrik")  # mit Bildern aus tools/wagen_bilder.py
WALLS = ("container", "tank", "kolonne", "tanklaster")
SMALL = ("mast", "windpumpe", "bruecke", "kran", "flutlicht", "foerderband", "schornstein")  # viele dünne Stäbe, Teilen brächte nichts
MODELS = {"rad": lambda k: k.wheel(), "rad2": lambda k: k.wheel_wide(), "rad_amboss": cars.rad_amboss, "rad_kojote": cars.rad_kojote, **cars.ALL, **wasteland.ALL, **ruins.ALL, **extras.ALL, **ausbau.ALL, **werkstatt.ALL, **felsen.ALL, **schiff.ALL, **wracks.ALL}


def finish(name):
    """Je Bauteil ein Mesh. Verschattung und Kantenabrieb kommen in die Eckfarben, die Materialnummer in die UV."""
    from mathutils.bvhtree import BVHTree
    groups = {}
    for ob in parts:
        me = ob.data
        # Zweite Ebene: Bildkoordinaten fremder Wagen (tools/blender/wagen.py), sonst 0
        pic = [c for u in me.uv_layers[:1] if u.name == "Bild" for q in u.data for c in q.uv]
        while me.uv_layers:
            me.uv_layers.remove(me.uv_layers[0])
        uv = me.uv_layers.new(name="UVMap")
        if name in OWN_PICTURE:
            me.uv_layers.new(name="Bild").data.foreach_set("uv", pic or [0.0, 1.0] * len(me.loops))
            uv = me.uv_layers["UVMap"]
        uv.data.foreach_set("uv", [(ob["mat"] + 0.5) / 32, 0.5] * len(me.loops))
        me.materials.clear()
        groups.setdefault(ob["teil"], []).append(ob)
    done = []
    for teil, obs in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for ob in obs:
            ob.select_set(True)
        bpy.context.view_layer.objects.active = obs[0]
        if len(obs) > 1:
            bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = teil
        ob.data.name = name + "_" + teil
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.dissolve_degenerate(bm, dist=0.0004, edges=bm.edges)
        # Lange Kanten teilen, sonst zieht eine verdeckte Ecke ihre Verschattung über die ganze Fläche
        span = max(max(v.co[i] for v in bm.verts) - min(v.co[i] for v in bm.verts) for i in range(3))
        for _ in range(3):
            far = [e for e in bm.edges if e.calc_length() > max(span * 0.1, 0.5) and any(f.calc_area() > 0.25 for f in e.link_faces)]
            if far and name not in SMALL:
                bmesh.ops.subdivide_edges(bm, edges=far, cuts=1, use_grid_fill=True)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.to_mesh(ob.data)
        bm.free()
        done.append(ob)
    # Teile des Ausbaus (Name beginnt mit a) sind nicht immer dran und werfen deshalb keinen Schatten auf den Wagen
    verts, faces, trees = [], [], []
    for later in (False, True):
        for ob in done:
            if (name.startswith("fahrzeug") and ob.name[0] == "a") == later:
                base = len(verts)
                verts += [v.co.copy() for v in ob.data.vertices]
                faces += [[base + i for i in p.vertices] for p in ob.data.polygons]
        trees.append(BVHTree.FromPolygons(verts, faces))
    lo = [min(v[i] for v in verts) for i in range(3)]
    size = max(max(v[i] for v in verts) - lo[i] for i in range(3))
    rnd = random.Random(1)
    dirs = []
    while len(dirs) < 14:
        d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
        if 0.1 < d.length < 1:
            dirs.append(d.normalized())
    reach = min(size * 0.2, 3.0)
    total = 0
    for ob in done:
        me = ob.data
        tree = trees[ob.name[0] == "a"]
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.normal_update()
        attr = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for v in bm.verts:
            hits = tot = 0.0
            for d in dirs:
                c = d.dot(v.normal)
                if c < 0:
                    d, c = -d, -c
                if c < 0.12:
                    continue
                tot += c
                h = tree.ray_cast(v.co + v.normal * size * 0.0015 + d * size * 0.001, d, reach)
                if h[0] is not None:
                    hits += c * (1 - 0.6 * h[3] / reach)
            e = 0.0
            for ed in v.link_edges:
                if len(ed.link_faces) == 2 and ed.is_convex:
                    e = max(e, ed.calc_face_angle(0) / 0.9)
            if name.startswith("schiff"):
                e *= 0.12  # Plattenstöße sind kein Kantenabrieb
            ao = 1 - hits / max(tot, 0.01)
            if name in WALLS:
                ao = 0.5 + 0.5 * ao  # Rippen auf glatten Wänden sonst zu fleckig
            attr.data[v.index].color = (ao, min(1, e), 0, 1)
        bm.free()
        me.color_attributes.active_color = attr
        total += len(me.polygons)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in done:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", use_selection=True, export_apply=True, export_vertex_color="ACTIVE",
                              export_texcoords=True, export_animations=False, export_materials="NONE", export_yup=True)
    print(f"MODELL {name}: {total} Dreiecke, {len(done)} Teile", flush=True)


for name, build in MODELS.items():
    if ONLY and name not in ONLY:
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = []
    OFF = 0.0
    GROUP = "rumpf"
    build(KIT)
    finish(name)
