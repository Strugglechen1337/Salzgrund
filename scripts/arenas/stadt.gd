extends Arena
## Versandete Stadt: zwei Straßen zwischen halb verschütteten Häusern, Dächer als Sprungschanzen, Treibsand und häufige Stürme.

const PITS := [Vector3(-22, 34, 9), Vector3(30, -30, 8), Vector3(-72, -14, 8)]
## Sandrampen vor Dächern: x, z, Radius, Höhe
const DRIFTS := [[Vector2(-36, 58), 15.0, 2.6], [Vector2(62, -20), 15.0, 2.4], [Vector2(18, 62), 13.0, 2.2], [Vector2(-60, -84), 16.0, 3.4], [Vector2(84, 76), 18.0, 4.0], [Vector2(-88, 60), 16.0, 3.6]]


func mood() -> Dictionary:
	return {
		"fog": Color("bca88c"), "density": 0.0024, "ambient": 0.92, "exposure": 0.86, "saturation": 0.94,
		"sun": Color("fff0d2"), "power": 2.3, "angle": Vector3(-46, -38, 0),
		"low": Vector3(0.80, 0.66, 0.47), "mid": Vector3(0.52, 0.56, 0.58), "high": Vector3(0.17, 0.29, 0.42), "halo": Vector3(0.80, 0.62, 0.36), "photo": "schleier", "tone": Color(1.06, 1.0, 0.94, 0.7), "gain": 1.35, "haze": 6.0,
		"storm_every": 44.0, "storm_fog": Color("94683c"),
		"light": Color("b08c64"), "dark": Color("8f7050"), "used": Color("7f674c"), "slope": Color("a5825a"), "dust": Color("a8865e"), "salty": 0.0, "scrap": 0.4, "bedrock": 0.0,
		"rock_light": Color("a5835f"), "rock_dark": Color("80634a"), "rock_pale": Color("b09a7c"),
	}


func plan() -> void:
	start = [Vector2(94, 12), Vector2(40, 94), Vector2(-6, 94), Vector2(-94, 24), Vector2(-94, -34), Vector2(-22, -94), Vector2(6, -94), Vector2(92, -54), Vector2(66, 90), Vector2(-66, 90)]
	flats = [Vector3(4, 0, 12), Vector3(4, 24, 10), Vector3(4, -26, 10), Vector3(4, 52, 10), Vector3(4, -54, 10), Vector3(4, 78, 8), Vector3(4, -78, 8), Vector3(-26, 6, 9), Vector3(-52, 6, 9), Vector3(32, 6, 9), Vector3(58, 6, 9), Vector3(34, 26, 11), Vector3(-66, -62, 12)]
	lines = [[PackedVector2Array([Vector2(4, -104), Vector2(4, 104)]), 7.0, Color(0.55, 0.5, 0.42, 0.55)], [PackedVector2Array([Vector2(-104, 6), Vector2(104, 6)]), 7.0, Color(0.55, 0.5, 0.42, 0.55)]]
	for p: Vector3 in PITS:
		danger.append(Vector3(p.x, p.y, p.z + 2.0))
		lines.append([PackedVector2Array([Vector2(p.x - 3, p.y), Vector2(p.x + 3, p.y)]), 9.0, Color(0.8, 0.5, 0.2, 0.7)])


func relief(x: float, z: float) -> float:
	# Dünen: lange sanfte Luvseite, steiler Kamm
	var warp := noise.get_noise_2d(x * 0.7, z * 0.7) * 18.0
	var ridge := 1.0 - absf(sin((x * 0.6 + z + warp) * 0.052))
	var h := noise.get_noise_2d(x, z) * 1.6 + ridge * ridge * 3.4
	h = level(h, x, z, 0.35)
	for d in DRIFTS:
		h += d[2] * smoothstep(d[1], 2.0, Vector2(x - d[0].x, z - d[0].y).length())
	for p: Vector3 in PITS:
		var r := Vector2(x - p.x, z - p.y).length()
		h = lerpf(h, -2.4 + r * 0.3, smoothstep(p.z + 3.0, p.z - 2.0, r))
	var out := rim_of(x, z)
	return h + smoothstep(WALL - 14.0, WALL + 20.0, out) * (15.0 + 7.0 * noise.get_noise_2d(x * 1.2, z * 1.2)) * (1.0 - 0.55 * smoothstep(WALL + 20.0, WALL + 60.0, out))


