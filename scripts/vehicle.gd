class_name Vehicle
extends RigidBody3D
## Ein Fahrzeug. Auf dem Gastgeber echte Physik, auf den Mitspieler-Geräten nur Anzeige.

enum { ALIVE, WRECK, DEAD }

const REST := 0.34
## Felder, die einfach herunterzählen
const CLOCKS := ["stun_t", "snare_t", "shield_t", "boost_t", "fog_t", "nitro_t", "spike_t", "magnet_t", "rapid_t", "leech_t", "drone_t", "beam_t", "flame_t", "flat_t", "dash_t", "pull_t", "tow_t", "slick_t", "plow_t", "ram_cd", "cd_gun", "cd_wpn"]
## Zustände, die als Bit zu den Mitspielern gehen, mit Dauer für deren Anzeige
const FLAGS := [["shield_t", 8.0], ["boost_t", 10.0], ["fog_t", 10.0], ["burn_t", 1.0], ["beam_t", 1.0], ["stun_t", 1.0], ["snare_t", 1.0], ["flat_t", 1.0],
	["nitro_t", 6.0], ["spike_t", 12.0], ["magnet_t", 14.0], ["rapid_t", 10.0], ["leech_t", 12.0], ["drone_t", 12.0], ["flame_t", 0.3], ["tow_t", 5.0], ["slick_t", 0.4], ["plow_t", 1.0]]
const MOTOR := [0, 1, 1, 2, 3, 0, 3, 2, 1, 0, 3, 2, 1, 2]  # Klangfarbe des Motors je Fahrzeug
const DROP_AT := [0.3, 0.55, 0.8]  # Zonenschaden, ab dem Teile der Stufe 1 bis 3 abfallen

var game: Node3D
var vid := 0
var kind := 0
var peer := 0  # 0 = KI
var team := 0
var pname := ""
var sim := true

# Eingabe
var throttle := 0.0
var steer := 0.0
var bits := 0  # 1 Handbremse, 2 MG, 4 Waffe, 8 Alternativschuss, 16 Spezial, 32 Turbo
var swaps := 0
var swaps_done := 0

# Zustand
var state := ALIVE
var armor := 100.0
var armor_max := 100.0
var zones := Vector4.ZERO  # Schaden 0..1: vorn, hinten, links, rechts
var wreck_t := 0.0
var wreck_hp := 0.0
var slots: Array = []  # je [Waffe, Munition]
var slot := 0
var special := 0
var target := -1
var cd_gun := 0.0
var cd_wpn := 0.0
var stun_t := 0.0
var snare_t := 0.0
var shield_t := 0.0
var boost_t := 0.0
var fog_t := 0.0
var nitro_t := 0.0
var spike_t := 0.0
var magnet_t := 0.0
var rapid_t := 0.0
var leech_t := 0.0
var drone_t := 0.0
var bare := -1  # Ecke ohne Rad: 0 vorn links, 1 vorn rechts, 2 hinten links, 3 hinten rechts
var hubs := Vector4.ZERO  # Schaden an den vier Radaufhängungen
var burn_t := 0.0
var burn_by := -1
var beam_t := 0.0
var flame_t := 0.0
var flat_t := 0.0
var dash_t := 0.0
var pull_t := 0.0
var pull_by := -1
var tow_t := 0.0  # hängt am Seil der Winde von tow_by
var tow_by := -1
var slick_t := 0.0  # Öl unter den Reifen
var plow_t := 0.0  # Räumschild des Mammuts ist unten
var plowed := {}  # vid -> Zeit, zu der ihn der Schild zuletzt erwischt hat
var plow_vis := 0.0
var stomp := 0.0  # Hub der Erdramme, nur fürs Bild
var tracks: Array[MeshInstance3D] = []
var chain_at := 0.0
var spec_held := false  # Spezialtaste noch vom letzten Einsatz gedrückt
var combo := {}
var kills := 0
var rung := 0  # Stufe auf der Waffenleiter
var back_at := 0.0  # Spielzeit des Wiedereinstiegs, für die Anzeige
var gun_side := 1.0
var prev_vel := Vector3.ZERO
var ram_cd := 0.0
var latch := false  # Waffe leer geschossen, Taste noch gedrückt
var ai := {}
var turbo := 0.5  # 0..1, lädt sich durch Driften und Treffer
var turbo_on := false
var drifting := false

var grounded := 0
var flip_t := 0.0
var wedge_t := 0.0
var wedge_dirs := 0  # 1 = vorwärts versucht, 2 = rückwärts versucht
var wedge_pos := Vector3.ZERO

# Anzeige
var visual: Node3D
# Lage der letzten beiden Rechenschritte, damit das Bild auch über 60 Hz ruhig läuft
var xf_old := Transform3D.IDENTITY
var xf_new := Transform3D.IDENTITY
var body: MeshInstance3D
var parts: Array[Dictionary] = []
var wheels: Array[Node3D] = []
var steer_count := 2
var wheel_r := 0.55
var spin := 0.0
var steer_vis := 0.0
var gas := 0.0  # Gas und Lenkrad folgen der Eingabe verzögert
var wheel_at := 0.0
var sag := PackedFloat32Array([0, 0, 0, 0])  # Federweg je Ecke, für die Räder im Bild
var hubs_at: Array[Vector3] = []
var lift := PackedFloat32Array([0, 0, 0, 0, 0, 0])
var lean := Vector2.ZERO  # Nicken und Wanken des Aufbaus
var lean_v := Vector2.ZERO
var lean_old := Vector2.ZERO
var pace_f := 0.0
var turn_f := 0.0
var anchors: Array[Vector3] = []
var net_pos := Vector3.ZERO
var net_rot := Quaternion.IDENTITY
var net_vel := Vector3.ZERO
var net_age := 0.0  # Sekunden seit der letzten Meldung vom Gastgeber
var look_zones := Vector4.ONE * -1.0
var look_burnt := -1.0
var lost_wheel := -1  # welches Rad in der Anzeige fehlt
var paint := 0
var extra := 0
# Ausbau und was er bewirkt
var ups: Array = []
var tune := 0
var boss := false
var rival := false  # hat den Gastgeber zuletzt am öftesten erwischt
var convoy := false  # gepanzerter Konvoi-Tanklaster im Konvoi-Modus
var carrier := false
var dmg_mult := 1.0
var ram_mult := 1.0
var turbo_mult := 1.0
var kit: MeshInstance3D
var turret: MeshInstance3D
var turret_base := Transform3D.IDENTITY
var turret_yaw := 0.0
var turret_kick := 0.0
var brake_on := false
var brake_vis := 0.0
var was_turbo := false
var veiled := false  # die Kamera steckt im eigenen Wagen: nicht zeigen
var skin := {}
var top_v := 30.0
var pull_v := 15.0
var turn_v := 2.0
var hold_v := 1.0
var fire_fx: Node3D
var shield_fx: MeshInstance3D
var flame_fx: Node3D
var flame_on := false
var spike_fx: MeshInstance3D
var drone_fx: Node3D
var team_fx: Node3D
var carry_fx: Node3D
var wanted_fx: Node3D
var dust: CPUParticles3D
var tire_smoke: CPUParticles3D
var under: MeshInstance3D
var jet: CPUParticles3D
var smoke: CPUParticles3D
var flames: AudioStreamPlayer3D
var motor: AudioStreamPlayer3D
var beam: SpotLight3D
var jet_light: OmniLight3D
var skid_t := 0.0


