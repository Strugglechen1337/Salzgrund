extends Node3D
## Das Match. Der Gastgeber rechnet alles und verteilt Ereignisse, die Mitspieler zeigen es an.

signal ended(title: String, won: bool)
signal feed(text: String, color: Color)
signal banner(text: String, color: Color)
signal killed(killer: Vehicle, victim: Vehicle, weapon: int)
signal combo_shown(mult: float, damage: float, vid: int)
signal hit_from(pos: Vector3, amount: float)

const STORM_LONG := 34.0
const COMEBACK := 2.5  # Sekunden vom Totalschaden bis zum Wiedereinstieg
const OBJ_GOAL := 100.0
const ZONE_R := 11.5
const PLATES := 0.68  # Anteil eines Treffers, der durch die Platten des Konvoi-Lasters geht: So hält er ungefähr jede zweite Runde durch
const BOSS_NAMES: Array[String] = ["EISENFRESSER", "ROSTKÖNIG", "SALZBRECHER"]
const CONVOY_ROUTES: Dictionary = {
	0: [Vector3(64, 0, -64), Vector3(-64, 0, -64), Vector3(-64, 0, 64), Vector3(64, 0, 64)],
	1: [Vector3(58, 0, -58), Vector3(-58, 0, -58), Vector3(-58, 0, 58), Vector3(58, 0, 58)],
	2: [Vector3(62, 0, -60), Vector3(-62, 0, -60), Vector3(-62, 0, 60), Vector3(62, 0, 60)],
	3: [Vector3(64, 0, -62), Vector3(-44, 0, -52), Vector3(-64, 0, 62), Vector3(64, 0, 62)],
	4: [Vector3(66, 0, -62), Vector3(-66, 0, -62), Vector3(-66, 0, 62), Vector3(66, 0, 62)],
	5: [Vector3(66, 0, -54), Vector3(-66, 0, -54), Vector3(-66, 0, 54), Vector3(66, 0, 54)],
}

var active := false
var running := false
var cfg := {}
var mode := "gefecht"
var mutator := 0  # Data.MUTATORS-Index
var difficulty := 1
var arena: Arena
var arms: Arsenal
var nav: Nav
var vehicles := {}
var pickups := {}
var respawns: Array[Dictionary] = []
var local_vid := -1
var countdown := 0.0
## Vor dem Countdown warten alle, bis auch das langsamste Gerät die Arena geladen hat
## Ereignisse, die ein Nachzügler nicht mehr zu sehen braucht
const PASSING := ["say", "crash", "combo", "cone", "bolt", "rail", "rope", "warn", "strike", "emp", "special"]
var hold := false
var hold_t := 0.0
var waiting := {}
var backlog := {}  # Fahrer, der noch lädt -> aufgehobene Ereignisse
var frames := 0
var smooth := 0  # flüssige Bilder in Folge, erst dann ist ein Gerät wirklich bereit
var frame_at := 0
var begun_at := 0
var told := false
var go_at := 0
var probe: Node3D
var time := 0.0
var wave := 0
var wave_wait := 0.0
var storm_clock := -1.0
var storm_wait := 40.0
var event_wait := 45.0  # bis zum Ereignis der Arena
var bolt_wait := 0.0
var next_id := 1
var snap_t := 0.0
var over := false
var autopilot := false  # nur für Tests: die KI fährt auch das eigene Fahrzeug
var controls: Node
var cam: Camera3D
var shake := 0.0
var flash := 0.0
var local_swaps := 0
var fx: Node3D
var loose: Array[RigidBody3D] = []
var skids: MultiMesh
var skid_next := 0
var kick := 0.0
var cam_blocked := 0.0
var cam_push := Vector3.ZERO
var lens := SphereShape3D.new()
var cam_over := 0.0  # wie weit die Kamera gerade über einen fremden Wagen gehoben ist
var cam_roll := 0.0
var cam_dir := Vector3.FORWARD
var cam_who := -1
var last_down := {}  # letzter Ausfall: {vid, by, at} für die Schlussszene
var finale := {}  # laufende Schlussszene: {who, winner, t, ang}
var dueling := false
var limit := 0.0  # Sekunden, nach denen abgerechnet wird; 0: Der letzte Fahrer gewinnt
var due := {}  # vid -> Sekunden bis zum Wiedereinstieg (Gastgeber)
var tally := {}  # vid -> [Abschüsse, Schaden, Eingesteckt, Fundstücke, beste Kette, Strecke], zählt der Gastgeber
var heat := 0.0  # wie heftig gerade gekämpft wird, steuert die Musik
var told_at := 0
var count_shown := 0
var spec_vid := -1  # wem man nach dem Ausscheiden zuschaut
var bounty_target := -1
var bounty_value := 0
var bounty_remaining := 0.0
var last_killer := {}
var revenge_count := {}
var hurt_me := {}  # Fahrer -> wie oft er den eigenen Wagen erledigt hat
var rival_beaten := 0
var weapon_damage := {}  # Fahrzeugnummer -> Waffe -> Schaden
var bounty_scores := {}
var boss_killed := false
var kill_by := -1  # Abschuss-Rückblick: wer hat uns erledigt
var kill_weapon := -1
var kill_cam_t := 0.0
var supply_wait := 52.0  # Sekunden bis zur nächsten Versorgungskapsel
var devil_on := false  # Staubteufel im Sandsturm
var devil_pos := Vector3.ZERO
var devil_dir := Vector3.FORWARD
var devil_fx: Node3D
var devil_t := 0.0
var funk_30 := false  # CB-Funk "Letzte 30 Sekunden"
# Witzige Runden-Rekorde ("Momente des Gefechts")
var air_from := {}  # vid -> Absprungpunkt
var best_jump := ["", 0.0]  # [Name, Meter]
var wheels_torn := 0
var closest_hp := ["", 999.0]  # [Name, tiefste überlebte HP]
var match_highlights: Array[String] = []
# Zielmodi: König der Düne (zone) und Sprit-Raub (kanister)
var obj_scores := {}  # team -> Punkte bis OBJ_GOAL
var zone_pos := Vector3.ZERO
var zone_owner := -1
var zone_t := 0.0
var zone_fx: Node3D
var canister_pos := Vector3.ZERO
var canister_by := -1
var canister_fx: Node3D
var convoy_stage := 3  # 75 %, 50 %, 25 % Panzerung -> Konvoi wirft Ladung ab


func host() -> bool:
	return Net.is_host()


## Wer noch lädt, bekommt seine Ereignisse gesammelt nachgereicht (siehe _keep_for). Das Netzprotokoll verdoppelt sonst bei
## jedem unbeantworteten Paket die Wartezeit, und das Startsignal käme erst lange nach dem Laden an.
func ev(kind: String, args: Array) -> void:
	if Net.online and waiting.keys().any(func(id: int) -> bool: return id != Net.my_id()):
		for id in multiplayer.get_peers():
			if waiting.has(id):
				_keep_for(id, kind, args)
			else:
				_ev.rpc_id(id, kind, args)
		_ev(kind, args)
	else:
		_ev.rpc(kind, args)


## Nur was bleibt, zählt für Nachzügler: verpuffte Schüsse und reine Effekte fallen weg.
func _keep_for(id: int, kind: String, args: Array) -> void:
	if kind in PASSING:
		return
	var list: Array = backlog.get_or_add(id, [])
	if kind == "boom" or kind == "thud":
		list.assign(list.filter(func(e: Array) -> bool: return not (e[0] in ["shot", "stick"] and e[1][0] == args[0])))
		return
	list.append([kind, args.duplicate(true), Time.get_ticks_msec()])


func _hand_over(id: int) -> void:
	for e: Array in backlog.get(id, []):
		if e[0] in ["field", "oil"]:
			e[1][3] -= (Time.get_ticks_msec() - e[2]) / 1000.0
			if e[1][3] <= 0.0:
				continue
		_ev.rpc_id(id, e[0], e[1])
	backlog.erase(id)


@rpc("authority", "call_local", "reliable")
func _ev(kind: String, args: Array) -> void:
	if not active:
		return
	if has_method("e_" + kind):
		callv("e_" + kind, args)
	elif arms.has_method("e_" + kind):
		arms.callv("e_" + kind, args)


func shot_line(vid: int, weapon: int, from: Vector3, to: Vector3, hit: int) -> void:
	if Net.online:
		for id in multiplayer.get_peers():
			if not waiting.has(id):
				_gun.rpc_id(id, vid, weapon, from, to, hit)
	_gun(vid, weapon, from, to, hit)


## Leuchtspur einer Kugel. hit: 0 daneben, 1 Umgebung, 2 Fahrzeug
@rpc("authority", "call_local", "unreliable")
func _gun(vid: int, weapon: int, from: Vector3, to: Vector3, hit: int) -> void:
	if not active or not vehicles.has(vid):
		return
	var hot := weapon == Data.DREH
	if weapon != Data.TURM:
		var v: Vehicle = vehicles[vid]
		from = v.gun_tip(signf(v.to_local(from).x))
	Fx.line(fx, from.lerp(to, 0.08), to, Color(1, 0.8, 0.4, 0.85), 0.09 if hot else 0.06, 0.05)
	Fx.muzzle(fx, from, (to - from).normalized(), 1.25 if hot else 0.95)
	var shooter: Vehicle = vehicles[vid]
	if cam and cam.global_position.distance_squared_to(from) < 900.0:
		Fx.casing(fx, from + shooter.global_basis.z * 0.7, shooter.global_basis.x, shooter.linear_velocity)
	if hit > 0:
		Fx.sparks(fx, to, Color("ffd27a"), 6 if hit == 2 else 3)
	Sfx.at("dreh" if hot else "mg", from, -6.0 if hot else -5.0)
	if hit == 2:
		if randf() < 0.35:
			Sfx.at("kling", to, -8.0, randf_range(1.1, 1.45))
			# Sichtbarer Querschläger: Funkenstrahl prallt schräg von der Panzerung ab
			var ric_dir := ((from - to).normalized() + Vector3(randf_range(-0.7, 0.7), randf_range(0.3, 0.9), randf_range(-0.7, 0.7))).normalized()
			Fx.line(fx, to, to + ric_dir * randf_range(4.5, 9.0), Color(1.0, 0.9, 0.55, 0.9), 0.05, 0.08)
		if vid == local_vid:
			combo_shown.emit(1.0, 0.0, -1)


# --- Aufbau ------------------------------------------------------------------

