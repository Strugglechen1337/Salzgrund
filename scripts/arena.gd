class_name Arena
extends Node3D
## Das Ödland: Salzwüste mit Schlucht, eingestürztem Highway, Raffinerie, Schrottplatz und Siedlung.
## Aus demselben Seed entsteht auf jedem Gerät dieselbe Karte.

const HALF := 120.0
const WALL := 108.0
const CELL := 2.0
const ROAD_X := 52.0
const ROAD_Y := 6.9  # Fahrbahnhöhe des Highways
const SPAWNS := [Vector2(88, 4), Vector2(78, 62), Vector2(30, 88), Vector2(-24, 88), Vector2(-86, 34), Vector2(-92, -8), Vector2(-40, -88), Vector2(16, -90), Vector2(82, -58), Vector2(-90, 78)]
const RAMPS := [[Vector2(-30, 24), 90.0], [Vector2(20, -34), -90.0], [Vector2(80, -30), 20.0], [Vector2(-52, -18), 200.0], [Vector2(26, 40), -70.0]]

var noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
var props: Array[Dictionary] = []
var pickup_spots: Array[Vector3] = []
var spawns: Array[Transform3D] = []
var flats: Array[Vector3] = []  # x, z, Radius: eingeebnete Bauplätze
var keep: Array[Vector3] = []  # x, z, Radius: hier streut nichts
var solid: StaticBody3D
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var rotor: Node3D
var flare: OmniLight3D
var wind: CPUParticles3D
var storm := 0.0
var wind_dir := Vector3(1, 0, 0)
var mobile := false
## Grafikstufe aus den Einstellungen: 0 schnell, 1 ausgewogen, 2 schön
static var quality := 2


func build(seed_value: int) -> void:
	mobile = RenderingServer.get_current_rendering_method() != "forward_plus"
	rng.seed = seed_value
	noise.seed = seed_value
	noise.frequency = 0.018
	noise.fractal_octaves = 3
	wind_dir = Vector3(cos(seed_value * 1.7), 0, sin(seed_value * 1.7))
	for z in range(-64, 65, 16):
		flats.append(Vector3(ROAD_X, z, 13))
	flats.append_array([Vector3(-66, -58, 27), Vector3(-46, 54, 24), Vector3(84, 32, 15), Vector3(-31, -6, 7), Vector3(13, -6, 7)])
	for r in RAMPS:
		flats.append(Vector3(r[0].x, r[0].y, 9))
	solid = StaticBody3D.new()
	add_child(solid)
	var we := environment()
	env = we.environment
	sky_mat = env.sky.sky_material
	add_child(we)
	sun = sunlight()
	add_child(sun)
	_terrain()
	for s in SPAWNS:
		var p := Vector3(s.x, height(s.x, s.y) + 2.0, s.y)
		spawns.append(Transform3D(Basis.looking_at(Vector3(-p.x, 0, -p.z)), p))
		keep.append(Vector3(s.x, s.y, 9))
	_highway()
	_refinery()
	_scrapyard()
	_camp()
	_bridge()
	_ramps()
	_pylons()
	_scatter()
	_stones()
	_grass()
	_wind()


static func channel_x(z: float) -> float:
	return -6.0 + 16.0 * sin(z / 34.0)


func height(x: float, z: float) -> float:
	var h := noise.get_noise_2d(x, z) * 3.4 + 0.4
	h += 6.0 * smoothstep(24.0, 6.0, Vector2(x + 70, z - 8).length())
	for f in flats:
		h = lerpf(0.3, h, smoothstep(f.z, f.z + 14.0, Vector2(x - f.x, z - f.y).length()))
	h -= 5.0 * smoothstep(17.0, 5.0, absf(x - channel_x(z)))
	var edge := maxf(absf(x), absf(z))
	# Steilwand mit Absätzen, zu steil zum Befahren
	var rise := smoothstep(WALL - 2.0, WALL + 7.0, edge + 2.5 * noise.get_noise_2d(x * 5.0, z * 5.0))
	h += rise * 17.0 + smoothstep(WALL + 5.0, HALF, edge) * (7.0 + 14.0 * absf(noise.get_noise_2d(x * 2.2, z * 2.2)))
	return h


# --- Licht und Luft ----------------------------------------------------------