func setup(g: Node3D, info: Dictionary, simulate: bool) -> void:
	game = g
	vid = info.vid
	kind = info.kind
	peer = info.peer
	team = info.team
	pname = info.name
	paint = clampi(info.get("paint", 0), 0, Garage.PAINTS.size() - 1)
	extra = clampi(info.get("extra", 0), 0, Garage.EXTRAS.size() - 1)
	sim = simulate
	skin = info.get("skin", {})
	ups = Garage.tidy_ups(info.get("ups"))
	tune = clampi(int(info.get("tune", 0)), 0, Data.TUNES.size() - 1)
	boss = bool(info.get("boss", false))
	rival = bool(info.get("rival", false))
	convoy = bool(info.get("convoy", false))
	var giant := boss or convoy
	var td: Dictionary = Data.TUNES[tune]
	dmg_mult = td.dmg
	ram_mult = td.ram
	turbo_mult = td.turbo
	top_v = Data.top_speed(kind) * (1.0 + 0.03 * ups[Garage.MOTOR]) * td.speed * (0.72 if convoy else (0.9 if boss else 1.0))
	pull_v = Data.acceleration(kind) * (1.0 + 0.06 * ups[Garage.MOTOR]) * td.speed
	turn_v = Data.turn_rate(kind) * (1.0 + 0.04 * ups[Garage.FAHRWERK]) * td.turn
	hold_v = 1.0 + 0.05 * ups[Garage.FAHRWERK]
	var d: Dictionary = Data.VEHICLES[kind]
	var s: Vector3 = d.size * (1.32 if convoy else (1.28 if boss else 1.0))
	armor_max = Data.max_armor(kind) * (1.0 + 0.07 * ups[Garage.PANZER]) * td.armor * (3.1 if convoy else (3.4 if boss else 1.0))
	armor = armor_max
	arm_up()
	mass = d.mass * (1.8 if giant else 1.0)
	if game.mutator == 1:
		gravity_scale = 0.52
	collision_layer = 2
	collision_mask = 3
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -s.y * 0.5, 0)
	angular_damp = 1.2
	linear_damp = 0.05
	continuous_cd = true
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 4
	var pm := PhysicsMaterial.new()
	pm.friction = 0.12
	pm.bounce = 0.15
	physics_material_override = pm
	var cs := CollisionShape3D.new()
	cs.shape = _hull(s)
	add_child(cs)
	anchors = [Vector3(-s.x * 0.45, 0, -s.z * 0.38), Vector3(s.x * 0.45, 0, -s.z * 0.38), Vector3(-s.x * 0.45, 0, s.z * 0.38), Vector3(s.x * 0.45, 0, s.z * 0.38)]
	var built := VehicleBuilder.build(kind, paint, extra, ups, skin, info.get("art", PackedByteArray()))
	visual = built.root
	if giant:
		visual.scale = Vector3.ONE * (1.32 if convoy else 1.28)
	body = built.body
	parts = built.parts
	kit = built.kit
	turret = built.get("turret")
	if turret:
		turret_base = turret.transform
	wheels = built.wheels
	steer_count = built.steer
	tracks = built.tracks
	wheel_r = built.radius * (1.32 if convoy else (1.28 if boss else 1.0))
	hubs_at.assign(wheels.map(func(w: Node3D) -> Vector3: return w.position))
	add_child(visual)
	if not sim:
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true
		contact_monitor = false
	else:
		body_entered.connect(_on_body)
	net_pos = position
	_make_fx(s)


func _make_fx(s: Vector3) -> void:
	shield_fx = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 28
	sm.rings = 14
	shield_fx.mesh = sm
	shield_fx.scale = Vector3(s.x * 0.85, s.y * 1.3, s.z * 0.68)
	shield_fx.material_override = Fx.shield_mat()
	shield_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shield_fx.visible = false
	add_child(shield_fx)
	flame_fx = Fx.jet_flame()
	flame_fx.position = Vector3(0, s.y * 0.4, -s.z * 0.5 - 0.6)
	add_child(flame_fx)
	fire_fx = Fx.fire()
	fire_fx.position = Vector3(0, s.y * 0.35, (-s.z if Data.VEHICLES[kind].engine == 0 else s.z) * 0.28)
	fire_fx.visible = false
	add_child(fire_fx)
	var plane := PlaneMesh.new()
	plane.size = Vector2(s.x + 1.8, s.z + 1.8)
	var dark := ShaderMaterial.new()
	dark.shader = load("res://shaders/schatten.gdshader")
	dark.set_shader_parameter("body", Vector2(s.x, s.z) * 0.5)
	plane.material = dark
	under = MeshInstance3D.new()
	under.mesh = plane
	under.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(under)
	dust = Fx.dust()
	dust.position = Vector3(0, -s.y * 0.5 - 0.4, s.z * 0.4)
	add_child(dust)
	tire_smoke = Fx.puffs(12 if (game.arena and game.arena.mobile) else 22, 0.9, 1.4, [Color(0.82, 0.78, 0.74, 0.0), Color(0.84, 0.80, 0.76, 0.36), Color(0.75, 0.72, 0.68, 0.0)])
	tire_smoke.direction = Vector3(0, 0.35, 0.6)
	tire_smoke.spread = 32
	tire_smoke.initial_velocity_min = 1.2
	tire_smoke.initial_velocity_max = 3.2
	tire_smoke.gravity = Vector3(0, 1.1, 0)
	tire_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	tire_smoke.emission_box_extents = Vector3(s.x * 0.42, 0.08, 0.2)
	tire_smoke.position = Vector3(0, -s.y * 0.5 - 0.35, s.z * 0.36)
	tire_smoke.emitting = false
	add_child(tire_smoke)
	jet = Fx.parts(30, 0.2, 0.42, [Color(0.55, 0.75, 1, 0.55), Color(0.3, 0.5, 1.0, 0.4), Color(1.0, 0.45, 0.1, 0.4), Color(0.9, 0.3, 0.05, 0)], true)
	jet.direction = Vector3(0, 0.1, 1)
	jet.spread = 6
	jet.gravity = Vector3.ZERO
	jet.initial_velocity_min = 7.0
	jet.initial_velocity_max = 12.0
	jet.local_coords = true
	jet.position = Vector3(0, -s.y * 0.15, s.z * 0.5 + 0.15)
	jet.emitting = false
	add_child(jet)
	if not (game.arena and game.arena.mobile):
		jet_light = OmniLight3D.new()
		jet_light.light_color = Color("6db8ff")
		jet_light.light_energy = 2.8
		jet_light.omni_range = 7.5
		jet_light.position = jet.position + Vector3(0, 0.25, 0.8)
		jet_light.visible = false
		add_child(jet_light)
	smoke = Fx.parts(18, 1.5, 1.5, [Color(0.06, 0.055, 0.05, 0.0), Color(0.07, 0.065, 0.06, 0.6), Color(0.2, 0.19, 0.18, 0)], false)
	smoke.direction = Vector3.UP
	smoke.gravity = Vector3(0, 2.5, 0)
	smoke.scale_amount_curve = Fx.grow()
	smoke.position = fire_fx.position
	smoke.emitting = false
	add_child(smoke)
	if game.arena and game.arena.look.night > 0.5:
		beam = SpotLight3D.new()
		beam.light_color = Color("ffe2b0")
		beam.light_energy = 42.0 if peer == Net.my_id() else 20.0
		beam.spot_range = 44.0 if peer == Net.my_id() else 26.0
		beam.spot_angle = 34.0
		beam.spot_angle_attenuation = 0.8
		beam.light_specular = 0.3
		beam.position = Vector3(0, s.y * 0.1, -s.z * 0.5 - 0.35)
		beam.rotation_degrees.x = -8.0
		add_child(beam)
	flames = AudioStreamPlayer3D.new()
	flames.unit_size = 12.0
	flames.max_distance = 90.0
	flames.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	add_child(flames)
	motor = AudioStreamPlayer3D.new()
	motor.unit_size = 7.0
	motor.max_distance = 80.0
	motor.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	add_child(motor)
	if game.mode in ["banden", "konvoi"] or boss or convoy:
		_make_marker(s)