func start(c: Dictionary) -> void:
	clear()
	cfg = c
	mode = c.mode
	mutator = clampi(int(c.get("mutator", 0)), 0, Data.MUTATORS.size() - 1)
	difficulty = c.diff
	limit = 60.0 * c.get("back", 0)
	if mutator == 2:
		storm_wait = 1.0
	due.clear()
	active = true
	Net.patience(true)
	Fx.warm()
	fx = Node3D.new()
	add_child(fx)
	_make_skids()
	arena = Arena.make(c.get("arena", 0))
	add_child(arena)
	arena.build(c.seed, int(c.get("tod", 0)))
	if c.has("event_at"):
		arena.event_set(c.event_at)
	Fx.set_dim(1.0 - 0.62 * arena.look.night)
	Fx.earth = arena.look.dust.lerp(arena.look.light, 0.4)
	Fx.lean = arena.mobile
	arms = Arsenal.new()
	arms.game = self
	add_child(arms)
	for info in c.roster:
		_add_vehicle(info, info.vid)
	cam = Camera3D.new()
	cam.fov = 68
	cam.far = 420
	add_child(cam)
	cam.make_current()
	var v: Vehicle = vehicles.get(local_vid)
	if v:
		# Anflug von schräg oben während des Countdowns
		cam.global_position = v.global_position + Vector3(0, 13, 0) - v.forward() * 30.0 + v.global_basis.x * 16.0
	countdown = 0.0 if c.get("late", false) else 3.6
	if host():
		for o: Vehicle in vehicles.values():
			if o.rival:
				feed.emit.call_deferred(Lang.t("%s ist wieder da. Ihr habt eine Rechnung offen.") % o.pname, Color("ff6a3a"))
	count_shown = 0
	hold = not c.get("late", false)
	running = bool(c.get("late", false))
	hold_t = 0.0
	frames = 0
	smooth = 0
	told = false
	begun_at = Time.get_ticks_msec()
	waiting.clear()
	Voice.loading = waiting
	backlog.clear()
	for info in c.roster:
		if info.peer != 0:
			waiting[info.peer] = true
	if host():
		for i in arena.pickup_spots.size():
			_spawn_pickup(_roll(), arena.pickup_spots[i], i, randf() < 0.2 and mode != "probe")
		if mode == "probe":
			# Direkt vor dem eigenen Wagen liegen Beispiel-Waffen zum sofortigen Testen
			var v0: Vehicle = vehicles.get(local_vid)
			if v0:
				var sample := [Data.SPUER, Data.SCHROT, Data.SAEGE, Data.FLAMME, Data.SCHIENE, Data.HAFT, Data.P_SPEZIAL, Data.P_NITRO]
				for i in sample.size():
					var p := v0.global_position + v0.forward() * (14.0 + i * 7.0) + v0.global_basis.x * ((i % 2) * 5.0 - 2.5)
					_spawn_pickup(sample[i], arms.floor_at(p) + Vector3.UP * 1.2, -1, false)
		elif mode == "zone":
			zone_t = 0.0
			_move_zone()
		elif mode == "kanister":
			_drop_canister(arms.floor_at(Vector3.ZERO) + Vector3.UP * 1.2)


## Generalprobe hinter dem Ladebild: Jeder Effekt und jedes Geschoss wird einmal gezeichnet, damit die Grafikkarte
## alles kennt, bevor es ernst wird.
func _rehearse() -> void:
	probe = Node3D.new()
	fx.add_child(probe)
	var ahead := -cam.global_basis.z
	var side := cam.global_basis.x
	var at := cam.global_position + ahead * 16.0
	Fx.boom(probe, at, 7.5)
	Fx.boom(probe, at + side * 3.0, 4.0, true)
	Fx.sparks(probe, at)
	Fx.muzzle(probe, at, side)
	Fx.casing(probe, at, side, Vector3.UP)
	Fx.chips(probe, at, Vector3.UP, Color.GRAY, 3)
	Fx.chips(probe, at, Vector3.UP, Color.GRAY, 3, true)
	Fx.bolt(probe, at - side * 3.0, at + side * 3.0, Color("9ad0ff"), 0.09, 1.0)
	Fx.marker(probe, at, 3.0, 1.0, Color.RED)
	var things: Array[Node3D] = [Fx.fire(), Fx.jet_flame(), Fx.dust(), Fx.burning_tail(1.0), Fx.beacon(Color.WHITE)]
	for w in range(1, Data.WEAPONS.size()):
		things.append(arms._shot_node(w, 0))
	var bubble := MeshInstance3D.new()
	bubble.mesh = SphereMesh.new()
	bubble.material_override = Fx.shield_mat()
	things.append(bubble)
	var motor := MeshInstance3D.new()
	motor.mesh = Models.engine()
	things.append(motor)
	things.append(arms.puddle(1, at, 2.0))
	things.append(arms.rope_node())
	things.append(Vehicle.wanted_sign())
	things.append(Arsenal.drone_node())
	Fx.wave(probe, at, 3.0, Color(0.9, 0.75, 0.5, 0.6), 0.5)
	Fx.debris(probe, at, 3, Color.GRAY, 2.0, true)
	Fx.debris(probe, at, 3, Color.GRAY, 2.0)
	Fx.ring(probe, at, 3.0, Color(0.45, 0.75, 1.0, 0.5), 0.45)
	for i in things.size():
		things[i].position = at + side * (i % 9 - 4.0) + Vector3.UP * (i / 9 - 1.0)
		probe.add_child(things[i])
		Fx.emit(things[i], true)


## Reifenspuren: ein Ringpuffer aus flachen Streifen, ein einziger Draw Call.
func _make_skids() -> void:
	skids = MultiMesh.new()
	skids.transform_format = MultiMesh.TRANSFORM_3D
	var q := PlaneMesh.new()
	q.size = Vector2(0.36, 1.3)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.07, 0.05, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	skids.mesh = q
	skids.instance_count = 900
	for i in skids.instance_count:
		skids.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -60, 0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = skids
	mi.custom_aabb = AABB(Vector3(-130, -20, -130), Vector3(260, 60, 260))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	skid_next = 0


func skid(v: Vehicle, heavy := true) -> void:
	var vel := v.linear_velocity if v.sim else v.net_vel
	vel.y = 0.0
	if vel.length() < 3.0:
		return
	var sc := Vector3(1.0, 1.0, 1.0) if heavy else Vector3(0.72, 1.0, 0.85)
	for i in range(v.steer_count, v.wheels.size()):
		var p: Vector3 = v.wheels[i].global_position
		var hit := arms.ray(p, p + Vector3.DOWN * (v.wheel_r + 0.5), 1)
		if hit.is_empty():
			continue
		var n: Vector3 = hit.normal
		skids.set_instance_transform(skid_next, Transform3D(Basis.looking_at(vel.normalized().slide(n).normalized(), n).scaled(sc), hit.position + n * 0.05))
		skid_next = (skid_next + 1) % skids.instance_count


## Kurzer Zeitstopp bei schweren Treffern. Im Netzwerk nur Kamerawucht, damit alle im Takt bleiben.
func punch(strength: float) -> void:
	kick = maxf(kick, strength)
	shake = maxf(shake, strength * 0.6)
	if Net.online or Engine.time_scale < 1.0 or autopilot:
		return
	Engine.time_scale = 0.12
	get_tree().create_timer(0.04 + 0.05 * strength, true, false, true).timeout.connect(func() -> void: Engine.time_scale = 1.0)


## Abgerissenes Blech oder Rad: fliegt auf jedem Gerät für sich, liegt kurz herum und verschwindet.
func throw_part(v: Vehicle, node: MeshInstance3D, zone: int, burnt: float, force := 1.0, burning := false) -> void:
	loose = loose.filter(func(x: Variant) -> bool: return is_instance_valid(x))
	if loose.size() >= (9 if arena.mobile else 22):
		loose.pop_front().queue_free()
	var box := node.mesh.get_aabb()
	var b := RigidBody3D.new()
	b.collision_layer = 0
	b.collision_mask = 1
	b.mass = 30.0
	var mi := MeshInstance3D.new()
	mi.mesh = node.mesh
	mi.material_override = node.material_override
	mi.position = -box.get_center()
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = (box.size * node.global_basis.get_scale()).max(Vector3.ONE * 0.08)
	mi.scale = node.global_basis.get_scale()
	mi.position *= mi.scale
	cs.shape = s
	b.add_child(cs)
	fx.add_child(b)
	mi.set_instance_shader_parameter("zones", v.zones)
	mi.set_instance_shader_parameter("burnt", burnt)
	var at := node.global_transform
	b.global_transform = Transform3D(at.basis.orthonormalized(), at * box.get_center())
	var out: Vector3 = v.global_basis * [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(1, 0, 0)][zone]
	var vel := v.linear_velocity if v.sim else v.net_vel
	b.linear_velocity = vel * 0.7 + out * randf_range(2, 5) * force + Vector3.UP * randf_range(3, 7) * force
	b.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
	loose.append(b)
	Fx.sparks(fx, b.global_position, Color("ffd27a"), 8)
	Sfx.at("blech", b.global_position, -2.0)
	if burning:
		var tail := Fx.burning_tail(clampf(box.size.length() * 0.6, 0.7, 1.5))
		b.add_child(tail)
		b.create_tween().tween_interval(randf_range(1.6, 3.2)).finished.connect(func() -> void: Fx.emit(tail, false))
	Fx.expire(b, randf_range(7.0, 9.0) if arena.mobile else randf_range(11.0, 15.0))


func clear() -> void:
	active = false
	running = false
	Engine.time_scale = 1.0
	for n in get_children():
		# Bis zum Löschen am Bildende nichts mehr rechnen lassen, sonst greifen Wagen auf schon Geleertes zu
		n.set_process(false)
		n.set_physics_process(false)
		n.queue_free()
	vehicles = {}
	tally = {}
	pickups = {}
	respawns = []
	loose = []
	arena = null
	arms = null
	nav = null
	cam = null
	local_vid = -1
	time = 0.0
	wave = 0
	wave_wait = 0.0
	storm_clock = -1.0
	storm_wait = 40.0
	event_wait = randf_range(35.0, 55.0)
	over = false
	flash = 0.0
	heat = 0.0
	local_swaps = 0
	spec_vid = -1
	boss_killed = false
	bounty_target = -1
	bounty_value = 0
	bounty_remaining = 0.0
	bounty_scores = {}
	weapon_damage = {}
	last_killer = {}
	revenge_count = {}
	hurt_me = {}
	rival_beaten = 0
	kill_by = -1
	kill_weapon = -1
	kill_cam_t = 0.0
	last_down = {}
	finale = {}
	dueling = false
	supply_wait = 52.0
	devil_on = false
	devil_pos = Vector3.ZERO
	devil_fx = null
	devil_t = 0.0
	funk_30 = false
	air_from = {}
	best_jump = ["", 0.0]
	wheels_torn = 0
	closest_hp = ["", 999.0]
	match_highlights = []
	obj_scores = {}
	zone_pos = Vector3.ZERO
	zone_owner = -1
	zone_t = 0.0
	zone_fx = null
	canister_pos = Vector3.ZERO
	canister_by = -1
	canister_fx = null
	convoy_stage = 3
	Sfx.engine_off()
	Sfx.set_storm(0.0)
	Livery.trim_cache()


func _add_vehicle(info: Dictionary, spawn: int) -> void:
	var v := Vehicle.new()
	var xf := arena.spawns[spawn % arena.spawns.size()]
	v.transform = xf
	v.net_pos = xf.origin
	v.net_rot = xf.basis.get_rotation_quaternion()
	v.setup(self, info, host())
	v.net_pos = xf.origin
	add_child(v)
	vehicles[v.vid] = v
	if mode == "leiter":
		# Kurze Duelle, damit die Leiter vorankommt
		v.armor_max *= 0.35
		v.armor = v.armor_max
		v.climb(0)
	if v.peer == Net.my_id():
		local_vid = v.vid


func me() -> Vehicle:
	return vehicles.get(local_vid)


func is_spectating() -> bool:
	var m := me()
	return active and (m == null or m.state == Vehicle.DEAD)