static func environment() -> WorldEnvironment:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/sky.gdshader")
	mat.set_shader_parameter("grain", Models.grain())
	sky.sky_material = mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.95
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.05
	e.tonemap_white = 5.0
	e.fog_enabled = true
	e.fog_light_color = Color("ad8562")
	e.fog_density = 0.0042
	e.fog_aerial_perspective = 0.35
	e.fog_sky_affect = 0.0
	e.fog_sun_scatter = 0.3
	e.glow_enabled = true
	e.glow_intensity = 0.6
	e.glow_bloom = 0.04
	e.glow_hdr_luminance_cap = 5.0
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.08
	e.adjustment_saturation = 1.06
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		e.ssao_enabled = quality > 0
		e.ssao_radius = 1.6
		e.ssao_intensity = 2.2
	we.environment = e
	return we


static func sunlight() -> DirectionalLight3D:
	var s := DirectionalLight3D.new()
	s.rotation_degrees = Vector3(-26, 138, 0)
	s.light_color = Color("ffcf9e")
	s.light_energy = 2.2
	s.shadow_enabled = true
	s.shadow_blur = 1.2
	s.directional_shadow_max_distance = 95.0
	s.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		s.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		s.directional_shadow_max_distance = 60.0
	return s


static func sand(tint := Color.WHITE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/sand.gdshader")
	m.set_shader_parameter("grain", Models.grain())
	m.set_shader_parameter("tint", tint)
	return m


## Sandsturm: 0 = klar, 1 = mittendrin.
func set_storm(v: float) -> void:
	storm = v
	env.fog_density = lerpf(0.0042, 0.026, v)
	env.fog_light_color = Color("ad8562").lerp(Color("7d5434"), v)
	env.fog_sky_affect = v * 0.55
	env.ambient_light_energy = lerpf(0.95, 0.7, v)
	sun.light_energy = lerpf(2.2, 0.55, v)
	sky_mat.set_shader_parameter("storm", v)
	wind.emitting = v > 0.05


func _wind() -> void:
	wind = Fx.parts(90 if mobile else 220, 1.5, 3.4, [Color(0.55, 0.34, 0.18, 0.0), Color(0.58, 0.37, 0.2, 0.3), Color(0.5, 0.3, 0.16, 0.0)], false)
	wind.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	wind.emission_box_extents = Vector3(26, 5, 26)
	wind.direction = wind_dir + Vector3.UP * 0.06
	wind.spread = 6.0
	wind.gravity = Vector3.ZERO
	wind.initial_velocity_min = 20.0
	wind.initial_velocity_max = 34.0
	wind.scale_amount_min = 0.5
	wind.scale_amount_max = 1.6
	wind.emitting = false
	add_child(wind)


func _process(_dt: float) -> void:
	if rotor:
		rotor.rotate_object_local(Vector3.BACK, _dt * (1.2 + 5.0 * storm))
	if flare:
		flare.light_energy = 5.0 + sin(Time.get_ticks_msec() * 0.013) * 1.1 + randf() * 0.8
	var cam := get_viewport().get_camera_3d()
	if cam and storm > 0.0:
		wind.global_position = cam.global_position - wind_dir * 18.0 + Vector3.UP * 2.0 - cam.global_basis.z * 10.0


# --- Gelände -----------------------------------------------------------------

func _terrain() -> void:
	var n := int(HALF * 2.0 / CELL)
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	for j in n + 1:
		for i in n + 1:
			var x := -HALF + i * CELL
			var z := -HALF + j * CELL
			var y := height(x, z)
			v.append(Vector3(x, y, z))
			var nn := Vector3(height(x - 1, z) - height(x + 1, z), 2.0, height(x, z - 1) - height(x, z + 1)).normalized()
			nm.append(nn)
			var speck := noise.get_noise_2d(x * 9.0, z * 9.0)
			var col := Color("bfa27c").lerp(Color("957a58"), clampf(0.5 + speck, 0, 1))
			# Ölige, festgefahrene Erde rund um Raffinerie, Schrottplatz und Straße
			var used := 0.0
			for f in flats:
				used = maxf(used, smoothstep(f.z + 8.0, f.z * 0.4, Vector2(x - f.x, z - f.y).length()))
			col = col.lerp(Color("67533f"), used * (0.55 + speck * 0.6))
			col = col.lerp(Color("86654c"), smoothstep(0.93, 0.72, nn.y) * (1.0 if y > 0.0 else 0.35))
			c.append(col)
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			idx.append_array([a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, sand())
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var shape: ConcavePolygonShape3D = mesh.create_trimesh_shape()
	shape.backface_collision = true
	_shape(shape, Transform3D.IDENTITY)
	# Unsichtbare Wände, falls jemand die Klippen hochspringt
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		_block(Vector3(4, 80, HALF * 2) if d.x != 0 else Vector3(HALF * 2, 80, 4), Transform3D(Basis.IDENTITY, d * (WALL + 7.0)))


# --- Kollision ---------------------------------------------------------------

func _shape(s: Shape3D, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = s
	cs.transform = xf
	solid.add_child(cs)


func _block(size: Vector3, xf: Transform3D) -> void:
	var b := BoxShape3D.new()
	b.size = size
	_shape(b, xf)


func _round(radius: float, h: float, pos: Vector3) -> void:
	var c := CylinderShape3D.new()
	c.radius = radius
	c.height = h
	_shape(c, Transform3D(Basis.IDENTITY, pos))


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, height(x, z), z)


static func _at(pos: Vector3, rot := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot * PI / 180.0), pos)


# --- Bauten ------------------------------------------------------------------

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
	add_child(Models.node("wrack", _at(Vector3(ROAD_X + 2.8, ROAD_Y, 20.0), Vector3(0, 24, 0)), {"lack": "6f3a26"}))
	_block(Vector3(1.8, 1.4, 4.4), _at(Vector3(ROAD_X + 2.8, ROAD_Y + 0.7, 20.0), Vector3(0, 24, 0)))
	pickup_spots.append_array([Vector3(ROAD_X, ROAD_Y + 1.2, -20), Vector3(ROAD_X - 2.5, ROAD_Y + 1.2, 22), Vector3(ROAD_X, 1.4, 0), Vector3(ROAD_X, 1.4, -21), Vector3(ROAD_X, 1.4, 21)])


func _deck(name: String, pos: Vector3, rot: Vector3) -> void:
	var xf := _at(pos, rot)
	add_child(Models.node(name, xf))
	_block(Vector3(10, 0.6, 12.1), xf * Transform3D(Basis.IDENTITY, Vector3(0, -0.3, 0)))
	for x in [-4.76, 4.76]:
		_block(Vector3(0.4, 1.0, 12.0), xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.5, 0)))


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
	var cols := ["6f3a26", "4d5a58", "8a7a52", "3e4650", "7d2f22", "8c8576"]
	var rows := [[-60, 44, 10], [-60, 52, -8], [-60, 60, 6], [-49, 40, 96], [-40, 40, 84], [-46, 54, 20], [-35, 50, 4], [-35, 58, -12], [-46, 68, 92], [-55, 70, 80]]
	for i in rows.size():
		var r: Array = rows[i]
		var p := _ground(r[0], r[1])
		var xf := _at(p, Vector3(0, r[2], 0))
		add_child(Models.node("schrottstapel", xf, {"lack": cols[i % 6], "lack2": cols[(i * 2 + 1) % 6]}))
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
		add_child(Models.node("huette", xf, {"lack": "6a7a74", "lack2": "8c4a2c"}))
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


