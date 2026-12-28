extends Arena
## Schrottplatz: Gassen aus gestapelten Wagen, in der Mitte eine Presse, die im Takt zuschlägt, daneben ein Kran, der Autos fallen lässt.

const CRANE := Vector2(-52, 6)
const PRESS_BEAT := 9.0
const DROP_BEAT := 13.0
const OPEN := 5.6  # Höhe der Pressplatte in Ruhe

var ram: Node3D
var ram_body: AnimatableBody3D
var trolley: Node3D
var load_: AnimatableBody3D
var clock := 0.0
var hit_beat := -1
var drop_beat := -1
var warned := -1
var marks: Array[float] = []


func mood() -> Dictionary:
	return {
		"fog": Color("a39c8e"), "density": 0.0026, "ambient": 1.0, "exposure": 1.02, "saturation": 0.96, "scrap": 0.6,
		"sun": Color("ffdca2"), "power": 2.3, "angle": Vector3(-34, 58, 0),
		"low": Vector3(0.62, 0.56, 0.47), "mid": Vector3(0.42, 0.45, 0.47), "high": Vector3(0.17, 0.22, 0.28), "halo": Vector3(0.62, 0.46, 0.24), "photo": "truebe", "tone": Color(1.04, 1.0, 0.93, 1.0), "gain": 1.0, "haze": 6.0,
		"storm_fog": Color("6d5a3c"),
		"grass": 0.25, "light": Color("958470"), "dark": Color("6c5d4b"), "used": Color("40372c"), "slope": Color("6f5d47"), "salty": 0.12, "bedrock": 0.0,
		"rock_light": Color("7d6d58"), "rock_dark": Color("5a4c3d"), "rock_pale": Color("8a7f6e"),
	}


func plan() -> void:
	edge = 1.6
	start = [Vector2(92, 6), Vector2(40, 92), Vector2(-24, 94), Vector2(-94, 40), Vector2(-94, -20), Vector2(-34, -94), Vector2(24, -94), Vector2(92, -60), Vector2(90, 56), Vector2(-80, 84)]
	flats = [Vector3(0, 0, 30), Vector3(CRANE.x, CRANE.y, 24), Vector3(52, 40, 26), Vector3(56, -46, 26), Vector3(-44, -60, 24), Vector3(-40, 62, 22)]
	lines = [[PackedVector2Array([Vector2(0, -104), Vector2(0, 104)]), 7.0, Color(0.5, 0.45, 0.36, 0.5)], [PackedVector2Array([CRANE - Vector2(17, 0), CRANE + Vector2(17, 0)]), 4.0, Color(0.85, 0.6, 0.15, 0.7)],
		[PackedVector2Array([Vector2(0, -3.5), Vector2(0, 3.5)]), 12.0, Color(0.85, 0.3, 0.15, 0.7)]]
	danger = [Vector3(0, 0, 5), Vector3(CRANE.x, CRANE.y, 9)]


func relief(x: float, z: float) -> float:
	var h := level(noise.get_noise_2d(x, z) * 2.8 + 0.3, x, z)
	# Hinter dem Zaun türmt sich der Rest
	var out := rim_of(x, z)
	return h + smoothstep(WALL + 4.0, WALL + 26.0, out) * (11.0 + 9.0 * noise.get_noise_2d(x * 1.7, z * 1.7)) * smoothstep(WALL + 90.0, WALL + 40.0, out)


func paved(x: float, z: float) -> float:
	return maxf(smoothstep(10.0, 6.0, absf(x)) * 0.8, smoothstep(26.0, 18.0, Vector2(x, z).length()))


func open_at(p: Vector3) -> bool:
	return absf(p.x) > 8.0


