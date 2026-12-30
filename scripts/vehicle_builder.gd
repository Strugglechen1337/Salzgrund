class_name VehicleBuilder
## Setzt Aufbau, abnehmbare Teile und Räder zusammen. Vorne ist -Z, Ursprung ist die Mitte des Aufbaus.

# Radius, Breite, Radmitten
const WHEELS := [
	[0.38, 0.26, [Vector3(-0.77, 0, -1.325), Vector3(0.77, 0, -1.325), Vector3(-0.77, 0, 1.135), Vector3(0.77, 0, 1.135)]],
	[0.48, 0.31, [Vector3(-0.82, 0, -1.458), Vector3(0.82, 0, -1.458), Vector3(-0.82, 0, 1.21), Vector3(0.82, 0, 1.21)]],
	[0.46, 0.33, [Vector3(-0.87, 0, -1.70), Vector3(0.87, 0, -1.70), Vector3(-0.87, 0, 1.35), Vector3(0.87, 0, 1.35)]],
	[0.56, 0.38, [Vector3(-0.87, 0, -2.1), Vector3(0.87, 0, -2.1), Vector3(-0.87, 0, 1.08), Vector3(0.87, 0, 1.08), Vector3(-0.87, 0, 2.2), Vector3(0.87, 0, 2.2)]],
	[0.40, 0.32, [Vector3(-0.83, 0, -1.363), Vector3(0.83, 0, -1.363), Vector3(-0.84, 0, 1.285), Vector3(0.84, 0, 1.285)]],
	[0.46, 0.34, [Vector3(-0.77, 0, -1.4), Vector3(0.77, 0, -1.4), Vector3(-0.96, 0, 1.35), Vector3(0.96, 0, 1.35)]],
	[0.40, 0.30, [Vector3(-0.81, 0, -1.344), Vector3(0.81, 0, -1.344), Vector3(-0.82, 0, 1.173), Vector3(0.82, 0, 1.173)]],
	[0.50, 0.38, [Vector3(-0.96, 0, -1.65), Vector3(0.96, 0, -1.65), Vector3(-0.96, 0, 0.25), Vector3(0.96, 0, 0.25), Vector3(-0.96, 0, 1.48), Vector3(0.96, 0, 1.48)]],
	[0.42, 0.34, [Vector3(0.0, 0, -1.48), Vector3(-0.82, 0, 1.18), Vector3(0.82, 0, 1.18)]],
	[0.42, 0.30, [Vector3(-0.80, 0, -1.26), Vector3(0.80, 0, -1.26), Vector3(-0.80, 0, 1.26), Vector3(0.80, 0, 1.26)]],
	[0.42, 0.34, [Vector3(-0.77, 0, -1.20), Vector3(0.77, 0, -1.20), Vector3(-0.80, 0, 1.19), Vector3(0.80, 0, 1.19)]],
	[0.64, 0.58, [Vector3(-0.92, 0, -1.71), Vector3(0.92, 0, -1.71), Vector3(-0.92, 0, 1.18), Vector3(0.92, 0, 1.18)]],
	[0.48, 0.32, [Vector3(-0.82, 0, -1.36), Vector3(0.82, 0, -1.36), Vector3(-0.82, 0, 1.36), Vector3(0.82, 0, 1.36)]],
	[0.43, 0.34, [Vector3(-0.88, 0, -1.02), Vector3(0.88, 0, -1.02), Vector3(-0.88, 0, 0.14), Vector3(0.88, 0, 0.14), Vector3(-0.88, 0, 1.30), Vector3(0.88, 0, 1.30)]],
]
const WHEEL := ["rad", "rad", "rad", "rad", "rad2", "rad_kojote", "rad2", "rad", "rad_kojote", "rad", "rad2", "rad", "rad", "rad_kette"]
## Wagen mit eigenen Bildern (tools/wagen_bilder.py)
const PICTURE := {2: "glutofen", 11: "mammut", 12: "geier", 13: "maulwurf"}
## Wo die Teile des Ausbaus sitzen: Motor, Dach, Raketenrohre, Ramme, Turboflaschen
const FITTINGS: Array[Array] = [
	[Vector3(0, 0.08, -1.42), Vector3(0, 0.62, 0.2), Vector3(0, 0.12, 0.35), Vector3(0, -0.2, -2.24), Vector3(0, 0.62, 0.78)],
	[Vector3(0, 0.14, -1.55), Vector3(0, 0.62, -0.3), Vector3(0, 0.22, 0.3), Vector3(0, -0.2, -2.35), Vector3(0, 0.62, 0.2)],
	[Vector3(0, 0.36, -1.75), Vector3(0, 1.12, -0.7), Vector3(0, 0.36, 0.55), Vector3(0, -0.24, -2.45), Vector3(0, 0.92, 1.75)],
	[Vector3(0, 0.16, -2.15), Vector3(0, 1.42, -0.75), Vector3(0, 0.62, 0.4), Vector3(0, -0.28, -3.15), Vector3(0, 0.62, 1.7)],
	[Vector3(0, 0.08, 1.3), Vector3(0, 0.34, 0.22), Vector3(0, 0.05, 0.05), Vector3(0, -0.3, -2.2), Vector3(0, 0.06, 1.85)],
	[Vector3(0, 0.1, 1.4), Vector3(0, 0.68, 0.2), Vector3(0, 0.12, 0.1), Vector3(0, -0.2, -2.1), Vector3(0, 0.1, 1.5)],
	[Vector3(0, -0.08, -1.42), Vector3(0, 0.36, 0.35), Vector3(0, 0.06, 0.2), Vector3(0, -0.36, -2.52), Vector3(0, 0.33, 0.9)],
	[Vector3(0, 0.14, -1.55), Vector3(0, 0.88, 0.22), Vector3(0, 0.34, 0.52), Vector3(0, -0.22, -2.68), Vector3(0, 0.44, 1.78)],
	[Vector3(0, 0.18, 1.22), Vector3(0, 0.58, 0.28), Vector3(0, 0.08, 0.25), Vector3(0, -0.18, -1.82), Vector3(0, 0.2, 1.48)],
	[Vector3(0, 0.06, -1.42), Vector3(0, 0.62, 0.2), Vector3(0, 0.1, 0.2), Vector3(0, -0.32, -2.42), Vector3(0, 0.2, 1.75)],
	[Vector3(0, 0.2, -1.42), Vector3(0, 0.62, 0.2), Vector3(0, 0.1, 0.2), Vector3(0, -0.34, -2.2), Vector3(0, 0.3, 1.6)],
	[Vector3(0, 0.42, -2.35), Vector3(0, 0.98, -1.35), Vector3(0, 0.55, 0.9), Vector3(0, -0.3, -3.7), Vector3(0, 0.98, -0.75)],
	[Vector3(0, 0.22, -1.5), Vector3(0, 1.1, -0.05), Vector3(0, 0.2, 0.9), Vector3(0, -0.3, -2.5), Vector3(0, 0.12, 0.75)],
	[Vector3(0, 0.62, -0.75), Vector3(0, 1.05, 0.7), Vector3(0, 0.28, 0.3), Vector3(0, -0.35, -2.6), Vector3(0, 1.05, 1.4)],
]
static var _kits := {}