func watching() -> Vehicle:
	var m := me()
	if m and m.state != Vehicle.DEAD:
		return m
	var cur: Vehicle = vehicles.get(spec_vid)
	if cur and cur.state == Vehicle.ALIVE:
		return cur
	for o: Vehicle in vehicles.values():
		if o.state == Vehicle.ALIVE and is_friend(o):
			spec_vid = o.vid
			return o
	for o: Vehicle in vehicles.values():
		if o.state == Vehicle.ALIVE:
			spec_vid = o.vid
			return o
	return null


func step_spec(dir: int) -> void:
	var list: Array[Vehicle] = []
	for o: Vehicle in vehicles.values():
		if o.state == Vehicle.ALIVE:
			list.append(o)
	if list.is_empty():
		return
	var idx := 0
	for i in list.size():
		if list[i].vid == spec_vid:
			idx = i
			break
	spec_vid = list[posmod(idx + dir, list.size())].vid


func active_boss() -> Vehicle:
	for v: Vehicle in vehicles.values():
		if v.boss and v.state == Vehicle.ALIVE:
			return v
	return null


func active_convoy() -> Vehicle:
	for v: Vehicle in vehicles.values():
		if v.convoy and v.state == Vehicle.ALIVE:
			return v
	return null


func convoy_route() -> Array:
	var a_idx: int = clampi(int(cfg.get("arena", 0)), 0, Data.ARENAS.size() - 1)
	return CONVOY_ROUTES.get(a_idx, CONVOY_ROUTES[0])


func is_friend(v: Vehicle) -> bool:
	var m := me()
	return m != null and m.team == v.team


func alive(team := -1) -> int:
	var n := 0
	for v: Vehicle in vehicles.values():
		if v.state == Vehicle.ALIVE and (team < 0 or v.team == team):
			n += 1
	return n


# --- Takt --------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not active:
		return
	if hold:
		hold_t += dt
		if nav == null and host() and hold_t > 0.2:
			nav = Nav.new()
			nav.build(arena)
		if host() and (waiting.is_empty() or hold_t > 25.0):
			ev("go", [])
	elif countdown > 0.0:
		# Gäste zählen nach der Uhr, damit Ruckler sie nicht hinter den Gastgeber zurückwerfen
		countdown = countdown - dt if host() else 3.6 - (Time.get_ticks_msec() - go_at) / 1000.0
		if ceili(countdown) != count_shown and countdown > 0.0 and countdown <= 3.0:
			count_shown = ceili(countdown)
			Sfx.ui("zahl", -4.0)
		if countdown <= 0.0:
			running = true
			Sfx.ui("los", -2.0)
			# Kurzer Startschutz
			for v: Vehicle in vehicles.values():
				v.shield_t = maxf(v.shield_t, 3.0)
	if running:
		time += dt
	_storm(dt)
	arena.act(dt, self)
	arena.run_event(dt, self)
	_read_local()
	if host():
		for v: Vehicle in vehicles.values():
			if v.state == Vehicle.ALIVE and running:
				# Wer noch lädt, steht nicht als Zielscheibe herum, solange fährt die KI
				if v.peer == 0 or waiting.has(v.peer) or (autopilot and v.vid == local_vid):
					Ai.think(v, self, dt)
			arms.drive(v, dt)
			if running and not over:
				_note(v.vid, 5, absf(v.speed_fwd()) * dt)
				_track_feats(v)
		_pickups_tick(dt)
		_devil_tick(dt)
		_rules(dt)
		snap_t -= dt
		if snap_t <= 0.0 and Net.online:
			snap_t = 1.0 / 30.0
			_send_snap()
	arms.tick(dt)


func e_go() -> void:
	print("Los nach %.1f s Laden" % ((Time.get_ticks_msec() - begun_at) / 1000.0))
	hold = false
	if not host():
		Net.patience(false)
	if is_instance_valid(probe):
		probe.queue_free()
	go_at = Time.get_ticks_msec()


## Meldet dem Gastgeber, dass die Arena steht und die ersten Bilder gezeichnet sind.
@rpc("any_peer", "call_local", "reliable")
func _loaded() -> void:
	var id := maxi(1, multiplayer.get_remote_sender_id())
	if not host() or not waiting.has(id):
		return
	waiting.erase(id)
	_hand_over(id)
	Net.patience(false, id)


func _read_local() -> void:
	var v := me()
	if v == null or controls == null or (autopilot and host()):
		return
	var c: Dictionary = controls.read()
	if c.swap:
		local_swaps += 1
		Sfx.ui("wechsel", -8.0)
	if host():
		v.throttle = c.throttle
		v.steer = c.steer
		v.bits = c.bits
		v.swaps = local_swaps
	else:
		v.steer = c.steer
		_input_from.rpc_id(1, c.throttle, c.steer, c.bits, local_swaps)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _input_from(th: float, st: float, b: int, sw: int) -> void:
	if not active or not host():
		return
	var id := multiplayer.get_remote_sender_id()
	for v: Vehicle in vehicles.values():
		if v.peer == id:
			v.throttle = clampf(th, -1, 1) if is_finite(th) else 0.0
			v.steer = clampf(st, -1, 1) if is_finite(st) else 0.0
			v.bits = b
			v.swaps = clampi(sw, v.swaps_done, v.swaps_done + 3)
			return


func peer_left(id: int) -> void:
	waiting.erase(id)
	backlog.erase(id)
	if active and host():
		for v: Vehicle in vehicles.values():
			if v.peer == id:
				v.peer = 0
				ev("say", ["%s ist weg, die KI übernimmt." % v.pname])


func _send_snap() -> void:
	var chunk := []
	for v: Vehicle in vehicles.values():
		if v.state == Vehicle.DEAD:
			continue
		chunk.append([v.vid, v.global_position, v.quaternion, v.linear_velocity, v.armor, v.flags(), v.slot, v.slots, v.special, v.target, v.steer, v.wreck_t, v.turbo, v.pack_zones(), v.bare, v.cd_wpn])
		if chunk.size() == 4:
			_spread(chunk)
			chunk = []
	if not chunk.is_empty():
		_spread(chunk)


## Wer noch lädt, liest nichts und erstickte nur an alten Ständen.
func _spread(chunk: Array) -> void:
	for id in multiplayer.get_peers():
		if not waiting.has(id):
			_snap.rpc_id(id, chunk, time, obj_scores, zone_owner)


@rpc("authority", "call_remote", "unreliable_ordered")
func _snap(chunk: Array, host_time := -1.0, scores_in := {}, z_own := -1) -> void:
	if not active:
		return
	if host_time >= 0.0 and running:
		# Sanfter Zeitabgleich gegen Drift, damit Gefahren (Presse/Kran) und Restzeit synchron bleiben
		if absf(time - host_time) > 0.35:
			time = host_time
		else:
			time = lerpf(time, host_time, 0.25)
	if not scores_in.is_empty():
		obj_scores = scores_in
	if mode == "zone":
		zone_owner = z_own
	for s in chunk:
		var v: Vehicle = vehicles.get(s[0])
		if v == null:
			continue
		v.net_pos = s[1]
		v.net_rot = s[2]
		v.net_vel = s[3]
		v.net_age = 0.0
		v.armor = s[4]
		v.apply_flags(s[5])
		v.slot = s[6]
		v.slots = s[7]
		v.special = s[8]
		v.target = s[9]
		if v.vid != local_vid:
			v.steer = s[10]
		v.wreck_t = s[11]
		v.turbo = s[12]
		v.unpack_zones(s[13])
		v.bare = clampi(s[14], -1, 3)
		if s.size() > 15:
			v.cd_wpn = s[15]


@rpc("authority", "call_remote", "unreliable")
func _hurt_dir(pos: Vector3, amount: float) -> void:
	if active:
		hit_from.emit(pos, amount)


# --- Schaden (nur Gastgeber) -------------------------------------------------

func damage_prop(i: int, amount: float, by: int) -> void:
	var p: Dictionary = arena.props[i]
	if p.hp <= 0.0 or not host():
		return
	p.hp -= amount
	if p.hp > 0.0:
		return
	ev("prop", [i])
	if p.get("mega", false):
		ev("say", ["FUNK: Treibstofftank gesprengt! Alles in Deckung!"])
		arms.blast.call_deferred(p.pos, 16.0, 72.0, by, Arsenal.AROUND)
		for k in 3:
			var a := TAU * k / 3.0 + randf()
			var fp := arms.floor_at(p.pos + Vector3(cos(a), 0, sin(a)) * 6.5)
			next_id += 1
			ev("field", [next_id, fp, 5.5, 9.0, by, -1])
		arms.after(0.28, func() -> void:
			if active:
				arms.blast(p.pos + Vector3(3.0, 1.0, -2.0), 11.0, 34.0, by, Arsenal.AROUND))
	elif p.explosive:
		arms.blast.call_deferred(p.pos, 8.0, 38.0, by, Arsenal.AROUND)
	elif randf() < 0.6:
		_spawn_pickup(_roll(), arms.floor_at(p.pos) + Vector3.UP * 1.2, -1, false)