func paved(x: float, z: float) -> float:
	var road := maxf(smoothstep(8.5, 5.0, absf(x - 4.0)) * smoothstep(100.0, 80.0, absf(z)), smoothstep(8.5, 5.0, absf(z - 6.0)) * smoothstep(92.0, 70.0, absf(x)))
	road = maxf(road, smoothstep(14.0, 9.0, Vector2(x - 34, z - 26).length()))
	return road * 0.92


func open_at(p: Vector3) -> bool:
	return absf(p.x - 4.0) > 7.0 and absf(p.z - 6.0) > 7.0


func furnish() -> void:
	_apron()
	_houses()
	_station()
	_church()
	_poles()
	_pits()
	_clutter()
	_beyond()
	_junk(13, ["faesser2", "planenwagen", "planenwagen", "holzkiste", "kanister", "munitionskiste", "stromerzeuger"])
	_stones(16, 150)


var ruin: MeshInstance3D  # das Eckhaus an der Kreuzung
var ruin_at := Transform3D.IDENTITY
var ruin_body: Array = []


func event_text() -> String:
	return "FUNK: Das Eckhaus an der Kreuzung stürzt ein!"


func event_warn(game: Node3D) -> void:
	Fx.marker(game.fx, _ground(20, -14) + Vector3(0, 0.3, 0), 10.0, EVENT_WARN + 1.0, Color("ff5a2a"))


## Das Haus kippt und versinkt im Staub. Danach führt der Weg mitten hindurch.
func event_tick(t: float, _dt: float, game: Node3D) -> void:
	if ruin == null:
		return
	var at := ruin_at.origin
	if t < 0.0:
		if randf() < 0.06:
			Fx.debris(game.fx, at + Vector3(randf_range(-5, 5), 6.0, randf_range(-4, 4)), 3, Color("a08468"), 3.0, true)
		return
	var k := clampf(t / 2.2, 0.0, 1.0)
	ruin.transform = Transform3D(Basis(Vector3(0.8, 0, 0.6), 0.4 * k * k) * ruin_at.basis, at + Vector3(sin(t * 40.0) * 0.08, -10.5 * k * k, 0))
	if t < 2.4 and Engine.get_physics_frames() % (18 if mobile else 10) == 0:
		var a := randf() * TAU
		dust_at(at + Vector3(cos(a) * 6.5, 0.8, sin(a) * 6.0), 6.5, game)
	if k < 1.0:
		return
	ruin.queue_free()
	ruin = null
	for cs in ruin_body:
		cs.queue_free()
	for r in [[Vector2(-5.6, -3.6), 20.0], [Vector2(5.6, 3.8), 200.0]]:
		_model("truemmer", _at(_ground(at.x + r[0].x, at.z + r[0].y) - Vector3(0, 0.3, 0), Vector3(0, r[1], 0)), {"putz": "c96f56"}, [[Vector3(4.6, 1.9, 4.0), Vector3(0, 0.7, 0)]])
	if t < 3.5:
		crash_at(_ground(at.x, at.z), 8.0, 50.0, game)
		if game.host():
			game._spawn_pickup(game._roll(), _ground(at.x, at.z) + Vector3(0, 1.2, 0), -1, true)
	if game.host() and game.nav:
		var nav: Nav = game.nav
		get_tree().create_timer(0.2).timeout.connect(func() -> void: nav.refresh(at, 13.0))


