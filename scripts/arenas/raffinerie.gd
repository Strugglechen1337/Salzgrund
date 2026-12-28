extends Arena
## Verlassene Raffinerie bei Nacht: Fackeln, Flutlicht, eine Rohrbrücke quer durchs Gelände und Leitungen, aus denen Flammen schlagen.

const BRIDGE_Z := 32.0
const HIGH := 6.6
## Ort, Richtung in Grad, Versatz im Takt
const VENTS := [[Vector2(-10, -12), 90.0, 0.0], [Vector2(10, 4), -90.0, 2.4], [Vector2(-34, -14), 180.0, 4.1], [Vector2(34, -25), 0.0, 1.3], [Vector2(-10, 62), 90.0, 3.2], [Vector2(44, 40), 0.0, 5.0], [Vector2(-46, 26), 90.0, 6.0]]
const BEAT := 7.0
const BLOW := 2.2

var vents: Array[Dictionary] = []
var clock := 0.0


func mood() -> Dictionary:
	return {
		"fog": Color("2b2521"), "density": 0.0068, "ambient": 0.85, "exposure": 1.3, "saturation": 1.1,
		"sun": Color("a8bfe8"), "power": 1.4, "angle": Vector3(-36, 148, 0),
		"low": Vector3(0.060, 0.046, 0.040), "mid": Vector3(0.032, 0.036, 0.052), "high": Vector3(0.010, 0.015, 0.032), "halo": Vector3(0.10, 0.13, 0.20), "night": 1.0,
		"photo": "nacht", "tone": Color(0.62, 0.72, 1.0, 0.8), "gain": 0.42,
		"storm_fog": Color("3a291c"), "storm_power": 0.2, "storm_ambient": 2.6,
		"light": Color("8d7a62"), "dark": Color("6d5c48"), "grass": 0.5, "used": Color("3d342b"), "slope": Color("6a5644"), "salty": 0.45,
	}


func plan() -> void:
	edge = 1.6
	start = [Vector2(92, 6), Vector2(34, 92), Vector2(-28, 94), Vector2(-94, 30), Vector2(-94, -8), Vector2(-26, -94), Vector2(26, -94), Vector2(92, -84), Vector2(92, 36), Vector2(-88, -86)]
	flats = [Vector3(0, 0, 26), Vector3(0, BRIDGE_Z, 48), Vector3(-66, -52, 26), Vector3(66, -54, 28), Vector3(58, 62, 22), Vector3(-66, 64, 26), Vector3(0, -62, 22), Vector3(0, 74, 16)]
	lines = [[PackedVector2Array([Vector2(0, -104), Vector2(0, 104)]), 7.0, Color(0.42, 0.44, 0.5, 0.5)], [PackedVector2Array([Vector2(-104, -6), Vector2(104, -6)]), 7.0, Color(0.42, 0.44, 0.5, 0.5)],
		[PackedVector2Array([Vector2(-43, BRIDGE_Z), Vector2(43, BRIDGE_Z)]), 5.0, Color(0.8, 0.55, 0.25, 0.6)]]
	for v in VENTS:
		danger.append(Vector3(v[0].x, v[0].y, 7))
	danger.append(Vector3(0, -62, 9))


func relief(x: float, z: float) -> float:
	return level(noise.get_noise_2d(x, z) * 2.4 + 0.3, x, z)


func paved(x: float, z: float) -> float:
	var road := maxf(smoothstep(8.5, 5.5, absf(x)), smoothstep(8.5, 5.5, absf(z + 6.0)))
	var yard := smoothstep(27.0, 20.0, Vector2(x, z).length())
	for f in [Vector3(-66, -52, 24), Vector3(66, -54, 26), Vector3(58, 62, 20), Vector3(-66, 64, 24)]:
		yard = maxf(yard, smoothstep(f.z, f.z - 7.0, Vector2(x - f.x, z - f.y).length()) * 0.85)
	return maxf(road, yard)


func open_at(p: Vector3) -> bool:
	return absf(p.x) > 7.0 and absf(p.z + 6.0) > 7.0


