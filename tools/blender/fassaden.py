"""Fassadenteile von Poly Haven (CC0, siehe QUELLEN.md) in eigene Bauten einsetzen: Fenster, Türen, Gesimse, Rollläden, Feuertreppen.

Die Teile kommen in das Bauteil "zier" mit eigenen Bildkoordinaten; UV.x trägt die Lage im Bildstapel assets/flaechen/fassade_*
(tools/fotos.py, FASSADE), gezeichnet wird mit shaders/fassade.gdshader. Lage 31 ist Fensterglas.
"""
import bmesh
import bpy
import glob
import math
import os
from mathutils import Matrix, Vector

ROOT = os.environ.get("SALZGRUND_ASSETS", "D:/DevCache/assets/polyhaven")
KITS = {"wohn": "modular_urban_apartments_facade", "werk": "modular_factory_facade", "treppe": "modular_fire_escape", "tor": "rollershutter_door", "laden": "rollershutter_window_01",
        "laden3": "rollershutter_window_03", "klima": "exterior_aircon_unit", "kasten": "utility_box_01"}
# Material der Vorlage: Lage im Stapel, Viertel des Bildes (Spalte, Zeile) oder None für das ganze
LAYERS = {
    "modular_urban_apartments_facade_objects": (0, None), "modular_urban_apartments_facade_trim_02": (1, None), "modular_urban_apartments_facade_trim_01": (2, None),
    "modular_factory_facade_windows": (3, None), "utility_box_01": (4, (0, 0)), "exterior_aircon_unit_rusted_01": (4, (1, 0)), "modular_fire_escape_01": (4, (0, 1)), "modular_fire_escape_02": (4, (1, 1)),
    "rollershutter_door_graffiti": (5, None), "rollershutter_window_01_graffiti": (6, None), "rollershutter_window_03": (7, (0, 0)), "rollershutter_door": (7, (1, 0)),
    "modular_factory_facade_doors": (7, (0, 1)), "modular_factory_facade_brick_doors": (7, (0, 1)), "rollershutter_window_03_graffiti": (7, (1, 1)), "modular_factory_facade_trim_01": (8, None),
}
GLASS = 31


class Fassade:
    def __init__(self, k):
        self.k, self.src, self.holes = k, {}, {}

    def kit(self, name):
        if name not in self.src:
            old = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=glob.glob(f"{ROOT}/{KITS[name]}/*.gltf")[0])
            got = {}
            for o in set(bpy.data.objects) - old:
                if o.type == "MESH":
                    M = o.matrix_world.copy()
                    M.translation = (0, 0, 0)
                    me = o.data.copy()
                    me.transform(M)
                    key = o.name.split(".0")[0]
                    got[key.replace(KITS[name] + "_", "") if KITS[name].startswith("modular") else key] = me
                bpy.data.objects.remove(o)
            self.src[name] = got
        return self.src[name]

    def box(self, kit, name):
        co = [v.co for v in self.kit(kit)[name].vertices]
        return [min(c[i] for c in co) for i in range(3)], [max(c[i] for c in co) for i in range(3)]

    def hole(self, name):
        """Öffnung der zugehörigen Wand: Rand der Wandfläche, der nicht am Außenrand liegt. (x0, x1, y0, y1)"""
        if name not in self.holes:
            bm = bmesh.new()
            bm.from_mesh(self.kit(name[0])["wall_" + name[1]])
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
            lo = [min(v.co[i] for v in bm.verts) for i in range(3)]
            hi = [max(v.co[i] for v in bm.verts) for i in range(3)]
            pts = [v.co for e in bm.edges if len(e.link_faces) == 1 for v in e.verts if lo[0] + 0.02 < v.co.x < hi[0] - 0.02 and lo[2] + 0.02 < v.co.z < hi[2] - 0.02]
            y0, y1 = min(p.z for p in pts), max(p.z for p in pts)
            if name[1].startswith("door") or "tall" in name[1]:
                y0 = 0.0
            if "tall_large_02" in name[1]:
                y1 = 3.0
            self.holes[name] = (min(p.x for p in pts), max(p.x for p in pts), y0, y1)
            print("OEFFNUNG", name[1], [round(v, 2) for v in self.holes[name]], flush=True)
            bm.free()
        return self.holes[name]

    def put(self, kit, name, pos, ry=0, scale=(1, 1, 1), anchor=(0, 0, 0), faces=0, skip=()):
        """Teil name mit dem Punkt anchor (Blenderkoordinaten des Teils) auf pos (Spiel) setzen; ry = 0 schaut nach +z. scale: Breite, Tiefe, Höhe."""
        k = self.k
        me = self.kit(kit)[name]
        M = Matrix.Translation(k.V(*pos)) @ k.rot(0, ry, 0) @ Matrix.Diagonal((*scale, 1)) @ Matrix.Translation(-Vector(anchor))
        total = sum(len(p.vertices) - 2 for p in me.polygons)
        old, k.GROUP = k.GROUP, "zier"
        for i, m in enumerate(me.materials):
            stuff = m.name.split(".0")[0]
            glass = "glass" in stuff
            if stuff in skip or not glass and stuff not in LAYERS:
                continue
            layer, cell = (GLASS, None) if glass else LAYERS[stuff]
            bm = bmesh.new()
            bm.from_mesh(me)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != i], context="FACES")
            if not bm.faces:
                bm.free()
                continue
            if faces and faces < total and not glass:
                bm = self.less(bm, faces / total)
            uv = bm.loops.layers.uv.active
            for f in bm.faces:
                for c in f.loops:
                    u, v = c[uv].uv
                    if cell:
                        u, v = (min(max(u, 0.004), 0.996) + cell[0]) / 2, 1 - (min(max(1 - v, 0.004), 0.996) + cell[1]) / 2
                    c[uv].uv = (u, v)
            bm.transform(M)
            ob = k.add(bm, "lack", 40, False)
            ob["mat"] = layer
            while len(ob.data.uv_layers) > 1:
                ob.data.uv_layers.remove(ob.data.uv_layers[-1])
            ob.data.uv_layers[0].name = "Bild"
        k.GROUP = old

    def less(self, bm, ratio):
        me = bpy.data.meshes.new("t")
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("t", me)
        bpy.context.collection.objects.link(o)
        mod = o.modifiers.new("d", "DECIMATE")
        mod.ratio = ratio
        out = bmesh.new()
        out.from_mesh(bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())))
        bpy.data.objects.remove(o)
        return out