## Zentrale Schadensstelle. weapon: Waffennummer oder eine der Ursachen ab 90 in arsenal.gd.
func damage(v: Vehicle, amount: float, by: int, weapon: int, impulse := Vector3.ZERO, from := Vector3.INF) -> void:
	if not host() or over or v.state == Vehicle.DEAD:
		return
	var a: Vehicle = vehicles.get(by)
	if a and a != v and a.team == v.team:
		return
	if impulse != Vector3.ZERO:
		v.apply_central_impulse(impulse)
	if a and a.boost_t > 0.0:
		amount *= 2.0
	if mutator == 5:
		amount *= 2.0
	if a and weapon < 90:
		amount *= (1.0 + (0.09 * a.ups[Garage.DACH] if weapon in [Data.MG, Data.DREH, Data.TURM] else 0.06 * a.ups[Garage.ROHRE])) * a.dmg_mult
	if a and a.peer == 0 and weapon != Arsenal.BURN:
		amount *= [0.5, 0.75, 1.0][difficulty]
	# Lange Runden spitzen sich zu: ab zwei Minuten wächst jeder Schaden
	if mode != "wellen" and limit <= 0.0:
		amount *= 1.0 + clampf((time - 120.0) / 60.0, 0.0, 2.0)
	# Verschiedene Waffen kurz hintereinander vervielfachen den Schaden
	var mult := 1.0
	if a and a != v and weapon != Arsenal.BURN:
		var log: Dictionary = v.combo.get_or_add(by, {})
		for w in log.keys():
			if time - log[w] > 2.2:
				log.erase(w)
		var before := log.size()
		log[weapon] = time
		mult = minf(4.0, log.size())
		if tally.has(by):
			tally[by][4] = maxf(tally[by][4], mult)
		var steady := weapon in [Data.MG, Data.DREH, Data.FLAMME, Data.TURM]
		amount *= 1.0 + (mult - 1.0) * (0.25 if steady else 0.5)
		a.turbo = minf(1.0, a.turbo + amount * 0.004)
		if (not steady and amount > 3.0) or log.size() > before:
			ev("combo", [by, v.vid, mult, amount])
	if v.shield_t > 0.0:
		amount *= 0.12
	elif v.plow_t > 0.0 and from.is_finite() and v.forward().dot((from - v.global_position).normalized()) > 0.45:
		# Der Räumschild fängt ab, was von vorn kommt
		amount *= 0.15
	if v.convoy:
		amount *= PLATES
	if v.state == Vehicle.ALIVE:
		var had_wheel := v.bare
		v.hurt_zone(amount, from)
		if had_wheel < 0 and v.bare >= 0:
			wheels_torn += 1
		if from.is_finite() and amount >= 1.5 and v.peer != 0:
			if v.vid == local_vid:
				hit_from.emit(from, amount)
			elif Net.online and v.peer in multiplayer.get_peers():
				_hurt_dir.rpc_id(v.peer, from, amount)
		_note(v.vid, 2, minf(amount, v.armor))
		if a and a != v:
			_note(by, 1, minf(amount, v.armor))
			var damage_by_weapon: Dictionary = weapon_damage.get_or_add(by, {})
			damage_by_weapon[weapon] = float(damage_by_weapon.get(weapon, 0.0)) + minf(amount, v.armor)
		v.armor -= amount
		if v.convoy and v.armor > 0.0:
			var frac := v.armor / v.armor_max
			if convoy_stage > 0 and frac <= float(convoy_stage) * 0.25:
				convoy_stage -= 1
				var pct := (convoy_stage + 1) * 25
				ev("say", ["FUNK: Konvoi bei %d %% Panzerung – Ladung abgeworfen!", pct])
				var drop_t: int = [Data.P_WUT, Data.P_SPEZIAL, Data.P_FLICK][convoy_stage % 3]
				var dp := arms.floor_at(v.global_position - v.forward() * 5.0) + Vector3.UP * 1.2
				_spawn_pickup(drop_t, dp, -1, false)
		if v.armor > 0.0 and v.armor < closest_hp[1]:
			closest_hp = [v.pname, v.armor]
		if a and a != v and a.leech_t > 0.0 and a.state == Vehicle.ALIVE:
			a.mend(amount * 0.35 / a.armor_max)
		if v.armor <= 0.0:
			v.armor = 0.0
			v.wreck_t = 7.0 if limit <= 0.0 else 3.0
			v.wreck_hp = 35.0
			if v.boss:
				boss_killed = true
				ev("say", ["BOSS ZERSTÖRT! %s geht in Flammen auf!" % v.pname])
			elif v.convoy:
				ev("say", ["KONVOI ZERSTÖRT! %s geht in Flammen auf!" % v.pname])
			if mode == "kanister" and canister_by == v.vid:
				_drop_canister(arms.floor_at(v.global_position) + Vector3.UP * 1.2)
			ev("state", [v.vid, Vehicle.WRECK, by, weapon])
			if mode == "kopfgeld":
				_bounty_kill(a, v)
			if mode == "leiter" and a and a != v and a.rung < Data.LADDER.size() and weapon in [Data.LADDER[a.rung], Arsenal.BURN, Arsenal.AROUND, Arsenal.RAM]:
				if a.rung == Data.LADDER.size() - 1:
					a.rung += 1
					_finish("%s hat die Leiter geschafft!" % a.pname, a.team)
				else:
					ev("rung", [a.vid, a.rung + 1])
	elif v.wreck_t < (6.6 if limit <= 0.0 else 2.6) and not weapon in [Data.MG, Data.DREH, Data.TURM, Arsenal.BURN]:
		v.wreck_hp -= amount
		if v.wreck_hp <= 0.0:
			_total(v, by)


func _total(v: Vehicle, by: int) -> void:
	ev("state", [v.vid, Vehicle.DEAD, by, -1])
	ev("say", ["Totalschaden! Von %s bleibt nur Blech." % v.pname])
	for i in 3:
		var a := TAU * i / 3.0 + randf()
		_spawn_pickup([Data.P_FLICK, Data.P_SPEZIAL if mode != "leiter" else Data.P_FLICK, _roll()][i], arms.floor_at(v.global_position + Vector3(cos(a), 0.5, sin(a)) * 4.0) + Vector3.UP * 1.2, -1, false)
	arms.blast.call_deferred(v.global_position, 6.0, 18.0, by, Arsenal.AROUND)


# --- Fundstücke und Regeln (nur Gastgeber) -----------------------------------

func _roll() -> int:
	# Auf der Leiter liegt nur, was dem Wagen hilft: Waffen gibt es für Abschüsse
	if mode == "leiter":
		return [Data.P_FLICK, Data.P_FLICK, Data.P_SCHILD, Data.P_ZAPFER, Data.P_DROHNE, Data.P_VOLL].pick_random()
	if mutator == 3:
		return [Data.ROHR, Data.MOERSER, Data.HAGEL, Data.SCHIENE, Data.HAFT, Data.P_SPEZIAL, Data.P_FLICK, Data.P_LUFT].pick_random()
	if randf() < 0.55:
		return Data.WEAPON_DROPS.pick_random()
	var sum := 0
	for t in Data.POWERS:
		sum += Data.POWERS[t][3]
	var r := randi() % sum
	for t in Data.POWERS:
		r -= Data.POWERS[t][3]
		if r < 0:
			# Beim Überfall sind Reparaturen knapp
			return t if mode != "wellen" or t != Data.P_FLICK or randf() < 0.5 else Data.P_SPEZIAL
	return Data.P_SPEZIAL


func _spawn_pickup(type: int, pos: Vector3, spot: int, hidden: bool) -> void:
	next_id += 1
	ev("pick_add", [next_id, type, pos, spot, hidden])


func _pickups_tick(dt: float) -> void:
	for r in respawns.duplicate():
		r.t -= dt
		if r.t <= 0.0:
			respawns.erase(r)
			_spawn_pickup(_roll(), arena.pickup_spots[r.spot], r.spot, randf() < 0.2)
	for id in pickups.keys():
		var p: Dictionary = pickups[id]
		for v: Vehicle in vehicles.values():
			# Der Panzerlaster sammelt nichts ein: Eine Reparaturkiste am Weg machte sonst die Arbeit von Minuten zunichte
			if v.state == Vehicle.ALIVE and not v.convoy and v.global_position.distance_to(p.pos) < (14.0 if v.magnet_t > 0.0 else 3.3):
				v.give(p.type)
				_note(v.vid, 3, 1.0)
				if p.type == Data.P_STOER:
					arms.emp(v)
				elif p.type == Data.P_LUFT:
					arms.air_strike(v)
				if p.spot >= 0:
					respawns.append({"t": 14.0 if mode != "wellen" else 22.0, "spot": p.spot})
				ev("pick_del", [id, v.vid])
				break


func _rules(dt: float) -> void:
	for v: Vehicle in vehicles.values():
		if v.state == Vehicle.WRECK:
			v.wreck_t -= dt
			if v.wreck_t <= 0.0:
				ev("state", [v.vid, Vehicle.DEAD, -1, -1])
	if not running or over:
		return
	if mode == "probe":
		# Probefahrt endet nie von selbst; zerstörte Zielwagen kehren rasch zurück
		for v: Vehicle in vehicles.values():
			if v.state == Vehicle.DEAD:
				due[v.vid] = due.get(v.vid, 1.8) - dt
				if due[v.vid] <= 0.0:
					due.erase(v.vid)
					ev("back", [v.vid, _free_spawn(v)])
		return
	if limit > 0.0:
		for v: Vehicle in vehicles.values():
			if v.state == Vehicle.DEAD and not v.convoy:
				due[v.vid] = due.get(v.vid, COMEBACK) - dt
				if due[v.vid] <= 0.0:
					due.erase(v.vid)
					ev("back", [v.vid, _free_spawn(v)])
	storm_wait -= dt
	if storm_wait <= 0.0:
		storm_wait = arena.look.storm_every
		ev("storm", [])
	event_wait -= dt
	if event_wait <= 0.0:
		event_wait = arena.event_every() if arena.event_every() > 0.0 else INF
		if not arena.event_text().is_empty() and not (mode == "konvoi" and arena.event_blocks()):
			ev("arena_event", [time + Arena.EVENT_WARN])
	if mode == "kopfgeld" and bounty_target >= 0:
		bounty_remaining -= dt
		if not vehicles.has(bounty_target) or vehicles[bounty_target].state != Vehicle.ALIVE:
			ev("bounty", [-1, 0, 0.0, bounty_scores])
		elif bounty_remaining <= 0.0:
			var scores := bounty_scores.duplicate()
			scores[bounty_target] = int(scores.get(bounty_target, 0)) + bounty_value
			ev("bounty_notice", ["KOPFGELD: Überlebt! Prämie gesichert.", []])
			ev("bounty", [-1, 0, 0.0, scores])
	if mode in ["gefecht", "banden", "zone", "kanister", "konvoi", "kopfgeld"]:
		supply_wait -= dt
		if supply_wait <= 0.0:
			supply_wait = 58.0
			_drop_supply()
	if limit > 0.0 and not funk_30 and limit - time <= 30.0 and limit - time > 5.0:
		funk_30 = true
		ev("say", ["FUNK: Letzte 30 Sekunden – alles nach vorn!"])
		Sfx.ui("sirene", -6.0)
	if arena.storm > 0.7:
		bolt_wait -= dt
		if bolt_wait <= 0.0:
			bolt_wait = randf_range(0.7, 1.7)
			var v: Vehicle = vehicles.values().pick_random()
			var p := v.global_position + v.linear_velocity * 1.0 + Vector3(randf_range(-13, 13), 1, randf_range(-13, 13))
			arms.strike(arms.floor_at(p), 4.5, 1.1, 22.0, -1, Arsenal.BOLT)
	if mode == "konvoi":
		if active_convoy() == null:
			_finish("Konvoi zerstört! Die Angreifer gewinnen!", 0)
		elif limit > 0.0 and time >= limit:
			_finish("Der Konvoi ist durchgekommen! Die Eskorte gewinnt!", 1)
		return
	if mode == "zone":
		_zone_tick(dt)
		if limit > 0.0 and time >= limit and not over:
			_settle()
		return
	if mode == "kanister":
		_canister_tick(dt)
		if limit > 0.0 and time >= limit and not over:
			_settle()
		return
	if mode == "wellen":
		if alive(1) == 0 and not _any_wreck():
			_finish("Alle Wagen verloren. Ihr habt Welle %d erreicht." % wave, -1)
		elif alive(2) == 0 and not _any_wreck():
			if wave_wait <= 0.0:
				wave_wait = 4.0 if wave > 0 else 0.6
			wave_wait -= dt
			if wave_wait <= 0.0:
				_next_wave()
		return
	if limit > 0.0:
		if time >= limit:
			_settle()
		return
	var teams := {}
	for v: Vehicle in vehicles.values():
		if v.state == Vehicle.ALIVE:
			teams[v.team] = v
	if teams.size() <= 1:
		if teams.is_empty():
			_finish("Unentschieden, niemand fährt mehr.", -1)
		else:
			var w: Vehicle = teams.values()[0]
			_finish("%s gewinnt!" % (Net.GANGS[w.team] if mode == "banden" else w.pname), w.team)


## Kopfgeld: ein Punkt je Abschuss, dazu die Prämie auf den Gejagten. Wer trifft, wird selbst zum Ziel.
func _bounty_kill(killer: Vehicle, victim: Vehicle) -> void:
	var scores := bounty_scores.duplicate()
	var target := bounty_target
	var value := bounty_value
	var remaining := bounty_remaining
	if killer != null and killer != victim:
		scores[killer.vid] = int(scores.get(killer.vid, 0)) + 1
		if victim.vid == target:
			scores[killer.vid] += value
			ev("bounty_notice", ["KOPFGELD: %s kassiert %d Punkte!", [killer.pname, value]])
			target = -1
		if killer.vid == target:
			value += 1
		if target < 0:
			target = killer.vid
			value = 3
			remaining = 45.0
			ev("bounty_notice", ["KOPFGELD auf %s!", [killer.pname]])
	elif victim.vid == target:
		target = -1
		value = 0
		remaining = 0.0
	ev("bounty", [target, value, remaining, scores])