func furnish() -> void:
	_apron()
	_fence("mauer", [{"beton": "77736c"}, {"beton": "6b6a66"}, {"beton": "80786a"}])
	_crossing()
	_tanks()
	_works()
	_hall()
	_racks()
	_lights()
	_vents()
	_pool()
	_megatank(_ground(16, -22), 35.0)
	_clutter()
	_beyond()
	_junk(9, ["faesser2", "stromerzeuger", "stromerzeuger", "munitionskiste", "kanister", "holzkiste"])
	_stones(14, 90)


## Stahlbrücke mit Auffahrten auf beiden Seiten, darunter geht es durch.
func _crossing() -> void:
	var xf := _at(Vector3(0, HIGH, BRIDGE_Z))
	_model("bruecke", xf, {"lack": "5b6266"}, [[Vector3(38, 0.7, 8), Vector3(0, -0.35, 0)], [Vector3(36, 5.0, 0.4), Vector3(0, 2.5, 4)], [Vector3(36, 5.0, 0.4), Vector3(0, 2.5, -4)]])
	for s: float in [-1.0, 1.0]:
		_slope(Vector3(0, 0, BRIDGE_Z), -90.0 * s, 19.0, HIGH)
		var p := Vector3(s * 18.6, 0, BRIDGE_Z)
		_model("pfeiler", _at(Vector3(p.x, HIGH - 3.6 - 5.8, p.z), Vector3(0, 90, 0)))
		_block(Vector3(2.4, 6.0, 7.0), _at(p + Vector3(0, 2.6, 0)))
		keep.append_array([Vector3(s * 18, BRIDGE_Z, 11), Vector3(s * 32, BRIDGE_Z, 11), Vector3(s * 46, BRIDGE_Z, 12)])
	keep.append(Vector3(0, BRIDGE_Z, 12))
	pickup_spots.append_array([Vector3(0, HIGH + 1.2, BRIDGE_Z), Vector3(0, 1.4, BRIDGE_Z), Vector3(28, 1.4, BRIDGE_Z + 9)])


func _tanks() -> void:
	keep.append(Vector3(-66, -52, 27))
	var leg := []
	for i in 8:
		leg.append([Vector3(0.9, 5.0, 0.9), Vector3(cos(TAU * i / 8), 0, sin(TAU * i / 8)) * 5.3 + Vector3(0, 2.2, 0)])
	for t in [[-80.0, -62.0, "8f948f"], [-58.0, -68.0, "a09a88"], [-74.0, -36.0, "7f8a86"]]:
		_model("kugeltank", _at(_ground(t[0], t[1]), Vector3(0, t[0] * 3.0, 0)), {"lack": t[2], "lack2": "8a5a24"}, leg)
		_round(4.7, 8.0, _ground(t[0], t[1]) + Vector3(0, 6.2, 0))
	keep.append(Vector3(-66, 64, 27))
	for t in [[-80.0, 74.0, "8c5a3c"], [-58.0, 78.0, "7d857f"], [-76.0, 50.0, "9a8f7c"]]:
		_model("tank", _at(_ground(t[0], t[1]), Vector3(0, t[1] * 5.0, 0)), {"lack": t[2], "lack2": "5a4a3e"})
		_round(6.1, 9.0, _ground(t[0], t[1]) + Vector3(0, 4.2, 0))
	pickup_spots.append_array([_ground(-68, -52) + Vector3(0, 1.2, 0), _ground(-80, -48) + Vector3(0, 1.2, 0), _ground(-66, 64) + Vector3(0, 1.2, 0), _ground(-58, 58) + Vector3(0, 1.2, 0)])