class Wall:
    """Eine Außenwand: pos = Mitte des Fußes, ry wie bei ruins.wall, out = -1, wenn draußen auf der Rückseite liegt."""

    def __init__(self, F, pos, ry, t, out=1, top=None):
        self.F, self.pos, self.ry, self.t, self.out, self.top = F, pos, ry, t, out, top
        self.face = ry if out > 0 else ry + 180

    def at(self, x, y, off=0.0):
        """Punkt auf der Außenfläche; off weiter nach draußen."""
        a, f = math.radians(self.ry), math.radians(self.face)
        q = self.t / 2 + off
        return (self.pos[0] + x * math.cos(a) + math.sin(f) * q, self.pos[1] + y, self.pos[2] - x * math.sin(a) + math.cos(f) * q)

    def whole(self, x0, x1, y):
        return not self.top or min(self.top(x0 + (x1 - x0) * i / 6) for i in range(7)) >= y

    def window(self, art, hole, force=False):
        """Fenster oder Tür eines Bausatzes in die Öffnung einpassen."""
        x0, x1, y0, y1 = hole
        if not force and not self.whole(x0 - 0.1, x1 + 0.1, y1 + 0.15):
            return
        h = self.F.hole(art)
        s = ((x1 - x0) / (h[1] - h[0]), 1.0, (y1 - y0) / max(h[3] - h[2], 0.1))
        self.F.put(art[0], art[1], self.at((x0 + x1) / 2, y0), self.face, s, ((h[0] + h[1]) / 2, 0, h[2]), 640 if art[0] == "wohn" else 420)

    def shut(self, kit, name, hole, off=0.06):
        """Rollladen mit Kasten vor die Öffnung."""
        x0, x1, y0, y1 = hole
        lo, hi = self.F.box(kit, name)
        self.F.put(kit, name, self.at((x0 + x1) / 2, y0, off), self.face, ((x1 - x0 + 0.12) / (hi[0] - lo[0]), 1, (y1 - y0 + 0.1) / (hi[2] - lo[2])), ((lo[0] + hi[0]) / 2, hi[1], lo[2]))

    def run(self, kit, name, y, x0, x1, high=1.0, deep=1.0, faces=0, gaps=(), need=None):
        """Gesims aus 3-m-Stücken von x0 bis x1; gaps: ausgesparte Bereiche, need: nur, wo die Mauer bis hier hinauf steht."""
        cuts = [x0]
        for a, b in sorted(gaps):
            cuts += [a, b]
        cuts.append(x1)
        for a, b in zip(cuts[::2], cuts[1::2]):
            n = max(1, round((b - a) / 3))
            for i in range(n):
                p, q = a + (b - a) * i / n, a + (b - a) * (i + 1) / n
                if b - a < 0.05 or need is not None and not self.whole(p, q, need):
                    continue
                right = q if self.out > 0 else p
                self.F.put(kit, name, self.at(right, y), self.face, ((q - p) / 3, deep, high), faces=faces)

    def hang(self, kit, name, x, y, faces=0, off=0.0, scale=(1, 1, 1), anchor=None):
        """Kleinteil an die Wand: Rückseite auf die Außenfläche."""
        lo, hi = self.F.box(kit, name)
        self.F.put(kit, name, self.at(x, y, off), self.face, scale, anchor or ((lo[0] + hi[0]) / 2, hi[1], lo[2]), faces)

    def stair(self, x, y, storey, floors, bottom=True):
        """Feuertreppe: je Stockwerk Podest, Geländer und Treppe, unten die hängende Leiter. y = Höhe des untersten Podests."""
        s = storey / 4.0
        back = 0.77
        for i in range(floors):
            q = self.at(x, y + i * storey)
            self.F.put("treppe", "platform_middle", q, self.face, (1, 1, 1), (0, 0.69 - 0.08, 0.07), 700)
            self.F.put("treppe", "railing_middle", q, self.face, (1, 1, 1), (0, 0.69 - 0.33, -0.64), 620)
            if i < floors - 1:
                self.F.put("treppe", "stairs", q, self.face, (1, 1, s), (0, back + 0.38, -2.4 + 0.02), 1900)
        if bottom:
            self.F.put("treppe", "ladder_bottom", self.at(x + 1.9 * self.out, y + 0.9), self.face, (1, 1, 0.62), (0, 0.6, 2.9), 300)