const PITCH := 0.17  # Länge eines Kettenglieds
const PHASES := 6
static var _chains: Array[Mesh] = []


## Die Kette einer Seite in sechs Stellungen, je ein Sechstel Glied weiter. vehicle.gd wechselt sie im Takt der Fahrt,
## so läuft die Kette ohne zusätzliche Rechenarbeit.
static func chains(kind: int) -> Array[Mesh]:
	if _chains.is_empty():
		var spec: Array = WHEELS[kind]
		var front: float = spec[2][0].z
		var back: float = spec[2][4].z
		var r: float = spec[0] - 0.06
		var line := back - front
		var arc := PI * r
		var count := roundi((line + arc) * 2.0 / PITCH)
		var step := (line + arc) * 2.0 / count
		var link: Mesh = Models.parts("kettenglied")[0][1]
		for p in PHASES:
			var st := SurfaceTool.new()
			for i in count:
				var s := fposmod((i + float(p) / PHASES) * step, (line + arc) * 2.0)
				var at := Vector3.ZERO
				var turn := 0.0
				# Oben nach vorn, um das vordere Rad, unten zurück, um das hintere Rad
				if s < line:
					at = Vector3(0, r, back - s)
				elif s < line + arc:
					turn = (s - line) / r
					at = Vector3(0, cos(turn) * r, front - sin(turn) * r)
				elif s < line * 2.0 + arc:
					turn = PI
					at = Vector3(0, -r, front + s - line - arc)
				else:
					turn = PI + (s - line * 2.0 - arc) / r
					at = Vector3(0, cos(turn) * r, back - sin(turn) * r)
				st.append_from(link, 0, Transform3D(Basis(Vector3.RIGHT, -turn) * Basis.from_scale(Vector3(0.52, 1.0, step)), at))
			_chains.append(st.commit())
	return _chains