func _houses() -> void:
	var roof := [[Vector3(8.0, 3.9, 9.6), Vector3(-2.4, 1.95, 0)], [Vector3(4.6, 2.0, 9.0), Vector3(3.8, 1.0, 0)], [Vector3(12.3, 2.0, 9.3), Vector3(0, -1.0, 0)]]
	var corner := [[Vector3(6.6, 7.2, 9.2), Vector3(-2.2, 3.6, 0)], [Vector3(4.6, 6.4, 5.0), Vector3(3.3, 3.2, 2.1)], [Vector3(4.2, 1.3, 4.0), Vector3(3.4, 0.6, -2.4)], [Vector3(11.4, 2.0, 9.4), Vector3(0, -1.0, 0)]]
	var bones := [[Vector3(15.2, 7.6, 11.0), Vector3(0, 8.3, 0)], [Vector3(3.4, 3.6, 5.0), Vector3(-5.2, 1.8, -0.4)], [Vector3(3.4, 2.4, 1.6), Vector3(-5.2, 1.0, 4.0)]]
	for x in [-7.0, -3.4, 3.4, 7.0]:
		for z in [-5.0, 0.0, 5.0]:
			bones.append([Vector3(0.7, 4.6, 0.7), Vector3(x, 2.3, z)])
	# Modell, Ort, Drehung, Tiefe im Sand
	var list := [
		["haus1", Vector2(20, -14), 180.0, 0.5], ["haus1", Vector2(-13, -16), 90.0, 0.9], ["haus2", Vector2(-20, 58), 0.0, 0.3], ["haus2", Vector2(48, -8), 90.0, 0.2], ["haus0", Vector2(-38, 48), 0.0, 1.9],
		["haus0", Vector2(62, -31), 180.0, 1.9], ["haus1", Vector2(20, 46), -90.0, 1.2], ["haus0", Vector2(21, 72), 180.0, 1.9], ["haus1", Vector2(-40, -12), 0.0, 0.7], ["haus2", Vector2(-34, -52), 90.0, 0.4],
		["haus1", Vector2(22, -52), 0.0, 0.8], ["haus0", Vector2(-14, -72), 90.0, 1.0], ["haus1", Vector2(-46, 24), 180.0, 1.0], ["haus0", Vector2(74, 24), 90.0, 1.2], ["haus2", Vector2(52, 58), 60.0, 0.6],
		["haus1", Vector2(80, -4), -90.0, 2.2], ["haus1", Vector2(-74, 40), 45.0, 2.6], ["haus0", Vector2(46, -76), 30.0, 1.5]]
	for i in list.size():
		var h: Array = list[i]
		var p := _ground(h[1].x, h[1].y)
		p.y = minf(p.y, 1.6) - h[3]
		var xf := _at(p, Vector3(rng.randf_range(-1.5, 1.5), h[2], rng.randf_range(-1.5, 1.5)))
		var first := solid.get_child_count()
		var mi := _model(h[0], xf, Models.house(i * 5 + i / 6, h[3] + 1.0 if h[0] != "haus2" else 0.0), {"haus0": roof, "haus1": corner, "haus2": bones}[h[0]])
		if i == 0:
			ruin = mi
			ruin_at = xf
			ruin_body = solid.get_children().slice(first)
		keep.append(Vector3(h[1].x, h[1].y, 10))
		if h[0] == "haus2":
			pickup_spots.append(xf * Vector3(0, h[3] + 1.2, 0))
		elif h[0] == "haus0" and h[3] > 1.8:
			pickup_spots.append(xf * Vector3(-2.6, 5.1, 0))
	for t in [Vector2(12, -32), Vector2(-8, 26), Vector2(-60, -8), Vector2(40, 40), Vector2(-26, -34), Vector2(66, 44)]:
		var xf := _at(_ground(t.x, t.y) - Vector3(0, 0.3, 0), Vector3(0, rng.randf() * 360.0, 0))
		_model("truemmer", xf, {"putz": "c96f56"}, [[Vector3(4.6, 1.9, 4.0), Vector3(0, 0.7, 0)]])
		keep.append(Vector3(t.x, t.y, 6))


func _station() -> void:
	var xf := _at(_ground(34, 26), Vector3(0, 12, 0))
	var blocks := [[Vector3(13, 0.9, 8), Vector3(0, 5.1, 0)], [Vector3(2.4, 8, 0.6), Vector3(8.9, 3.8, -3.4)]]
	for x in [-4.4, 4.4]:
		for z in [-2.2, 2.2]:
			blocks.append([Vector3(0.7, 5, 0.7), Vector3(x, 2.4, z)])
		blocks.append([Vector3(0.9, 1.7, 2.6), Vector3(x, 0.8, 0)])
	_model("tankstelle", xf, {"lack": "2f7f8c", "lack2": "c23a20", "weiss": "e8e0cc", "raw": 0.0}, blocks)
	keep.append(Vector3(34, 26, 13))
	for z in [-5.6, 5.8]:
		_drum(xf * Vector3(5.6, 0, z))
	_drum(xf * Vector3(-6.4, 0, 3.8))
	_megatank(xf * Vector3(-8.5, 0, -4.5), 12.0)
	pickup_spots.append_array([xf * Vector3(0, 1.2, 0), xf * Vector3(0, 1.2, 9)])


