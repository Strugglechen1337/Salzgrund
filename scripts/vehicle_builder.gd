class_name VehicleBuilder
## Setzt Aufbau, abnehmbare Teile und Räder zusammen. Vorne ist -Z, Ursprung ist die Mitte des Aufbaus.

# Radius, Breite, Radmitten
const WHEELS := [
	[0.42, 0.27, [Vector3(-0.76, 0, -1.18), Vector3(0.76, 0, -1.18), Vector3(-0.76, 0, 1.2), Vector3(0.76, 0, 1.2)]],
	[0.5, 0.31, [Vector3(-0.80, 0, -1.3), Vector3(0.80, 0, -1.3), Vector3(-0.80, 0, 1.32), Vector3(0.80, 0, 1.32)]],
	[0.5, 0.33, [Vector3(-0.84, 0, -1.55), Vector3(0.84, 0, -1.55), Vector3(-0.84, 0, 1.5), Vector3(0.84, 0, 1.5)]],
	[0.62, 0.44, [Vector3(-1.05, 0, -2.05), Vector3(1.05, 0, -2.05), Vector3(-1.05, 0, 1.35), Vector3(1.05, 0, 1.35), Vector3(-1.05, 0, 2.62), Vector3(1.05, 0, 2.62)]],
	[0.42, 0.34, [Vector3(-0.84, 0, -1.32), Vector3(0.84, 0, -1.32), Vector3(-0.86, 0, 1.3), Vector3(0.86, 0, 1.3)]],
	[0.5, 0.34, [Vector3(-0.88, 0, -1.45), Vector3(0.88, 0, -1.45), Vector3(-0.88, 0, 1.3), Vector3(0.88, 0, 1.3)]],
]


## Liefert {"root", "wheels", "steer", "radius", "body", "parts"}. Teile heißen Zone + Stufe + Name, z. B. "v2_haube".
static func build(kind: int, paint := 0, extra := 0) -> Dictionary:
	var root := Node3D.new()
	var mat := Models.material(Garage.look(kind, paint), Data.VEHICLES[kind].size * 0.5)
	var parts: Array[Dictionary] = []
	var body: MeshInstance3D
	for p in Models.parts("fahrzeug%d" % kind):
		var mi := MeshInstance3D.new()
		mi.mesh = p[1]
		mi.material_override = mat
		root.add_child(mi)
		var zone := "vhlr".find(p[0][0])
		if p[0] == "rumpf" or zone < 0:
			body = mi
		else:
			parts.append({"node": mi, "zone": zone, "level": int(p[0][1]), "on": true, "slack": 0.0, "rest": Transform3D.IDENTITY})
	if extra > 0:
		var e: Dictionary = Garage.EXTRAS[extra]
		var mi := MeshInstance3D.new()
		mi.mesh = Models.parts("extra%d" % extra)[0][1]
		mi.material_override = mat
		mi.transform = Transform3D(Basis.from_scale(Vector3.ONE * clampf(Data.VEHICLES[kind].size.x / 1.9, 0.92, 1.2)), Garage.MOUNTS[kind][e.at])
		root.add_child(mi)
		parts.append({"node": mi, "zone": e.zone, "level": e.level, "on": true, "slack": 0.0, "rest": mi.transform})
	var spec: Array = WHEELS[kind]
	var nodes: Array[Node3D] = []
	for p: Vector3 in spec[2]:
		var hub := Node3D.new()
		hub.position = p + Vector3(0, -Data.VEHICLES[kind].size.y * 0.5 - 0.1, 0)
		hub.rotation_order = EULER_ORDER_YXZ
		hub.add_child(Models.node("rad", Transform3D(Basis.from_scale(Vector3(spec[1] / 0.8, spec[0], spec[0])), Vector3.ZERO)))
		root.add_child(hub)
		nodes.append(hub)
	return {"root": root, "wheels": nodes, "steer": 2, "radius": spec[0], "body": body, "parts": parts}
