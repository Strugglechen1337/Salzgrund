extends Arena
## Schiffsfriedhof: Ausgetrockneter Meeresboden mit zerbrochenem Rost-Frachter (befahrbarer Rumpf), Hafenkränen, Container-Gassen und alten Kaianlagen.

const TANK := Vector2(-15, 21)  # neben der Lücke im Rumpf: Die Mitte bleibt frei für Kanister und Fundstück


func mood() -> Dictionary:
	return {
		"fog": Color("bfb19c"), "density": 0.0028, "ambient": 0.98, "exposure": 1.0, "saturation": 0.96, "scrap": 0.45,
		"sun": Color("ffe4bc"), "power": 2.35, "angle": Vector3(-28, 152, 0),
		"low": Vector3(0.78, 0.68, 0.56), "mid": Vector3(0.46, 0.52, 0.56), "high": Vector3(0.14, 0.24, 0.34), "halo": Vector3(0.95, 0.68, 0.36),
		"photo": "schleier", "tone": Color(1.06, 1.01, 0.94, 0.8), "gain": 1.2, "haze": 6.5,
		"storm_fog": Color("7d6246"), "storm_every": 56.0,
		"light": Color("c7bca8"), "dark": Color("91826e"), "used": Color("584a3c"), "slope": Color("7c6b58"),
		"crust": Color("d0c8b8"), "salty": 1.45, "bedrock": 0.35, "grass": 0.15, "piste": 0.2,
		"rock_light": Color("9e8d78"), "rock_dark": Color("6e5d4c"), "rock_pale": Color("b8ad9c"), "dust": Color("b8a892"),
	}


var cargo: Array[Array] = []


func event_text() -> String:
	return "FUNK: Die Ladung auf dem Frachter rutscht!"


func event_warn(game: Node3D) -> void:
	for c in cargo:
		Fx.marker(game.fx, c[2].origin - Vector3(0, 1.0, 0), 4.0, EVENT_WARN + 1.0, Color("ff5a2a"))


func event_begin(_game: Node3D) -> void:
	for i in cargo.size():
		var body := BoxShape3D.new()
		body.size = Vector3(2.5, 2.6, 6.0)
		_fall(cargo[i][0], cargo[i][1], cargo[i][2], i * 0.8, 1.35, body, 3.4, Vector3(0, 0, 0), false)


## Erst wackelt es, dann rutscht es.
func event_tick(t: float, _dt: float, _game: Node3D) -> void:
	if t < 0.0 and t > -EVENT_WARN:
		for c in cargo:
			c[0].transform = c[1] * _at(Vector3.ZERO, Vector3(0, 0, sin(t * 9.0) * 1.6 * (1.0 + t / EVENT_WARN)))


func plan() -> void:
	edge = 1.5
	start = [Vector2(90, 14), Vector2(44, 90), Vector2(-28, 92), Vector2(-92, 34), Vector2(-92, -26), Vector2(-36, -92), Vector2(30, -90), Vector2(90, -52), Vector2(74, 72), Vector2(-74, -74)]
	flats = [Vector3(0, 0, 44), Vector3(-56, -44, 24), Vector3(58, 44, 24), Vector3(-60, 52, 22), Vector3(60, -52, 22)]
	lines = [
		[PackedVector2Array([Vector2(-48, -14), Vector2(-8, -4)]), 12.0, Color(0.68, 0.30, 0.18, 0.8)],
		[PackedVector2Array([Vector2(10, 4), Vector2(52, 16)]), 12.0, Color(0.55, 0.32, 0.22, 0.8)],
		[PackedVector2Array([Vector2(-96, 68), Vector2(96, 68)]), 7.0, Color(0.56, 0.52, 0.44, 0.55)],
		[PackedVector2Array([Vector2(-56, -64), Vector2(-56, -24)]), 4.0, Color(0.85, 0.6, 0.15, 0.65)],
	]
	danger = [Vector3(TANK.x, TANK.y, 7.0)]


func relief(x: float, z: float) -> float:
	# Ehemaliges Hafenbecken: in der Mitte flache Salzpfanne, am Kai leicht ansteigend
	var wave := noise.get_noise_2d(x * 0.9, z * 0.9) * 2.2
	var rim_d := rim_of(x, z)
	var shore := smoothstep(WALL - 18.0, WALL + 16.0, rim_d) * 7.5
	var h := level(wave + shore * 0.45, x, z, 0.15)
	return h + smoothstep(WALL + 2.0, WALL + 32.0, rim_d) * (10.0 + 7.0 * noise.get_noise_2d(x * 1.4, z * 1.4)) * smoothstep(WALL + 95.0, WALL + 45.0, rim_d)


