extends Arena
## Roter Canyon: Tafelberge und Felsbögen, dazwischen ein Ring aus Staubpisten, ein Kreuz durch die Mitte und ein Plateau mit zwei Auffahrten.

const PLATEAU := Rect2(-46, -44, 30, 28)
const TOP := 6.2
## Modell, Ort, Drehung, Größe
const MESAS := [
	["tafel0", Vector2(33, 31), 20.0, 0.92], ["tafel1", Vector2(-32, 34), 110.0, 1.0], ["tafel2", Vector2(36, -34), -30.0, 0.8],
	["tafel2", Vector2(-82, 78), 40.0, 0.95], ["tafel1", Vector2(84, 74), 200.0, 1.15], ["tafel0", Vector2(82, -80), 75.0, 1.1], ["tafel1", Vector2(-86, -82), 300.0, 1.05]]
const ARCHES := [["bogen0", Vector2(6.5, 31), 6.0, 1.0], ["bogen1", Vector2(63, -3), 84.0, 1.0], ["bogen0", Vector2(-3, -62), 96.0, 0.95]]


func mood() -> Dictionary:
	return {
		"fog": Color("bd9a80"), "density": 0.0024, "ambient": 0.95, "exposure": 1.0, "saturation": 0.88,
		"sun": Color("ffd2a0"), "power": 2.5, "angle": Vector3(-24, 118, 0),
		"low": Vector3(0.86, 0.58, 0.38), "mid": Vector3(0.50, 0.50, 0.52), "high": Vector3(0.14, 0.24, 0.37), "halo": Vector3(1.0, 0.55, 0.22), "photo": "wolken", "tone": Color(1.03, 1.0, 0.96, 0.95), "gain": 1.25, "haze": 7.0,
		"storm_fog": Color("8a4a2c"),
		"light": Color("a8745a"), "dark": Color("885640"), "used": Color("76493a"), "slope": Color("85503c"), "salty": 0.0, "piste": 1.0, "grass": 0.7,
		"rock_light": Color("b56f50"), "rock_dark": Color("844736"), "rock_pale": Color("c79a78"), "dust": Color("a97a5e"),
	}


func plan() -> void:
	start = [Vector2(92, 26), Vector2(90, -34), Vector2(38, 90), Vector2(-16, 94), Vector2(-52, 86), Vector2(-94, 26), Vector2(-94, -26), Vector2(-38, -92), Vector2(18, -94), Vector2(48, -88)]
	flats = [Vector3(0, 0, 14), Vector3(-86, 2, 13)]
	for m: Array in MESAS:
		flats.append(Vector3(m[1].x, m[1].y, 9))
	for a: Array in ARCHES:
		flats.append(Vector3(a[1].x, a[1].y, 12))
	var ring := PackedVector2Array()
	for i in 49:
		var a := TAU * i / 48.0
		ring.append(Vector2.from_angle(a) * ring_at(a))
	var cross := PackedVector2Array()
	for i in 13:
		cross.append(Vector2(cross_x(-60.0 + i * 10.0), -60.0 + i * 10.0))
	var c := Color(0.72, 0.42, 0.26, 0.6)
	lines = [[ring, 6.0, c], [cross, 5.0, c], [PackedVector2Array([Vector2(-60, 2), Vector2(60, 2)]), 5.0, c]]
	var mid := PLATEAU.get_center()
	lines.append([PackedVector2Array([mid - Vector2(9, 0), mid + Vector2(9, 0)]), 20.0, Color(0.62, 0.3, 0.18, 0.75)])


static func ring_at(a: float) -> float:
	return 62.0 + 4.0 * sin(a * 3.0 + 0.6) + 2.5 * sin(a * 5.0)


static func cross_x(z: float) -> float:
	return 7.0 * sin(z / 24.0)