## Deutliche Erkennung am Wagen: Bandenfahne im Team-Modus, roter/goldener Signalmast am Boss/Konvoi.
func _make_marker(s: Vector3) -> void:
	team_fx = Node3D.new()
	var big := boss or convoy
	var col := Color("ffbb22") if convoy else (Color("ff3d1e") if boss else (Ui.AMBER if team == 0 else Color("58c4ff")))
	var k := MeshKit.new()
	var h := 2.6 if big else 1.75
	k.rod(Vector3(0, 0, 0), Vector3(0, h, 0), 0.04, Color("2a2825"), 6)
	var pole := MeshInstance3D.new()
	pole.mesh = k.commit()
	team_fx.add_child(pole)
	var flag := MeshInstance3D.new()
	var q := BoxMesh.new()
	q.size = Vector3(0.08, 0.52 if big else 0.36, 1.05 if big else 0.72)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = col
	fm.emission_enabled = true
	fm.emission = col
	fm.emission_energy_multiplier = 1.8 if big else 1.1
	q.material = fm
	flag.mesh = q
	flag.position = Vector3(0, h - 0.22, 0.42)
	team_fx.add_child(flag)
	team_fx.position = Vector3(-s.x * 0.36, s.y * 0.42, s.z * 0.36) / (1.32 if convoy else (1.28 if boss else 1.0))
	visual.add_child(team_fx)


func forward() -> Vector3:
	return -global_basis.z


func speed_fwd() -> float:
	return (linear_velocity if sim else net_vel).dot(forward())


func flags() -> int:
	var f := (1 if turbo_on else 0) | (2 if drifting else 0)
	for i in FLAGS.size():
		if get(FLAGS[i][0]) > 0.0:
			f |= 4 << i
	if carrier:
		f |= 4 << FLAGS.size()
	if brake_on:
		f |= 4 << (FLAGS.size() + 1)
	return f


func apply_flags(f: int) -> void:
	turbo_on = (f & 1) != 0
	drifting = (f & 2) != 0
	for i in FLAGS.size():
		var n: String = FLAGS[i][0]
		if not f & (4 << i):
			set(n, 0.0)
		elif get(n) <= 0.0:
			set(n, FLAGS[i][1])
	carrier = (f & (4 << FLAGS.size())) != 0
	brake_on = (f & (4 << (FLAGS.size() + 1))) != 0


func pack_zones() -> int:
	return int(zones.x * 255) | int(zones.y * 255) << 8 | int(zones.z * 255) << 16 | int(zones.w * 255) << 24


func unpack_zones(p: int) -> void:
	zones = Vector4(p & 255, p >> 8 & 255, p >> 16 & 255, p >> 24 & 255) / 255.0


## Schaden auf die Zone legen, aus deren Richtung der Treffer kam.
func hurt_zone(amount: float, from: Vector3) -> void:
	var a := amount / armor_max * 1.8
	var w := Vector4.ONE * 0.4
	if from.is_finite():
		var l := to_local(from)
		var s: Vector3 = Data.VEHICLES[kind].size
		var x := l.x / s.x
		var z := l.z / s.z
		if absf(z) > absf(x):
			w = Vector4(1.2 if z < 0 else 0.15, 1.2 if z > 0 else 0.15, 0.45 if x < 0 else 0.15, 0.45 if x > 0 else 0.15)
		else:
			w = Vector4(0.45 if z < 0 else 0.15, 0.45 if z > 0 else 0.15, 1.2 if x < 0 else 0.15, 1.2 if x > 0 else 0.15)
		# Immer dieselbe Ecke getroffen: Irgendwann reißt ein kräftiger Schlag dort das Rad ab
		var corner := (0 if l.x < 0.0 else 1) + (0 if l.z < 0.0 else 2)
		hubs[corner] = minf(1.0, hubs[corner] + amount / armor_max * 1.5 * (1.0 - 0.09 * ups[Garage.FAHRWERK]))
		if bare < 0 and state == ALIVE and hubs[corner] > 0.5 and amount > 6.0:
			bare = corner
			hubs[corner] = 1.0
	zones = (zones + w * a).clamp(Vector4.ZERO, Vector4.ONE)


func mend(share: float) -> void:
	armor = minf(armor_max, armor + armor_max * share)
	zones = (zones - Vector4.ONE * share * 1.3).clamp(Vector4.ZERO, Vector4.ONE)
	hubs = (hubs - Vector4.ONE * share * 1.3).clamp(Vector4.ZERO, Vector4.ONE)
	if bare >= 0 and hubs[bare] < 0.55:
		bare = -1


## Frisch aus der Werkstatt, für die nächste Welle.
func renew() -> void:
	for n in CLOCKS:
		set(n, 0.0)
	burn_t = 0.0
	combo.clear()
	gas = 0.0
	wheel_at = 0.0
	zones = Vector4.ZERO
	hubs = Vector4.ZERO
	bare = -1
	arm_up()


func engine_hurt() -> float:
	return zones.x if Data.VEHICLES[kind].engine == 0 else zones.y


func _physics_process(dt: float) -> void:
	xf_old = xf_new
	xf_new = global_transform
	if not sim:
		# Kurze Lücken überbrücken, bei längerer Stille stehen bleiben statt ins Blaue zu fahren
		net_age += dt
		if net_age < 0.35:
			net_pos += net_vel * dt
		global_position = global_position.lerp(net_pos, 1.0 - exp(-14.0 * dt)) if global_position.distance_to(net_pos) < 12.0 else net_pos
		quaternion = quaternion.slerp(net_rot, 1.0 - exp(-14.0 * dt))
		wheel_at = move_toward(wheel_at, -steer, dt * 3.4)
		_springs()
		_sway(dt)
		# Restzeiten laufen zur Anzeige mit, das Ende bestimmt der Gastgeber
		for f in FLAGS:
			if get(f[0]) > 0.0:
				set(f[0], maxf(0.05, get(f[0]) - dt))
		return
	if state == DEAD:
		return
	for n in CLOCKS:
		set(n, maxf(0.0, get(n) - dt))
	prev_vel = linear_velocity
	_suspension(dt)
	_sway(dt)
	if game.arena.storm > 0.2:
		apply_central_force(game.arena.wind_dir * mass * 1.6 * game.arena.storm * clampf(1500.0 / mass, 0.5, 1.4))
	if global_position.y < -25.0:
		global_position = Vector3(global_position.x * 0.8, 15.0, global_position.z * 0.8)
		linear_velocity = Vector3.ZERO


