extends Arena
## Salzschlucht: Klippen ringsum, in der Mitte eine Schlucht mit Stahlbrücke, dazu ein eingestürzter Highway, Raffinerie, Schrottplatz und Siedlung.

const ROAD_X := 52.0
const ROAD_Y := 6.9  # Fahrbahnhöhe des Highways
const RAMPS := [[Vector2(-30, 24), 90.0], [Vector2(20, -34), -90.0], [Vector2(80, -30), 20.0], [Vector2(-52, -18), 200.0], [Vector2(26, 40), -70.0]]


func plan() -> void:
	start = [Vector2(88, 4), Vector2(78, 62), Vector2(30, 88), Vector2(-24, 88), Vector2(-86, 34), Vector2(-92, -8), Vector2(-40, -88), Vector2(16, -90), Vector2(82, -58), Vector2(-90, 78)]
	for z in range(-64, 65, 16):
		flats.append(Vector3(ROAD_X, z, 13))
	flats.append_array([Vector3(-66, -58, 27), Vector3(-46, 54, 24), Vector3(84, 32, 15), Vector3(-31, -6, 7), Vector3(13, -6, 7)])
	for r in RAMPS:
		flats.append(Vector3(r[0].x, r[0].y, 9))
	var gorge := PackedVector2Array()
	for i in 19:
		var z := -108.0 + i * 12.0
		gorge.append(Vector2(channel_x(z), z))
	lines = [[gorge, 9.0, Color(0.55, 0.3, 0.16, 0.6)], [PackedVector2Array([Vector2(ROAD_X, -50), Vector2(ROAD_X, 50)]), 6.0, Color(0.6, 0.58, 0.52, 0.55)]]


static func channel_x(z: float) -> float:
	return -6.0 + 16.0 * sin(z / 34.0)


func relief(x: float, z: float) -> float:
	var h := noise.get_noise_2d(x, z) * 3.4 + 0.4
	h += 6.0 * smoothstep(24.0, 6.0, Vector2(x + 70, z - 8).length())
	h = level(h, x, z)
	h -= 5.0 * smoothstep(17.0, 5.0, absf(x - channel_x(z)))
	# Schutthalde am Fuß der Klippen
	return h + smoothstep(WALL - 10.0, WALL + 2.0, rim_of(x, z)) * (2.2 + 2.4 * noise.get_noise_2d(x * 3.0, z * 3.0))


func open_at(p: Vector3) -> bool:
	return absf(p.x - channel_x(p.z)) >= 15.0


func bare(p: Vector3) -> bool:
	return absf(p.x - ROAD_X) < 6.0 and absf(p.z) < 52.0


## Felssturz: Abstand von der Ostwand, Größe und Versatz der Brocken auf der Piste zwischen Klippe und Highway.
const ROCKS := [[97.0, 2.3, 1.0], [90.0, 1.7, -2.0], [84.0, 2.1, 1.5], [77.5, 1.6, -1.0], [71.5, 1.9, 1.0]]


func event_text() -> String:
	return "FUNK: Felssturz an der Ostwand – weg da!"


func event_warn(game: Node3D) -> void:
	for r in ROCKS:
		Fx.marker(game.fx, _ground(r[0], -8.0 + r[2]) + Vector3(0, 0.3, 0), 2.0 * r[1], EVENT_WARN + 1.5, Color("ff5a2a"))


func event_begin(_game: Node3D) -> void:
	for i in ROCKS.size():
		var r: Array = ROCKS[i]
		var s: float = r[1]
		var body := CylinderShape3D.new()
		body.radius = 2.0 * s
		body.height = 3.8 * s
		var to := Transform3D(Basis(Vector3.UP, i * 2.1) * Basis.from_scale(Vector3(2.6, 2.0, 2.3) * s), _ground(r[0], -8.0 + r[2]) + Vector3(0, 0.3 * s, 0))
		var from := to
		from.origin = Vector3(118.0 + i * 2.0, 34.0 + i * 1.5, -8.0 + r[2] * 3.0)
		_fall(Models.node("brocken%d" % (i % 3), to, {"stein": ["857061", "8d6a52", "766557"][i % 3]}), from, to, i * 0.35, 1.5 + i * 0.22, body, 2.2 * s, Vector3(0, 0, 9.0))


func event_tick(t: float, _dt: float, game: Node3D) -> void:
	# Vorher rieselt es schon
	if t < 0.0 and randf() < 0.05:
		Fx.debris(game.fx, Vector3(106, 20, randf_range(-14, -2)), 3, look.rock_light, 4.0, true)


func furnish() -> void:
	for r in ROCKS:
		keep.append(Vector3(r[0], -8.0 + r[2], 2.4 * r[1]))
	_cliffs()
	_highway()
	_refinery()
	_scrapyard()
	_camp()
	_bridge()
	_ramps()
	_pylons()
	_scatter()
	_stones()