func relief(x: float, z: float) -> float:
	var h := noise.get_noise_2d(x, z) * 3.6 + 0.3
	h = level(h, x, z)
	# Pisten liegen etwas tiefer als ihr Rand
	h -= 0.35 * paved(x, z)
	# Plateau mit senkrechten Kanten, Auffahrten nach Westen und Norden
	var q := (Vector2(x, z) - PLATEAU.get_center()).abs() - PLATEAU.size * 0.5
	var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) + noise.get_noise_2d(x * 3.0, z * 3.0) * 1.6
	var up := smoothstep(2.2, -0.6, d)
	var mid := PLATEAU.get_center()
	up = maxf(up, clampf(1.0 - (PLATEAU.position.x + 2.0 - x) / 22.0, 0.0, 1.0) * smoothstep(8.5, 5.5, absf(z - mid.y - 4.0)) * float(x < mid.x))
	up = maxf(up, clampf(1.0 - (PLATEAU.position.y + 2.0 - z) / 22.0, 0.0, 1.0) * smoothstep(8.5, 5.5, absf(x - mid.x - 4.0)) * float(z < mid.y))
	h = lerpf(h, TOP + noise.get_noise_2d(x, z) * 0.7, up)
	return h + smoothstep(WALL - 10.0, WALL + 2.0, rim_of(x, z)) * (2.2 + 2.4 * noise.get_noise_2d(x * 3.0, z * 3.0))


func paved(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var way := smoothstep(7.5, 4.0, absf(p.length() - ring_at(p.angle())))
	if p.length() < 64.0:
		way = maxf(way, smoothstep(6.5, 3.4, absf(x - cross_x(z))))
		way = maxf(way, smoothstep(6.5, 3.4, absf(z - 2.0 - 3.0 * sin(x / 19.0))))
	return way * 0.9


func open_at(p: Vector3) -> bool:
	return paved(p.x, p.z) < 0.1 and not PLATEAU.grow(4.0).has_point(Vector2(p.x, p.z)) and absf(height(p.x + 2.0, p.z) - height(p.x - 2.0, p.z)) < 1.6


func bare(p: Vector3) -> bool:
	return paved(p.x, p.z) > 0.25


func furnish() -> void:
	_cliffs()
	_rocks()
	_plateau()
	_camp()
	_scatter()
	_plants()
	_stones(40, 130)


## Fels mit dem Material der Klippen; die Kollision kommt aus der groben Fassung.
func _rock(name: String, xf: Transform3D, hard := true) -> Array:
	if not _wall:
		_wall = _stone("cliff", look)
		_wall.set_shader_parameter("dust", look.dust)
	var mi := MeshInstance3D.new()
	mi.mesh = Models.mesh(name)
	mi.material_override = _wall
	mi.transform = xf
	add_child(mi)
	if hard:
		var f := Models.mesh(name + "_k").get_faces()
		for i in f.size():
			f[i] = xf * f[i]
		var s := ConcavePolygonShape3D.new()
		s.set_faces(f)
		s.backface_collision = true
		return [mi, _shape(s, Transform3D.IDENTITY)]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return [mi]


var _wall: ShaderMaterial
var arch: Array = []  # der Bogen, der einstürzt: Netz und Körper
## Seine Trümmer: Ort neben der Bogenmitte, Größe
const RUBBLE := [[Vector2(-9.0, 0.5), 1.7], [Vector2(9.0, -0.5), 1.7], [Vector2(-5.0, 3.5), 1.1], [Vector2(5.0, -3.6), 1.15], [Vector2(-4.4, -4.4), 0.9], [Vector2(5.2, 4.2), 0.95], [Vector2(0.4, -6.4), 1.0], [Vector2(-0.6, 6.6), 0.85]]


func event_text() -> String:
	return "FUNK: Der Felsbogen im Süden bricht – nicht drunter durch!"


func event_warn(game: Node3D) -> void:
	var a: Vector2 = ARCHES[0][1]
	Fx.marker(game.fx, _ground(a.x, a.y) + Vector3(0, 0.3, 0), 10.0, EVENT_WARN, Color("ff5a2a"))


func event_begin(game: Node3D) -> void:
	var a: Vector2 = ARCHES[0][1]
	var mid := _ground(a.x, a.y)
	if arch.size() > 1 and is_instance_valid(arch[0]):
		arch[0].queue_free()
		arch[1].queue_free()
		arch.resize(1)
	if game.time - event_at < 1.0:
		dust_at(mid + Vector3(0, 7, 0), 9.0, game)
		Sfx.at("crash", mid, 6.0, 0.4)
	for i in RUBBLE.size():
		var s: float = RUBBLE[i][1]
		var off: Vector2 = RUBBLE[i][0]
		var body := CylinderShape3D.new()
		body.radius = 1.9 * s
		body.height = 3.4 * s
		var to := Transform3D(Basis(Vector3.UP, i * 1.7) * Basis.from_scale(Vector3(2.5, 2.1, 2.2) * s), _ground(a.x + off.x, a.y + off.y) + Vector3(0, 0.3 * s, 0))
		var from := to
		from.origin = mid + Vector3(off.x * 0.8, 9.0 - absf(off.x) * 0.45, off.y * 0.25)
		var node := Models.node("brocken%d" % (i % 3), to)
		node.material_override = _wall
		_fall(node, from, to, i * 0.07, 0.75 + 0.05 * (i % 4), body, 2.1 * s, Vector3(1.6, 0, 1.1))


func event_tick(t: float, _dt: float, game: Node3D) -> void:
	if t < 0.0 and randf() < 0.07:
		var a: Vector2 = ARCHES[0][1]
		Fx.debris(game.fx, _ground(a.x, a.y) + Vector3(randf_range(-6, 6), 8.0, randf_range(-2, 2)), 3, look.rock_light, 3.0, true)


func _rocks() -> void:
	for m: Array in MESAS:
		_rock(m[0], Transform3D(Basis(Vector3.UP, deg_to_rad(m[2])) * Basis.from_scale(Vector3.ONE * m[3]), Vector3(m[1].x, 0.0, m[1].y)))
		keep.append(Vector3(m[1].x, m[1].y, {"tafel0": 17.0, "tafel1": 13.0, "tafel2": 21.0}[m[0]] * m[3]))
	for a: Array in ARCHES:
		var made := _rock(a[0], Transform3D(Basis(Vector3.UP, deg_to_rad(a[2])) * Basis.from_scale(Vector3.ONE * a[3]), Vector3(a[1].x, 0.0, a[1].y)))
		if arch.is_empty():
			arch = made
		keep.append(Vector3(a[1].x, a[1].y, 16))
		pickup_spots.append(_ground(a[1].x, a[1].y) + Vector3(0, 1.2, 0))
	# Ferne Tafelberge hinter der Kante
	for i in 11:
		var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / 11.0
		var p := Vector2.from_angle(a) * rng.randf_range(165, 235)
		var s := rng.randf_range(1.7, 2.7)
		_rock("tafel%d" % (i % 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(s, s * rng.randf_range(0.9, 1.4), s)), Vector3(p.x, -3, p.y)), false)
	# Nadeln, wo die Pisten Kurven machen
	for t in [[Vector2(-14, 44), 1.7], [Vector2(48, 58), 2.0], [Vector2(-66, 44), 1.8], [Vector2(54, -66), 1.6], [Vector2(18, -26), 1.5], [Vector2(-52, -70), 1.9]]:
		var p := _ground(t[0].x, t[0].y) - Vector3(0, 0.6, 0)
		var s: float = t[1]
		var mi := Models.node("nadel%d" % (rng.randi() % 2), Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(s, s * 1.25, s)), p))
		mi.material_override = _wall
		add_child(mi)
		_round(1.8 * s, 9.0 * s, p)
		keep.append(Vector3(p.x, p.z, 5))