## Alle fest verschraubten Teile des Ausbaus zu einem Netz verschmolzen: kostet nur einen Zeichenaufruf je Wagen.
static func _kit(kind: int, ups: Array) -> Mesh:
	var step := func(what: int) -> int: return (int(ups[what]) + 1) / 2  # Stufe 1, 3 und 5 sieht man
	var list: Array[Array] = []
	var scale := clampf(Data.VEHICLES[kind].size.x / 1.9, 0.9, 1.2)
	var add := func(name: String, at: Vector3, yaw := 0.0) -> void:
		list.append([Models.parts(name)[0][1], Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), at)])
	var spots: Array = FITTINGS[kind]
	if step.call(Garage.MOTOR) > 0:
		add.call("ausbau_motor%d" % mini(2, step.call(Garage.MOTOR)), spots[0], PI if Data.VEHICLES[kind].engine == 1 else 0.0)
	if step.call(Garage.ROHRE) > 0:
		add.call("ausbau_rohre%d" % step.call(Garage.ROHRE), spots[2])
	if step.call(Garage.TURBO) > 0:
		add.call("ausbau_turbo%d" % mini(2, step.call(Garage.TURBO)), spots[4], PI * 0.5)
	for p in Models.parts("fahrzeug%d" % kind):
		# a1 Gitter weicht auf Stufe 5 den Sehschlitzen
		if p[0][0] == "a" and ups[Garage.PANZER] >= int(p[0][1]) and not (p[0] == "a1_gitter" and ups[Garage.PANZER] >= 5):
			list.append([p[1], Transform3D.IDENTITY])
	if list.is_empty():
		return null
	var key := str(kind, list)
	if not _kits.has(key):
		var st := SurfaceTool.new()
		for e in list:
			st.append_from(e[0], 0, e[1])
		_kits[key] = st.commit()
	return _kits[key]