func _suspension(dt: float) -> void:
	var up := global_basis.y
	var space := get_world_3d().direct_space_state
	var full := Data.VEHICLES[kind].size.y * 0.5 + 0.1 + wheel_r + REST as float
	var g := 18.0
	var k := mass * g / (4.0 * REST)
	var c := 1.05 * sqrt(k * mass / 4.0)
	grounded = 0
	var normal := Vector3.ZERO
	for i in 4:
		# Ohne Rad schleift die nackte Achse am Boden, der Wagen hängt auf dieser Ecke
		var reach := full - wheel_r * 0.8 if i == bare else full
		var from := to_global(anchors[i])
		var q := PhysicsRayQueryParameters3D.create(from, from - up * reach, 1)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			sag[i] = lerpf(sag[i], -0.2, 0.2)
			continue
		grounded += 1
		normal += hit.normal
		var comp: float = reach - from.distance_to(hit.position)
		sag[i] = clampf(comp - REST, -0.2, 0.22)
		var off := from - global_position
		var v := (linear_velocity + angular_velocity.cross(off)).dot(up)
		apply_force(up * clampf(k * comp - c * v, 0.0, k * REST * 5.0), off)
	var can_drive: bool = state == ALIVE and stun_t <= 0.0 and game.running
	# Das Gaspedal braucht einen Moment, das Lenkrad auch; zurück in die Mitte geht es schneller
	var push := throttle if can_drive else 0.0
	gas = move_toward(gas, push, dt * (1.9 if absf(push) > absf(gas) and push * gas >= 0.0 else 5.0))
	var turn := -steer if can_drive else 0.0
	wheel_at = move_toward(wheel_at, turn, dt * (3.2 if absf(turn) > absf(wheel_at) and turn * wheel_at >= 0.0 else 4.6))
	var th := gas
	var st := -wheel_at
	if grounded > 0:
		normal = normal.normalized()
		# An Steilwänden finden die Reifen keinen Halt
		var grip_k := grounded / 4.0 * smoothstep(0.52, 0.76, normal.y)
		var fwd := forward().slide(normal).normalized()
		var side := global_basis.x.slide(normal).normalized()
		var vf := linear_velocity.dot(fwd)
		var vs := linear_velocity.dot(side)
		# Ein zerschossener Motor zieht schlechter, platte Reifen kosten Tempo und Halt
		var ill := smoothstep(0.55, 1.0, engine_hurt())
		var top := top_v * (0.25 if snare_t > 0.0 else 1.0) * (0.62 if flat_t > 0.0 else 1.0) * (1.0 - 0.12 * ill) * (0.8 if bare >= 0 else 1.0) * (0.86 if carrier else 1.0)
		if plow_t > 0.0:
			top *= 1.45
		if th < 0.0:
			top *= 0.5
		var acc := pull_v * (1.0 - 0.28 * ill) * (2.2 if plow_t > 0.0 else 1.0)
		turbo_on = can_drive and (((bits & 32) != 0 and turbo > 0.02) or nitro_t > 0.0) and th >= 0.0 and snare_t <= 0.0
		if turbo_on:
			if nitro_t <= 0.0:
				turbo = maxf(0.0, turbo - 0.33 * dt / ((1.0 + 0.09 * ups[Garage.TURBO]) * turbo_mult * (1.4 if game.mutator == 4 else 1.0)))
			top *= 1.95 if game.mutator == 4 else 1.55
			acc *= 2.8 if game.mutator == 4 else 2.3
			th = 1.0
			gas = 1.0
		var want := th * top
		var brake: bool = (bits & 1) != 0 and can_drive
		brake_on = can_drive and (brake or (th < -0.15 and vf > 1.5))
		# Handbremse mit Gas ist Driften, ohne Gas ist sie eine Bremse
		drifting = brake and absf(vs) > 2.0 and absf(vf) > 5.0
		var charge_k := 2.4 if game.mutator == 4 else 1.0
		if drifting:
			turbo = minf(1.0, turbo + (0.16 + 0.03 * absf(vs)) * dt * (1.0 + 0.12 * ups[Garage.TURBO]) * charge_k)
		elif not turbo_on:
			turbo = minf(1.0, turbo + 0.05 * dt * (1.0 + 0.12 * ups[Garage.TURBO]) * charge_k)
		if dash_t <= 0.0:
			# Voller Zug erst nach dem Anrollen, gegen Ende geht dem Motor die Luft aus
			var ease := clampf(vf * th / maxf(top, 1.0), 0.0, 1.0)
			var limit := acc * lerpf(0.72, 1.0, smoothstep(0.0, 0.16, ease)) * (1.0 - 0.6 * ease * ease)
			if turbo_on:
				limit = acc
			if vf > top + 1.0:
				limit = 4.5  # nach dem Turbo rollt der Wagen aus, statt zu bremsen
			elif absf(th) < 0.05:
				limit = 3.2 if can_drive else 8.0
			elif vf * th < 0.0:
				limit = 17.0
			if brake:
				limit = acc * 0.8 if th > 0.3 else 15.0
				want = want if th > 0.3 else 0.0
			apply_central_force(fwd * clampf((want - vf) * 4.0, -limit, limit) * mass * grip_k)
			# Am Hang hilft der Motor nach, sonst bliebe ein schwerer Wagen stehen
			apply_central_force(fwd * 18.0 * fwd.y * 0.85 * minf(1.0, absf(th) * 1.5) * mass * grip_k)
			# Abtrieb hält den Wagen bei Tempo am Boden
			apply_central_force(-up * mass * absf(vf) * 0.12)
		# Seitenhalt: weich genug, dass das Heck in der Kurve ein wenig nachschiebt
		var grip: float = 1.3 if brake else (3.6 + 0.16 * Data.VEHICLES[kind].handling) * (0.8 if turbo_on else 1.0) * hold_v
		if flat_t > 0.0:
			grip *= 0.45
		if slick_t > 0.0:
			grip *= 0.16
		elif tow_t > 0.0:
			grip *= 0.6
		if bare >= 0:
			grip *= 0.8
		if stun_t > 0.0 or state == WRECK:
			grip = 1.3
		apply_central_force(-side * vs * grip * mass * grip_k)
		# Einseitiger Schaden lässt den Wagen leicht zur Seite ziehen
		st = clampf(st + (zones.w - zones.z) * 0.07 * absf(th), -1.0, 1.0)
		if bare >= 0:
			# Die schleifende Achse zieht den Wagen deutlich auf ihre Seite
			st = clampf(st + (-0.24 if bare % 2 == 0 else 0.24) * clampf(absf(vf) / 12.0, 0.0, 1.0), -1.0, 1.0)
		# Halbkette (Bison) und Kettenpanzer (Maulwurf) drehen auch bei niedrigem Tempo fast auf der Stelle
		var turn_factor := clampf(vf / 7.5, -1.0, 1.0)
		var pivot := 0.55 if kind == 7 else (0.8 if kind == 13 else 0.0)
		if absf(turn_factor) < pivot and can_drive:
			turn_factor = pivot if vf >= -0.5 else -pivot
		var rate := -st * turn_v * turn_factor * (1.55 if brake else 1.0)
		rate *= lerpf(1.0, 0.78, clampf(absf(vf) / Data.FAST, 0.0, 1.0))
		var yaw := angular_velocity.dot(up)
		angular_velocity += up * (rate - yaw) * minf(1.0, (1.1 if slick_t > 0.0 else 5.0) * dt) * grip_k
		flip_t = 0.0
		_unwedge(dt)
	else:
		turbo_on = false
		drifting = false
		# In der Luft leicht ausrichten, damit Sprünge gut landen
		var axis := up.cross(Vector3.UP)
		if up.y > 0.1:
			apply_torque(axis * mass * 7.0)
		if linear_velocity.length() < 3.5 and state == ALIVE:
			flip_t += dt
			if flip_t > 1.2:
				flip_t = 0.0
				var f := forward()
				f.y = 0
				if f.length() < 0.1:
					f = Vector3.FORWARD
				global_transform = Transform3D(Basis.looking_at(f.normalized()), global_position + Vector3(0, 1.6, 0))
				linear_velocity = Vector3.ZERO
				angular_velocity = Vector3.ZERO