## Highway auf Stelzen: Auffahrt, zwei Platten, sechs Meter Lücke, zwei Platten, Abfahrt.
func _highway() -> void:
	keep.append_array([Vector3(ROAD_X, -56, 12), Vector3(ROAD_X, -38, 11), Vector3(ROAD_X, -20, 11), Vector3(ROAD_X, -4, 11), Vector3(ROAD_X, 12, 11), Vector3(ROAD_X, 28, 11), Vector3(ROAD_X, 44, 11), Vector3(ROAD_X, 58, 12)])
	for s: float in [-1.0, 1.0]:
		var turn := 0.0 if s < 0.0 else 180.0
		# Von innen nach außen: Bruchplatte (Kante leicht angehoben), gerade Platte, zwei Platten Rampe
		_deck("fahrbahn_bruch", Vector3(ROAD_X, ROAD_Y + 0.35, s * 9.0), Vector3(-3.4, turn, 0))
		_deck("fahrbahn", Vector3(ROAD_X, ROAD_Y, s * 21.0), Vector3(0, turn, 0))
		var tilt := rad_to_deg(asin(ROAD_Y / 25.0))
		for i in 2:
			var along := 6.15 + i * 12.0
			_deck("fahrbahn", Vector3(ROAD_X, ROAD_Y - sin(deg_to_rad(tilt)) * along + 0.02, s * (27.0 + cos(deg_to_rad(tilt)) * along - 0.1)), Vector3(-tilt, turn, 0))
		for z in [6.5, 15.0, 27.0]:
			var p := Vector3(ROAD_X, 0.0, s * z)
			var top := ROAD_Y - 1.25 + (0.1 if z < 10.0 else 0.0)
			add_child(Models.node("pfeiler", _at(Vector3(p.x, top - 5.85, p.z))))
			_block(Vector3(1.9, 6, 1.3), _at(Vector3(p.x, 2.4, p.z)))
		add_child(Models.node("laterne", _at(Vector3(ROAD_X - 5.6 * s, height(ROAD_X, s * 58.0), s * 56.0), Vector3(0, 90.0 * s + 90.0, 5))))
	add_child(Models.node("wrack2", _at(Vector3(ROAD_X + 2.8, ROAD_Y, 20.0), Vector3(0, 24, 0)), Models.junk(5)))
	_block(Vector3(1.8, 1.4, 4.4), _at(Vector3(ROAD_X + 2.8, ROAD_Y + 0.7, 20.0), Vector3(0, 24, 0)))
	pickup_spots.append_array([Vector3(ROAD_X, ROAD_Y + 1.2, -20), Vector3(ROAD_X - 2.5, ROAD_Y + 1.2, 22), Vector3(ROAD_X, 1.4, 0), Vector3(ROAD_X, 1.4, -21), Vector3(ROAD_X, 1.4, 21)])


func _refinery() -> void:
	keep.append(Vector3(-66, -58, 27))
	var paint := [{"lack": "9a8f7c", "lack2": "7c3a24"}, {"lack": "7d857f", "lack2": "8a6a2c"}, {"lack": "8c5a3c", "lack2": "5a4a3e"}]
	var at := [Vector2(-82, -72), Vector2(-64, -78), Vector2(-86, -50)]
	for i in 3:
		var p := _ground(at[i].x, at[i].y)
		add_child(Models.node("tank", _at(p, Vector3(0, i * 130, 0)), paint[i]))
		_round(6.1, 9.0, p + Vector3(0, 4.2, 0))
	var c := _ground(-64, -58)
	add_child(Models.node("kolonne", _at(c), {"lack": "8a8c86", "lack2": "8f3a22"}))
	_round(2.6, 20.0, c + Vector3(0, 9.0, 0))
	_round(0.5, 26.0, c + Vector3(-3.1, 12.0, -2.4))
	var fire := Fx.flame(3.2, 46 if not mobile else 26)
	fire.position = c + Vector3(-3.1, 27.2, -2.4)
	add_child(fire)
	flare = OmniLight3D.new()
	flare.light_color = Color("ff8a3a")
	flare.omni_range = 42.0
	flare.position = c + Vector3(-3.1, 28.5, -2.4)
	add_child(flare)
	for t in [[Vector2(-50, -66), 90.0], [Vector2(-52, -46), 40.0], [Vector2(-74, -40), 100.0]]:
		var p := _ground(t[0].x, t[0].y)
		var xf := _at(p, Vector3(0, t[1], 0))
		add_child(Models.node("rohrbruecke", xf, {"lack": "6d5a3a"}))
		for z in [-6.5, 0.0, 6.5]:
			for x in [-2.6, 2.6]:
				_block(Vector3(0.5, 5.4, 0.5), xf * Transform3D(Basis.IDENTITY, Vector3(x, 2.4, z)))
		pickup_spots.append(xf * Vector3(0, 1.2, 0))
	pickup_spots.append(_ground(-73, -61) + Vector3(0, 1.2, 0))
	for p2 in [Vector2(-56, -70), Vector2(-74, -66), Vector2(-60, -50)]:
		_drum(_ground(p2.x, p2.y))