func _works() -> void:
	keep.append(Vector3(66, -54, 29))
	var o := _at(_ground(54, -46), Vector3(0, 20, 0))
	_model("ofen", o, {"lack": "5e6462", "lack2": "7c3a24"}, [[Vector3(9.6, 9.0, 8.2), Vector3(0, 4.4, 0)]])
	for t in [Vector2(78, -62), Vector2(60, -74)]:
		var c := _ground(t.x, t.y)
		_model("kolonne", _at(c), {"lack": "8a8c86", "lack2": "8f3a22"})
		_round(2.6, 20.0, c + Vector3(0, 9.0, 0))
		_round(0.5, 26.0, c + Vector3(-3.1, 12.0, -2.4))
		var fire := Fx.flame(3.4, 46 if not mobile else 26)
		fire.position = c + Vector3(-3.1, 27.2, -2.4)
		add_child(fire)
		if flare == null:
			flare = OmniLight3D.new()
			flare.light_color = Color("ff8a3a")
			flare.omni_range = 62.0
			flare.position = c + Vector3(-8.0, 25.0, 4.0)
			add_child(flare)
	var ch := _ground(86, -30)
	_model("schornstein", _at(ch), {"lack2": "8f2f1c"}, [[Vector3(6.4, 3.0, 6.4), Vector3(0, 0.6, 0)]])
	_round(2.4, 24.0, ch + Vector3(0, 11, 0))
	keep.append(Vector3(86, -30, 8))
	pickup_spots.append_array([_ground(66, -58) + Vector3(0, 1.2, 0), _ground(44, -62) + Vector3(0, 1.2, 0), _ground(74, -46) + Vector3(0, 1.2, 0)])


func _hall() -> void:
	keep.append(Vector3(58, 62, 21))
	var xf := _at(_ground(58, 62), Vector3(0, 24, 0))
	var blocks := [[Vector3(16.5, 0.5, 26), Vector3(0, 8.4, 0)]]
	for s: float in [-1.0, 1.0]:
		for i in 5:
			blocks.append([Vector3(0.9, 6.6, 0.9), Vector3(s * 8.0, 3.0, -13.0 + 6.5 * i)])
		for y in [1.6, 3.9]:
			blocks.append([Vector3(0.3, 1.0, 26), Vector3(s * 8.1, y, 0)])
	_model("halle", xf, {"lack": "3f8088", "lack2": "c98f2a"}, blocks)
	var l := OmniLight3D.new()
	l.light_color = Color("ffd9a0")
	l.light_energy = 3.2
	l.omni_range = 17.0
	l.position = xf * Vector3(0, 5.2, 0)
	add_child(l)
	_drum(xf * Vector3(-6.0, 0, 7))
	_crate(xf * Vector3(5.6, 1.3, -8), 24.0, "7c3a26")
	pickup_spots.append_array([xf * Vector3(0, 1.2, 0), xf * Vector3(0, 1.2, 9), xf * Vector3(0, 1.2, -9)])


func _racks() -> void:
	for t in [[-28.0, -22.0, 90.0], [-43.0, -22.0, 90.0], [28.0, -22.0, 90.0], [43.0, -22.0, 90.0], [-24.0, 50.0, 0.0], [-24.0, 65.0, 0.0], [26.0, 56.0, 12.0], [-88.0, 8.0, 8.0]]:
		var xf := _at(_ground(t[0], t[1]), Vector3(0, t[2], 0))
		var blocks := []
		for z in [-6.5, 0.0, 6.5]:
			for x in [-2.6, 2.6]:
				blocks.append([Vector3(0.5, 5.4, 0.5), Vector3(x, 2.4, z)])
		_model("rohrbruecke", xf, {"lack": "5a5f60", "lack2": "8a5a24"}, blocks)
		keep.append(Vector3(t[0], t[1], 9))
		pickup_spots.append(xf * Vector3(0, 1.2, 3.2))


func _lights() -> void:
	# Mast, Blickrichtung
	for t in [[Vector2(20, 10), 60.0], [Vector2(-20, -22), 235.0], [Vector2(-44, 44), 40.0], [Vector2(40, -32), 200.0], [Vector2(18, 84), 60.0], [Vector2(-52, -84), 130.0]]:
		var p := _ground(t[0].x, t[0].y)
		var xf := _at(p, Vector3(0, t[1], 0))
		_model("flutlicht", xf, {"lack": "8a5a24"})
		_round(0.6, 12.0, p + Vector3(0, 5.6, 0))
		keep.append(Vector3(t[0].x, t[0].y, 5))
		var l := SpotLight3D.new()
		l.light_color = Color("ffe6bd")
		l.light_energy = 34.0
		l.spot_range = 46.0
		l.spot_angle = 50.0
		l.spot_angle_attenuation = 0.7
		l.transform = xf * _at(Vector3(0, 12.2, -0.8), Vector3(-48, 0, 0))
		add_child(l)


