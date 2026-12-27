"""Bereitet freie Modelle von Poly Haven (CC0) auf: blender -b -P tools/blender/fremd.py -- QUELLORDNER ZIELORDNER [Name ...]

Netz verkleinern, mehrere zu einem Haufen stellen, ohne Bilder als GLB speichern. Die Bilder dazu legt tools/fotos.py
in assets/fotos ab, scripts/models.gd ordnet sie zu.
"""
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector

src, out, *only = sys.argv[sys.argv.index("--") + 1:]


def load(ref, faces, skip=()):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f"{src}/{ref}/{ref}.gltf" if os.path.exists(f"{src}/{ref}/{ref}.gltf") else [f"{src}/{ref}/{f}" for f in os.listdir(f"{src}/{ref}") if f.endswith(".gltf")][0])
    obs = [o for o in bpy.data.objects if o.type == "MESH" and o.name not in skip]
    for o in obs:
        o.data = o.data.copy()
        o.data.transform(o.matrix_world)
        o.matrix_world = Matrix()
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.parent = None
    n = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if n > faces:
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.remove_doubles(threshold=0.0002)
        bpy.ops.object.mode_set(mode="OBJECT")
        m = o.modifiers.new("d", "DECIMATE")
        m.ratio = faces / n
        bpy.ops.object.modifier_apply(modifier="d")
    return o


def box(o):
    v = [Vector(c) for c in o.bound_box]
    return Vector(map(min, zip(*v))), Vector(map(max, zip(*v)))


def ground(o, grow=1.0, mid=False):
    a, b = box(o)
    c = (a + b) / 2
    o.data.transform(Matrix.Scale(grow, 4) @ Matrix.Translation((-c.x, -c.y, -c.z if mid else -a.z)))


def heap(o, places):
    """places: je [x, y, z, Drehung hoch, Kippen]"""
    base = o.data.copy()
    parts = []
    for x, y, z, turn, tip in places:
        me = base.copy()
        me.transform(Matrix.Translation((x, y, z)) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Rotation(tip, 4, "X"))
        ob = bpy.data.objects.new("t", me)
        bpy.context.collection.objects.link(ob)
        parts.append(ob)
    bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    return parts[0]


def save(o, name):
    o.name = o.data.name = name
    o.data.materials.clear()
    for f in o.data.polygons:
        f.use_smooth = True
    for other in list(bpy.data.objects):
        if other != o:
            bpy.data.objects.remove(other)
    o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f"{out}/{name}.glb", export_format="GLB", use_selection=True, export_materials="NONE", export_yup=True, export_tangents=False)
    a, b = box(o)
    print("MODELL", name, sum(len(p.vertices) - 2 for p in o.data.polygons), [round(v, 2) for v in (*a, *b)], flush=True)


def tyres():
    # Drei Stapel und einer, der lehnt. Das Modell steht aufrecht, erst flach legen
    o = load("old_tyre", 620)
    ground(o, 1.42, True)
    a, b = box(o)
    d = b - a
    flat = min(range(3), key=lambda i: d[i])
    if flat == 1:
        o.data.transform(Matrix.Rotation(math.pi / 2, 4, "X"))
    elif flat == 0:
        o.data.transform(Matrix.Rotation(math.pi / 2, 4, "Y"))
    r = random.Random(4)
    h = d[flat] * 0.93
    pl = []
    for x, y, n in ((-0.75, 0.25, 5), (0.15, 0.1, 6), (0.95, 0.35, 3), (0.45, -0.75, 2)):
        for i in range(n):
            pl.append((x + r.uniform(-0.05, 0.05), y + r.uniform(-0.05, 0.05), h * (i + 0.5), r.uniform(0, 6.3), r.uniform(-0.03, 0.03)))
    pl.append((-0.45, -0.52, 0.42, 0.5, 1.25))
    return heap(o, pl)


def drums(ref, seed):
    o = load(ref, 1100)
    ground(o, 1.22)
    r = random.Random(seed)
    pl = [(x, y, 0.02, r.uniform(0, 6.3), 0) for x, y in ((-0.40, -0.28), (0.38, -0.30), (-0.02, 0.42))]
    pl.append((0.72, 0.62, 0.36, 0.9, math.pi / 2))
    return heap(o, pl)


def single(ref, faces, grow=1.0, mid=False):
    o = load(ref, faces)
    ground(o, grow, mid)
    return o


def stone(ref, faces):
    o = load(ref, faces)
    a, b = box(o)
    o.data.transform(Matrix.Translation(-(a + b) / 2))
    d = b - a
    o.data.transform(Matrix.Diagonal((1.8 / d.x, 1.8 / d.y, 1.8 / d.z * min(1.0, 1.25 * d.z / max(d.x, d.y)), 1)))
    return o


def barriers():
    o = load("concrete_road_barrier_02", 1500)
    ground(o, 1.25)
    a, b = box(o)
    if b.y - a.y > b.x - a.x:
        o.data.transform(Matrix.Rotation(math.pi / 2, 4, "Z"))
        a, b = box(o)
    w = b.x - a.x
    return heap(o, [(-w * 0.98, 0.05, 0, 0.05, 0), (0.02, -0.04, 0, -0.03, 0), (w * 0.99, 0.10, 0.0, 0.10, 0.0)])


ROCKS = ["boulder_01", "namaqualand_boulder_03", "namaqualand_boulder_04"]
JOBS = {
    **{f"fels{i}": (lambda i=i: stone(ROCKS[i], 900)) for i in range(3)},
    **{f"brocken{i}": (lambda i=i: stone(ROCKS[i], 7000)) for i in range(3)},
    "reifenstapel": tyres,
    "faesser": lambda: drums("Barrel_01", 2),
    "faesser2": lambda: drums("barrel_03", 5),
    "betonwand": barriers,
    "planenwagen": lambda: single("covered_car", 7000, 1.0),
    "kanister": lambda: heap(single("metal_jerrycan", 1500, 1.15), [(-0.3, 0, 0, 0.2, 0), (0.0, 0.1, 0, -0.15, 0), (0.42, -0.1, 0.1, 1.2, 1.5)]),
    "stromerzeuger": lambda: single("portable_generator", 7000, 1.35),
    "munitionskiste": lambda: heap(single("old_military_crate", 1800, 1.1), [(0, 0, 0, 0.1, 0), (0.05, 0.02, 0.40, -0.12, 0), (0.95, 0.35, 0, 0.9, 0)]),
    "holzkiste": lambda: heap(single("wooden_crate_02", 1500, 1.3), [(0, 0, 0, 0.1, 0), (0.75, 0.1, 0, 0.0, 0), (0.3, 0.05, 0.60, 0.4, 0)]),
    "stamm": lambda: single("dead_tree_trunk_02", 4500, 1.0),
}
for name in only or JOBS:
    save(JOBS[name](), name)