func furnish() -> void:
	_apron()
	_fence("zaun", [{"lack": "6a6f62", "lack2": "6f4430"}, {"lack": "5c5a4c", "lack2": "7a6a44", "rost": "4a3226"}, {"lack": "7a5a40", "lack2": "56605e"}])
	_press()
	_crane()
	_lanes()
	_jumps()
	_clutter()
	_heaps()
	_junk(12, ["faesser2", "kanister", "stromerzeuger", "munitionskiste", "planenwagen", "holzkiste"])
	_stones(10, 110)


func _press() -> void:
	var xf := _at(_ground(0, 0) + Vector3(0, 0.05, 0))
	keep.append(Vector3(0, 0, 14))
	var blocks := [[Vector3(8.8, 2.8, 6.6), Vector3(0, 9.9, 0)], [Vector3(1.6, 2.4, 2.0), Vector3(5.4, 1.2, 0.4)]]
	for x in [-3.8, 3.8]:
		for z in [-2.7, 2.7]:
			blocks.append([Vector3(1.3, 9, 1.3), Vector3(x, 4.4, z)])
	_model("presse", xf, {"lack": "6f7a5a", "lack2": "a5661f"}, blocks)
	ram_body = AnimatableBody3D.new()
	ram_body.sync_to_physics = false
	ram_body.add_child(Models.node("pressplatte", Transform3D.IDENTITY, {"lack2": "a5661f"}))
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(6.2, 1.2, 5.6)
	cs.shape = b
	cs.position.y = 0.7
	ram_body.add_child(cs)
	ram_body.position = xf.origin + Vector3(0, OPEN, 0)
	add_child(ram_body)
	pickup_spots.append(xf.origin + Vector3(0, 1.2, 0))


func _crane() -> void:
	var p := _ground(CRANE.x, CRANE.y)
	keep.append_array([Vector3(CRANE.x, CRANE.y, 12), Vector3(CRANE.x - 17, CRANE.y, 8), Vector3(CRANE.x + 17, CRANE.y, 8), Vector3(CRANE.x - 9, CRANE.y, 9), Vector3(CRANE.x + 9, CRANE.y, 9)])
	var blocks := [[Vector3(35, 2.4, 3.0), Vector3(0, 13, 0)]]
	for x in [-17.0, 17.0]:
		for z in [-4.0, 4.0]:
			blocks.append([Vector3(1.0, 9.0, 2.4), Vector3(x, 4.0, z)])
		blocks.append([Vector3(0.6, 0.9, 8.0), Vector3(x, 1.2, 0)])
	_model("kran", _at(p), {"warn": "c78a1e", "lack2": "7c3a24"}, blocks)
	for x in [-17.0, 17.0]:
		add_child(MeshInstance3D.new())
		var rail := get_child(-1) as MeshInstance3D
		var bar := BoxMesh.new()
		bar.size = Vector3(0.3, 0.16, 34.0)
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color("3a3632")
		steel.metallic = 0.4
		steel.roughness = 0.6
		bar.material = steel
		rail.mesh = bar
		rail.position = p + Vector3(x, 0.02, 0)
	trolley = Node3D.new()
	trolley.position = p + Vector3(0, 12.0, 0)
	trolley.add_child(Models.node("magnet"))
	add_child(trolley)
	load_ = AnimatableBody3D.new()
	load_.sync_to_physics = false
	load_.add_child(Models.node("wrack1", _at(Vector3(0, -0.6, 0)), Models.junk(2)))
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(1.8, 1.4, 4.4)
	cs.shape = b
	load_.add_child(cs)
	load_.position = p + Vector3(0, 6.0, 0)
	add_child(load_)
	for i in 40:
		marks.append(rng.randf_range(-12.0, 12.0))
	pickup_spots.append_array([p + Vector3(-6, 1.2, 0), p + Vector3(6, 1.2, 0)])