## Rohrstutzen im Boden, die im festen Takt Feuer spucken. Kurz vorher zischt und flackert es.
func _vents() -> void:
	for t in VENTS:
		var p := _ground(t[0].x, t[0].y)
		var xf := _at(p + Vector3(0, 0.9, 0), Vector3(0, t[1], 0))
		var k := MeshKit.new()
		k.cyl(0.42, 0.42, 1.8, MeshKit.at(Vector3(0, -0.4, 0.9)), Color("4a3a2e"), 14)
		k.cyl(0.36, 0.36, 1.6, MeshKit.at(Vector3(0, 0.3, 0.2), Vector3(90, 0, 0)), Color("5a4030"), 14)
		k.cyl(0.5, 0.5, 0.16, MeshKit.at(Vector3(0, 0.3, -0.5), Vector3(90, 0, 0)), Color("c78a1e"), 14)
		k.box(Vector3(1.6, 0.3, 1.6), MeshKit.at(Vector3(0, -0.85, 0.9)), Color("6b665e"))
		var mi := MeshInstance3D.new()
		mi.mesh = k.commit()
		mi.transform = xf
		add_child(mi)
		_block(Vector3(1.2, 2.2, 1.9), xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.5)))
		var fire := Fx.jet_flame()
		fire.transform = xf * _at(Vector3(0, 0.3, -0.8), Vector3(4, 0, 0))
		fire.scale = Vector3.ONE * 1.5
		add_child(fire)
		var pilot := Fx.flame(0.4, 8)
		pilot.position = xf * Vector3(0, 0.35, -0.8)
		add_child(pilot)
		var l := OmniLight3D.new()
		l.light_color = Color("ff8436")
		l.omni_range = 15.0
		l.light_energy = 0.0
		l.position = xf * Vector3(0, 1.2, -3.5)
		add_child(l)
		keep.append(Vector3(p.x, p.z, 6))
		vents.append({"xf": xf, "fire": fire, "light": l, "off": t[2], "on": false, "hiss": false})


## Brennende Öllache mitten auf der Südstraße.
func _pool() -> void:
	var p := _ground(0, -62)
	keep.append(Vector3(0, -62, 11))
	var spot := Decal.new()
	spot.texture_albedo = Fx.puff()
	spot.modulate = Color(0.01, 0.01, 0.012)
	spot.size = Vector3(19, 3, 19)
	spot.position = p
	add_child(spot)
	for i in 5:
		var a := TAU * i / 5.0
		var f := Fx.flame(2.2, 14 if not mobile else 9)
		f.position = p + (Vector3(cos(a), 0, sin(a)) * 3.0 if i > 0 else Vector3.ZERO) + Vector3(0, 0.1, 0)
		add_child(f)
	var l := OmniLight3D.new()
	l.light_color = Color("ff7a2e")
	l.light_energy = 5.0
	l.omni_range = 26.0
	l.position = p + Vector3(0, 4.0, 0)
	add_child(l)
	pickup_spots.append(p + Vector3(0, 1.2, 0))