## Federwege auf Mitspieler-Geräten, nur fürs Bild.
func _springs() -> void:
	var up := global_basis.y
	var space := get_world_3d().direct_space_state
	var full := Data.VEHICLES[kind].size.y * 0.5 + 0.1 + wheel_r + REST as float
	for i in 4:
		var from := to_global(anchors[i])
		var q := PhysicsRayQueryParameters3D.create(from, from - up * full, 1)
		var hit := space.intersect_ray(q)
		sag[i] = lerpf(sag[i], -0.2 if hit.is_empty() else clampf(full - from.distance_to(hit.position) - REST, -0.2, 0.22), 0.35)


## Der Aufbau federt nach: taucht beim Bremsen ein, hebt beim Gasgeben die Nase, wankt in Kurven. Eine gedämpfte
## Feder im Takt der Physik, damit nichts zuckt, wenn das Bild schneller läuft.
func _sway(dt: float) -> void:
	var v := linear_velocity if sim else net_vel
	var was := pace_f
	pace_f = lerpf(pace_f, v.dot(forward()), 0.2)
	turn_f = lerpf(turn_f, (angular_velocity.dot(global_basis.y) if sim else wheel_at * turn_v * clampf(pace_f / 7.5, -1.0, 1.0)), 0.2)
	var goal := Vector2(clampf((pace_f - was) / dt * 0.0062, -0.085, 0.085), clampf(-turn_f * pace_f * 0.0036, -0.11, 0.11))
	lean_old = lean
	lean_v += ((goal - lean) * 52.0 - lean_v * 6.2) * dt
	lean += lean_v * dt


## Zwischen Felsen verkeilt: Wer vor und zurück vergeblich Gas gibt, wird angehoben und zur Arenamitte geschoben.
func _unwedge(dt: float) -> void:
	if global_position.distance_to(wedge_pos) > 1.2 or state != ALIVE or stun_t > 0.0:
		wedge_pos = global_position
		wedge_t = 0.0
		wedge_dirs = 0
		return
	if absf(throttle) < 0.4:
		return
	wedge_t += dt
	wedge_dirs |= 1 if throttle > 0.0 else 2
	if wedge_t > 2.5 and wedge_dirs == 3:
		wedge_t = 0.0
		wedge_dirs = 0
		var home := Vector3(-global_position.x, 0, -global_position.z).normalized()
		global_position += Vector3(0, 1.8, 0)
		linear_velocity = home * 7.0 + Vector3(0, 4.0, 0)
		angular_velocity = Vector3.ZERO


## Kasten mit gebrochenen Ecken und Kufen: An Felskanten und Pfosten gleitet er ab, statt mit der Ecke einzuhaken.
static func _hull(s: Vector3) -> ConvexPolygonShape3D:
	var h := s * 0.5
	var cut := minf(0.55, h.x * 0.55)
	var pts := PackedVector3Array()
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			for y in [-h.y + minf(0.42, h.y), h.y * 0.5]:
				pts.append(Vector3(x * h.x, y, z * (h.z - cut * 1.5)))
				pts.append(Vector3(x * (h.x - cut), y, z * h.z))
			pts.append(Vector3(x * h.x * 0.8, h.y, z * h.z * 0.8))
			pts.append(Vector3(x * (h.x - 0.28), -h.y, z * (h.z - 0.9)))
	var c := ConvexPolygonShape3D.new()
	c.points = pts
	return c


## An Fels und Wand entlangschrammen statt kleben: Das Tempo längs der Wand bleibt, die Schnauze dreht von ihr weg.
func _integrate_forces(s: PhysicsDirectBodyState3D) -> void:
	if not sim or state != ALIVE or s.get_contact_count() == 0:
		return
	var wall := Vector3.ZERO
	for i in s.get_contact_count():
		var n := s.get_contact_local_normal(i)
		if absf(n.y) < 0.65 and s.get_contact_collider_object(i) is StaticBody3D:
			wall += n
	wall.y = 0.0
	if wall.length() < 0.1:
		return
	wall = wall.normalized()
	var v := s.linear_velocity
	var along := Vector3(prev_vel.x, 0, prev_vel.z).slide(wall)
	var now := Vector3(v.x, 0, v.z).slide(wall)
	if along.length() > 2.0 and now.dot(along) < along.length_squared() * 0.96:
		s.linear_velocity += along * 0.96 - now
	var f := forward()
	var into := -f.dot(wall)
	if into > 0.08 and gas > 0.2:
		# Wer frontal davorsteht, dreht dahin, wohin er lenkt
		var turn := signf(f.cross(wall).y)
		if into > 0.94 and absf(wheel_at) > 0.3:
			turn = signf(wheel_at)
		var spin := s.angular_velocity.dot(Vector3.UP)
		s.angular_velocity += Vector3.UP * (turn * (0.6 + 1.6 * into) - spin) * minf(1.0, 7.0 * s.step)


func _on_body(other: Node) -> void:
	if state == DEAD:
		return
	if other.has_meta("prop"):
		# Mit Schwung durch Fässer und Bleche brechen statt daran hängen zu bleiben
		var v := prev_vel.length()
		if v > 5.0:
			var i: int = other.get_meta("prop")
			var explosive: bool = game.arena.props[i].explosive
			game.damage_prop(i, v * 6.5, vid)
			if game.arena.props[i].hp <= 0.0:
				set_deferred("linear_velocity", prev_vel * (0.92 if explosive else 0.85))
		return
	if other.has_meta("turm"):
		game.arms.hurt_turret(other.get_meta("turm"), prev_vel.length() * 3.0)
		return
	if ram_cd > 0.0:
		return
	if not (other is Vehicle):
		# Harter Aufprall auf Fels oder Beton: Blech verbeult, Panzerung leidet kaum
		var loss := prev_vel.length() - linear_velocity.length()
		if loss > 8.5:
			ram_cd = 0.4
			var ahead := global_position + prev_vel.normalized() * 4.0
			var tough: float = 1.0 - 0.12 * ups[Garage.RAMME]
			hurt_zone(loss * 1.2 * tough, ahead)
			game.damage(self, (loss - 7.0) * 0.45 * tough, -1, 93)
			game.ev("crash", [vid, ahead, loss])
		return
	var o: Vehicle = other
	var dir := (o.global_position - global_position).normalized()
	var rel := (prev_vel - o.prev_vel).dot(dir)
	var mine := prev_vel.dot(dir)
	if rel < 5.0 or mine < 2.0:
		return
	ram_cd = 0.5
	var dmg: float = (rel - 3.5) * 1.1 * clampf(mass / o.mass, 0.5, 2.0) * (1.0 + 0.14 * ups[Garage.RAMME]) * ram_mult
	game.ev("crash", [vid, (global_position + o.global_position) * 0.5, rel])
	if o.spike_t > 0.0 and o.team != team:
		game.damage(self, dmg * 1.4, o.vid, 90, -dir * mass * 3.0, o.global_position)
	if plow_t > 0.0 and forward().dot(dir) > 0.5:
		return  # Was der Räumschild trifft, rechnet arsenal.gd ab
	if dash_t > 0.0:
		dash_t = 0.0
		game.damage(o, 55.0, vid, Data.SPEZIAL, (dir + Vector3.UP * 0.5) * o.mass * 14.0, global_position)
	else:
		game.damage(o, dmg * (2.6 if spike_t > 0.0 else 1.0), vid, 90, dir * o.mass * 2.0, global_position)
		hurt_zone(dmg * 0.4 * (1.0 - 0.16 * ups[Garage.RAMME]), o.global_position)


# --- Anzeige -----------------------------------------------------------------