func _church() -> void:
	var xf := _at(_ground(-66, -62) - Vector3(0, 0.6, 0), Vector3(0, 30, 2.5))
	_model("kirche", xf, {"putz": "efe3c8", "accent": "b8a888", "weiss": "d8a848", "lack2": "3f7f78", "rahmen": "3f6d64", "gesims": "f4ecd8", "leiste": "f0e6cc", "band": 1.6}, [[Vector3(7, 13, 7), Vector3(0, 6.5, 0)], [Vector3(0.6, 3.6, 11), Vector3(-4.6, 1.8, 8.5)], [Vector3(0.6, 2.4, 11), Vector3(4.6, 1.2, 8.5)]])
	keep.append(Vector3(-66, -62, 10))
	var nave := xf * Vector3(0, 0, 8.5)
	keep.append(Vector3(nave.x, nave.z, 7))
	danger.append(Vector3(nave.x, nave.z, 7))
	pickup_spots.append(xf * Vector3(0, 1.9, 9))


func _poles() -> void:
	var last := Transform3D.IDENTITY
	var k := MeshKit.new()
	for i in 9:
		var z := -92.0 + i * 23.0
		var p := _ground(12.5, z)
		var xf := _at(p, Vector3(rng.randf_range(-6, 6), 90, rng.randf_range(-5, 5)))
		if i == 4:
			xf = _at(p + Vector3(0, 0.6, 0), Vector3(4, 60, 82))  # umgestürzt
		_model("strommast", xf)
		if i != 4:
			_round(0.25, 8.0, p + Vector3(0, 4, 0))
		if i > 0 and i != 4 and i != 5:
			for x in [-1.1, 1.3]:
				var a: Vector3 = last * Vector3(x, 8.6, 0.14)
				var b: Vector3 = xf * Vector3(x, 8.6, 0.14)
				var old := a
				for q in range(1, 9):
					var f := q / 8.0
					var next := a.lerp(b, f) - Vector3(0, 1.4 * 4.0 * f * (1.0 - f), 0)
					k.rod(old, next, 0.03, Color("1c1c1c"), 4)
					old = next
		last = xf
		keep.append(Vector3(12.5, z, 3))
	var mi := MeshInstance3D.new()
	mi.mesh = k.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Treibsand: Der Trichter zieht nach innen und bremst. Rieselnder Staub verrät ihn.
func _pits() -> void:
	for p: Vector3 in PITS:
		keep.append(Vector3(p.x, p.y, p.z + 4.0))
		var d := Fx.puffs(12, 2.6, 3.0, [Color(0.78, 0.6, 0.4, 0.0), Color(0.78, 0.6, 0.4, 0.22), Color(0.74, 0.58, 0.4, 0.0)])
		d.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		d.emission_ring_axis = Vector3.UP
		d.emission_ring_radius = p.z
		d.emission_ring_inner_radius = p.z - 2.0
		d.emission_ring_height = 0.2
		d.gravity = Vector3(0, 0.25, 0)
		d.radial_accel_min = -2.4
		d.radial_accel_max = -1.4
		d.position = _ground(p.x, p.y) + Vector3(0, 1.6, 0)
		add_child(d)
		pickup_spots.append(_ground(p.x, p.y) + Vector3(0, 1.1, 0))