func _scrapyard() -> void:
	keep.append(Vector3(-46, 54, 25))
	var cols := ["a8321f", "2f6f8f", "d0a028", "3f7a58", "c4622a", "7fa9a6"]
	var rows := [[-60, 44, 10], [-60, 52, -8], [-60, 60, 6], [-49, 40, 96], [-40, 40, 84], [-46, 54, 20], [-35, 50, 4], [-35, 58, -12], [-46, 68, 92], [-55, 70, 80]]
	for i in rows.size():
		var r: Array = rows[i]
		var p := _ground(r[0], r[1])
		var xf := _at(p, Vector3(0, r[2], 0))
		add_child(Models.node(["schrottstapel", "schrottstapel2"][i % 2], xf, {"lack": cols[i % 6], "lack2": cols[(i * 2 + 1) % 6], "weiss": cols[(i + 3) % 6], "warn": cols[(i * 5 + 2) % 6]}))
		_block(Vector3(1.9, 2.8, 4.6), xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.3, 0)))
	var tp := _ground(-66, 72)
	add_child(Models.node("wachturm", _at(tp, Vector3(0, -40, 0))))
	_block(Vector3(3.8, 9, 3.8), _at(tp + Vector3(0, 4.2, 0)))
	var q := _at(_ground(-30, 66), Vector3(0, 60, 0))
	add_child(Models.node("tanklaster", q, {"lack": "8a8f8c", "lack2": "7c3a24"}))
	_block(Vector3(2.8, 2.8, 11), q * Transform3D(Basis.IDENTITY, Vector3(0, 1.3, 0)))
	for t in [Vector2(-52, 48), Vector2(-41, 62), Vector2(-54, 62)]:
		_tyres(_ground(t.x, t.y))
	for b in [[-28, 44, 50], [-66, 36, -40]]:
		_barricade(_ground(b[0], b[1]), b[2])
	for t in [Vector2(-43, 46), Vector2(-54, 56), Vector2(-40, 70)]:
		pickup_spots.append(_ground(t.x, t.y) + Vector3(0, 1.2, 0))
	_fire(_ground(-48, 60.5))


func _camp() -> void:
	keep.append(Vector3(85, 32, 17))
	for t in [[Vector2(92, 24), -70.0], [Vector2(94, 38), -110.0], [Vector2(80, 44), 170.0]]:
		var xf := _at(_ground(t[0].x, t[0].y), Vector3(0, t[1], 0))
		add_child(Models.node("huette", xf, {"lack": "3f8088", "lack2": "b5432a"}))
		_block(Vector3(6.2, 3.4, 5.2), xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 0)))
	var w := _ground(74, 24)
	add_child(Models.node("windpumpe", _at(w, Vector3(0, 30, 0))))
	_block(Vector3(2.6, 9, 2.6), _at(w + Vector3(0, 4, 0)))
	rotor = Node3D.new()
	rotor.transform = _at(w, Vector3(0, 30, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 9.4, -0.62))
	rotor.add_child(Models.node("windrotor"))
	add_child(rotor)
	_fire(_ground(84, 31))
	_barricade(_ground(72, 36), 80)
	pickup_spots.append(_ground(87, 28) + Vector3(0, 1.2, 0))
	pickup_spots.append(_ground(82, 36) + Vector3(0, 1.2, 0))


## Stahlbrücke über die Schlucht, unten bleibt Platz zum Durchfahren.
func _bridge() -> void:
	var cx := channel_x(-6.0)
	var xf := _at(Vector3(cx, 0.75, -6))
	keep.append_array([Vector3(cx - 24, -6, 9), Vector3(cx + 24, -6, 9)])
	add_child(Models.node("bruecke", xf, {"lack": "6e4a34"}))
	_block(Vector3(38, 0.7, 8), xf * Transform3D(Basis.IDENTITY, Vector3(0, -0.35, 0)))
	for s: float in [-1.0, 1.0]:
		_block(Vector3(36, 5.0, 0.4), xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.5, s * 4.0)))
		var ramp := _at(Vector3(cx + s * 21.4, 0.42, -6), Vector3(0, 0, -s * 8.0))
		_block(Vector3(5.4, 0.3, 7.4), ramp * Transform3D(Basis.IDENTITY, Vector3(0, -0.13, 0)))
		var plate := Models.node("rampe", ramp * Transform3D(Basis(Vector3.UP, PI / 2.0) * Basis.from_scale(Vector3(1.2, 0.3, 0.5)), Vector3(0, -0.05, 0)))
		add_child(plate)
	pickup_spots.append(Vector3(cx, 1.9, -6))