func _plateau() -> void:
	var mid := PLATEAU.get_center()
	var tower := _ground(mid.x + 9, mid.y + 8)
	add_child(Models.node("wachturm", _at(tower, Vector3(0, 130, 0))))
	_block(Vector3(3.8, 9, 3.8), _at(tower + Vector3(0, 4.2, 0)))
	for t in [[7, -7, 20], [-6, 9, -70]]:
		_barricade(_ground(mid.x + t[0], mid.y + t[1]), t[2])
	_drum(_ground(mid.x - 9, mid.y - 9))
	for t in [Vector2(0, 0), Vector2(8, -2), Vector2(-7, 4), Vector2(3, -9)]:
		pickup_spots.append(_ground(mid.x + t.x, mid.y + t.y) + Vector3(0, 1.2, 0))


func _camp() -> void:
	keep.append(Vector3(-86, 2, 15))
	for t in [[Vector2(-95, -4), 80.0], [Vector2(-94, 11), 110.0]]:
		_model("huette", _at(_ground(t[0].x, t[0].y), Vector3(0, t[1], 0)), {"lack": "c4622a", "lack2": "3f8088"}, [[Vector3(6.2, 3.4, 5.2), Vector3(0, 1.5, 0)]])
	var w := _ground(-82, -8)
	add_child(Models.node("windpumpe", _at(w, Vector3(0, 60, 0))))
	_block(Vector3(2.6, 9, 2.6), _at(w + Vector3(0, 4, 0)))
	rotor = Node3D.new()
	rotor.transform = _at(w, Vector3(0, 60, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 9.4, -0.62))
	rotor.add_child(Models.node("windrotor"))
	add_child(rotor)
	_fire(_ground(-86, 4))
	_model("tanklaster", _at(_ground(-80, 14), Vector3(0, 35, 0)), {"lack": "9a4a2c", "lack2": "6a6f62"}, [[Vector3(2.8, 2.8, 11), Vector3(0, 1.3, 0)]])
	pickup_spots.append_array([_ground(-88, -2) + Vector3(0, 1.2, 0), _ground(-84, 9) + Vector3(0, 1.2, 0)])
	# Sprungschanzen am Rand der Pisten
	for t in [[Vector2(18, 13), 60.0], [Vector2(-20, 14), -50.0], [Vector2(74, 40), 190.0], [Vector2(-74, -46), 20.0], [Vector2(32, 72), 100.0]]:
		var xf := _at(_ground(t[0].x, t[0].y) + Vector3(0, 1.3, 0), Vector3(16, t[1], 0))
		_model("rampe", xf, {}, [[Vector3(6, 0.5, 11), Vector3(0, -0.05, 0)]])
		keep.append(Vector3(t[0].x, t[0].y, 13))