## Reihen aus Altwagen, Würfeln und Containern bilden Gassen.
func _lanes() -> void:
	var cols := ["a8321f", "2f6f8f", "d0a028", "3f7a58", "c4622a", "7fa9a6"]
	var cubes: Array[Transform3D] = []
	var n := 0
	# Mitte, Richtung, Zahl der Stapel
	for r in [[Vector2(28, -22), 90.0, 4], [Vector2(28, 24), 90.0, 4], [Vector2(46, 34), 0.0, 4], [Vector2(62, 46), 0.0, 5], [Vector2(46, 62), 90.0, 3], [Vector2(46, -40), 0.0, 4], [Vector2(64, -52), 0.0, 5], [Vector2(50, -68), 90.0, 3],
			[Vector2(-30, -48), 0.0, 4], [Vector2(-50, -66), 90.0, 4], [Vector2(-58, -46), 0.0, 3], [Vector2(-28, 44), 0.0, 4], [Vector2(-44, 58), 90.0, 4], [Vector2(-58, 72), 0.0, 3], [Vector2(78, 0), 0.0, 3], [Vector2(-22, -14), 0.0, 2],
			[Vector2(28, -52), 0.0, 3], [Vector2(80, -36), 0.0, 4], [Vector2(80, 50), 0.0, 4], [Vector2(28, 46), 0.0, 3], [Vector2(62, 14), 90.0, 3], [Vector2(56, -22), 90.0, 3], [Vector2(-16, -64), 0.0, 3], [Vector2(-14, 66), 0.0, 3],
			[Vector2(-74, 58), 0.0, 4], [Vector2(-76, -62), 0.0, 4], [Vector2(-34, -28), 90.0, 3], [Vector2(-34, 30), 90.0, 3], [Vector2(56, 84), 90.0, 3], [Vector2(56, -86), 90.0, 3], [Vector2(-58, -86), 90.0, 3], [Vector2(-52, 88), 90.0, 3]]:
		var along := Vector2(0, 1).rotated(-deg_to_rad(r[1]))
		for i in int(r[2]):
			var q: Vector2 = r[0] + along * (i - (r[2] - 1) * 0.5) * 5.3
			var p := _ground(q.x, q.y)
			n += 1
			keep.append(Vector3(q.x, q.y, 4.5))
			if n % 4 == 0:
				# Ein Turm aus Würfeln statt eines Wagenstapels
				for c in [Vector3(-1.05, 0, -1.05), Vector3(-1.05, 0, 1.0), Vector3(1.0, 0, -1.0), Vector3(1.0, 0, 1.05), Vector3(0, 1.45, 0.1)]:
					var at: Vector3 = p + c
					cubes.append(Transform3D(Basis(Vector3.UP, rng.randi_range(0, 3) * PI * 0.5 + rng.randf_range(-0.12, 0.12)), at))
				_block(Vector3(4.0, 3.0, 4.0), _at(p + Vector3(0, 1.2, 0)))
			else:
				var xf := _at(p, Vector3(0, r[1] + rng.randf_range(-7, 7), 0))
				_model(["schrottstapel", "schrottstapel2"][n / 2 % 2], xf, {"lack": cols[n % 6], "lack2": cols[(n * 2 + 1) % 6], "weiss": cols[(n + 3) % 6], "warn": cols[(n * 5 + 2) % 6]}, [[Vector3(1.9, 2.8, 4.6), Vector3(0, 1.3, 0)]])
	_many(Models.mesh("wuerfel", {"lack": "a8321f", "lack2": "2f6f8f"}), cubes, 0.0)
	for t in [[Vector2(20, 60), 20.0, "3f7a58"], [Vector2(-78, 20), 84.0, "d0a028"], [Vector2(30, -84), 100.0, "2f6f8f"]]:
		var xf := _at(_ground(t[0].x, t[0].y), Vector3(0, t[1], 0))
		_model("bus", xf, {"lack": t[2], "lack2": "7c3a24"}, [[Vector3(2.6, 3.0, 11.0), Vector3(0, 1.5, 0)]])
		keep.append(Vector3(t[0].x, t[0].y, 9))
	var tp := _ground(18, 16)
	_model("wachturm", _at(tp, Vector3(0, 40, 0)), {}, [[Vector3(3.8, 9, 3.8), Vector3(0, 4.2, 0)]])
	keep.append(Vector3(18, 16, 6))