func _clutter() -> void:
	for t in [[16.0, -14.0], [-14.0, 14.0], [22.0, 24.0], [-30.0, 40.0], [48.0, -34.0], [70.0, -74.0], [-70.0, -72.0], [-60.0, -40.0], [-68.0, 80.0], [66.0, 46.0], [30.0, -40.0], [-36.0, -34.0]]:
		_drum(_ground(t[0], t[1]))
	for b in [[14.0, -38.0, 70.0], [-16.0, 78.0, 20.0], [70.0, 12.0, 100.0], [-40.0, 4.0, 80.0]]:
		_barricade(_ground(b[0], b[1]), b[2])
	var q := _at(_ground(-36, 84), Vector3(0, 70, 0))
	_model("tanklaster", q, {"lack": "8a8f8c", "lack2": "7c3a24"}, [[Vector3(2.8, 2.8, 11), Vector3(0, 1.3, 0)]])
	keep.append(Vector3(-36, 84, 9))
	for t in [[Vector2(-26, 8), 90.0], [Vector2(24, -50), 160.0], [Vector2(76, 20), -40.0]]:
		var xf := _at(_ground(t[0].x, t[0].y) + Vector3(0, 1.3, 0), Vector3(16, t[1], 0))
		_model("rampe", xf, {}, [[Vector3(6, 0.5, 11), Vector3(0, -0.05, 0)]])
		keep.append(Vector3(t[0].x, t[0].y, 13))
	var paint: Array[String] = ["5e4636", "7c3a26", "8a6a30", "4d5654", "3a4a52"]
	for i in 13:
		var p := free_spot(5.5)
		if p == Vector3.INF:
			continue
		var rot := rng.randi_range(0, 3) * 45.0 + rng.randf_range(-8, 8)
		_crate(p + Vector3(0, 1.3, 0), rot, paint[rng.randi() % paint.size()])
		if rng.randf() < 0.4:
			_crate(p + Vector3(0, 3.9, 0), rot + rng.randf_range(-10, 10), paint[rng.randi() % paint.size()])
	for i in 14:
		var p := free_spot(4.0)
		if p != Vector3.INF:
			_drum(p)
	for i in 4:
		var p := free_spot(5.0)
		if p != Vector3.INF:
			var xf := _at(p, Vector3(0, rng.randf() * 360.0, 0))
			_wreck(i, xf)
	for i in 18:
		var p := free_spot(4.0)
		if p != Vector3.INF:
			pickup_spots.append(p + Vector3(0, 1.2, 0))
	for z in [-86.0, -30.0, 12.0, 52.0, 92.0]:
		pickup_spots.append(_ground(0, z) + Vector3(0, 1.2, 0))
	for x in [-60.0, 62.0]:
		pickup_spots.append(_ground(x, -6) + Vector3(0, 1.2, 0))


## Die Anlage geht hinter der Mauer weiter.
func _beyond() -> void:
	for t in [["kolonne", 0.03], ["schornstein", 0.10], ["kugeltank", 0.17], ["tank", 0.24], ["schornstein", 0.33], ["kolonne", 0.41], ["tank", 0.47], ["ofen", 0.55], ["kugeltank", 0.62], ["schornstein", 0.69], ["kolonne", 0.78], ["tank", 0.85], ["ofen", 0.93]]:
		var at := rim(WALL + 24.0 + 14.0 * rng.randf(), t[1] * rim_long(WALL))
		var p := Vector3(at[0].x, far_height(at[0].x, at[0].y) - 0.4, at[0].y)
		var xf := _at(p, Vector3(0, rng.randf() * 360.0, 0))
		_model(t[0], xf, {"lack": "8f9a94", "lack2": "a8432a"})
		if t[0] == "kolonne":
			var f := Fx.flame(3.2, 20)
			f.position = xf * Vector3(-3.1, 27.2, -2.4)
			add_child(f)


	for t in [[0.075, 0], [0.29, 1], [0.515, 0], [0.74, 1], [0.97, 0]]:
		var at := rim(WALL + 26.0, t[0] * rim_long(WALL))
		_model("fabrik", _at(Vector3(at[0].x, far_height(at[0].x, at[0].y) - 1.0, at[0].y), Vector3(0, t[1] * 180.0 + rng.randf_range(-12.0, 12.0), 0)), Models.house(t[1] * 3))


const FRONT := 27.0  # Tempo der Feuerwalze
const LANE := 7.0
var front: Node3D
var burnt := {}


func event_text() -> String:
	return "FUNK: Überdruck in der Hauptleitung – Feuerwalze auf der %s!" % ("Ost-West-Straße" if _lane_x() else "Nord-Süd-Straße")


func event_every() -> float:
	return 62.0


func event_blocks() -> bool:
	return false


## Abwechselnd rollt das Feuer über die eine und die andere Hauptstraße.
func _lane_x() -> bool:
	return int(event_at / 31.0) % 2 == 0


func _lane(along: float) -> Vector3:
	var p := Vector2(along, -6.0) if _lane_x() else Vector2(0.0, along)
	return _ground(p.x, p.y)


func event_warn(game: Node3D) -> void:
	for i in 6:
		Fx.marker(game.fx, _lane(-85.0 + i * 34.0) + Vector3(0, 0.3, 0), LANE, EVENT_WARN, Color("ff5a2a"))