func _clutter() -> void:
	# Ein Bus steckt mit der Schnauze im Sand: Das Dach ist eine Schanze
	var ramp := _at(_ground(4, -40) + Vector3(0, -1.55, 0), Vector3(15, 180, 0))
	_model("bus", ramp, {"lack": "d0a028", "lack2": "7c3a24"}, [[Vector3(2.8, 3.1, 11.0), Vector3(0, 1.5, 0)]])
	keep.append(Vector3(4, -40, 9))
	for t in [[Vector2(-60, 14), 82.0, "2f7f8c"], [Vector2(12, 32), 30.0, "b5432a"]]:
		var xf := _at(_ground(t[0].x, t[0].y) - Vector3(0, 0.5, 0), Vector3(2, t[1], 4))
		_model("bus", xf, {"lack": t[2], "lack2": "7c3a24"}, [[Vector3(2.6, 3.0, 11.0), Vector3(0, 1.5, 0)]])
		keep.append(Vector3(t[0].x, t[0].y, 8))
	for t in [[Vector2(-28, 6), -90.0], [Vector2(4, 60), 180.0], [Vector2(70, 6), 90.0]]:
		var xf := _at(_ground(t[0].x, t[0].y) + Vector3(0, 1.3, 0), Vector3(16, t[1], 0))
		_model("rampe", xf, {}, [[Vector3(6, 0.5, 11), Vector3(0, -0.05, 0)]])
		keep.append(Vector3(t[0].x, t[0].y, 12))
	for b in [[4.0, 20.0, 0.0], [-10.0, 6.0, 90.0], [22.0, 6.0, 90.0], [-70.0, 4.0, 80.0], [4.0, -84.0, 5.0]]:
		_barricade(_ground(b[0], b[1]), b[2])
	_fire(_ground(-4, 14))
	_fire(_ground(28, -8))
	for i in 11:
		var p := free_spot(4.5)
		if p != Vector3.INF:
			var xf := _at(p - Vector3(0, rng.randf_range(0.0, 0.5), 0), Vector3(rng.randf_range(-6, 6), rng.randf() * 360.0, rng.randf_range(-6, 6)))
			_wreck(i, xf)
	for i in 13:
		var p := free_spot(4.0)
		if p != Vector3.INF:
			_drum(p)
	for i in 6:
		var p := free_spot(5.0)
		if p != Vector3.INF:
			_crate(p + Vector3(0, 1.1, 0), rng.randf() * 180.0, ["7c3a26", "8a6a30", "4d5654"][i % 3])
	for i in 6:
		var p := free_spot(4.5)
		if p != Vector3.INF:
			_tyres(p)
	for i in 7:
		var p := free_spot(4.0)
		if p != Vector3.INF:
			_model("baum%d" % (i % 2), Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p), {"holz": "6a5a46"})
			_round(0.35, 5.0, p + Vector3(0, 2, 0))
	for i in 18:
		var p := free_spot(4.0)
		if p != Vector3.INF:
			pickup_spots.append(p + Vector3(0, 1.2, 0))
	for t in [[4.0, 0.0], [4.0, 40.0], [4.0, -64.0], [4.0, 88.0], [-44.0, 6.0], [40.0, 6.0], [-86.0, 6.0]]:
		pickup_spots.append(_ground(t[0], t[1]) + Vector3(0, 1.2, 0))


## Weiter draußen schauen nur noch Dächer und Türme aus dem Sand.
func _beyond() -> void:
	for i in 22:
		var at := rim(WALL + rng.randf_range(12.0, 46.0), (i + rng.randf_range(-0.3, 0.3)) / 22.0 * rim_long(WALL))
		var name: String = ["haus2", "haus1", "fabrik", "haus0", "haus1", "kirche"][i % 6]
		var p := Vector3(at[0].x, far_height(at[0].x, at[0].y) - rng.randf_range(3.0, 6.0), at[0].y)
		_model(name, _at(p, Vector3(rng.randf_range(-4, 4), rng.randf() * 360.0, rng.randf_range(-4, 4))), Models.house(i))


func act(_dt: float, game: Node3D) -> void:
	if game == null or not game.running or not game.host():
		return
	for v: Vehicle in game.vehicles.values():
		if v.state == Vehicle.DEAD or v.grounded == 0:
			continue
		for p: Vector3 in PITS:
			var to := Vector2(p.x - v.global_position.x, p.y - v.global_position.z)
			var r := to.length()
			if r < p.z and v.global_position.y < 2.5:
				# Zum Rand hin schwächer, damit man mit Schwung oder Turbo herauskommt
				var pull: float = 1.0 - r / p.z
				v.apply_central_force(Vector3(to.x, 0, to.y).normalized() * v.mass * 9.0 * pull)
				v.linear_velocity *= 1.0 - 0.018 * pull