## Förderbänder als Schanzen und zwei Containerstapel zum Überfliegen.
func _jumps() -> void:
	for t in [[Vector2(0, -44), 0.0], [Vector2(0, 46), 180.0], [Vector2(74, 24), 90.0], [Vector2(-82, -34), 160.0]]:
		var xf := _at(_ground(t[0].x, t[0].y), Vector3(0, t[1], 0))
		var tilt := atan2(4.2, 15.0)
		_model("foerderband", xf, {"lack2": "7c3a24"})
		_block(Vector3(5.0, 0.5, 15.7), xf * Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(0, 1.88, 0)))
		for x in [-2.4, 2.4]:
			_block(Vector3(0.4, 3.0, 0.4), xf * _at(Vector3(x, 1.4, -6.6)))
		keep.append(Vector3(t[0].x, t[0].y, 12))
		var land: Vector3 = xf * Vector3(0, 0, -22)
		keep.append(Vector3(land.x, land.z, 9))
		pickup_spots.append(xf * Vector3(0, 6.0, -10.5))


func _clutter() -> void:
	for t in [[12.0, -12.0], [-12.0, 12.0], [54.0, 40.0], [55.0, -46.0], [-40.0, -56.0], [-36.0, 52.0], [-66.0, 0.0], [22.0, 0.0]]:
		_drum(_ground(t[0], t[1]))
	for t in [Vector2(-14, -20), Vector2(54, 52), Vector2(56, -60), Vector2(-44, -52), Vector2(-52, 66), Vector2(34, 2)]:
		_tyres(_ground(t.x, t.y))
	for b in [[14.0, 34.0, 30.0], [-14.0, -34.0, 30.0], [84.0, 30.0, 90.0], [-84.0, 60.0, 60.0], [36.0, 76.0, 0.0]]:
		_barricade(_ground(b[0], b[1]), b[2])
	_fire(_ground(-14, 24))
	_fire(_ground(70, -20))
	var paint: Array[String] = ["5e4636", "7c3a26", "8a6a30", "4d5654", "5a3a34"]
	for i in 12:
		var p := free_spot(5.5)
		if p == Vector3.INF:
			continue
		var rot := rng.randi_range(0, 1) * 90.0 + rng.randf_range(-8, 8)
		_crate(p + Vector3(0, 1.3, 0), rot, paint[rng.randi() % paint.size()])
		if rng.randf() < 0.5:
			_crate(p + Vector3(0, 3.9, 0), rot + rng.randf_range(-10, 10), paint[rng.randi() % paint.size()])
	for i in 7:
		var p := free_spot(5.0)
		if p != Vector3.INF:
			var xf := _at(p, Vector3(0, rng.randf() * 360.0, 0))
			_wreck(i, xf)
	for i in 10:
		var p := free_spot(4.0)
		if p != Vector3.INF:
			_drum(p)
	for i in 6:
		var p := free_spot(4.5)
		if p != Vector3.INF:
			_tyres(p)
	for t in [[54.0, 34.0], [54.0, -36.0], [-42.0, -46.0], [-38.0, 46.0], [0.0, 22.0], [0.0, -22.0], [0.0, 84.0], [0.0, -84.0]]:
		pickup_spots.append(_ground(t[0], t[1]) + Vector3(0, 1.2, 0))
	for i in 18:
		var p := free_spot(4.0)
		if p != Vector3.INF:
			pickup_spots.append(p + Vector3(0, 1.2, 0))