func _scatter() -> void:
	_junk(9, ["faesser2", "stamm", "stamm", "munitionskiste", "holzkiste", "kanister", "planenwagen"])
	for i in 16:
		var p := free_spot(5.5)
		if p == Vector3.INF:
			continue
		var s := rng.randf_range(0.7, 1.5)
		var mi := Models.node("brocken%d" % (i % 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(2.6, 2.3, 2.2) * s), p + Vector3(0, 0.6 * s, 0)), {"stein": "a5674b"})
		add_child(mi)
		_round(2.0 * s, 3.8 * s, p)
	for i in 6:
		var p := free_spot(5.0)
		if p != Vector3.INF:
			_wreck(i, _at(p, Vector3(0, rng.randf() * 360.0, 0)))
	for i in 7:
		var p := free_spot(5.5)
		if p != Vector3.INF:
			_crate(p + Vector3(0, 1.3, 0), rng.randf_range(0, 180), ["7c3a26", "4d5654", "8a6a30"][i % 3])
	for i in 14:
		var p := free_spot(4.0)
		if p != Vector3.INF:
			_drum(p)
	for i in 5:
		var p := free_spot(4.5)
		if p != Vector3.INF:
			_tyres(p)
	for i in 5:
		var p := free_spot(5.0)
		if p != Vector3.INF:
			_barricade(p, rng.randf() * 180.0)
	for i in 14:
		var p := free_spot(3.0)
		if p != Vector3.INF:
			pickup_spots.append(p + Vector3(0, 1.2, 0))
	# Auf den Pisten liegt das meiste
	for i in 10:
		var a := TAU * (i + 0.5) / 10.0
		var q := Vector2.from_angle(a) * ring_at(a)
		pickup_spots.append(_ground(q.x, q.y) + Vector3(0, 1.2, 0))
	for t in [Vector2(cross_x(-24), -24), Vector2(cross_x(16), 16), Vector2(-30, -1), Vector2(30, 5), Vector2(0, 2)]:
		pickup_spots.append(_ground(t.x, t.y) + Vector3(0, 1.2, 0))


func _plants() -> void:
	# Kakteen brechen, wenn man hineinfährt
	for i in 26:
		var p := free_spot(2.6)
		if p == Vector3.INF:
			continue
		var s := rng.randf_range(0.7, 1.25)
		_prop(Models.mesh("kaktus%d" % (i % 2), {"holz": ["5d6b3c", "54643c"][i % 2]}), p, rng.randf() * 360.0, Vector3(0.8, 4.6, 0.8), Vector3(0, 2.2, 0), 6.0, "kaktus")
		props[-1].node.get_child(0).scale = Vector3.ONE * s
	var tiles := {}
	for i in (110 if mobile else 260):
		var p := Vector3(rng.randf_range(-104, 104), 0, rng.randf_range(-104, 104))
		if paved(p.x, p.z) > 0.2 or PLATEAU.grow(3.0).has_point(Vector2(p.x, p.z)):
			continue
		p.y = height(p.x, p.z) - 0.05
		var s := rng.randf_range(0.7, 1.7)
		var key := Vector2i(floori(p.x / 52.0), floori(p.z / 52.0))
		if not tiles.has(key):
			tiles[key] = [] as Array[Transform3D]
		tiles[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(s, s * rng.randf_range(0.7, 1.0), s)), p))
	for t in tiles.values():
		_many(Models.mesh("busch", {"gras": "8a7d4c"}), t, 95.0)