## Dellen, Ruß und fehlende Teile an den Zustand der vier Zonen anpassen.
func _show_damage() -> void:
	var burnt := 0.0 if state == ALIVE else 1.0
	if burnt == look_burnt and (zones - look_zones).length() < 0.015:
		return
	var first := look_burnt < 0.0
	if not first and burnt == 0.0:
		_shed(zones - look_zones, look_zones)
	look_zones = zones
	look_burnt = burnt
	var z := zones if burnt == 0.0 else Vector4.ONE
	for p in parts:
		var hit: float = z[p.zone]
		var at: float = DROP_AT[p.level - 1]
		p.slack = clampf((hit - at + 0.17) / 0.17, 0.0, 1.0) if p.on else 0.0
		if p.slack == 0.0:
			p.node.transform = p.rest
		if p.on and hit > at:
			p.on = false
			p.node.visible = false
			p.slack = 0.0
			if not first:
				game.throw_part(self, p.node, p.zone, burnt)
		elif not p.on and hit < at - 0.08 and burnt == 0.0:
			p.on = true
			p.node.visible = true
	for n: MeshInstance3D in [body] + ([kit] if kit else []) + ([turret] if turret else []) + parts.map(func(p: Dictionary) -> MeshInstance3D: return p.node):
		n.set_instance_shader_parameter("zones", z)
		n.set_instance_shader_parameter("burnt", burnt)


## Fehlendes Rad zeigen: im Fahren die getroffene Ecke, beim Ausfall irgendeines.
func _show_wheel(vf: float) -> void:
	var want := lost_wheel
	if state == ALIVE:
		if bare < 0:
			want = -1
		elif wheels.size() == 3:
			want = 0 if bare < 2 else bare - 1
		else:
			want = bare if bare < 2 or wheels.size() == 4 else bare + 2
	elif lost_wheel < 0:
		want = (vid * 7 + int(global_position.x)) % wheels.size()
	if want != lost_wheel:
		if lost_wheel >= 0:
			wheels[lost_wheel].visible = true
		lost_wheel = want
		if want >= 0:
			wheels[want].visible = false
			game.throw_part(self, wheels[want].get_child(0), 2 + want % 2, 0.0, 1.5)
			Sfx.at("crash", wheels[want].global_position, 0.0, 1.3)
			if vid == game.local_vid and state == ALIVE:
				game.shake = maxf(game.shake, 0.6)
				game.feed.emit("Rad verloren! Eine Reparatur bringt es zurück." if tracks.is_empty() else "Kette gerissen! Eine Reparatur bringt sie zurück.", Ui.RUST)
	if lost_wheel >= 0 and state == ALIVE and absf(vf) > 5.0 and (grounded > 1 or not sim) and randf() < 0.45:
		Fx.sparks(game.fx, wheels[lost_wheel].global_position - global_basis.y * wheel_r * 0.2, Color("ffc27a"), 3)


## Neuer Schaden reißt Lacksplitter ab, bei schweren Treffern platzen die Scheiben.
func _shed(more: Vector4, before: Vector4) -> void:
	var s: Vector3 = Data.VEHICLES[kind].size * 0.5
	var vel := linear_velocity if sim else net_vel
	for i in 4:
		if more[i] < 0.02:
			continue
		var at := to_global([Vector3(0, 0, -s.z), Vector3(0, 0, s.z), Vector3(-s.x, 0, 0), Vector3(s.x, 0, 0)][i] + Vector3(randf_range(-0.4, 0.4), randf_range(-0.2, 0.3), randf_range(-0.6, 0.6)))
		Fx.chips(game.fx, at, vel, Color(Livery.look(kind, paint, skin).lack), clampi(int(more[i] * 60.0), 2, 12))
		for limit: float in [0.32, 0.62]:
			if before[i] < limit and zones[i] >= limit:
				Fx.chips(game.fx, at + global_basis.y * s.y * 0.8, vel, Color.WHITE, 18, true)
				Sfx.at("glas", at, 1.0)