# --- Streugut ----------------------------------------------------------------

func free_spot(gap: float) -> Vector3:
	for attempt in 60:
		var p := Vector3(rng.randf_range(-98, 98), 0, rng.randf_range(-98, 98))
		if absf(p.x - channel_x(p.z)) < 15.0:
			continue
		var ok := true
		for t in keep:
			if Vector2(t.x - p.x, t.y - p.z).length() < t.z + gap:
				ok = false
				break
		if ok:
			keep.append(Vector3(p.x, p.z, gap))
			p.y = height(p.x, p.z)
			return p
	return Vector3.INF


func _scatter() -> void:
	for i in 13:
		var p := free_spot(6.5)
		if p == Vector3.INF:
			continue
		var s := rng.randf_range(0.8, 1.7)
		var kind := i % 3
		var name: String = ["nadel0", "nadel1", "fels2"][kind]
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
			add_child(Models.node("wrack", xf, {"lack": ["6f3a26", "4d5a58", "8a7a52", "3e4650"][i % 4]}))
			_block(Vector3(1.8, 1.8, 4.4), xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)))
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


## Felsen am Fuß der Klippen und Geröll, je Modell ein Draw Call und ohne Kollision.
func _stones() -> void:
	for kind in 3:
		var n := 130
		var xfs: Array[Transform3D] = []
		for i in n:
			var p: Vector3
			var s: float
			if i < 34:
				var a := rng.randf_range(-WALL, WALL)
				var b := (WALL - rng.randf_range(-0.5, 5.0)) * (1.0 if rng.randf() < 0.5 else -1.0)
				p = Vector3(a, 0, b) if rng.randf() < 0.5 else Vector3(b, 0, a)
				s = rng.randf_range(1.2, 4.2)
			else:
				p = Vector3(rng.randf_range(-104, 104), 0, rng.randf_range(-104, 104))
				s = rng.randf_range(0.1, 0.42)
			p.y = height(p.x, p.z) - s * (0.3 if s > 1.0 else 0.0)
			var b3 := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)))
			xfs.append(Transform3D(b3 * Basis.from_scale(Vector3(s, s * rng.randf_range(0.6, 1.1), s * rng.randf_range(0.7, 1.3))), p))
		_many(Models.mesh("fels%d" % kind), xfs, 0.0)