## Liefert {"root", "wheels", "steer", "radius", "body", "parts"}. Teile heißen Zone + Stufe + Name, z. B. "v2_haube".
static func build(kind: int, paint := 0, extra := 0, ups: Array = [], skin := {}, art := PackedByteArray()) -> Dictionary:
	var root := Node3D.new()
	# Mit der Panzerung weicht der Lack rohem, rostigem Stahl
	var own: bool = skin.get("on", false)
	var raw: float = [0.0, 0.08, 0.2, 0.36, 0.55, 0.8][ups[Garage.PANZER]] * (0.0 if own and skin.w == 0 else (0.35 if own else 1.0)) if not ups.is_empty() else 0.0
	var look := {"raw": raw}
	if PICTURE.has(kind):
		look.bild = PICTURE[kind]
	var mat := Models.material(Livery.look(kind, paint, skin).merged(look), Data.VEHICLES[kind].size * 0.5, not own)
	if own:
		var tex := Livery.texture(art)
		mat.set_shader_parameter("has_art", tex != null)
		mat.set_shader_parameter("art", tex)
		mat.set_shader_parameter("art_low", Livery.low(kind))
		mat.set_shader_parameter("art_high", Livery.high(kind))
	var rims := {"felge": skin.c[3]} if own else {}
	var parts: Array[Dictionary] = []
	var body: MeshInstance3D
	for p in Models.parts("fahrzeug%d" % kind):
		var mi := MeshInstance3D.new()
		mi.mesh = p[1]
		mi.material_override = mat
		if p[0][0] == "a":
			mi.free()
			continue
		root.add_child(mi)
		var zone := "vhlr".find(p[0][0])
		if p[0] == "rumpf" or zone < 0:
			body = mi
		else:
			parts.append({"name": p[0], "node": mi, "zone": zone, "level": int(p[0][1]), "on": true, "slack": 0.0, "rest": Transform3D.IDENTITY})
	var kit: MeshInstance3D
	var turret: MeshInstance3D
	if not ups.is_empty():
		var mesh := _kit(kind, ups)
		if mesh:
			kit = MeshInstance3D.new()
			kit.mesh = mesh
			kit.material_override = mat
			root.add_child(kit)
		if ups[Garage.DACH] > 0:
			# Eigenständiger Knoten: das Dachgeschütz schwenkt im Gefecht auf das erfasste Ziel
			var sc := clampf(Data.VEHICLES[kind].size.x / 1.9, 0.9, 1.2)
			turret = MeshInstance3D.new()
			turret.mesh = Models.parts("ausbau_dach%d" % ((ups[Garage.DACH] + 1) / 2))[0][1]
			turret.material_override = mat
			turret.transform = Transform3D(Basis.from_scale(Vector3.ONE * sc), FITTINGS[kind][1])
			root.add_child(turret)
		if ups[Garage.RAMME] > 0:
			var ram := MeshInstance3D.new()
			ram.mesh = Models.parts("ausbau_ramme%d" % ((ups[Garage.RAMME] + 1) / 2))[0][1]
			ram.material_override = mat
			ram.transform = Transform3D(Basis.from_scale(Vector3.ONE * clampf(Data.VEHICLES[kind].size.x / 1.9, 0.9, 1.2)), FITTINGS[kind][3])
			root.add_child(ram)
			parts.append({"name": "ramme", "node": ram, "zone": 0, "level": 3, "on": true, "slack": 0.0, "rest": ram.transform})
	if extra > 0:
		var e: Dictionary = Garage.EXTRAS[extra]
		var mi := MeshInstance3D.new()
		mi.mesh = Models.parts("extra%d" % extra)[0][1]
		mi.material_override = mat
		mi.transform = Transform3D(Basis.from_scale(Vector3.ONE * clampf(Data.VEHICLES[kind].size.x / 1.9, 0.92, 1.2)), Garage.MOUNTS[kind][e.at] + (Vector3(0, 0, 0.75) if e.at == "roof" and not ups.is_empty() and ups[Garage.DACH] > 0 else Vector3.ZERO))
		root.add_child(mi)
		parts.append({"name": "extra", "node": mi, "zone": e.zone, "level": e.level, "on": true, "slack": 0.0, "rest": mi.transform})
	var spec: Array = WHEELS[kind]
	var nodes: Array[Node3D] = []
	# Fahrwerk: ab Stufe 2 Geländereifen, ganz oben Stacheln an den Naben
	var tyre: int = ups[Garage.FAHRWERK] if not ups.is_empty() else 0
	var wide := 1.0 + 0.04 * tyre
	var wheel: String = "rad" if tyre >= 2 and WHEEL[kind] != "rad_kette" else WHEEL[kind]
	var single := wheel == "rad_kojote"  # Räder fremder Wagen haben nur eine Außenseite
	for p: Vector3 in spec[2]:
		var hub := Node3D.new()
		hub.position = p + Vector3(0, -Data.VEHICLES[kind].size.y * 0.5 - 0.1, 0)
		hub.rotation_order = EULER_ORDER_YXZ
		hub.add_child(Models.node(wheel, Transform3D(Basis(Vector3.UP, PI if single and p.x < 0.0 else 0.0) * Basis.from_scale(Vector3(spec[1] * wide / 0.8, spec[0], spec[0])), Vector3.ZERO), rims))
		if tyre >= 5 and wheel != "rad_kette":
			hub.get_child(0).add_child(Models.node("ausbau_dorn", Transform3D(Basis(Vector3.UP, 0.0 if p.x > 0.0 or single else PI), Vector3.ZERO)))
		root.add_child(hub)
		nodes.append(hub)
	var tracks: Array[MeshInstance3D] = []
	if WHEEL[kind] == "rad_kette":
		# Eigener Werkstoff: Der Staub des Wagens würde die Kette so hell färben wie den Boden darunter
		var belt := Models.material({"kette": kind}, Data.VEHICLES[kind].size * 0.5)
		belt.set_shader_parameter("low", -0.6)
		for s: float in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			mi.mesh = chains(kind)[0]
			mi.material_override = belt
			mi.position = Vector3(s * spec[2][1].x, -Data.VEHICLES[kind].size.y * 0.5 - 0.1, 0)
			root.add_child(mi)
			tracks.append(mi)
	return {"root": root, "wheels": nodes, "tracks": tracks, "steer": 0 if not tracks.is_empty() else (1 if nodes.size() == 3 else 2), "radius": spec[0], "body": body, "parts": parts, "kit": kit, "turret": turret, "mat": mat}