func paved(x: float, z: float) -> float:
	# Alte Kaimauer im Süden als betonierte Hafenstraße
	return smoothstep(11.0, 6.0, absf(z - 68.0)) * 0.85


func open_at(p: Vector3) -> bool:
	return Vector2(p.x, p.z).length() > 28.0 and absf(p.z - 68.0) > 9.0


func furnish() -> void:
	_apron()
	_fence("betonwand", [{"lack": "7c766c"}, {"lack": "6a655c"}], 5.0)
	_freighter()
	_harbor_cranes()
	# Vor dem Streugut, damit nichts in den Tanks landet
	_megatank(_ground(TANK.x, TANK.y), 62.0)
	_megatank(_ground(58, -50), -35.0)
	_container_yard()
	_pier()
	_beyond_wrecks()
	_junk(14, ["faesser2", "kanister", "holzkiste", "munitionskiste", "stromerzeuger", "planenwagen"])
	_stones(14, 120)


## Zerbrochener Rost-Frachter in der Mitte: Bug- und Heckhälfte mit befahrbarem Rumpf-Tunnel.
func _freighter() -> void:
	# Bug-Hälfte (Westen) – aufgerissener Bauch zum Durchfahren
	_hull_section(_ground(-26, -7), 14.0, true)
	# Heck-Hälfte (Osten) – mit hoher Kommandobrücke und Durchfahrt
	_hull_section(_ground(28, 8), 16.0, false)
	keep.append_array([Vector3(-26, -7, 22), Vector3(-46, -2, 9), Vector3(28, 8, 22), Vector3(0, 0, 12)])
	# Sprungschanze mitten über die gebrochene Kiel-Lücke
	for t in [[Vector2(-2, -26), 192.0], [Vector2(4, 28), 12.0]]:
		var xf := _at(_ground(t[0].x, t[0].y), Vector3(0, t[1], 0))
		var tilt := atan2(4.2, 15.0)
		_model("foerderband", xf, {"lack2": "8a3822"})
		_block(Vector3(5.0, 0.5, 15.7), xf * Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(0, 1.88, 0)))
		pickup_spots.append(xf * Vector3(0, 6.2, -10.5))
	pickup_spots.append_array([
		_ground(-26, -7) + Vector3(0, 1.2, 0),
		_ground(28, 8) + Vector3(0, 1.2, 0),
		_ground(0, 0) + Vector3(0, 1.2, 0),
	])


func _hull_section(pos: Vector3, yaw: float, is_bow: bool) -> void:
	var xf := _at(pos, Vector3(0, yaw, 0))
	# Die Kollision kennt nur Wände, Deck und Bug; tools/blender/schiff.py baut genau darum herum
	add_child(Models.node("schiff_bug" if is_bow else "schiff_heck", xf, {"lack": "35464f", "lack2": "74261a", "weiss": "aaa292", "rost": "5e3120", "stahl": "4a4d4c", "raw": 0.34}))
	for side: float in [-1.0, 1.0]:
		_block(Vector3(30.0, 9.5, 2.4), xf * _at(Vector3(0, 4.6, side * 7.8)))
		if is_bow:
			_block(Vector3(10.0, 9.9, 2.4), xf * _at(Vector3(-19.2, 4.45, side * 6.3), Vector3(0, side * -14.0, 0)))
	_block(Vector3(28.0, 1.0, 17.6), xf * _at(Vector3(0, 9.2, 0)))
	if is_bow:
		_block(Vector3(10.0, 1.0, 11.6), xf * _at(Vector3(-18.9, 9.2, 0)))
		_block(Vector3(6.0, 3.4, 7.0), xf * _at(Vector3(-26.6, 9.9, 0)))
	else:
		_block(Vector3(10.6, 9.0, 12.6), xf * _at(Vector3(6.9, 14.2, 0)))
	# Container als Deckladung auf dem Frachter
	for cx in [-4.0, 4.0]:
		var deck_c := Models.node("container", xf * _at(Vector3(cx, 10.9, -4.0 if is_bow else -4.6), Vector3(0, 90 if is_bow else 84, 0)), {"lack": "7c3a24" if cx < 0 else "3b5660"})
		add_child(deck_c)
		# Landeplatz neben dem Rumpf, falls die Ladung verrutscht
		var land := xf * _at(Vector3(cx * 1.35, 0, -13.2), Vector3(0, 90 + cx * 4.0, 0))
		land.origin.y = height(land.origin.x, land.origin.z) + 1.3
		cargo.append([deck_c, deck_c.transform, land])
	# Feuerschein im aufgerissenen Rumpf
	_fire(xf * Vector3(-6.0 if is_bow else 6.0, 0.1, 4.8))