func e_bounty_notice(message: String, args: Array) -> void:
	e_say(Lang.t(message) % args if not args.is_empty() else Lang.t(message))


func e_bounty(target: int, value: int, remaining: float, scores: Dictionary) -> void:
	bounty_target = target
	bounty_value = value
	bounty_remaining = remaining
	bounty_scores = scores.duplicate()


## Punkte je Seite: Zielpunkte in Zone/Sprit-Raub, Sprossen auf der Leiter, sonst Abschüsse.
func score(team: int) -> float:
	if mode in ["zone", "kanister"]:
		return float(obj_scores.get(team, 0.0))
	if mode == "kopfgeld":
		return float(bounty_scores.get(team, 0))
	var sum := 0.0
	for v: Vehicle in vehicles.values():
		if v.team == team:
			sum += (v.rung if mode == "leiter" else v.kills) + minf(0.9, (tally[v.vid][1] if tally.has(v.vid) else 0.0) / 100000.0)
	return sum


func _move_zone() -> void:
	var spot := Vector3.ZERO
	if nav:
		spot = nav.random_spot()
	elif not arena.pickup_spots.is_empty():
		spot = arena.pickup_spots.pick_random()
	spot = arms.floor_at(spot) + Vector3.UP * 0.25
	zone_t = 35.0
	ev("zone", [spot])


func _zone_tick(dt: float) -> void:
	zone_t -= dt
	if zone_t <= 0.0:
		_move_zone()
		ev("say", ["Die Zone wandert!"])
	var inside := {}
	for v: Vehicle in vehicles.values():
		if v.state == Vehicle.ALIVE and Vector2(v.global_position.x - zone_pos.x, v.global_position.z - zone_pos.z).length() <= ZONE_R:
			inside[v.team] = v
	if inside.size() == 1:
		var t: int = inside.keys()[0]
		zone_owner = t
		obj_scores[t] = float(obj_scores.get(t, 0.0)) + 4.0 * dt
		if obj_scores[t] >= OBJ_GOAL:
			var w: Vehicle = inside[t]
			_finish("%s ist König der Düne!" % w.pname, t)
	else:
		zone_owner = -2 if inside.size() > 1 else -1


func _drop_canister(pos: Vector3) -> void:
	if canister_by >= 0 and vehicles.has(canister_by):
		vehicles[canister_by].carrier = false
	canister_by = -1
	ev("canister", [pos, -1])


func _canister_tick(dt: float) -> void:
	if canister_by < 0:
		for v: Vehicle in vehicles.values():
			if v.state == Vehicle.ALIVE and v.global_position.distance_to(canister_pos) < 3.6:
				canister_by = v.vid
				v.carrier = true
				ev("canister", [v.global_position, v.vid])
				ev("say", ["%s hat den Spritkanister geschnappt!" % v.pname])
				break
	else:
		var holder: Vehicle = vehicles.get(canister_by)
		if holder == null or holder.state != Vehicle.ALIVE:
			_drop_canister(arms.floor_at(canister_pos) + Vector3.UP * 1.2)
			return
		canister_pos = holder.global_position
		obj_scores[holder.team] = float(obj_scores.get(holder.team, 0.0)) + 2.5 * dt
		if obj_scores[holder.team] >= OBJ_GOAL:
			_finish("%s bringt den Sprit durch!" % holder.pname, holder.team)


func _settle() -> void:
	var best := -1.0
	var winner := -1
	var tie := false
	for v: Vehicle in vehicles.values():
		if v.team == winner:
			continue
		var s := score(v.team)
		if s > best:
			best = s
			winner = v.team
			tie = false
		elif is_equal_approx(s, best):
			tie = true
	if tie or best < 1.0:
		_finish("Die Zeit ist um, unentschieden.", -1)
		return
	var who := ""
	for v: Vehicle in vehicles.values():
		if v.team == winner:
			who = Net.GANGS[winner] if mode == "banden" else v.pname
	_finish("Die Zeit ist um, %s gewinnt!" % who, winner)


## Startplatz mit dem größten Abstand zum nächsten Gegner.
func _free_spawn(v: Vehicle) -> int:
	var best := 0
	var most := -1.0
	for i in arena.spawns.size():
		var near := 400.0
		for o: Vehicle in vehicles.values():
			if o != v and o.state != Vehicle.DEAD:
				near = minf(near, o.global_position.distance_to(arena.spawns[i].origin) * (1.0 if o.team != v.team else 2.0))
		near += randf() * 12.0
		if near > most:
			most = near
			best = i
	return best


func _any_wreck() -> bool:
	for v: Vehicle in vehicles.values():
		if v.state == Vehicle.WRECK:
			return true
	return false


func _next_wave() -> void:
	var infos := []
	var players := 0
	for v: Vehicle in vehicles.values():
		if v.team == 1:
			players += 1
	var next_n := wave + 1
	var is_boss := next_n % 4 == 0
	var n := mini(maxi(2, players - 1) + next_n / 2, 7)
	if is_boss:
		n = clampi(n - 1, 2, 4)  # Boss + Eskorte
	var mates := vehicles.values().map(func(v: Vehicle) -> String: return v.pname if v.team == 1 else "")
	var names := Data.BOT_NAMES.filter(func(x: String) -> bool: return not x in mates)
	names.shuffle()
	if is_boss:
		next_id += 1
		infos.append({"vid": 1000 + next_id, "peer": 0, "kind": 3, "paint": 7, "extra": 3,
			"name": BOSS_NAMES[(next_n / 4 - 1) % BOSS_NAMES.size()], "team": 2, "boss": true,
			"ups": Garage.random_ups(mini(35, 16 + next_n * 2)), "tune": 1})
	for i in n:
		next_id += 1
		infos.append({"vid": 1000 + next_id, "peer": 0, "kind": randi() % Data.VEHICLES.size(), "paint": randi() % Garage.PAINTS.size() if randf() < 0.5 else 0, "extra": randi() % Garage.EXTRAS.size() if randf() < 0.4 else 0, "name": names[i], "team": 2,
			"ups": Garage.random_ups(roundi(cfg.get("level", 0.0) * 0.6 + wave * 0.7))})
	ev("wave", [next_n, infos])


func _track_feats(v: Vehicle) -> void:
	if v.state != Vehicle.ALIVE:
		air_from.erase(v.vid)
		return
	if v.grounded == 0:
		if not air_from.has(v.vid):
			air_from[v.vid] = v.global_position
	elif air_from.has(v.vid):
		var start_p: Vector3 = air_from[v.vid]
		air_from.erase(v.vid)
		var jump_m := Vector2(v.global_position.x - start_p.x, v.global_position.z - start_p.z).length()
		if jump_m > best_jump[1] and jump_m < 140.0:
			best_jump = [v.pname, jump_m]


## Staubteufel / kleiner Wirbelsturm während starker Sandstürme: zieht und wirbelt Fahrzeuge hoch.
func _devil_tick(dt: float) -> void:
	if arena.storm > 0.35:
		if not devil_on:
			devil_on = true
			devil_pos = nav.random_spot() if nav else Vector3(randf_range(-50, 50), 0, randf_range(-50, 50))
			devil_dir = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
			devil_t = 0.0
			ev("devil", [devil_pos, true])
			ev("say", ["FUNK: Staubteufel gesichtet – Abstand halten!"])
		devil_pos += devil_dir * 13.5 * dt
		if Vector2(devil_pos.x, devil_pos.z).length() > Arena.WALL - 14.0:
			devil_dir = (-Vector3(devil_pos.x, 0, devil_pos.z).normalized() + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))).normalized()
		devil_pos.y = arena.height(devil_pos.x, devil_pos.z)
		devil_t -= dt
		if devil_t <= 0.0:
			devil_t = 0.25
			ev("devil", [devil_pos, true])
		for v: Vehicle in vehicles.values():
			if v.state == Vehicle.ALIVE:
				var d := devil_pos - v.global_position
				d.y = 0
				var dist := d.length()
				if dist < 13.0:
					var k := 1.0 - dist / 13.0
					var swirl := d.normalized().cross(Vector3.UP)
					v.apply_central_force((d.normalized() * 14.0 + swirl * 18.0 + Vector3.UP * (24.0 * k)) * v.mass * k)
					v.apply_torque(Vector3.UP * v.mass * 12.0 * k)
	elif devil_on:
		devil_on = false
		ev("devil", [devil_pos, false])


func e_devil(pos: Vector3, active_on: bool) -> void:
	devil_on = active_on
	devil_pos = pos
	if active_on and not is_instance_valid(devil_fx):
		devil_fx = Node3D.new()
		for h in [1.5, 5.5, 11.0]:
			var p := Fx.puffs(10 if arena.mobile else 18, 1.3, 3.2 + h * 0.35, [Fx.soil(0.85, 0.0), Fx.soil(0.82, 0.55), Fx.soil(0.75, 0.0)])
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
			p.emission_ring_axis = Vector3.UP
			p.emission_ring_radius = 1.6 + h * 0.45
			p.emission_ring_inner_radius = 0.6 + h * 0.25
			p.direction = Vector3.UP
			p.initial_velocity_min = 4.0
			p.initial_velocity_max = 8.0
			p.orbit_velocity_min = 1.2
			p.orbit_velocity_max = 2.0
			p.position.y = h
			devil_fx.add_child(p)
		fx.add_child(devil_fx)
	if is_instance_valid(devil_fx):
		devil_fx.visible = active_on
		if active_on:
			devil_fx.global_position = pos


func _finish(title: String, team: int) -> void:
	over = true
	var table := {}
	for v: Vehicle in vehicles.values():
		if mode == "wellen" and v.team != 1:
			continue
		var row: Array = tally.get(v.vid, [0, 0.0, 0.0, 0, 1.0, 0.0])
		table[v.vid] = [v.kills, roundi(row[1]), roundi(row[2]), int(row[3]), row[4], roundi(row[5])]
	var hi: Array[String] = []
	if best_jump[1] >= 12.0:
		hi.append("Weitester Sprung: %s (%.0f m)" % [best_jump[0], best_jump[1]])
	if closest_hp[1] < 25.0 and closest_hp[0] != "":
		hi.append("Knappstes Überleben: %s (%d HP)" % [closest_hp[0], maxi(1, int(closest_hp[1]))])
	if wheels_torn > 0:
		hi.append("Abgerissene Räder in dieser Runde: %d" % wheels_torn)
	if Net.cup_active:
		var ranking: Array = vehicles.values().filter(func(v: Vehicle) -> bool: return table.has(v.vid))
		ranking.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return score(a.team) > score(b.team))
		Net.record_cup(ranking)
	ev("end", [title, team, table, hi, boss_killed, Net.cup_points, Net.cup_names, weapon_damage])