## Schrottberge hinter dem Zaun.
func _heaps() -> void:
	for kind in 4:
		var xfs: Array[Transform3D] = []
		for i in 82:
			var at := rim(WALL + 7.0 + 24.0 * rng.randf(), rng.randf() * rim_long(WALL))
			var s := rng.randf_range(1.1, 2.0)
			var p := Vector3(at[0].x, far_height(at[0].x, at[0].y) - 0.7 * s, at[0].y)
			xfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))) * Basis.from_scale(Vector3.ONE * s), p))
		_many(Models.mesh(["schrottstapel_fern", "wuerfel", "wrack_fern0", "wrack_fern1"][kind], Models.junk([1, 7, 2, 0][kind]).merged({"fern": 1})), xfs, 0.0)
	for t in [0.12, 0.38, 0.6, 0.87]:
		var at := rim(WALL + 34.0, t * rim_long(WALL))
		_model("kran", _at(Vector3(at[0].x, far_height(at[0].x, at[0].y) - 2.0, at[0].y), Vector3(0, t * 720.0, 0)), {"warn": "8a6a30"})


## Höhe der Pressplatte zum Zeitpunkt t im Takt: kurzes Zucken als Warnung, dann schlägt sie zu.
static func ram_at(t: float) -> float:
	if t < 5.6:
		return OPEN
	if t < 6.6:
		return OPEN - 0.5 + 0.12 * sin(t * 40.0)
	if t < 6.95:
		return lerpf(OPEN - 0.5, 0.1, pow((t - 6.6) / 0.35, 2.0))
	if t < 7.6:
		return 0.1
	return lerpf(0.1, OPEN, smoothstep(7.6, PRESS_BEAT, t))


func act(dt: float, game: Node3D) -> void:
	clock = game.time if game else clock + dt
	var base := _ground(0, 0).y + 0.05
	var beat := int(clock / PRESS_BEAT)
	var t := fposmod(clock, PRESS_BEAT)
	var y := ram_at(t)
	# Wer drinsteht, wird zerquetscht und hinausgedrückt; die Platte bleibt solange auf ihm stehen
	var inside: Array[Vehicle] = []
	if game:
		for v: Vehicle in game.vehicles.values():
			if v.state != Vehicle.DEAD and absf(v.global_position.x) < 3.2 and absf(v.global_position.z) < 3.4 + Data.VEHICLES[v.kind].size.z * 0.25 and v.global_position.y < 4.0:
				inside.append(v)
				y = maxf(y, Data.VEHICLES[v.kind].size.y + 0.9)
	ram_body.position.y = base + y
	if t >= 6.95 and hit_beat != beat:
		hit_beat = beat
		if game and game.running:
			Sfx.at("crash", Vector3(0, 1, 0), 6.0, 0.6)
			Fx.debris(game.fx, Vector3(0, 0.6, 3.2), 6, Color("4a4038"), 5.0)
			Fx.sparks(game.fx, Vector3(0, 0.8, -3.2), Color("ffc27a"), 14)
			if game.me() and game.me().global_position.length() < 40.0:
				game.shake = maxf(game.shake, 0.5)
			if game.host():
				for v in inside:
					game.damage(v, 80.0, -1, Arsenal.WALL, Vector3(0, 0, signf(v.global_position.z + 0.01)) * v.mass * 13.0, v.global_position + Vector3.UP * 3.0)
	_haul(game)


const PULL := 19.0
const PULL_TIME := 5.0


func event_text() -> String:
	return "FUNK: Magnetkran überladen – Abstand halten!"


func event_every() -> float:
	return 48.0


func event_blocks() -> bool:
	return false


func _magnet() -> Vector3:
	return _ground(trolley.position.x, trolley.position.z) + Vector3(0, 0.6, 0)


func event_warn(game: Node3D) -> void:
	Fx.marker(game.fx, _magnet(), PULL, EVENT_WARN, Color(0.45, 0.75, 1.0))


