"""Echtes Feuer: Blenders Gaslöser rechnet Flammen, Explosionen und Rauch, dieses Skript sichert die Gitter.

    blender --background --python tools/effects/sim.py -- <feuer|strahl|knall0|knall1> <Ordner> [Auflösung] [Bilder]
"""
import math
import os
import random
import sys

import bpy
import numpy as np

WHAT, OUT = sys.argv[sys.argv.index("--") + 1:][:2]
REST = sys.argv[sys.argv.index("--") + 3:]
RES = int(REST[0]) if REST else 96
BLAST = WHAT.startswith("knall")
FRAMES = int(REST[1]) if len(REST) > 1 else (58 if BLAST else 74)
WARM = {"feuer": 34, "strahl": 26}.get(WHAT, 0)
SEED = {"feuer": 7, "strahl": 5, "knall0": 11, "knall1": 29}[WHAT]
SIZE = {"feuer": (1.9, 1.9, 2.5), "strahl": (3.4, 1.6, 1.8)}.get(WHAT, (4.4, 3.6, 4.4))

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 30
scene.render.threads_mode = "FIXED"
scene.render.threads = 3
scene.frame_start, scene.frame_end = 1, WARM + FRAMES
rnd = random.Random(SEED)

bpy.ops.mesh.primitive_cube_add(size=1.0, location=(SIZE[0] / 2 if WHAT == "strahl" else 0, 0, SIZE[2] / 2))
domain = bpy.context.object
domain.scale = SIZE
bpy.ops.object.transform_apply(scale=True)
domain.modifiers.new("Fluid", "FLUID").fluid_type = "DOMAIN"
d = domain.modifiers["Fluid"].domain_settings
d.domain_type = "GAS"
d.resolution_max = RES
d.use_adaptive_domain = False
d.cache_type = "REPLAY"
d.cache_directory = os.path.join(OUT, "cache_" + WHAT)
d.cache_frame_start, d.cache_frame_end = 1, scene.frame_end
for side in ("front", "back", "left", "right", "top"):
    setattr(d, "use_collision_border_" + side, False)
d.use_collision_border_bottom = WHAT != "strahl"
d.use_dissolve_smoke = True
if WHAT == "feuer":
    d.alpha, d.beta, d.vorticity, d.burning_rate = 0.4, 1.5, 0.10, 0.36
    d.flame_smoke, d.flame_vorticity, d.dissolve_speed, d.time_scale = 0.7, 0.45, 26, 0.85
    d.flame_ignition, d.flame_max_temp = 1.4, 3.0
elif WHAT == "strahl":
    d.alpha, d.beta, d.vorticity, d.burning_rate = 0.2, 0.7, 0.15, 0.40
    d.flame_smoke, d.flame_vorticity, d.dissolve_speed = 0.8, 0.6, 12
    d.flame_ignition, d.flame_max_temp, d.timesteps_max = 1.4, 2.6, 6
else:
    d.alpha, d.beta, d.vorticity, d.burning_rate = 0.15, 1.5, 0.16, 0.30
    d.flame_smoke, d.flame_vorticity, d.dissolve_speed = 1.5, 0.65, 150
    d.flame_ignition, d.flame_max_temp, d.timesteps_max = 1.3, 2.6, 8


def source(x, y, z, r, kind, flat=1.0):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=(x, y, z), segments=20, ring_count=10)
    ball = bpy.context.object
    ball.scale.z = flat
    ball.modifiers.new("Fluid", "FLUID").fluid_type = "FLOW"
    f = ball.modifiers["Fluid"].flow_settings
    f.flow_behavior, f.flow_type = "INFLOW", kind
    f.surface_distance = 0.4
    f.use_initial_velocity = True
    f.temperature = 2.0
    return ball, f


def pulse(f, start, stop):
    for frame, on in ((1, start <= 1), (start, True), (stop, False)):
        f.use_inflow = on
        f.keyframe_insert("use_inflow", frame=frame)


if WHAT == "feuer":
    for x, y, r in [(0.0, 0.05, 0.20), (-0.34, 0.12, 0.13), (0.33, -0.10, 0.14), (0.14, 0.30, 0.11), (-0.16, -0.26, 0.12), (0.52, 0.16, 0.08), (-0.55, -0.08, 0.08)]:
        ball, f = source(x, y, 0.1, r, "FIRE", 0.35)
        f.velocity_coord = (0, 0, 0.35)
        for frame in range(1, scene.frame_end + 1, 5):
            f.fuel_amount = rnd.uniform(0.15, 1.5)
            f.keyframe_insert("fuel_amount", frame=frame)
            ball.location = (x + rnd.uniform(-0.09, 0.09), y + rnd.uniform(-0.09, 0.09), 0.1)
            ball.keyframe_insert("location", frame=frame)
elif WHAT == "strahl":
    ball, f = source(0.16, 0.0, 0.8, 0.10, "FIRE")
    for frame in range(1, scene.frame_end + 1, 5):
        f.fuel_amount = rnd.uniform(0.9, 1.6)
        f.keyframe_insert("fuel_amount", frame=frame)
        f.velocity_coord = (19, rnd.uniform(-0.9, 0.9), rnd.uniform(-0.8, 0.8))
        f.keyframe_insert("velocity_coord", frame=frame)
else:
    ball, f = source(0, 0, 0.5, 0.42, "BOTH")
    f.velocity_normal, f.velocity_coord, f.fuel_amount = 5.0, (0, 0, 1.5), 2.6
    f.density = 1.0
    pulse(f, 1, 5)
    for i in range(15):
        a, up = rnd.uniform(0, math.tau), rnd.uniform(-0.05, 1.0)
        flat = math.sqrt(1.0 - up * up)
        ball, f = source(math.cos(a) * flat * 0.4, math.sin(a) * flat * 0.4, 0.45 + up * 0.35, rnd.uniform(0.12, 0.24), "BOTH")
        v = rnd.uniform(6.0, 13.0)
        f.velocity_coord = (math.cos(a) * flat * v, math.sin(a) * flat * v, up * v * 0.85 + 1.0)
        f.fuel_amount = rnd.uniform(1.6, 3.0)
        f.density = rnd.uniform(0.7, 1.3)
        pulse(f, 1, rnd.randint(3, 6))

for frame in range(1, scene.frame_end + 1):
    scene.frame_set(frame)
    if frame <= WARM:
        continue
    now = domain.evaluated_get(bpy.context.evaluated_depsgraph_get()).modifiers["Fluid"].domain_settings
    nx, ny, nz = now.domain_resolution
    take = lambda name: np.array(getattr(now, name)[:], dtype=np.float32).reshape(nz, ny, nx)
    np.savez(os.path.join(OUT, "%s_%03d.npz" % (WHAT, frame - WARM - 1)), density=take("density_grid").astype(np.float16), flame=take("flame_grid").astype(np.float16))
    if frame % 15 == 0:
        print("BILD", WHAT, frame, nx, ny, nz, "Rauch %.2f Flamme %.2f" % (take("density_grid").max(), take("flame_grid").max()), flush=True)