## Wer den eigenen Wagen am öftesten erwischt hat, wird zum Rivalen der nächsten Runde. Quitt ist man, wenn man ihn öfter erwischt.
func settle_rival() -> void:
	if not host() or mode in ["probe", "wellen"]:
		return
	for o: Vehicle in vehicles.values():
		if o.rival and rival_beaten > int(hurt_me.get(o.vid, 0)):
			Garage.rival = {}
	var most := 0
	for id in hurt_me:
		var o: Vehicle = vehicles.get(id)
		if o and o.peer == 0 and not o.convoy and not o.boss and o.pname in Data.BOT_NAMES and hurt_me[id] > most and not (o.rival and Garage.rival.is_empty()):
			most = hurt_me[id]
			Garage.rival = {"name": o.pname, "kind": o.kind, "paint": o.paint}


func _note(vid: int, what: int, amount: float) -> void:
	if not tally.has(vid):
		tally[vid] = [0, 0.0, 0.0, 0, 1.0, 0.0]
	tally[vid][what] += amount


# --- Ereignisse (laufen auf jedem Gerät) -------------------------------------

func e_say(text: String, number := -1) -> void:
	feed.emit(Lang.t(text) % number if number >= 0 else Lang.t(text), Ui.SAND)


## Vorwarnung per Funk; ab der genannten Spielzeit läuft das Ereignis auf jedem Gerät nach der Spieluhr ab.
func e_arena_event(at: float) -> void:
	arena.event_set(at)
	if host():
		Net.last_cfg["event_at"] = at
	if at - time > 0.0:
		feed.emit(Lang.t(arena.event_text()), Ui.AMBER)
		Sfx.ui("sirene", -5.0)
		arena.event_warn(self)


func e_wave(n: int, infos: Array) -> void:
	wave = n
	for id in vehicles.keys():
		var v: Vehicle = vehicles[id]
		if v.team == 2:
			v.queue_free()
			vehicles.erase(id)
		elif v.state == Vehicle.DEAD:
			# Wer ausgefallen ist, steigt zur nächsten Welle wieder ein
			_revive(v, v.vid % arena.spawns.size(), 0.75)
		elif n > 1:
			# Verschnaufpause: Wer die Welle überstanden hat, wird geflickt
			v.mend(0.45)
			v.special = mini(v.special + 1, 3)
	var has_boss := false
	for i in infos.size():
		_add_vehicle(infos[i], i * 3 + 2 + n)
		# Die ersten Wellen fahren halb zerfallene Kisten, später kommt schwereres Blech
		var foe: Vehicle = vehicles[infos[i].vid]
		if foe.boss:
			has_boss = true
		else:
			foe.armor_max *= clampf(0.36 + 0.08 * n, 0.4, 1.15)
			foe.armor = foe.armor_max
	var w_lbl := ("BOSS WAVE %d" if has_boss else "WAVE %d") if Lang.code == "en" else ("BOSS-WELLE %d" if has_boss else "WELLE %d")
	banner.emit(w_lbl % n, Ui.RUST if has_boss else Ui.AMBER)
	Sfx.ui("sirene", -2.0 if has_boss else -4.0)


func _drop_supply() -> void:
	var p := nav.random_spot() if nav else Vector3(randf_range(-50, 50), 0, randf_range(-50, 50))
	p = arms.floor_at(p)
	ev("supply", [p])
	arms.after(2.2, func() -> void:
		if not active or over:
			return
		var drops := [Data.P_VOLL, Data.P_SPEZIAL, [Data.P_WUT, Data.P_LUFT, Data.P_SCHILD].pick_random()]
		for i in 3:
			var a := TAU * i / 3.0
			_spawn_pickup(drops[i], arms.floor_at(p + Vector3(cos(a), 0, sin(a)) * 2.8) + Vector3.UP * 1.2, -1, false))


func e_supply(pos: Vector3) -> void:
	banner.emit(Lang.t("VERSORGUNGSKAPSEL!"), Ui.AMBER)
	feed.emit("Supply drop incoming!" if Lang.code == "en" else "Versorgungskapsel geht in der Arena nieder!", Ui.AMBER)
	Sfx.ui("pfeifen", -1.0)
	Fx.marker(fx, pos, 5.0, 2.2, Ui.AMBER)
	var pod := Node3D.new()
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.5, 1.5, 1.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("d9981c")
	mat.metallic = 0.45
	mat.roughness = 0.4
	bm.material = mat
	box.mesh = bm
	pod.add_child(box)
	var tail := Fx.burning_tail(1.4)
	pod.add_child(tail)
	fx.add_child(pod)
	pod.global_position = pos + Vector3(0, 62, 0)
	var tw := pod.create_tween()
	tw.tween_property(pod, "global_position", pos + Vector3(0, 0.8, 0), 2.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		boom(pos, 4.5, true)
		pod.queue_free())


func e_zone(pos: Vector3) -> void:
	zone_pos = pos
	zone_owner = -1
	if not is_instance_valid(zone_fx):
		zone_fx = Node3D.new()
		var ring := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = ZONE_R - 0.55
		t.outer_radius = ZONE_R + 0.25
		t.rings = 48
		t.ring_segments = 12
		var m := StandardMaterial3D.new()
		m.albedo_color = Ui.AMBER
		m.emission_enabled = true
		m.emission = Ui.AMBER
		m.emission_energy_multiplier = 2.2
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		t.material = m
		ring.mesh = t
		ring.name = "ring"
		zone_fx.add_child(ring)
		zone_fx.add_child(Fx.beacon(Ui.AMBER))
		add_child(zone_fx)
	zone_fx.global_position = pos + Vector3.UP * 0.25
	Sfx.ui("fund", -4.0)


func e_canister(pos: Vector3, by: int) -> void:
	if canister_by >= 0 and vehicles.has(canister_by):
		vehicles[canister_by].carrier = false
	canister_pos = pos
	canister_by = by
	if by >= 0 and vehicles.has(by):
		vehicles[by].carrier = true
	if not is_instance_valid(canister_fx):
		canister_fx = Node3D.new()
		var box := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.85, 1.15, 0.55)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("ff7a1e")
		m.emission_enabled = true
		m.emission = Color("ff9a2e")
		m.emission_energy_multiplier = 2.5
		b.material = m
		box.mesh = b
		canister_fx.add_child(box)
		canister_fx.add_child(Fx.beacon(Color("ff9a2e")))
		add_child(canister_fx)
	canister_fx.visible = by < 0
	canister_fx.global_position = pos
	if by == local_vid:
		banner.emit(Lang.t("SPRIT GESCHNAPPT!"), Ui.AMBER)
		Sfx.ui("fund", -2.0)


## Repariert zurück auf die Strecke.
func _revive(v: Vehicle, spawn: int, share := 1.0) -> void:
	_set_dead(v, false)
	v.state = Vehicle.ALIVE
	v.armor = v.armor_max * share
	v.renew()
	v.global_transform = arena.spawns[spawn]
	v.net_pos = v.global_position
	v.net_rot = v.quaternion
	v.net_vel = Vector3.ZERO
	v.xf_old = v.global_transform
	v.xf_new = v.global_transform
	v.linear_velocity = Vector3.ZERO
	v.angular_velocity = Vector3.ZERO


func e_back(vid: int, spawn: int) -> void:
	var v: Vehicle = vehicles.get(vid)
	if v == null:
		return
	_revive(v, spawn)
	v.shield_t = 3.0
	v.turbo = 0.5
	if mode == "leiter":
		v.climb(v.rung)
	if vid == local_vid:
		banner.emit(Lang.t("WEITER GEHT'S"), Ui.AMBER)
		Sfx.ui("los", -5.0)


## Nächste Sprosse der Waffenleiter.
func e_rung(vid: int, n: int) -> void:
	var v: Vehicle = vehicles.get(vid)
	if v == null:
		return
	v.climb(n)
	var weapon: String = Data.WEAPONS[Data.LADDER[n]].name
	if vid == local_vid:
		banner.emit(weapon.to_upper(), Ui.AMBER)
		Sfx.ui("fund", -1.0)
	elif n >= Data.LADDER.size() - 2:
		feed.emit("%s hat schon Waffe %d von %d!" % [v.pname, n + 1, Data.LADDER.size()], Ui.RUST)


func boom(pos: Vector3, size: float, dirt := false) -> void:
	Fx.boom(fx, pos, size, dirt)
	Sfx.at("boom_gross" if size > 5.0 else "boom_klein", pos, 4.0 if size > 5.0 else 1.0, clampf(5.0 / size, 0.8, 1.25))
	var v := me()
	if v:
		var d := v.global_position.distance_to(pos)
		shake = maxf(shake, clampf(size * 3.0 / (d + 4.0), 0.0, 1.2))
		if d < 28.0:
			var pwr := clampf(1.0 - d / 28.0, 0.15, 1.0) * clampf(size / 7.0, 0.4, 1.0)
			Controls.rumble(int(70 + 130 * pwr), pwr * 0.5, pwr)
		if d < 45.0:
			heat = minf(1.0, heat + 0.25)


func e_crash(vid: int, pos: Vector3, strength: float) -> void:
	Fx.sparks(fx, pos, Color("ffc27a"), int(clampf(strength, 6, 22)))
	Fx.debris(fx, pos, 3, Color("4a4038"), 5.0)
	Sfx.at("crash", pos, clampf(strength * 0.4 - 6.0, -6.0, 5.0))
	var v := me()
	if v and (vid == local_vid or v.global_position.distance_to(pos) < 5.0):
		var s := clampf(strength / 28.0, 0.2, 1.0)
		shake = maxf(shake, s * 0.9)
		Controls.rumble(int(55 + 95 * s), s * 0.55, s * 0.95)


func e_combo(by: int, vid: int, mult: float, dmg: float) -> void:
	if by == local_vid:
		heat = minf(1.0, heat + 0.35)
		combo_shown.emit(mult, dmg, vid)
		if dmg > 25.0:
			punch(clampf(dmg / 70.0, 0.3, 1.0))
			Controls.rumble(45, 0.45, 0.25)
		if mult >= 2.0:
			Sfx.ui("combo", -9.0)
	elif vid == local_vid:
		heat = minf(1.0, heat + 0.3)
		Controls.rumble(55, 0.5, clampf(dmg / 40.0, 0.2, 0.85))


func e_prop(i: int) -> void:
	var p: Dictionary = arena.props[i]
	p.hp = 0.0
	if is_instance_valid(p.node):
		p.node.queue_free()
		if nav:
			# Erst wenn das Teil wirklich weg ist
			get_tree().create_timer(0.15).timeout.connect(func() -> void:
				if active and nav:
					nav.refresh(p.pos))
	if p.get("mega", false):
		banner.emit(Lang.t("TREIBSTOFFTANK EXPLODIERT!"), Ui.RUST)
		boom(p.pos, 13.5)
	elif p.explosive:
		boom(p.pos, 8.0)
	else:
		Fx.debris(fx, p.pos, 16, {"reifen": Color("22211f"), "beton": Color("8b8378"), "kaktus": Color("5d6b3c")}.get(p.kind, Color("6a4a34")), 9.0)
		var sound: String = {"holz": "holz", "beton": "fels", "kaktus": "holz", "reifen": "blech"}.get(p.kind, "crash")
		Sfx.at(sound, p.pos, 2.0, 0.8 if p.kind == "reifen" else 1.0)


