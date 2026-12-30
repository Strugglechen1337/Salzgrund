"""Fremde Wagen (CC BY 4.0 und CC0, siehe QUELLEN.md) als Karosserie: laden, einpassen, in abnehmbare Teile zerlegen.

Die Vorlagen liegen nicht im Repo. Ordner über SALZGRUND_WAGEN angeben, Dateien heißen dort NAME.glb.
Flächen mit eigenem Bild behalten ihre Bildkoordinaten: finish() in models.py legt sie um 2 verschoben in die zweite UV-Ebene.
"""
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

SRC = os.environ.get("SALZGRUND_WAGEN", "D:/DevCache/assets/autos/vorlagen")


class Vorlage:
    """place(p) rechnet einen Punkt der Vorlage in Spielkoordinaten um (x rechts, y hoch, vorne -z)."""

    def __init__(self, k, name, place, by_stuff=False):
        self.k, self.place = k, place
        old = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=f"{SRC}/{name}.glb")
        new = [o for o in bpy.data.objects if o not in old]
        self.obs = {}
        for o in new:
            if o.type != "MESH":
                continue
            me = o.data.copy()
            me.transform(o.matrix_world)
            n = bpy.data.objects.new(o.name, me)
            n["von"] = o.parent.name if o.parent else o.name
            n["stoff"] = me.materials[0].name if me.materials else ""
            bpy.context.collection.objects.link(n)
            for v in me.vertices:
                v.co = k.V(*place(v.co))
            self.obs[n.name] = n
        for o in new:
            bpy.data.objects.remove(o)
        if by_stuff:
            # Netze mit mehreren Stoffen auftrennen, je Stoff ein Stück
            for o in list(self.obs.values()):
                for i, m in list(enumerate(o.data.materials))[1:]:
                    order = iter([p.material_index for p in o.data.polygons])
                    self.split(o, lambda *_: next(order) == i)["stoff"] = m.name
        for o in self.obs.values():
            if o.data.has_custom_normals:
                bpy.context.view_layer.objects.active = o
                bpy.ops.object.select_all(action="DESELECT")
                o.select_set(True)
                bpy.ops.mesh.customdata_custom_splitnormals_clear()

    def by(self, key):
        """Netze, deren Eltern- oder Stoffname key enthält."""
        return [o for o in self.obs.values() if key in o["von"] or key in o["stoff"] or key == o.name]

    def pos(self, v):
        """Blender -> Spielkoordinaten über Grund"""
        return v.x, v.z + self.k.OFF, -v.y

    def take(self, o, mat, group="rumpf", tile=None, faces=None, smooth=38.0):
        """Netz übernehmen. tile = (u0, v0, Breite, Höhe) im gemeinsamen Bild (v von oben), None = ohne Bild."""
        k = self.k
        me = o.data
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0004)
        bm.to_mesh(me)
        bm.free()
        n = len(me.polygons)
        if faces and n > faces:
            mod = o.modifiers.new("d", "DECIMATE")
            mod.ratio = faces / n
            new = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
            o.modifiers.clear()
            o.data = me = new
        if tile and me.uv_layers:
            uv = me.uv_layers[0]
            for p in me.polygons:
                c = [uv.data[i].uv.copy() for i in p.loop_indices]
                # Kacheln außerhalb des Bildes zurückholen
                du, dv = (math.floor(sum(q[a] for q in c) / len(c)) for a in (0, 1))
                for i, q in zip(p.loop_indices, c):
                    u, v = min(1, max(0, q.x - du)), 1 - min(1, max(0, q.y - dv))
                    uv.data[i].uv = (tile[0] + u * tile[2] + 2, 1 - (tile[1] + v * tile[3] + 2))
            uv.name = "Bild"
            while len(me.uv_layers) > 1:
                me.uv_layers.remove(me.uv_layers[-1])
        else:
            while me.uv_layers:
                me.uv_layers.remove(me.uv_layers[0])
        for p in me.polygons:
            p.use_smooth = True
        me.set_sharp_from_angle(angle=math.radians(smooth))
        o["mat"] = k.IDS.index(mat)
        o["teil"] = group
        k.parts.append(o)
        return o

    def split(self, o, test, name="stueck"):
        """Alle Flächen, für die test(x, y, z, nx, ny, nz) gilt, in ein eigenes Netz verschieben."""
        a, b = bmesh.new(), bmesh.new()
        a.from_mesh(o.data)
        b.from_mesh(o.data)
        a.normal_update()
        hit = set()
        for f in a.faces:
            n = f.normal
            if test(*self.pos(f.calc_center_median()), n.x, n.z, -n.y):
                hit.add(f.index)
        a.faces.ensure_lookup_table()
        b.faces.ensure_lookup_table()
        bmesh.ops.delete(a, geom=[f for f in a.faces if f.index in hit], context="FACES")
        bmesh.ops.delete(b, geom=[f for f in b.faces if f.index not in hit], context="FACES")
        me = o.data.copy()
        b.to_mesh(me)
        a.to_mesh(o.data)
        a.free()
        b.free()
        n = bpy.data.objects.new(name, me)
        for key in ("von", "stoff"):
            n[key] = o[key]
        bpy.context.collection.objects.link(n)
        self.obs[n.name] = n
        return n

    def inside(self, o, shape, name="stueck", wide=(-9, 9)):
        """Alles herauslösen, was von der Seite gesehen in der Umrisslinie [(z, y), ...] liegt; die Kanten werden sauber eingezogen."""
        ends = list(zip(shape, shape[1:] + shape[:1]))
        for (z0, y0), (z1, y1) in ends:
            bm = bmesh.new()
            bm.from_mesh(o.data)
            near = []
            for f in bm.faces:
                q = [self.pos(v.co) for v in f.verts]
                if max(c[2] for c in q) >= min(z0, z1) - 0.02 and min(c[2] for c in q) <= max(z0, z1) + 0.02 and max(c[1] for c in q) >= min(y0, y1) - 0.02 and min(c[1] for c in q) <= max(y0, y1) + 0.02:
                    near.append(f)
            geom = list({g for f in near for g in (*f.verts, *f.edges)}) + near
            bmesh.ops.bisect_plane(bm, geom=geom, dist=0.0005, plane_co=self.k.V(0, y0, z0), plane_no=Vector((0, -(y1 - y0), -(z1 - z0))))
            bm.to_mesh(o.data)
            bm.free()

        def test(x, y, z, *_):
            hit = False
            for (z0, y0), (z1, y1) in ends:
                if (y0 > y) != (y1 > y) and z < (z1 - z0) * (y - y0) / (y1 - y0) + z0:
                    hit = not hit
            return hit and wide[0] < abs(x) < wide[1]
        return self.split(o, test, name)

    def move(self, o, fn):
        """Jeden Punkt in Spielkoordinaten umrechnen."""
        for v in o.data.vertices:
            v.co = self.k.V(*fn(*self.pos(v.co)))

    def slice(self, o, point, normal):
        """Entlang einer Ebene (Spielkoordinaten) Kanten einziehen, damit split() sauber trennt."""
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=0.0005, plane_co=self.k.V(*point), plane_no=Vector((normal[0], -normal[2], normal[1])))
        bm.to_mesh(o.data)
        bm.free()

    def bore(self, o, r, x, y, z, wide=0.7):
        """Radlauf ausbohren; die Netze sind offen, darum lochtolerant."""
        k = self.k
        tool = k.cyl("dunkel", r, wide, (x, y, z), (0, 0, 90), 40, 0.0001)
        mod = o.modifiers.new("b", "BOOLEAN")
        mod.operation, mod.object, mod.solver, mod.use_hole_tolerant = "DIFFERENCE", tool, "EXACT", True
        me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        # Offene Netze hinterlassen Splitter: nichts darf danach weiter reichen als vorher
        lo, hi = ([f(v.co[i] for v in o.data.vertices) for i in range(3)] for f in (min, max))
        bm = bmesh.new()
        bm.from_mesh(me)
        cx, cy = k.V(x, y, z).y, k.V(x, y, z).z
        stray = [v for v in bm.verts if any(v.co[i] < lo[i] - 0.004 or v.co[i] > hi[i] + 0.004 for i in range(3))
                 or (abs(v.co.x - x) < wide / 2 - 0.01 and math.hypot(v.co.y - cx, v.co.z - cy) < r - 0.01)]
        bmesh.ops.delete(bm, geom=stray, context="VERTS")
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(abs(math.hypot(v.co.y - cx, v.co.z - cy) - r) < 0.004 for v in f.verts)], context="FACES")
        bm.to_mesh(me)
        bm.free()
        o.modifiers.clear()
        o.data = me
        k.parts.remove(tool)
        bpy.data.objects.remove(tool)

    def islands(self, o):
        """Zusammenhängende Stücke als [(Flächennummern, unten, oben)] in Spielkoordinaten."""
        bm = bmesh.new()
        bm.from_mesh(o.data)
        keys, root = {}, list(range(len(bm.faces)))

        def find(i):
            while root[i] != i:
                root[i] = root[root[i]]
                i = root[i]
            return i
        for f in bm.faces:
            for v in f.verts:
                q = tuple(round(c, 3) for c in v.co)
                if q in keys:
                    root[find(f.index)] = find(keys[q])
                keys[q] = f.index
        groups = {}
        for f in bm.faces:
            g = groups.setdefault(find(f.index), [[], [9e9] * 3, [-9e9] * 3])
            g[0].append(f.index)
            for v in f.verts:
                for i, c in enumerate(self.pos(v.co)):
                    g[1][i] = min(g[1][i], c)
                    g[2][i] = max(g[2][i], c)
        bm.free()
        return list(groups.values())

    def pick(self, o, test, name="stueck"):
        """Ganze Stücke, für die test(unten, oben, Flächenzahl) gilt, in ein eigenes Netz verschieben."""
        want = set()
        for faces, lo, hi in self.islands(o):
            if test(lo, hi, len(faces)):
                want.update(faces)
        order = iter(range(len(o.data.polygons)))
        return self.split(o, lambda *_: next(order) in want, name)


def wheel(k, name, tile, place, key, test=None):
    """Rad einer Vorlage auf Radius 1 und Breite 0,8 bringen, Außenseite nach +x."""
    s = Vorlage(k, name, place)
    o = s.by(key)[0]
    if test:
        o = s.pick(o, test)
    co = [v.co.copy() for v in o.data.vertices]
    lo, hi = Vector(map(min, zip(*co))), Vector(map(max, zip(*co)))
    c, d = (lo + hi) / 2, hi - lo
    M = Matrix.Diagonal((0.8 / d.x, 2 / d.y, 2 / d.z, 1)) @ Matrix.Translation(-c)
    o.data.transform(M)
    if not tile:
        # Ohne Bild trennt der Radius Felge und Gummi
        s.take(s.split(o, lambda x, y, z, *_: math.hypot(y, z) < 0.57), "felge")
    s.take(o, "gummi", tile=tile)