func _ramps() -> void:
	for t in RAMPS:
		var p := _ground(t[0].x, t[0].y) + Vector3(0, 1.3, 0)
		var xf := _at(p, Vector3(16, t[1], 0))
		add_child(Models.node("rampe", xf))
		_block(Vector3(6, 0.5, 11), xf * Transform3D(Basis.IDENTITY, Vector3(0, -0.05, 0)))
		keep.append(Vector3(t[0].x, t[0].y, 15))


func _pylons() -> void:
	var tops: Array[Transform3D] = []
	var line := [Vector2(98, -92), Vector2(30, -60), Vector2(-34, -30), Vector2(-98, 4)]
	for i in line.size():
		var p := _ground(line[i].x, line[i].y)
		var lean := Vector3(0, 26, 0) if i != 1 else Vector3(3, 26, -5)
		var xf := _at(p, lean)
		add_child(Models.node("mast", xf))
		_block(Vector3(3.6, 12, 3.6), xf * Transform3D(Basis.IDENTITY, Vector3(0, 5, 0)))
		keep.append(Vector3(line[i].x, line[i].y, 7))
		tops.append(xf)
	var k := MeshKit.new()
	for i in tops.size() - 1:
		for a in [Vector3(-4.6, 13.4, 0), Vector3(4.6, 13.4, 0), Vector3(-3.6, 17.0, 0), Vector3(3.6, 17.0, 0)]:
			if i == 1 and a.x > 0.0:
				continue  # gerissene Leitung
			var from: Vector3 = tops[i] * a
			var to: Vector3 = tops[i + 1] * a
			var last := from
			for q in range(1, 13):
				var f := q / 12.0
				var next := from.lerp(to, f) - Vector3(0, 5.5 * 4.0 * f * (1.0 - f), 0)
				k.rod(last, next, 0.05, Color("1c1c1c"), 4)
				last = next
	var mi := MeshInstance3D.new()
	mi.mesh = k.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _scatter() -> void:
	_junk(11, ["faesser2", "kanister", "holzkiste", "stamm", "stamm", "munitionskiste", "stromerzeuger", "planenwagen"])
	for i in 13:
		var p := free_spot(6.5)
		if p == Vector3.INF:
			continue
		var s := rng.randf_range(0.8, 1.7)
		var kind := i % 3
		var name: String = ["nadel0", "nadel1", "brocken%d" % (i / 3 % 3)][kind]
		var grow := Vector3(s, s * rng.randf_range(0.8, 1.2), s) if kind < 2 else Vector3(2.6, 1.7, 2.1) * s
		add_child(Models.node(name, Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(grow), p), {"stein": ["857061", "8d6a52", "766557"][i % 3]}))
		_round(1.8 * s if kind < 2 else 2.0 * s, 7.0 * s if kind < 2 else 3.6 * s, p)
	for i in 9:
		var p := free_spot(4.0)
		if p != Vector3.INF:
			var s := rng.randf_range(0.8, 1.3)
			add_child(Models.node("baum%d" % (i % 2), Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * s), p), {"holz": "5a4a3a"}))
			_round(0.35, 5.0, p + Vector3(0, 2, 0))
	for i in 7:
		var p := free_spot(5.0)
		if p != Vector3.INF:
			var xf := _at(p, Vector3(0, rng.randf() * 360.0, 0))
			_wreck(i, xf)
	var paint: Array[String] = ["5e4636", "7c3a26", "8a6a30", "4d5654", "5a3a34"]
	for i in 14:
		var p := free_spot(5.5)
		if p == Vector3.INF:
			continue
		var rot := rng.randf_range(0, 180)
		_crate(p + Vector3(0, 1.3, 0), rot, paint[rng.randi() % paint.size()])
		if rng.randf() < 0.35:
			_crate(p + Vector3(0, 3.9, 0), rot + rng.randf_range(-12, 12), paint[rng.randi() % paint.size()])
	for i in 15:
		var p := free_spot(4.0)
		if p != Vector3.INF:
			_drum(p)
	for i in 6:
		var p := free_spot(4.5)
		if p != Vector3.INF:
			_tyres(p)
	for i in 6:
		var p := free_spot(5.0)
		if p != Vector3.INF:
			_barricade(p, rng.randf() * 180.0)
	for i in 24:
		var p := free_spot(4.0)
		if p != Vector3.INF:
			pickup_spots.append(p + Vector3(0, 1.2, 0))
	# In der Schlucht liegt mehr, dafür kommt man schlecht wieder heraus
	for z in [-74.0, -44.0, -22.0, 12.0, 36.0, 62.0, 84.0]:
		pickup_spots.append(Vector3(channel_x(z), height(channel_x(z), z) + 1.2, z))