func event_begin(game: Node3D) -> void:
	burnt.clear()
	if game.time - event_at > 7.0:
		return
	game.boom(_lane(-100.0), 9.0)
	if front == null:
		front = Node3D.new()
		for i in 7:
			var f := Fx.flame(3.4, 34 if not mobile else 22)
			f.position = Vector3(-LANE + LANE * i / 3.0, 0.0, 1.2 * (i % 2))
			front.add_child(f)
		var l := OmniLight3D.new()
		l.light_color = Color("ff7a2e")
		l.light_energy = 9.0
		l.omni_range = 26.0
		l.position.y = 4.0
		front.add_child(l)
		add_child(front)
	front.rotation.y = -PI * 0.5 if _lane_x() else PI
	front.visible = true


func event_tick(t: float, _dt: float, game: Node3D) -> void:
	if front == null or not front.visible or t < 0.0:
		return
	var along := -100.0 + FRONT * t
	if along > 100.0:
		front.visible = false
		return
	front.position = _lane(along)
	# Alle vierzehn Meter platzt die Leitung unter der Straße auf
	var step := int(t * FRONT / 14.0)
	if step != burnt.get("step", -1):
		burnt["step"] = step
		game.boom(_lane(along) + front.global_basis.x * randf_range(-LANE, LANE) * 0.7, 3.4)
		Sfx.at("flamme", front.position, 5.0, 0.6)
	if not game.host() or not game.running:
		return
	var way := _lane(along + 1.0) - _lane(along)
	for v: Vehicle in game.vehicles.values():
		if v.state != Vehicle.DEAD and not burnt.has(v.vid) and _in_front(v.global_position, along):
			burnt[v.vid] = true
			game.damage(v, 40.0, -1, Arsenal.BURN, (way * 9.0 + Vector3.UP * 5.0) * v.mass, front.position)
			v.burn_t = maxf(v.burn_t, 3.0)
			v.burn_by = -1
	for i in props.size():
		if props[i].hp > 0.0 and _in_front(props[i].pos, along) and not burnt.has("p%d" % i):
			burnt["p%d" % i] = true
			game.damage_prop(i, 35.0, -1)


func _in_front(p: Vector3, along: float) -> bool:
	var q := Vector2(p.x, p.z + 6.0) if _lane_x() else Vector2(p.z, p.x)
	return absf(q.x - along) < 3.2 and absf(q.y) < LANE + 1.0 and p.y < 4.5


func act(dt: float, game: Node3D) -> void:
	clock = game.time if game else clock + dt
	var hot: bool = game != null and game.running and game.host()
	for v in vents:
		var t := fposmod(clock + v.off, BEAT)
		var on: bool = t > BEAT - BLOW and (game == null or game.running)
		var hiss: bool = t > BEAT - BLOW - 0.9 and not on
		if hiss and not v.hiss and game:
			Sfx.at("flamme", v.xf.origin, -14.0, 1.8)
		if on and not v.on and game:
			Sfx.at("flamme", v.xf.origin, 2.0, 0.8)
		v.hiss = hiss
		if on != v.on:
			v.on = on
			Fx.emit(v.fire, on)
		v.light.light_energy = move_toward(v.light.light_energy, (6.0 + randf() * 2.5) if on else (1.2 * randf() if hiss else 0.0), dt * 30.0)
		if on and hot:
			for c: Vehicle in game.vehicles.values():
				var l: Vector3 = v.xf.affine_inverse() * c.global_position
				if c.state != Vehicle.DEAD and l.z < 0.5 and l.z > -10.0 and absf(l.x) < 1.6 - l.z * 0.12 and absf(l.y) < 2.5:
					_scorch(c, game, 26.0 * dt)
	if hot:
		for c: Vehicle in game.vehicles.values():
			if c.state != Vehicle.DEAD and absf(c.global_position.y - 0.8) < 2.5 and Vector2(c.global_position.x, c.global_position.z + 62.0).length() < 5.5:
				_scorch(c, game, 12.0 * dt)


func _scorch(c: Vehicle, game: Node3D, amount: float) -> void:
	game.damage(c, amount, -1, Arsenal.BURN)
	c.burn_t = maxf(c.burn_t, 1.2)
	c.burn_by = -1