func _harbor_cranes() -> void:
	for t in [[Vector2(-56, -44), 25.0], [Vector2(58, 44), -150.0]]:
		var p := _ground(t[0].x, t[0].y)
		var xf := _at(p, Vector3(0, t[1], 0))
		var blocks := [[Vector3(35, 2.4, 3.0), Vector3(0, 13, 0)]]
		for x in [-17.0, 17.0]:
			for z in [-4.0, 4.0]:
				blocks.append([Vector3(1.0, 9.0, 2.4), Vector3(x, 4.0, z)])
		_model("kran", xf, {"warn": "c4841c", "lack2": "6d3522"}, blocks)
		keep.append(Vector3(t[0].x, t[0].y, 14))
		pickup_spots.append(p + Vector3(0, 1.2, 0))


func _container_yard() -> void:
	var cols := ["7c3a24", "3b5660", "8a6d32", "4d5c4e", "6a3428", "565b60"]
	var spots := [
		[Vector2(-60, 26), 12.0], [Vector2(-52, 34), 12.0], [Vector2(-74, 48), 88.0],
		[Vector2(64, -22), -8.0], [Vector2(72, -30), 82.0], [Vector2(48, -64), 18.0],
		[Vector2(-18, -64), 90.0], [Vector2(18, -66), 86.0], [Vector2(-68, -6), 4.0],
		[Vector2(76, 18), 94.0], [Vector2(-32, 46), 76.0], [Vector2(34, 48), -74.0],
	]
	for i in spots.size():
		var p := _ground(spots[i][0].x, spots[i][0].y)
		var rot: float = spots[i][1]
		_crate(p + Vector3(0, 1.3, 0), rot, cols[i % cols.size()])
		if i % 3 == 0:
			_crate(p + Vector3(0, 3.9, 0), rot + rng.randf_range(-8, 8), cols[(i + 2) % cols.size()])
		keep.append(Vector3(spots[i][0].x, spots[i][0].y, 6.5))
	for i in 8:
		var p := free_spot(5.0)
		if p != Vector3.INF:
			_drum(p)
	for i in 5:
		var p := free_spot(5.5)
		if p != Vector3.INF:
			_wreck(i, _at(p, Vector3(0, rng.randf() * 360.0, 0)))
	for i in 16:
		var p := free_spot(4.2)
		if p != Vector3.INF:
			pickup_spots.append(p + Vector3(0, 1.2, 0))


func _pier() -> void:
	# Alte Hafenstraße mit Laternen und Wachtürmen
	for x in [-64.0, -24.0, 24.0, 64.0]:
		var p := _ground(x, 78.0)
		_model("laterne", _at(p, Vector3(0, 180.0, 0)), {}, [[Vector3(0.5, 7.0, 0.5), Vector3(0, 3.5, 0)]])
		keep.append(Vector3(x, 78.0, 3.5))
	for t in [[Vector2(-82, 74), 25.0], [Vector2(82, -74), 205.0]]:
		var p := _ground(t[0].x, t[0].y)
		_model("wachturm", _at(p, Vector3(0, t[1], 0)), {}, [[Vector3(3.8, 9.0, 3.8), Vector3(0, 4.2, 0)]])
		keep.append(Vector3(t[0].x, t[0].y, 6.5))
	for t in [[Vector2(-44, 68), 0.0], [Vector2(42, 68), 0.0], [Vector2(-4, -82), 90.0]]:
		_barricade(_ground(t[0].x, t[0].y), t[1])


## Rostige Container und Hafenkräne jenseits des Beckenrands.
func _beyond_wrecks() -> void:
	var xfs: Array[Transform3D] = []
	for i in 90:
		var at := rim(WALL + 10.0 + 32.0 * rng.randf(), rng.randf() * rim_long(WALL))
		var p := Vector3(at[0].x, far_height(at[0].x, at[0].y) + 1.0, at[0].y)
		xfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))) * Basis.from_scale(Vector3.ONE * rng.randf_range(1.0, 1.7)), p))
	_many(Models.mesh("container", {"lack": "6e3624", "rost": "4a281c"}), xfs, 0.0)
	for t in [0.08, 0.34, 0.62, 0.85]:
		var at := rim(WALL + 28.0, t * rim_long(WALL))
		var brick := rim(WALL + 30.0, fposmod(t + 0.13, 1.0) * rim_long(WALL))
		_model("fabrik", _at(Vector3(brick[0].x, far_height(brick[0].x, brick[0].y) - 1.5, brick[0].y), Vector3(0, t * 540.0, 0)), Models.house(int(t * 10.0)))
		_model("kran", _at(Vector3(at[0].x, far_height(at[0].x, at[0].y) - 1.5, at[0].y), Vector3(0, t * 540.0, 0)), {"warn": "8a6a30"})