## Überladen zieht der Magnet alles Blech in der Nähe zu sich und lässt Funken schlagen.
func event_tick(t: float, _dt: float, game: Node3D) -> void:
	if t < 0.0 or t > PULL_TIME:
		return
	var p := _magnet()
	var beat := Engine.get_physics_frames()
	if beat % 30 == 0:
		Fx.ring(game.fx, p, PULL, Color(0.45, 0.75, 1.0, 0.5), 0.45)
		Sfx.at("impuls", p, 0.0, 0.8)
	for v: Vehicle in game.vehicles.values():
		var pull := p - v.global_position
		pull.y = 0.0
		var far := pull.length()
		if v.state != Vehicle.ALIVE or far > PULL:
			continue
		if (beat + v.vid * 5) % 22 == 0:
			Fx.bolt(game.fx, load_.global_position, v.global_position + Vector3.UP * 0.6, Color(0.6, 0.85, 1.0), 0.07, 0.14)
		if game.host() and game.running:
			v.apply_central_force((pull.normalized() * (17.0 * (1.0 - far / PULL * 0.55)) * smoothstep(0.5, 4.0, far) + Vector3.UP * 3.0) * v.mass)
			game.damage(v, 3.0 / 60.0, -1, Arsenal.WALL)


## Der Kran fährt zum nächsten Punkt, lässt den Wagen fallen und holt ihn wieder ab.
func _haul(game: Node3D) -> void:
	var p := _ground(CRANE.x, CRANE.y)
	var beat := int(clock / DROP_BEAT)
	var t := fposmod(clock, DROP_BEAT)
	var from := marks[beat % marks.size()]
	var to := marks[(beat + 1) % marks.size()]
	var x := lerpf(from, to, smoothstep(3.4, 7.5, t))
	trolley.position = p + Vector3(x, 12.0, 0)
	var sway := sin(clock * 2.1) * 0.05 + (to - from) * 0.012 * sin(clamp((t - 3.4) / 4.1, 0.0, 1.0) * TAU)
	trolley.rotation.z = sway
	# Bis 1,6 liegt der Wagen noch, dann zieht ihn der Magnet hoch
	var high := lerpf(0.75, 6.1, smoothstep(1.6, 3.4, t))
	if t > 9.0:
		high = maxf(0.75, 6.1 - 14.0 * pow(t - 9.0, 2.0))
	var drop := 0.0 if t > 3.4 and t < 9.0 else (1.0 - smoothstep(1.6, 3.4, t) if t < 3.4 else 0.0)
	trolley.scale.y = 1.0 + drop * 0.98
	load_.position = p + Vector3(x - sin(sway) * 6.0 * float(high > 3.0), high, 0)
	load_.rotation = Vector3(0, 0.5 + beat * 1.3 + (1.3 * smoothstep(3.4, 7.5, t)), sway)
	var land := p + Vector3(x, 0.2, 0)
	if t > 7.7 and warned != beat:
		warned = beat
		if game and game.running:
			Fx.marker(game.fx, land, 4.0, 1.9, Color("ff5a2a"))
			Sfx.at("zahl", land + Vector3.UP * 3.0, 0.0, 0.7)
	if t > 9.62 and drop_beat != beat:
		drop_beat = beat
		if game and game.running:
			Sfx.at("crash", land, 6.0, 0.7)
			Fx.debris(game.fx, land + Vector3.UP * 0.5, 12, Color("4d5a58"), 7.0)
			Fx.wave(game.fx, land + Vector3.UP * 0.3, 6.0, Color(0.6, 0.5, 0.36, 0.5))
			if game.me() and game.me().global_position.distance_to(land) < 35.0:
				game.shake = maxf(game.shake, 0.6)
			if game.host():
				for v: Vehicle in game.vehicles.values():
					var away := v.global_position - land
					away.y = 0.0
					if v.state != Vehicle.DEAD and away.length() < 4.4:
						var push := (away.normalized() if away.length() > 0.3 else Vector3.BACK) + Vector3.UP * 0.3
						game.damage(v, 60.0, -1, Arsenal.WALL, push * v.mass * 12.0, v.global_position + Vector3.UP * 3.0)