func e_pick_add(id: int, type: int, pos: Vector3, spot: int, hidden: bool) -> void:
	var n := Node3D.new()
	var col: Color = Data.drop_color(type) if not hidden else Color("b9ad98")
	var crate := Models.node("kiste", Transform3D(Basis.from_scale(Vector3.ONE * 1.15), Vector3.ZERO), {"lack": (col * 0.75).to_html(false)})
	crate.position.y = -0.7
	n.add_child(crate)
	var icon := Sprite3D.new()
	icon.texture = Data.icon("frage" if hidden else Data.drop_icon(type))
	icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icon.modulate = col.lightened(0.2)
	icon.pixel_size = 1.15 / icon.texture.get_width()
	icon.position.y = 1.0
	icon.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	icon.visibility_range_end = 75.0
	n.add_child(icon)
	n.add_child(Fx.beacon(col))
	var l := Label3D.new()
	l.text = "Unbekannt" if hidden else Data.drop_name(type)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font = Ui.font()
	l.font_size = 60
	l.outline_size = 18
	l.pixel_size = 0.0085
	l.position.y = 2.0
	l.visibility_range_begin = 11.0
	l.visibility_range_end = 26.0
	n.add_child(l)
	add_child(n)
	n.global_position = pos
	pickups[id] = {"type": type, "pos": pos, "spot": spot, "node": n, "mesh": crate, "icon": icon}


func e_pick_del(id: int, by: int) -> void:
	if not pickups.has(id):
		return
	var p: Dictionary = pickups[id]
	pickups.erase(id)
	var col := Data.drop_color(p.type)
	var v: Vehicle = vehicles.get(by)
	var n: Node3D = p.node
	if v and v.global_position.distance_to(p.pos) > 4.0:
		# Vom Magneten angezogen: fliegt zum Wagen
		var tw := n.create_tween()
		tw.tween_property(n, "global_position", v.global_position + (v.linear_velocity if v.sim else v.net_vel) * 0.2, 0.22)
		tw.tween_callback(n.queue_free)
	else:
		n.queue_free()
		Fx.ring(fx, p.pos, 2.5, col, 0.35)
	if by == local_vid:
		feed.emit("+ " + Data.drop_name(p.type), col.lightened(0.25))
		Sfx.ui("waffe" if p.type < 20 else "fund", -3.0)


func e_state(vid: int, st: int, by: int, weapon: int) -> void:
	var v: Vehicle = vehicles.get(vid)
	if v == null:
		return
	v.state = st
	var killer: Vehicle = vehicles.get(by)
	if st == Vehicle.WRECK:
		boom(v.global_position, 5.0)
		if killer and killer != v:
			killer.kills += 1
			if int(last_killer.get(killer.vid, -1)) == vid:
				revenge_count[killer.vid] = int(revenge_count.get(killer.vid, 0)) + 1
				last_killer.erase(killer.vid)
				if killer.vid == local_vid:
					feed.emit(Lang.t("REVANCHE! +15 Schrott"), Color("ffbf5b"))
			last_killer[vid] = killer.vid
			if vid == local_vid:
				hurt_me[killer.vid] = int(hurt_me.get(killer.vid, 0)) + 1
			elif v.rival and host() and killer.vid == local_vid:
				rival_beaten += 1
				feed.emit(Lang.t("RIVALE ERLEDIGT! +25 Schrott"), Color("ffbf5b"))
		if by == local_vid and vid != local_vid:
			punch(1.0)
			Sfx.ui("abschuss", -3.0)
		if vid == local_vid and killer and killer != v:
			kill_by = by
			kill_weapon = weapon
			kill_cam_t = 2.6
		last_down = {"vid": vid, "by": by, "at": Time.get_ticks_msec()}
		killed.emit(killer, v, weapon)
		_duel()
	elif st == Vehicle.DEAD:
		if by >= 0:
			_total_loss(v)
		else:
			Fx.debris(fx, v.global_position, 8, Color("2c2622"), 5.0)
		_set_dead(v, true)
		v.back_at = time + COMEBACK


## Nur noch zwei übrig: Ansage, treibende Musik und für beide eine Ladung der Spezialwaffe.
func _duel() -> void:
	if dueling or over or mode != "gefecht" or limit > 0.0 or vehicles.size() < 4 or alive() != 2:
		return
	dueling = true
	banner.emit(Lang.t("LETZTES DUELL"), Ui.RUST)
	Sfx.ui("sirene", -5.0)
	if host():
		for v: Vehicle in vehicles.values():
			if v.state == Vehicle.ALIVE:
				v.special = mini(v.special + 1, Data.WEAPONS[Data.SPEZIAL].max)


## Totalschaden: Räder, Motorblock und alle Bleche fliegen brennend davon.
func _total_loss(v: Vehicle) -> void:
	boom(v.global_position, 9.0)
	var burning := 2 if arena.mobile else 4
	for i in v.wheels.size():
		if i != v.lost_wheel and (i < 4 or not arena.mobile):
			throw_part(v, v.wheels[i].get_child(0), 2 + i % 2, 0.0, 2.2, burning > 0 and i % 2 == 0)
			burning -= 1 if i % 2 == 0 else 0
	var engine := MeshInstance3D.new()
	engine.mesh = Models.engine()
	v.visual.add_child(engine)
	throw_part(v, engine, 0 if Data.VEHICLES[v.kind].engine == 0 else 1, 0.0, 2.0, true)
	engine.queue_free()
	for p in v.parts:
		if p.on:
			p.node.transform = p.rest
			throw_part(v, p.node, p.zone, 1.0, 1.7, burning > 0)
			burning -= 1


func _set_dead(v: Vehicle, dead: bool) -> void:
	v.visible = not dead
	v.collision_layer = 0 if dead else 2
	v.collision_mask = 0 if dead else 3
	if dead:
		v.silence()
	if v.sim:
		v.set_deferred("freeze", dead)


func e_storm() -> void:
	storm_clock = 0.0
	banner.emit(Lang.t("SANDSTURM"), Color("ffb066"))
	Sfx.ui("sirene", -1.0)


func e_end(title: String, team: int, table: Dictionary, hi: Array = [], defeated_boss: bool = false, cup_scores: Dictionary = {}, cup_drivers: Dictionary = {}, damage_report: Dictionary = {}) -> void:
	over = true
	boss_killed = defeated_boss
	weapon_damage = damage_report.duplicate(true)
	if Net.cup_active:
		Net.cup_points = cup_scores.duplicate()
		Net.cup_names = cup_drivers.duplicate()
	tally = table
	match_highlights.assign(hi)
	var m := me()
	var won := m != null and m.team == team
	Sfx.ui("sieg" if won else "aus", 0.0)
	_begin_finale(team)
	ended.emit(title, won)


## Schlussszene: Die Kamera kreist um den letzten Abschuss, allein gespielt in Zeitlupe, danach um den Sieger.
func _begin_finale(team: int) -> void:
	var winner := -1
	for v: Vehicle in vehicles.values():
		if v.team == team and v.state == Vehicle.ALIVE and (winner < 0 or v.vid == local_vid or v.vid == last_down.get("by", -1)):
			winner = v.vid
	var fresh: bool = not last_down.is_empty() and Time.get_ticks_msec() - last_down.at < 900 and vehicles.has(last_down.vid)
	if winner < 0 and not fresh or mode == "probe" or cam == null:
		return
	finale = {"who": last_down.vid if fresh else winner, "winner": winner, "shot": fresh, "t": 0.0, "ang": 0.0, "at": Vector3.INF}
	kill_cam_t = 0.0


func _finale(dt: float) -> void:
	# In echter Zeit, sonst kreist die Kamera in der Zeitlupe kaum
	var real := dt / maxf(Engine.time_scale, 0.05)
	finale.t += real
	if not Net.online and not autopilot and finale.shot:
		Engine.time_scale = lerpf(0.2, 1.0, smoothstep(1.3, 2.1, finale.t))
	if finale.shot and finale.t > 2.4 and finale.winner >= 0 and finale.who != finale.winner:
		finale.who = finale.winner
		finale.at = Vector3.INF
	var v: Vehicle = vehicles.get(finale.who)
	if v == null:
		return
	v.veiled = false
	var mid := v.shown().origin + Vector3.UP * 0.8
	if finale.at == Vector3.INF:
		# Start dort, wo rundum am meisten Platz ist
		finale.at = mid
		var far := -1.0
		for i in 12:
			var room := 0.0
			for k in 4:
				room += minf(_room(mid, TAU * i / 12.0 + k * 0.25), 9.0)
			if room > far:
				far = room
				finale.ang = TAU * i / 12.0
	finale.at = finale.at.lerp(mid, 1.0 - exp(-6.0 * real))
	finale.ang += real * 0.3
	var out := Vector3(cos(finale.ang), 0.34, sin(finale.ang)).normalized()
	var p: Vector3 = finale.at + out * clampf(_room(finale.at, finale.ang) - 0.5, 3.0, 9.5)
	p.y = maxf(p.y, arena.height(p.x, p.z) + 0.8)
	cam.global_position = p
	cam.look_at(finale.at)
	cam.fov = lerpf(cam.fov, 52.0, 1.0 - exp(-3.0 * real))
	shake = maxf(0.0, shake - real * 1.8)
	var beat := Time.get_ticks_msec() * 0.001
	cam.h_offset = sin(beat * 61.0) * shake * 0.2
	cam.v_offset = sin(beat * 73.0 + 0.7) * shake * 0.2


## Freie Strecke vom Punkt schräg nach oben in Richtung ang, höchstens 10 m.
func _room(from: Vector3, ang: float) -> float:
	var out := Vector3(cos(ang), 0.34, sin(ang)).normalized()
	var hit := arms.ray(from, from + out * 10.0, 1)
	return 10.0 if hit.is_empty() else from.distance_to(hit.position)


func _storm(dt: float) -> void:
	if storm_clock < 0.0:
		return
	storm_clock += dt
	if mutator == 2:
		arena.set_storm(smoothstep(0.0, 5.0, storm_clock))
		Sfx.set_storm(arena.storm)
		return
	arena.set_storm(smoothstep(1.0, 7.0, storm_clock) * (1.0 - smoothstep(STORM_LONG - 7.0, STORM_LONG, storm_clock)))
	Sfx.set_storm(arena.storm)
	if storm_clock > STORM_LONG:
		storm_clock = -1.0


# --- Kamera und Anzeige ------------------------------------------------------


## Freier Platz hinter dem Wagen. Verdeckt etwas die Sicht, schwenkt die Kamera erst nach oben, dann zur Seite, erst zuletzt rückt sie näher.
const SWINGS := [[0.0, 0.0], [0.0, 2.0], [0.35, 0.6], [-0.35, 0.6], [0.0, 4.5], [0.7, 0.8], [-0.7, 0.8], [0.7, 3.0], [-0.7, 3.0], [0.0, 7.5], [1.1, 2.0], [-1.1, 2.0], [1.6, 3.0], [-1.6, 3.0]]
var cam_side := 1.0  # Seite, auf die zuletzt ausgewichen wurde, damit die Kamera nicht hin und her springt