## Lockere Teile klappern an ihrer letzten Schraube, bevor sie abreißen: Türen schwingen, die Haube schlägt hoch,
## Stoßstangen hängen einseitig herab und schleifen Funken.
func _rattle(vf: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var pace := clampf(absf(vf) / 25.0, 0.0, 1.0)
	for i in parts.size():
		var p := parts[i]
		if p.slack <= 0.0 or not p.on:
			continue
		var box: AABB = p.rest * p.node.mesh.get_aabb()
		var c := box.get_center()
		var shake := (sin(t * 23.0 + i) * 0.6 + sin(t * 37.0 + i * 2.0) * 0.4) * (0.02 + 0.07 * pace)
		var hinge := c
		var turn := Basis.IDENTITY
		if p.zone >= 2:
			var out := -1.0 if p.zone == 2 else 1.0
			hinge.z = box.position.z
			turn = Basis(Vector3.UP, out * p.slack * (0.16 + 0.3 * pace * absf(sin(t * 3.1 + i)) + absf(shake)))
		elif p.zone == 0 and p.level == 2:
			hinge.z = box.end.z
			turn = Basis(Vector3.RIGHT, -p.slack * (0.06 + 0.24 * pace + absf(shake)))
		else:
			var end := -1.0 if i % 2 == 0 else 1.0
			hinge.x = c.x + end * box.size.x * 0.5
			turn = Basis(Vector3.BACK, end * p.slack * (minf(0.3, 0.32 / maxf(box.size.x, 0.4)) + absf(shake)))
			if pace > 0.4 and randf() < 0.05 * p.slack and grounded > 0:
				Fx.sparks(game.fx, visual.to_global(Vector3(c.x - end * box.size.x * 0.5, box.position.y, c.z)), Color("ffc27a"), 3)
		p.node.transform = Transform3D(turn, hinge - turn * hinge) * p.rest


## Lage für die Anzeige, zwischen zwei Rechenschritten gemittelt.
func shown() -> Transform3D:
	if xf_old == Transform3D.IDENTITY or xf_old.origin.distance_squared_to(xf_new.origin) > 16.0:
		return global_transform
	return xf_old.interpolate_with(xf_new, Engine.get_physics_interpolation_fraction())


func _process(dt: float) -> void:
	if state == DEAD:
		return
	_show_damage()
	var vf := speed_fwd()
	_show_wheel(vf)
	spin = fposmod(spin - vf / wheel_r * dt, TAU)
	steer_vis = lerpf(steer_vis, wheel_at * 0.5, 1.0 - exp(-16.0 * dt))
	var wobble := 0.12 if flat_t > 0.0 else 0.0
	# Der Aufbau neigt sich, die Räder bleiben am Boden und federn einzeln
	var k := Engine.get_physics_interpolation_fraction()
	var tilt := lean_old.lerp(lean, k)
	var slump := (0.07 if lost_wheel % 2 == 0 else -0.07) if state == WRECK else 0.0
	var sway := Transform3D(Basis.from_euler(Vector3(tilt.x, 0, tilt.y + slump)), Vector3.ZERO)
	var level := sway.affine_inverse()
	for i in wheels.size():
		var at := hubs_at[i]
		var along := clampf((at.z - anchors[0].z) / (anchors[2].z - anchors[0].z), 0.0, 1.0)
		var side := 0 if at.x < 0.0 else 1
		var travel := lerpf(sag[side], sag[side + 2], along)
		lift[i] = lerpf(lift[i], travel, 1.0 - exp(-22.0 * dt))
		wheels[i].transform = level * Transform3D(Basis.from_euler(Vector3(spin, steer_vis if i < steer_count else 0.0, sin(spin * 2.0 + i) * wobble), EULER_ORDER_YXZ), at + Vector3.UP * lift[i])
	if not tracks.is_empty():
		_roll_tracks(vf, dt, level)
	_rattle(vf)
	# Flammen wehen gegen die Fahrtrichtung
	if fire_fx.visible:
		var v := linear_velocity if sim else net_vel
		fire_fx.get_node("flamme").global_basis = Basis(Quaternion(Vector3.UP, (Vector3.UP * 9.0 - v * 0.75).normalized()))
	var fog := fog_t > 0.0
	visual.visible = not veiled and (not fog or game.is_friend(self) or int(Time.get_ticks_msec() / 90.0) % 6 == 0)
	shield_fx.visible = shield_t > 0.0
	fire_fx.visible = burn_t > 0.0 or state == WRECK or armor < armor_max * 0.18
	if was_turbo and not turbo_on and state == ALIVE and absf(vf) > 12.0:
		# Auspuff-Knallen beim abrupten Ende des Turbos
		Fx.muzzle(game.fx, jet.global_position, global_basis.z, 1.35)
		Sfx.at("schrot", jet.global_position, -11.0, 1.55)
	was_turbo = turbo_on
	jet.emitting = turbo_on
	if jet_light:
		jet_light.visible = turbo_on and state == ALIVE and not fog
	# Brems- und Rückfahrlicht im Shader steuern (null zusätzliche Draw Calls)
	var want_brake := 1.0 if brake_on else (-0.8 if vf < -1.2 and state == ALIVE else 0.0)
	if stun_t > 0.0:
		want_brake = 1.0 if int(Time.get_ticks_msec() / 70.0) % 2 == 0 else 0.0
	if absf(want_brake - brake_vis) > 0.01:
		brake_vis = lerpf(brake_vis, want_brake, 1.0 - exp(-18.0 * dt))
		body.set_instance_shader_parameter("brake", brake_vis)
		for p in parts:
			if p.on and p.zone == 1:
				p.node.set_instance_shader_parameter("brake", brake_vis)
	# Dachgeschütz schwenkt sichtbar auf das erfasste Ziel und federt beim Schießen zurück
	if turret:
		var want_yaw := 0.0
		var t_veh: Vehicle = game.vehicles.get(target)
		if t_veh and t_veh.state != DEAD and state == ALIVE:
			var loc := to_local(t_veh.global_position)
			if loc.z < -0.5:
				want_yaw = clampf(atan2(-loc.x, -loc.z), -0.78, 0.78)
		turret_yaw = lerpf(turret_yaw, want_yaw, 1.0 - exp(-11.0 * dt))
		turret_kick = maxf(0.0, turret_kick - dt * 5.5)
		var rot := Basis(Vector3.UP, turret_yaw)
		turret.transform = Transform3D(rot * turret_base.basis, turret_base.origin + rot * Vector3(0, 0, turret_kick * 0.22))
	var spit := flame_t > 0.0 or beam_t > 0.0
	if spit != flame_on:
		flame_on = spit
		Fx.emit(flame_fx, spit)
	flame_fx.scale = Vector3.ONE * (1.7 if beam_t > 0.0 else 1.0)
	smoke.emitting = (state == ALIVE and (armor < armor_max * 0.4 or engine_hurt() > 0.6)) and not fog
	if beam:
		# Wer vorn schwer getroffen ist, fährt mit flackerndem Licht
		beam.visible = state == ALIVE and not fog and (zones.x < 0.6 or fmod(Time.get_ticks_msec() * 0.001 + vid, 1.7) > 0.5 + zones.x * 0.4)
	_loop(flames, "flamme", flame_on, -2.0)
	_extras(dt)
	visual.global_transform = shown() * sway
	# Der Bodenschatten liegt auf Höhe der Reifenaufstände und verschwindet im Sprung
	var tread := 0.0
	var wc := mini(4, wheels.size())
	for i in wc:
		tread += (wheels[i].global_position - shown().origin).dot(global_basis.y) / float(maxi(1, wc))
	under.global_transform = shown() * Transform3D(Basis.IDENTITY, Vector3(0, tread - wheel_r + 0.07, 0))
	under.visible = grounded > 1 or not sim
	skid_t -= dt
	if state == ALIVE and (not sim or grounded > 1) and skid_t <= 0.0:
		if drifting:
			skid_t = 0.04
			game.skid(self, true)
		elif absf(vf) > 8.5 and (absf(wheel_at) > 0.35 or brake_on):
			# Feine Reifenspuren auch bei scharfen Kurven und Bremsungen im Sand
			skid_t = 0.09
			game.skid(self, false)
	dust.emitting = absf(vf) > 6.5 and (not sim or grounded > 1)
	if tire_smoke:
		tire_smoke.emitting = drifting and state == ALIVE and (not sim or grounded > 1) and not fog
	var near: bool = vid != game.local_vid and state == ALIVE
	_loop(motor, "motor%d" % MOTOR[kind], near, -7.0)
	if near:
		motor.pitch_scale = (0.75 + clampf(absf(vf) / Data.FAST, 0.0, 1.3)) * (1.0 - clampf(engine_hurt(), 0.0, 1.0) * 0.12)


func silence() -> void:
	flames.stop()
	motor.stop()


func _loop(p: AudioStreamPlayer3D, sound: String, on: bool, db: float) -> void:
	if on and not p.playing:
		p.stream = Sfx.bank[sound]
		p.volume_db = db + Sfx.gain()
		p.play()
	elif not on and p.playing:
		p.stop()


## Ketten laufen mit: sechs Stellungen im Wechsel, dazu die Neigung aus den Federwegen vorn und hinten.
func _roll_tracks(vf: float, dt: float, level: Transform3D) -> void:
	chain_at = fposmod(chain_at + vf * dt / VehicleBuilder.PITCH, 1.0)
	var chains := VehicleBuilder.chains(kind)
	var front := hubs_at[0].z
	var back := hubs_at[4].z
	for i in 2:
		var t := tracks[i]
		t.visible = lost_wheel < 0 or lost_wheel % 2 != i
		t.mesh = chains[int(chain_at * chains.size()) % chains.size()]
		var slope := asin(clampf((lift[i] - lift[i + 4]) / (back - front), -0.5, 0.5))
		t.transform = level * Transform3D(Basis(Vector3.RIGHT, slope), Vector3(hubs_at[i].x, hubs_at[i].y + lift[i + 4] + back * sin(slope), 0.0))


## Bewegliche Teile der Spezialwaffen: Räumschild, Erdramme, Drohne auf der Rampe.
func _tools(dt: float) -> void:
	var part := {11: "v2_schild", 12: "h2_drohne", 13: "h2_ramme"}.get(kind, "") as String
	if part == "":
		return
	plow_vis = move_toward(plow_vis, 1.0 if plow_t > 0.0 else 0.0, dt * 3.5)
	stomp = move_toward(stomp, 0.0, dt * 2.6)
	for p in parts:
		if p.name != part:
			continue
		if kind == 12:
			p.node.visible = p.on and not game.arms.has_drone(vid)
			return
		p.rest = Transform3D(Basis.IDENTITY, Vector3(0, 0.34 * (1.0 - plow_vis), -0.12 * plow_vis) if kind == 11 else Vector3(0, 0.3 - 0.52 * stomp, 0))
		if p.slack <= 0.0:
			p.node.transform = p.rest
	if kind == 11 and plow_t > 0.0 and absf(speed_fwd()) > 4.0 and randf() < 0.5:
		var s: Vector3 = Data.VEHICLES[kind].size
		Fx.sparks(game.fx, visual.to_global(Vector3(randf_range(-1.3, 1.3), -s.y * 0.5 - 0.62, -s.z * 0.5 - 0.75)), Color("ffc27a"), 3)


## Stachelkranz und Flickdrohne entstehen erst, wenn sie gebraucht werden.
func _extras(dt: float) -> void:
	_tools(dt)
	var s: Vector3 = Data.VEHICLES[kind].size
	if spike_t > 0.0 and spike_fx == null:
		var k := MeshKit.new()
		for z in 5:
			for x in [-1.0, 1.0]:
				k.cyl(0.09, 0.0, 0.6, MeshKit.at(Vector3(x * (s.x * 0.5 + 0.28), -s.y * 0.1, lerpf(-s.z, s.z, z / 4.0) * 0.42), Vector3(0, 0, -90.0 * x)), Color("c9d0d2"), 6)
		for x in 5:
			k.cyl(0.1, 0.0, 0.7, MeshKit.at(Vector3(lerpf(-s.x, s.x, x / 4.0) * 0.45, -s.y * 0.1, -s.z * 0.5 - 0.5), Vector3(-90, 0, 0)), Color("c9d0d2"), 6)
		spike_fx = MeshInstance3D.new()
		spike_fx.mesh = k.commit()
		visual.add_child(spike_fx)
	if spike_fx:
		spike_fx.visible = spike_t > 0.0
	if drone_t > 0.0 and drone_fx == null:
		var k := MeshKit.new()
		k.box(Vector3(0.36, 0.14, 0.36), Transform3D.IDENTITY, Color("6a7a72"))
		for x in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				k.rod(Vector3.ZERO, Vector3(x * 0.36, 0.04, z * 0.36), 0.03, Color("2a2c2c"))
				k.cyl(0.2, 0.2, 0.02, MeshKit.at(Vector3(x * 0.36, 0.09, z * 0.36)), Color("9ab0a6"), 10)
		var mi := MeshInstance3D.new()
		mi.mesh = k.commit()
		drone_fx = Node3D.new()
		drone_fx.add_child(mi)
		var beam := Fx.parts(8, 0.4, 0.22, [Color(0.5, 1.0, 0.75, 0.9), Color(0.4, 1.0, 0.7, 0.0)], true)
		beam.direction = Vector3.DOWN
		beam.spread = 14
		beam.initial_velocity_min = 3.0
		beam.initial_velocity_max = 4.0
		beam.gravity = Vector3.ZERO
		drone_fx.add_child(beam)
		add_child(drone_fx)
	if drone_fx:
		drone_fx.visible = drone_t > 0.0
		var a := Time.get_ticks_msec() * 0.0022
		drone_fx.position = Vector3(cos(a) * 1.5, s.y * 0.5 + 2.2 + sin(a * 2.3) * 0.15, sin(a) * 1.5)
	if carrier and carry_fx == null:
		carry_fx = Node3D.new()
		var box := MeshInstance3D.new()
		var m := BoxMesh.new()
		m.size = Vector3(0.55, 0.72, 0.34)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("ff7a1e")
		mat.emission_enabled = true
		mat.emission = Color("ff9a2e")
		mat.emission_energy_multiplier = 2.4
		m.material = mat
		box.mesh = m
		carry_fx.add_child(box)
		carry_fx.add_child(Fx.beacon(Color("ff9a2e")))
		add_child(carry_fx)
	if carry_fx:
		carry_fx.visible = carrier and state == ALIVE
		var t := Time.get_ticks_msec() * 0.003
		carry_fx.position = Vector3(0, s.y * 0.5 + 1.55 + sin(t) * 0.15, 0)
		carry_fx.rotation.y = t
	# Kopfgeld: roter Steckbrief-Ring und Lichtsäule über dem Gejagten, beim eigenen Wagen sagt es die Anzeige
	var wanted: bool = game.mode == "kopfgeld" and game.bounty_target == vid and vid != game.local_vid
	if wanted and wanted_fx == null:
		wanted_fx = Node3D.new()
		wanted_fx.add_child(wanted_sign())
		wanted_fx.add_child(Fx.beacon(Color("ff4a1e")))
		add_child(wanted_fx)
	if wanted_fx:
		wanted_fx.visible = wanted and state == ALIVE and fog_t <= 0.0
		wanted_fx.position = Vector3(0, s.y * 0.5 + 2.1, 0)


## Woher das Mündungsfeuer der Gewehre kommt: mit Dachgeschütz vom schwenkbaren Dachlauf.
func gun_tip(side: float) -> Vector3:
	if turret:
		turret_kick = 1.0
		return turret.to_global(Vector3(side * 0.3, 0.32, -1.2))
	if ups.is_empty() or ups[Garage.DACH] == 0:
		return muzzle(side)
	var at: Vector3 = VehicleBuilder.FITTINGS[kind][1]
	return to_global(at + Vector3(side * 0.3, 0.32, -1.2))


func muzzle(side: float) -> Vector3:
	var s: Vector3 = Data.VEHICLES[kind].size
	return to_global(Vector3(side * s.x * 0.36, s.y * 0.5 + 0.15, -s.z * 0.5 - 0.5))


## Schussrichtung; bei erfasstem Ziel im Zielkegel wird darauf ausgerichtet.
func aim_dir(t: Variant, max_angle := 0.38, lead_speed := 0.0) -> Vector3:
	var f := forward()
	if t is Vehicle and is_instance_valid(t):
		var to: Vector3 = t.global_position - muzzle(0.0)
		if lead_speed > 0.0:
			to += (t.linear_velocity if t.sim else t.net_vel) * (to.length() / lead_speed)
		to = to.normalized()
		if f.angle_to(to) < max_angle:
			return to
	return f


## Waffen und einfache Aufwertungen. Was auf andere wirkt, macht game.gd.
## Grundausstattung: ein paar Raketen und eine Spezialladung, der Rest liegt draußen.
func arm_up() -> void:
	slots = [[Data.ROHR, 3 + (ups[Garage.ROHRE] if not ups.is_empty() else 0)]]
	slot = 0
	special = 1


## Waffenleiter: genau eine Waffe, unbegrenzt Munition, keine Spezialwaffe.
func climb(n: int) -> void:
	rung = n
	var w: int = Data.LADDER[mini(n, Data.LADDER.size() - 1)]
	slots = [[w, Data.WEAPONS[w].max]]
	slot = 0
	special = 0
	latch = false


func give(type: int) -> void:
	if Data.TIMED.has(type):
		set(Data.TIMED[type][0], Data.TIMED[type][1])
		return
	match type:
		Data.P_SPEZIAL:
			special = mini(special + 1, 3)
		Data.P_FLICK:
			mend(0.4)
		Data.P_VOLL:
			mend(1.0)
			flat_t = 0.0
			burn_t = 0.0
	if type >= 20:
		return
	var w: Dictionary = Data.WEAPONS[type]
	for s in slots:
		if s[0] == type:
			s[1] = mini(s[1] + w.ammo, w.max)
			return
	if slots.size() < 3:
		slots.append([type, w.ammo])
	else:
		# Nicht blind die gerade aktive Waffe löschen: den Platz mit dem kleinsten Munitionsanteil ersetzen
		var victim := slot
		var least := 2.0
		for i in slots.size():
			var ratio := float(slots[i][1]) / maxf(1.0, float(Data.WEAPONS[slots[i][0]].max))
			if ratio < least:
				least = ratio
				victim = i
		slots[victim] = [type, w.ammo]


func use_ammo(n: int) -> void:
	if game.mode == "leiter":
		return
	slots[slot][1] -= n
	if slots[slot][1] <= 0:
		slots.remove_at(slot)
		slot = 0 if slots.is_empty() else slot % slots.size()


## Zielscheibe über dem Wagen, auf den das Kopfgeld steht.
static func wanted_sign() -> Sprite3D:
	var sign := Sprite3D.new()
	sign.texture = load("res://assets/icons/ziel.svg")
	sign.pixel_size = 0.009
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.modulate = Color("ff5a2a")
	sign.shaded = false
	return sign