func _grass() -> void:
	# In Kacheln, damit ferne Büschel gar nicht erst gezeichnet werden
	var tiles := {}
	var patch := FastNoiseLite.new()
	patch.seed = noise.seed + 5
	patch.frequency = 0.03
	for i in (2600 if mobile else 6500) * (quality + 1) / 3:
		var p := Vector3(rng.randf_range(-106, 106), 0, rng.randf_range(-106, 106))
		if patch.get_noise_2d(p.x, p.z) < 0.05 or absf(p.x - ROAD_X) < 6.0 and absf(p.z) < 52.0:
			continue
		p.y = height(p.x, p.z) - 0.03
		var s := rng.randf_range(0.7, 1.7)
		var key := Vector2i(floori(p.x / 36.0), floori(p.z / 36.0))
		if not tiles.has(key):
			tiles[key] = [] as Array[Transform3D]
		tiles[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(s, s * rng.randf_range(0.7, 1.2), s)), p))
	for t in tiles.values():
		var mi := _many(Models.mesh("gras"), t, 62.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _many(mesh: Mesh, xfs: Array[Transform3D], reach: float) -> MultiMeshInstance3D:
	var mid := Vector3.ZERO
	for x in xfs:
		mid += x.origin
	mid /= maxf(1.0, xfs.size())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, Transform3D(xfs[i].basis, xfs[i].origin - mid))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = mid
	if reach > 0.0:
		mi.visibility_range_end = reach
	add_child(mi)
	return mi


func _fire(p: Vector3) -> void:
	add_child(Models.node("feuertonne", _at(p)))
	var f := Fx.flame(0.55, 14)
	f.position = p + Vector3(0, 1.05, 0)
	add_child(f)
	var l := OmniLight3D.new()
	l.light_color = Color("ff8a3a")
	l.light_energy = 2.0
	l.omni_range = 9.0
	l.position = p + Vector3(0, 1.8, 0)
	add_child(l)


func _crate(p: Vector3, rot: float, col: String) -> void:
	_prop(Models.mesh("container", {"lack": col}), p, rot, Vector3(2.5, 2.6, 6.0), Vector3.ZERO, 55.0, "blech")


func _drum(p: Vector3) -> void:
	_prop(Models.mesh("faesser", {"lack2": "8f2f1c"}), p, rng.randf() * 360.0, Vector3(1.5, 1.2, 1.5), Vector3(0, 0.6, 0), 12.0, "fass")


func _tyres(p: Vector3) -> void:
	_prop(Models.mesh("reifenstapel"), p, rng.randf() * 360.0, Vector3(2.0, 1.4, 2.0), Vector3(0.1, 0.7, 0.4), 24.0, "reifen")


func _barricade(p: Vector3, rot: float) -> void:
	_prop(Models.mesh("barrikade", {"lack": "6a6f62", "lack2": "7c3a24"}), p, rot, Vector3(5.0, 1.8, 0.8), Vector3(0, 0.9, 0.1), 30.0, "blech")


func _prop(mesh: Mesh, p: Vector3, rot: float, size: Vector3, mid: Vector3, hp: float, kind: String) -> void:
	var b := StaticBody3D.new()
	b.position = p
	b.rotation_degrees.y = rot
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = mid
	b.add_child(cs)
	b.set_meta("prop", props.size())
	add_child(b)
	props.append({"node": b, "hp": hp, "explosive": kind == "fass", "kind": kind, "pos": p + mid})