func _vantage(from: Vector3, top: Vector3, f: Vector3, back: float, high: float, under: float) -> Vector3:
	var best := top
	var far := -1.0
	for w: Array in SWINGS:
		var p: Vector3 = from - f.rotated(Vector3.UP, w[0] * cam_side) * back + Vector3.UP * (high + w[1])
		p.y = maxf(p.y, arena.height(p.x, p.z) + 1.4)
		if under < 8.9:
			# Unter einer Decke bleibt sie darunter
			if w[1] > 1.0:
				continue
			p.y = minf(p.y, from.y + under - 0.4)
		var hit := arms.ray(top, p, 1)
		if hit.is_empty() and arms.ray(from + Vector3.UP * 0.9, p, 1).is_empty():
			if w[0] < 0.0:
				cam_side = -cam_side
			return p
		var room := top.distance_to(p) if hit.is_empty() else top.distance_to(hit.position)
		# Die Mitte zählt etwas mehr, damit die Kamera nicht für ein paar Zentimeter zur Seite geht
		if room - absf(w[0]) * 2.0 > far:
			far = room - absf(w[0]) * 2.0
			best = top + (p - top).normalized() * maxf(0.5, room - 0.5)
	# Steht überall etwas im Weg, weicht die Kamera nach oben aus statt ins Heck zu kriechen
	if under > 8.9:
		best.y += maxf(0.0, 6.6 - best.distance_to(from)) * 0.6
	return best


func _touches(p: Vector3, radius: float, mask: int, but: Vehicle) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	lens.radius = radius
	q.shape = lens
	q.transform.origin = p
	q.collision_mask = mask
	q.exclude = [but.get_rid()]
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _process(dt: float) -> void:
	if not active or cam == null:
		return
	frames += 1
	if frames == 3:
		_rehearse()
	if not told:
		# Langsame Geräte übersetzen beim ersten Bild noch Shader. Wer da schon losfährt, steht als Zielscheibe herum.
		var now := Time.get_ticks_msec()
		smooth = smooth + 1 if now - frame_at < 120 else 0
		frame_at = now
		if frames >= 12 and (smooth >= 8 and now - begun_at > 1200 or now - begun_at > 18000):
			told = true
			told_at = now
			_loaded.rpc_id(1)
	elif hold and not host() and Time.get_ticks_msec() - told_at > 45000:
		# Der Gastgeber wartet höchstens 25 Sekunden. Kommt so lange nichts, ist er weg.
		Net.leave("Keine Verbindung mehr zum Gastgeber.")
		return
	for p in pickups.values():
		p.mesh.rotation.y += dt * 1.4
		p.mesh.position.y = -0.55 + sin(Time.get_ticks_msec() * 0.003 + p.pos.x) * 0.14
		p.icon.position.y = 1.0 + sin(Time.get_ticks_msec() * 0.003 + p.pos.x) * 0.14
	flash = maxf(0.0, flash - dt * 4.0)
	heat = maxf(0.0, heat - dt * 0.07)
	kill_cam_t = maxf(0.0, kill_cam_t - dt)
	if dueling and not over:
		heat = maxf(heat, 0.65)
	Sfx.tension = heat
	if not finale.is_empty():
		Sfx.engine_off()
		_finale(dt)
		return
	var v := watching()
	if kill_cam_t > 0.0 and vehicles.has(kill_by) and vehicles[kill_by].state != Vehicle.DEAD:
		v = vehicles[kill_by]
	if v == null or v.state == Vehicle.DEAD:
		return
	if is_instance_valid(zone_fx) and mode == "zone":
		var rm: StandardMaterial3D = zone_fx.get_node("ring").mesh.material
		var zc := Ui.AMBER if zone_owner == -1 else (Ui.RUST if zone_owner == -2 else (Ui.GREEN if me() and zone_owner == me().team else Color("ff5a3a")))
		rm.albedo_color = zc
		rm.emission = zc
	if is_instance_valid(devil_fx) and devil_on:
		devil_fx.global_position = devil_fx.global_position.lerp(devil_pos, 1.0 - exp(-6.0 * dt))
		devil_fx.rotation.y += dt * 5.0
	if is_instance_valid(canister_fx) and canister_fx.visible:
		canister_fx.rotation.y += dt * 2.2
		canister_fx.position.y = canister_pos.y + sin(Time.get_ticks_msec() * 0.004) * 0.25
	if v.vid == local_vid and v.state == Vehicle.ALIVE:
		Sfx.drive(v.kind, clampf(absf(v.speed_fwd()) / Data.FAST, 0.0, 1.3), absf(v.throttle), v.turbo_on, v.drifting and (not v.sim or v.grounded > 1), v.engine_hurt())
	else:
		Sfx.engine_off()
	_follow(v, dt)


## Kamera hinter dem Wagen, die Wänden, Decken und anderen Wagen ausweicht.
func _follow(v: Vehicle, dt: float) -> void:
	var here := v.shown()
	var f := -here.basis.z
	f.y *= 0.3
	f = f.normalized() if f.length() > 0.1 else Vector3.FORWARD
	# In der Kurve schwenkt die Kamera leicht mit, im Drift stärker
	f = f.rotated(Vector3.UP, -v.wheel_at * (0.2 if v.drifting else 0.06))
	# Die Kamera folgt dem Heck träge, so sieht man den Wagen in die Kurve gehen
	if cam_who != v.vid or cam_dir.dot(f) < -0.6:
		if vehicles.has(cam_who):
			vehicles[cam_who].veiled = false
		cam_dir = f
		cam_who = v.vid
	cam_dir = cam_dir.lerp(f, 1.0 - exp(-5.0 * dt)).normalized()
	f = cam_dir
	if controls:
		var yaw: float = controls.look_yaw(dt)
		if absf(yaw) > 0.01:
			f = f.rotated(Vector3.UP, yaw)
		if controls.looking_back():
			f = -f
	var big: float = Data.VEHICLES[v.kind].size.z / 4.3
	# Unter einer Decke bleibt die Kamera darunter, sonst landet sie im Stockwerk darüber
	var roof := arms.ray(here.origin, here.origin + Vector3.UP * 9.0, 1)
	var under: float = 9.0 if roof.is_empty() else roof.position.y - here.origin.y
	var top := here.origin + Vector3.UP * minf(2.6, under - 0.4)
	var want := _vantage(here.origin, top, f, 5.9 + 2.0 * big, 1.85 + 1.1 * big, under)
	var pace := 3.2 if countdown > 0.0 else 8.5
	want.y = maxf(want.y, arena.height(want.x, want.z) + 1.4)
	var at := (cam.global_position - cam_push - Vector3.UP * cam_over).lerp(want, 1.0 - exp(-pace * dt))
	# Nie in den eigenen Wagen hinein
	var gap := at - here.origin
	var least := 4.1 + big
	if gap.length() < least and under > 8.9:
		at = here.origin + (gap.normalized() * 0.4 + Vector3.UP * 0.6 - f * 0.4).normalized() * least
	# Bleibt die Sicht länger als einen Wimpernschlag verdeckt (Rampe, Brücke), springt die Kamera davor
	var block := arms.ray(top, at, 1)
	cam_blocked = 0.0 if block.is_empty() else cam_blocked + dt
	var wall := false
	if cam_blocked > 0.0:
		# Verdeckt etwas Breites das ganze Bild, wird nicht gewartet; dünne Masten huschen vorbei
		var right := cam.global_basis.x * 0.9
		wall = not arms.ray(top + right, at + right, 1).is_empty() and not arms.ray(top - right, at - right, 1).is_empty()
		# Ein Fels dicht vor der Linse füllt das Bild, auch wenn eine Seite frei ist
		if not wall and block.position.distance_to(at) < 4.0:
			wall = not arms.ray(top + right * 0.4, at + right * 0.4, 1).is_empty() and not arms.ray(top - right * 0.4, at - right * 0.4, 1).is_empty()
	if wall or cam_blocked > 0.18 or cam_blocked > 0.0 and _touches(at, 0.4, 1, v):
		at = block.position + (top - at).normalized() * 0.4
		# Eingeklemmt zwischen zwei Wänden: lieber von oben auf den Wagen schauen als aus der Nähe auf den Fels
		var tight := 1.0 - smoothstep(2.0, 4.5, Vector2(at.x - here.origin.x, at.z - here.origin.z).length())
		at.y += tight * clampf(under - 3.2, 0.0, 3.6)
	# Fels ist im Bild zerklüfteter als seine Kollision, darum bleibt die Kamera von Wänden weg
	var push := Vector3.ZERO
	for d: Vector3 in [(at - top).normalized(), cam.global_basis.x, -cam.global_basis.x]:
		var near := arms.ray(at, at + d * 2.4, 1)
		if not near.is_empty():
			push -= d * (2.4 - near.position.distance_to(at))
	cam_push = cam_push.lerp(push, 1.0 - exp(-12.0 * dt))
	# Beim Ausweichen nicht in das nächste Hindernis geraten
	var past := arms.ray(at, at + cam_push, 1)
	if not past.is_empty():
		cam_push *= maxf(0.0, past.position.distance_to(at) - 0.4) / maxf(cam_push.length(), 0.01)
	at += cam_push
	# Kommt ein anderer Wagen der Linse nahe, schaut sie über ihn hinweg
	var over := _touches(at, 1.3, 2, v) or cam_over > 0.05 and _touches(at + Vector3.UP * cam_over, 1.3, 2, v)
	cam_over = lerpf(cam_over, clampf(under - 3.2, 0.0, 1.9) if over else 0.0, 1.0 - exp((-16.0 if over else -3.0) * dt))
	at.y += cam_over
	# Letzte Kontrolle nach allem Schieben: Zwischen Linse und Wagendach darf nichts stehen
	var last := arms.ray(top, at, 1)
	if not last.is_empty() and (cam_blocked > 0.18 or wall):
		at = last.position + (top - at).normalized() * 0.35
	# Streift die Linse noch eine Wand, rückt sie ein Stück zum Wagen
	for i in 4:
		if not _touches(at, 0.25, 1, v):
			break
		at = at.move_toward(top, 0.45)
	# Passt die Kamera nirgends hin, verschwindet der Wagen aus dem Bild, statt es mit Blech zu füllen
	var l := here.affine_inverse() * at
	var half: Vector3 = Data.VEHICLES[v.kind].size * 0.5
	var room := 0.5 if v.veiled else 0.3
	v.veiled = absf(l.x) < half.x + room and l.y > -half.y - 0.5 and l.y < half.y + room + 0.5 and absf(l.z) < half.z + room
	cam.global_position = at
	var look := here.origin + f * lerpf(1.2, 8.0, smoothstep(1.5, 5.0, Vector2(at.x - here.origin.x, at.z - here.origin.z).length())) + Vector3.UP * 0.7
	if cam.global_position.distance_to(look) > 1.0:
		cam.look_at(look)
	cam_roll = lerpf(cam_roll, -v.wheel_at * clampf(v.speed_fwd() / Data.FAST, 0.0, 1.2) * (0.06 if v.drifting else 0.028), 1.0 - exp(-4.0 * dt))
	cam.rotate_object_local(Vector3.BACK, -cam_roll)
	shake = maxf(0.0, shake - dt * 1.8)
	# Schütteln als Schwingung statt als Zufall je Bild, sonst flimmert es bei hoher Bildrate
	var beat := Time.get_ticks_msec() * 0.001
	cam.h_offset = (sin(beat * 61.0) + sin(beat * 97.0 + 1.3)) * 0.5 * shake * 0.35
	cam.v_offset = (sin(beat * 73.0 + 0.7) + sin(beat * 109.0)) * 0.5 * shake * 0.35
	kick = maxf(0.0, kick - dt * 5.0)
	var wide := 64.0 + clampf(absf(v.speed_fwd()) / Data.FAST, 0.0, 1.5) * 11.0 + (12.0 if v.turbo_on else 0.0)
	cam.fov = lerpf(cam.fov, wide, 1.0 - exp(-4.0 * dt)) - kick * 0.8
	if v.turbo_on:
		shake = maxf(shake, 0.07)
