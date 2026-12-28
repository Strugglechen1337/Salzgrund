class_name Arena
extends Node3D
## Grundlage aller Arenen: Gelände, Licht, Kollision und die Bausteine zum Einrichten. Die Arenen selbst liegen in scripts/arenas.
## Aus demselben Seed entsteht auf jedem Gerät dieselbe Karte.

const HALF := 120.0
const WALL := 108.0
const ROUND := 26.0  # Rundung der Arenaecken
const CELL := 2.0
const FAR := 4.0  # Raster außerhalb der Arena
const TILES := 5  # Gelände in Kacheln: Mobilgeräte beleuchten jedes Stück nur mit acht Lampen
## Licht und Luft. Jede Arena ändert davon, was sie braucht.
const MOOD := {
	"fog": Color("b59d86"), "density": 0.0026, "ambient": 0.95, "exposure": 1.05, "saturation": 0.92,
	"sun": Color("ffd8ae"), "power": 2.45, "angle": Vector3(-26, 138, 0),
	"low": Vector3(0.80, 0.59, 0.41), "mid": Vector3(0.47, 0.42, 0.39), "high": Vector3(0.12, 0.17, 0.22), "halo": Vector3(1.0, 0.50, 0.18), "night": 0.0,
	"photo": "dunst", "tone": Color(1.12, 0.99, 0.90, 0.55), "gain": 1.25, "haze": 6.5,
	"storm_fog": Color("7d5434"), "storm_power": 0.55, "storm_ambient": 0.7, "storm_every": 64.0,
	"light": Color("bfa27c"), "dark": Color("957a58"), "used": Color("67533f"), "slope": Color("86654c"), "salty": 1.0, "bedrock": 1.0, "grass": 1.0, "piste": 0.0, "crust": Color("9c9180"),
	"rock_light": Color("ad8563"), "rock_dark": Color("855942"), "rock_pale": Color("a38f78"), "dust": Color("a88766"),
}

var noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
var look := {}
var edge := 5.0  # Abstand der unsichtbaren Wand vom Rand; mit Zaun oder Mauer steht sie direkt davor
var start: Array[Vector2] = []
var props: Array[Dictionary] = []
var pickup_spots: Array[Vector3] = []
var spawns: Array[Transform3D] = []
var flats: Array[Vector3] = []  # x, z, Radius: eingeebnete Bauplätze
var keep: Array[Vector3] = []  # x, z, Radius: hier streut nichts
var danger: Array[Vector3] = []  # x, z, Radius: Hier hält sich die KI nicht freiwillig auf
var lines: Array = []  # Radar: je [Punkte, Breite, Farbe]
var solid: StaticBody3D
var fence: StaticBody3D  # unsichtbare Wände am Rand
var soil: StaticBody3D  # nur das Gelände
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var rotor: Node3D
var flare: OmniLight3D
var wind: CPUParticles3D
var storm := 0.0
var calm := -1.0  # Nebeldichte bei klarem Wetter
var wind_dir := Vector3(1, 0, 0)
var ground_mat: ShaderMaterial
var mobile := false
## Grafikstufe aus den Einstellungen: 0 schnell, 1 ausgewogen, 2 schön
static var lean := false  # Rechner kommt nicht mit: ohne indirektes Licht und Spiegelungen
static var quality := 2


static func make(kind: int) -> Arena:
	return load("res://scripts/arenas/%s.gd" % Data.ARENAS[clampi(kind, 0, Data.ARENAS.size() - 1)].id).new()


func build(seed_value: int, tod := 0) -> void:
	mobile = RenderingServer.get_current_rendering_method() != "forward_plus"
	rng.seed = seed_value
	noise.seed = seed_value
	noise.frequency = 0.018
	noise.fractal_octaves = 3
	wind_dir = Vector3(cos(seed_value * 1.7), 0, sin(seed_value * 1.7))
	look = MOOD.duplicate()
	look.merge(mood(), true)
	_apply_time(tod)
	plan()
	solid = StaticBody3D.new()
	add_child(solid)
	soil = StaticBody3D.new()
	add_child(soil)
	fence = StaticBody3D.new()
	add_child(fence)
	var we := environment(look)
	env = we.environment
	sky_mat = env.sky.sky_material
	add_child(we)
	sun = sunlight(look)
	add_child(sun)
	_terrain()
	for s in start:
		var p := Vector3(s.x, height(s.x, s.y) + 2.0, s.y)
		spawns.append(Transform3D(Basis.looking_at(Vector3(-p.x, 0, -p.z)), p))
		keep.append(Vector3(s.x, s.y, 9))
	Models.tint(look.used.lerp(look.dust, 0.35), 1.0 - 0.5 * look.night)
	furnish()
	_grass()
	_litter()
	_footprint()
	_wind()
	_far_shadows()


## Tageszeit-Wahl: 0 Standard, 1 Mittag, 2 Abendrot, 3 Nacht (aktiviert automatisch Scheinwerfer).
func _apply_time(tod: int) -> void:
	match tod:
		1:  # Mittag: harte hohe Sonne, klare Luft
			look.night = 0.0
			look.angle = Vector3(-56, 120, 0)
			look.sun = Color("fff4de")
			look.power = 2.55
			look.ambient = 1.05
			look.exposure = 1.0
			look.fog = Color("c8b296")
			look.density = 0.0022
			look.low = Vector3(0.84, 0.72, 0.56)
			look.mid = Vector3(0.46, 0.56, 0.68)
			look.high = Vector3(0.14, 0.28, 0.48)
			look.halo = Vector3(1.0, 0.85, 0.55)
			look.photo = "schleier"
		2:  # Abendrot: tief stehende Sonne, lange Schatten, glühender Horizont
			look.night = 0.0
			look.angle = Vector3(-11, 218, 0)
			look.sun = Color("ff8c42")
			look.power = 2.45
			look.ambient = 0.72
			look.exposure = 1.08
			look.fog = Color("a65c3a")
			look.density = 0.0038
			look.low = Vector3(0.95, 0.42, 0.18)
			look.mid = Vector3(0.42, 0.26, 0.30)
			look.high = Vector3(0.08, 0.10, 0.20)
			look.halo = Vector3(1.0, 0.38, 0.12)
			look.photo = "dunst"
		3:  # Nacht: Sternenhimmel, kühles Mondlicht, Scheinwerfer an allen Wagen
			look.night = 1.0
			look.angle = Vector3(-34, 48, 0)
			look.sun = Color("8ca4d8")
			look.power = 0.72
			look.ambient = 0.62
			look.exposure = 1.12
			look.fog = Color("161c2a")
			look.density = 0.0044
			look.low = Vector3(0.10, 0.11, 0.16)
			look.mid = Vector3(0.05, 0.07, 0.12)
			look.high = Vector3(0.02, 0.03, 0.06)
			look.halo = Vector3(0.28, 0.34, 0.52)
			look.photo = "nacht"


# --- Das füllt jede Arena selbst ---------------------------------------------

func mood() -> Dictionary:
	return {}


## Bauplätze, Startplätze und Radarlinien festlegen, bevor das Gelände entsteht.
func plan() -> void:
	pass


func relief(x: float, z: float) -> float:
	return level(noise.get_noise_2d(x, z) * 3.0, x, z)


## Anteil Straßenbelag an dieser Stelle, 0 bis 1.
func paved(_x: float, _z: float) -> float:
	return 0.0


## Darf hier Streugut liegen?
func open_at(_p: Vector3) -> bool:
	return true


## Wächst hier kein Gras?
func bare(p: Vector3) -> bool:
	return paved(p.x, p.z) > 0.2


func furnish() -> void:
	pass


## Gefahren der Arena: läuft überall für die Anzeige, Schaden verteilt nur der Gastgeber.
func act(_dt: float, _game: Node3D) -> void:
	pass


# --- Höhen -------------------------------------------------------------------

func height(x: float, z: float) -> float:
	return relief(x, z) - _gullies(x, z)


## Regenrinnen in den Hügeln draußen: Sie laufen vom Kamm nach unten, sonst sähen die Hänge wie glatte Kegel aus.
func _gullies(x: float, z: float) -> float:
	var out := rim_of(x, z)
	if out < WALL + 7.0:
		return 0.0
	var way := Vector2(x, z).normalized() * WALL
	var run := out * 0.35
	var a := 1.0 - minf(1.0, absf(noise.get_noise_3d(way.x * 2.4, run, way.y * 2.4)) * 3.4)
	var b := 1.0 - minf(1.0, absf(noise.get_noise_3d(way.x * 6.0 + 90.0, run * 2.0, way.y * 6.0)) * 3.0)
	return (a * a * 4.6 + b * 1.5) * smoothstep(WALL + 7.0, WALL + 24.0, out)


## Bauplätze einebnen.
func level(h: float, x: float, z: float, base := 0.3) -> float:
	for f in flats:
		var d := Vector2(x - f.x, z - f.y).length_squared()
		if d < (f.z + 14.0) * (f.z + 14.0):
			h = lerpf(base, h, smoothstep(f.z, f.z + 14.0, sqrt(d)))
	return h


## Abstand zur Mitte, gemessen am abgerundeten Quadrat der Arena: WALL liegt genau auf dem Rand.
static func rim_of(x: float, z: float) -> float:
	var q := Vector2(absf(x), absf(z)) - Vector2.ONE * (WALL - ROUND)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) + WALL - ROUND


## Länge des Randes im Abstand r.
static func rim_long(r: float) -> float:
	return 8.0 * (r - ROUND) + TAU * ROUND


## Punkt auf dem Rand nach d Metern, dazu die Richtung nach außen: [Punkt, Richtung].
static func rim(r: float, d: float) -> Array[Vector2]:
	var half := r - ROUND
	var arc := PI * 0.5 * ROUND
	d = fposmod(d, rim_long(r))
	var turn := floorf(d / (2.0 * half + arc))
	d -= turn * (2.0 * half + arc)
	var p := Vector2(r, -half + d)
	var n := Vector2(1, 0)
	if d > 2.0 * half:
		n = Vector2.from_angle((d - 2.0 * half) / ROUND)
		p = Vector2(half, half) + n * ROUND
	return [p.rotated(turn * PI * 0.5), n.rotated(turn * PI * 0.5)]


# --- Licht und Luft ----------------------------------------------------------

static func environment(m := MOOD) -> WorldEnvironment:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/sky.gdshader")
	mat.set_shader_parameter("grain", Models.grain())
	mat.set_shader_parameter("photo", load("res://assets/himmel/%s.webp" % m.photo))
	for k in ["low", "mid", "high", "halo", "night", "tone", "gain", "haze"]:
		mat.set_shader_parameter(k, m[k])
	Models.mirror(m)
	sky.sky_material = mat
	var fp := RenderingServer.get_current_rendering_method() == "forward_plus"
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = m.ambient
	if m.night > 0.5:
		# Der Nachthimmel gibt zu wenig her: gleichmäßiges, bläuliches Restlicht, damit Wagen im Schatten lesbar bleiben
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color("7d8bb0")
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = m.exposure * 1.04
	e.tonemap_white = 6.0
	e.fog_enabled = true
	e.fog_light_color = m.fog
	e.fog_density = m.density * (0.8 if quality > 1 and fp else 1.0)
	e.fog_aerial_perspective = 0.6
	e.fog_sky_affect = 0.0
	e.fog_sun_scatter = 0.36 * (1.0 - m.night)
	e.glow_enabled = true
	e.glow_intensity = 0.55 + 0.35 * m.night
	e.glow_bloom = 0.05
	e.glow_hdr_luminance_cap = 6.0
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.17 - 0.11 * m.night  # nachts liefen die Schatten sonst zu
	e.adjustment_color_correction = _grade()
	e.adjustment_saturation = m.saturation
	if fp:
		e.ssao_enabled = quality > 0
		e.ssao_radius = 1.8
		e.ssao_intensity = 2.4
		# Indirektes Licht (SSIL) & dezente Spiegelungen (SSR) auf Stufe "Schön": Fels- und Feuerlicht färben Lack und Boden
		e.ssil_enabled = quality > 1 and not lean
		e.ssil_radius = 4.2
		e.ssil_intensity = 0.85
		e.ssil_sharpness = 0.85
		e.ssr_enabled = quality > 1 and not lean
		e.ssr_max_steps = 32
		e.ssr_fade_in = 0.2
		e.ssr_fade_out = 2.0
		e.ssr_depth_tolerance = 0.25
		# Staub in der Luft fängt das Licht: Strahlen durch Felsbögen und Hallen
		e.volumetric_fog_enabled = quality > 1
		e.volumetric_fog_density = m.density * (0.75 if m.night < 0.5 else 1.1)
		e.volumetric_fog_albedo = Color(m.fog).lightened(0.25)
		e.volumetric_fog_anisotropy = 0.58
		e.volumetric_fog_length = 120.0
		e.volumetric_fog_ambient_inject = 0.28
		e.volumetric_fog_sky_affect = 0.0
	we.environment = e
	return we


## Farbtrennung wie im Film: kühle Schatten, warme Lichter. Kostet nichts und nimmt den braunen Schleier.
static func _grade() -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	g.colors = PackedColorArray([Color(0.0, 0.003, 0.014), Color(0.228, 0.245, 0.272), Color(0.508, 0.503, 0.496), Color(0.785, 0.758, 0.724), Color(1.0, 0.985, 0.955)])
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 256
	return t


static func sunlight(m := MOOD) -> DirectionalLight3D:
	var s := DirectionalLight3D.new()
	s.rotation_degrees = m.angle
	s.light_color = m.sun
	s.light_energy = m.power
	s.shadow_enabled = true
	s.shadow_blur = 1.15
	s.directional_shadow_max_distance = 135.0 if quality > 0 else 95.0
	s.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality > 0 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	s.directional_shadow_blend_splits = quality > 0
	s.shadow_bias = 0.04
	s.shadow_normal_bias = 1.4
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		s.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		s.directional_shadow_max_distance = 60.0
		s.directional_shadow_blend_splits = false
	return s


static func sand(tint := Color.WHITE, l := MOOD) -> ShaderMaterial:
	var m := _stone("sand", l)
	m.set_shader_parameter("tint", tint)
	for k in ["salty", "bedrock", "piste", "crust"]:
		m.set_shader_parameter(k, l[k])
	return m


## Boden- oder Felsmaterial mit allen Oberflächen, die sein Shader kennt.
static func _stone(shader: String, l := MOOD) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	m.set_shader_parameter("grain", Models.grain())
	for u in m.shader.get_shader_uniform_list():
		var n: String = u.name
		if n.ends_with("_f") or n.ends_with("_n"):
			m.set_shader_parameter(n, load("res://assets/flaechen/%s.%s" % [n, "webp" if n.ends_with("_f") else "png"]))
	for k in ["rock_light", "rock_dark", "rock_pale"]:
		m.set_shader_parameter(k, l[k])
	return m


## Sandsturm: 0 = klar, 1 = mittendrin.
func set_storm(v: float) -> void:
	if calm < 0.0:
		calm = env.fog_density
	elif v == 0.0 and storm == 0.0:
		return
	storm = v
	env.fog_density = lerpf(calm, 0.026, v)
	env.fog_light_color = look.fog.lerp(look.storm_fog, v)
	env.fog_sky_affect = v * 0.55
	env.ambient_light_energy = lerpf(look.ambient, look.storm_ambient, v)
	sun.light_energy = lerpf(look.power, look.storm_power, v)
	sky_mat.set_shader_parameter("storm", v)
	ground_mat.set_shader_parameter("sun_power", 1.0 - v)
	sky_mat.set_shader_parameter("drift", Time.get_ticks_msec() / 1000.0 if v > 0.0 else 0.0)
	wind.emitting = v > 0.05


func _wind() -> void:
	var c := Color(0.55, 0.34, 0.18) if look.night < 0.5 else Color(0.24, 0.17, 0.13)
	wind = Fx.parts(90 if mobile else 220, 1.5, 3.4, [Color(c, 0.0), Color(c * 1.06, 0.3), Color(c * 0.9, 0.0)], false)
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


func _process(dt: float) -> void:
	if rotor:
		rotor.rotate_object_local(Vector3.BACK, dt * (1.2 + 5.0 * storm))
	if flare:
		flare.light_energy = 5.0 + sin(Time.get_ticks_msec() * 0.013) * 1.1 + randf() * 0.8
	var cam := get_viewport().get_camera_3d()
	if cam and storm > 0.0:
		wind.global_position = cam.global_position - wind_dir * 18.0 + Vector3.UP * 2.0 - cam.global_basis.z * 10.0


# --- Gelände -----------------------------------------------------------------

func _terrain() -> void:
	# Höhen einmal ausrechnen, mit einer Reihe mehr ringsum für die Normalen am Rand
	var n := int(HALF * 2.0 / CELL)
	var w := n + 3
	var hs := PackedFloat32Array()
	hs.resize(w * w)
	for j in w:
		for i in w:
			hs[j * w + i] = height(-HALF + (i - 1) * CELL, -HALF + (j - 1) * CELL)
	var mat := sand(Color.WHITE, look)
	ground_mat = mat
	var faces := PackedVector3Array()
	var per := n / TILES
	for tz in TILES:
		for tx in TILES:
			var v := PackedVector3Array()
			var nm := PackedVector3Array()
			var c := PackedColorArray()
			var idx := PackedInt32Array()
			for j in range(tz * per, (tz + 1) * per + 1):
				for i in range(tx * per, (tx + 1) * per + 1):
					var x := -HALF + i * CELL
					var z := -HALF + j * CELL
					var at := (j + 1) * w + i + 1
					var y := hs[at]
					v.append(Vector3(x, y, z))
					var nn := Vector3(hs[at - 1] - hs[at + 1], 2.0 * CELL, hs[at - w] - hs[at + w]).normalized()
					nm.append(nn)
					c.append(_soil(x, y, z, nn))
			for j in per:
				for i in per:
					var a := j * (per + 1) + i
					idx.append_array([a, a + 1, a + per + 1, a + 1, a + per + 2, a + per + 1])
			for k in idx:
				faces.append(v[k])
			_surface(v, nm, c, idx, mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var ground := CollisionShape3D.new()
	ground.shape = shape
	soil.add_child(ground)
	# Unsichtbare Wände, falls jemand über den Rand springt
	var reach := WALL + edge
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		_block(Vector3(4, 80, HALF * 2) if d.x != 0 else Vector3(HALF * 2, 80, 4), Transform3D(Basis.IDENTITY, d * (reach + 2.0)), fence)
	for i in 24:
		var a := (i % 6 + 0.5) / 6.0 * PI * 0.5
		var out := Vector2.from_angle(a)
		var p := (Vector2.ONE * (WALL - ROUND) + out * (ROUND + edge + 2.0)).rotated(i / 6 * PI * 0.5)
		_block(Vector3(4, 80, 11), Transform3D(Basis(Vector3.UP, -(a + i / 6 * PI * 0.5)), Vector3(p.x, 0, p.y)), fence)


## Farbe des Bodens: festgefahrene, ölige Erde rund um Bauten, Fels an Hängen, Straßenbelag über die Deckkraft.
func _soil(x: float, y: float, z: float, n: Vector3) -> Color:
	var speck := noise.get_noise_2d(x * 9.0, z * 9.0)
	var col: Color = look.light.lerp(look.dark, clampf(0.5 + speck, 0, 1))
	var used := 0.0
	for f in flats:
		used = maxf(used, smoothstep(f.z + 8.0, f.z * 0.4, Vector2(x - f.x, z - f.y).length()))
	col = col.lerp(look.used, used * (0.55 + speck * 0.6))
	col = col.lerp(look.slope, smoothstep(0.93, 0.72, n.y) * (1.0 if y > 0.0 else 0.35))
	col.a = 1.0 - clampf(paved(x, z), 0.0, 1.0)
	return col


func _surface(v: PackedVector3Array, nm: PackedVector3Array, c: PackedColorArray, idx: PackedInt32Array, mat: Material) -> MeshInstance3D:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	return mi


## Höhe des grob gerasterten Bodens draußen, damit dort nichts schwebt.
func far_height(x: float, z: float) -> float:
	var i := floorf(x / FAR) * FAR
	var j := floorf(z / FAR) * FAR
	var u := (x - i) / FAR
	var v := (z - j) / FAR
	return lerpf(lerpf(height(i, j), height(i + FAR, j), u), lerpf(height(i, j + FAR), height(i + FAR, j + FAR), u), v)


## Weiter Boden jenseits der Arena, grob gerastert.
func _apron(reach := 130.0) -> void:
	var step := FAR
	var n := int((HALF + reach) / step) * 2
	var mat := sand(Color.WHITE, look)
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	# Unter der Arena selbst braucht es nichts, das spart die Hälfte der Rechnung
	var w := n + 3
	var hs := PackedFloat32Array()
	hs.resize(w * w)
	for j in w:
		for i in w:
			var x := (i - 1 - n / 2) * step
			var z := (j - 1 - n / 2) * step
			if maxf(absf(x), absf(z)) >= HALF - step * 2.0:
				hs[j * w + i] = height(x, z)
	for j in n + 1:
		for i in n + 1:
			var x := (i - n / 2) * step
			var z := (j - n / 2) * step
			var k := (j + 1) * w + i + 1
			var nn := Vector3(hs[k - 1] - hs[k + 1], step * 2.0, hs[k - w] - hs[k + w]).normalized()
			v.append(Vector3(x, hs[k] - (0.25 if maxf(absf(x), absf(z)) <= HALF else 0.0), z))
			nm.append(nn)
			c.append(_soil(x, hs[k], z, nn) if maxf(absf(x), absf(z)) >= HALF - step else Color.WHITE)
	for j in n:
		for i in n:
			if maxf(absf(i + 0.5 - n / 2.0), absf(j + 0.5 - n / 2.0)) * step < HALF:
				continue
			var a := j * (n + 1) + i
			idx.append_array([a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1])
	_surface(v, nm, c, idx, mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Klippenring mit Bänken, Klüften und Absätzen, dahinter eine ferne Kette von Tafelbergen.
func _cliffs() -> void:
	var mat := _stone("cliff", look)
	mat.set_shader_parameter("dust", look.dust)
	_ring(mat, WALL + 3.5, 1.8, 1.15, 15.0, 1.0)
	_ring(mat, WALL + 95.0, 9.0, 5.0, 34.0, 3.4)
	# Grobe Kollision mit derselben Form
	var faces := PackedVector3Array()
	var total := rim_long(WALL + 3.5)
	var n := int(total / 3.0)
	for i in n:
		for y in [[-6.0, 4.0], [4.0, 14.0]]:
			var a := _cliff(WALL + 3.5, total * i / n, y[0], 1.0)
			var b := _cliff(WALL + 3.5, total * (i + 1) / n, y[0], 1.0)
			var c := _cliff(WALL + 3.5, total * i / n, y[1], 1.0)
			var d := _cliff(WALL + 3.5, total * (i + 1) / n, y[1], 1.0)
			faces.append_array([a, b, c, b, d, c])
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	_shape(shape, Transform3D.IDENTITY)


## Punkt der Klippe d Meter am Rand entlang in Höhe y. big vergrößert alle Formen.
func _cliff(r: float, d: float, y: float, big: float) -> Vector3:
	var at := rim(r, d)
	var p := at[0]
	var q := p / big
	var h := y / big
	var bulge := 5.0 * noise.get_noise_2d(q.x * 1.6 + 40.0, q.y * 1.6)
	bulge += 2.6 * noise.get_noise_3d(q.x * 6.0, h * 2.6, q.y * 6.0)
	# Bänke: jede ragt anders weit heraus und ist unten ausgehöhlt
	var s := h / 2.3 + noise.get_noise_2d(q.x * 0.5, q.y * 0.5) * 4.0
	var hard := fposmod(sin(floorf(s) * 127.1) * 43758.5, 1.0)
	var f := fposmod(s, 1.0)
	bulge += (hard - 0.5) * 2.4 + smoothstep(0.0, 0.35, f) * 0.7 - smoothstep(0.8, 1.0, f) * 0.5
	# Klüfte reichen vom Fuß bis zur Kante
	var cleft := 1.0 - absf(noise.get_noise_2d(q.x * 2.6 - 300.0, q.y * 2.6)) * 5.0
	bulge -= 3.6 * smoothstep(0.35, 1.0, cleft)
	return Vector3(p.x, y, p.y) + Vector3(at[1].x, 0, at[1].y) * (h * 0.16 - clampf(bulge, -6.0, 5.0)) * big


func _ring(mat: Material, r: float, step: float, lift: float, tall: float, big: float) -> void:
	var total := rim_long(r)
	var parts := 8
	var per := int(total / step / parts)
	var rows := int(tall * 1.55 / lift)
	for part in parts:
		var v := PackedVector3Array()
		var c := PackedColorArray()
		var idx := PackedInt32Array()
		var w := per + 1
		for i in w:
			var d := total * (part * per + i) / (parts * per)
			var at := rim(r, d)
			var p := at[0]
			var foot := (height(p.x, p.y) - 2.5) if big == 1.0 else -4.0
			var top := foot + tall * (1.05 + 0.45 * noise.get_noise_2d(p.x * 1.3 / big, p.y * 1.3 / big) + 0.35 * noise.get_noise_2d(p.x * 5.0 / big, p.y * 5.0 / big))
			var out := Vector3(at[1].x, 0, at[1].y)
			for k in rows + 3:
				var q: Vector3
				if k < rows:
					q = _cliff(r, d, lerpf(foot, top, k / float(rows - 1)), big)
				else:
					# Hochfläche hinter der Kante
					q = _cliff(r, d, top, big) + (out * [1.6, 9.0, 26.0][k - rows] + Vector3.UP * [0.05, 0.6, -0.4][k - rows]) * big
				v.append(q)
				c.append(Color.WHITE)
		rows += 3
		# Verschattung: Was hinter der Umgebung zurückliegt, ist dunkler
		for i in w:
			for k in rows:
				var a := i * rows + k
				var out2 := Vector3(v[a].x, 0, v[a].z).normalized()
				var near := 0.0
				var m := 0
				for o: Vector2i in [Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(-1, 1), Vector2i(1, 1)]:
					if i + o.x >= 0 and i + o.x < w and k + o.y >= 0 and k + o.y < rows - 3:
						near += (v[a] - v[(i + o.x) * rows + k + o.y]).dot(out2)
						m += 1
				c[a] = Color(clampf(0.92 - 0.42 * near / maxf(1.0, m) / big, 0.2, 1.0) if k < rows - 3 else 1.0, 0, 0)
		for i in per:
			for k in rows - 1:
				var a := i * rows + k
				idx.append_array([a, a + 1, a + rows, a + rows, a + 1, a + rows + 1])
		rows -= 3
		# Normalen: Kanten bleiben knackig, weil jede Fläche nach ihrer Größe zählt
		var nm := PackedVector3Array()
		nm.resize(v.size())
		for t in range(0, idx.size(), 3):
			var g := (v[idx[t + 2]] - v[idx[t]]).cross(v[idx[t + 1]] - v[idx[t]])
			for q in 3:
				nm[idx[t + q]] += g
		for q in nm.size():
			nm[q] = nm[q].normalized()
		var mi := _surface(v, nm, c, idx, mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if big == 1.0 and not mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- Kollision ---------------------------------------------------------------

func _shape(s: Shape3D, xf: Transform3D, body := solid) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	cs.shape = s
	cs.transform = xf
	body.add_child(cs)
	return cs


func _block(size: Vector3, xf: Transform3D, body := solid) -> void:
	var b := BoxShape3D.new()
	b.size = size
	_shape(b, xf, body)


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


## Bauwerk mit seinen Kollisionskörpern, je [Maße, Mitte].
func _model(name: String, xf: Transform3D, paint := {}, blocks := []) -> MeshInstance3D:
	var mi := Models.node(name, xf, paint)
	add_child(mi)
	for b in blocks:
		_block(b[0], xf * Transform3D(Basis.IDENTITY, b[1]))
	return mi


## Schrottwagen: sechs Karosserien in neun Farben, jede sechste ausgebrannt.
func _wreck(i: int, xf: Transform3D) -> void:
	var kind := i % 6
	_model("wrack%d" % kind, xf, Models.junk(i + i / 6 * 2, kind == 5), [[Vector3(1.8, 1.8, 4.4), Vector3(0, 0.5, 0)]])


## Auffahrt aus zwei Fahrbahnplatten: beginnt start Meter neben der Mitte in Höhe high und führt auf den Boden, Richtung yaw in Grad.
func _slope(mid: Vector3, yaw: float, start_at: float, high: float) -> void:
	var tilt := asin(high / 25.0)
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	for i in 2:
		var along := 6.15 + i * 12.0
		var p := mid + turn * Vector3(0, high - sin(tilt) * along + 0.02, -(start_at + cos(tilt) * along - 0.1))
		_deck("fahrbahn", p, Vector3(-rad_to_deg(tilt), yaw, 0))


## Dasselbe Teil in mehreren Anstrichen rings um die Arena, step Meter breit.
func _fence(name: String, paints: Array, step := 6.0) -> void:
	var r := WALL + 2.0
	var total := rim_long(r)
	var n := roundi(total / step)
	var xfs: Array[Transform3D] = []
	for i in n:
		var at := rim(r, total * (i + 0.5) / n)
		var bow := Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.015, 0.015))
		var p := Vector3(at[0].x, height(at[0].x, at[0].y), at[0].y)
		xfs.append(Transform3D(Basis.looking_at(Vector3(-at[1].x, 0, -at[1].y)) * Basis.from_euler(bow) * Basis.from_scale(Vector3(total / n / step, 1, 1)), p))
	# In acht Stücken, damit nur Sichtbares gezeichnet wird
	for q in 8:
		var sorted := {}
		for i in range(xfs.size() * q / 8, xfs.size() * (q + 1) / 8):
			var pick := (i * 7 + i / 3) % paints.size()
			if not sorted.has(pick):
				sorted[pick] = [] as Array[Transform3D]
			sorted[pick].append(xfs[i])
		for pick in sorted:
			_many(Models.mesh(name, paints[pick]), sorted[pick], 0.0)


func _deck(name: String, pos: Vector3, rot: Vector3) -> void:
	var xf := _at(pos, rot)
	add_child(Models.node(name, xf))
	_block(Vector3(10, 0.6, 12.1), xf * Transform3D(Basis.IDENTITY, Vector3(0, -0.3, 0)))
	for x in [-4.76, 4.76]:
		_block(Vector3(0.4, 1.0, 12.0), xf * Transform3D(Basis.IDENTITY, Vector3(x, 0.5, 0)))


# --- Ereignis der Arena ------------------------------------------------------
# Der Gastgeber nennt nur die Spielzeit, zu der es losgeht. Alles Weitere rechnet jedes Gerät aus der Spieluhr, deshalb sehen auch
# Nachzügler sofort den richtigen Zustand. Schaden und Stöße verteilt allein der Gastgeber.

const EVENT_WARN := 5.5
var event_at := INF
var event_on := false
var pieces: Array[Dictionary] = []


## Funkspruch der Vorwarnung; leer heißt: diese Arena hat kein Ereignis.
func event_text() -> String:
	return ""


## Sekunden bis zur Wiederholung, 0 = nur einmal je Runde.
func event_every() -> float:
	return 0.0


## Versperrt oder verändert das Ereignis Wege? Dann fällt es im Konvoi-Modus aus, dessen Route fest steht.
func event_blocks() -> bool:
	return true


func event_warn(_game: Node3D) -> void:
	pass


func event_begin(_game: Node3D) -> void:
	pass


## t: Sekunden seit Beginn, während der Vorwarnung negativ.
func event_tick(_t: float, _dt: float, _game: Node3D) -> void:
	pass


func event_set(at: float) -> void:
	event_at = at
	event_on = false


func run_event(dt: float, game: Node3D) -> void:
	if event_at == INF:
		return
	var t: float = game.time - event_at
	if t >= 0.0 and not event_on:
		event_on = true
		event_begin(game)
	event_tick(t, dt, game)
	for p in pieces:
		if not p.done:
			_fall_tick(p, t, game)


## Ein Brocken fällt: node von from nach to, Beginn at Sekunden nach dem Start. Danach steht er mit seinem Körper shape im Weg.
func _fall(node: Node3D, from: Transform3D, to: Transform3D, at: float, last: float, shape: Shape3D, reach: float, spin := Vector3.ZERO, stone := true) -> void:
	if node.get_parent() == null:
		add_child(node)
	node.transform = from
	pieces.append({"node": node, "from": from, "to": to, "at": at, "last": last, "shape": shape, "reach": reach, "spin": spin, "stone": stone, "done": false})


func _fall_tick(p: Dictionary, t: float, game: Node3D) -> void:
	var f := clampf((t - p.at) / p.last, 0.0, 1.0)
	var a: Transform3D = p.from
	var b: Transform3D = p.to
	var pos := a.origin.lerp(b.origin, f)
	pos.y = lerpf(a.origin.y, b.origin.y, f * f)
	var turn := a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), f)
	var roll := Basis.from_euler(p.spin * (1.0 - f)) if p.spin != Vector3.ZERO else Basis.IDENTITY
	p.node.transform = Transform3D(roll * Basis(turn) * Basis.from_scale(b.basis.get_scale()), pos)
	if f < 1.0:
		return
	p.done = true
	_shape(p.shape, Transform3D(Basis(b.basis.get_rotation_quaternion()), b.origin))
	if t - p.at - p.last < 1.0:
		crash_at(b.origin, p.reach, 45.0, game, p.stone)
	if game.host() and game.nav:
		var nav: Nav = game.nav
		# Erst im nächsten Rechenschritt kennt die Physik den neuen Körper
		get_tree().physics_frame.connect(func() -> void: nav.refresh(b.origin, p.reach + 4.0), CONNECT_ONE_SHOT)


## Aufschlag mit Staub, Krach und Wucht für alle, die darunter stehen.
func crash_at(at: Vector3, reach: float, dmg: float, game: Node3D, stone := true) -> void:
	Sfx.at("fels" if stone else "crash", at, 6.0, 0.7)
	Fx.debris(game.fx, at, 9, look.rock_light if stone and look.has("rock_light") else Color("5a4a3e"), 7.0, stone)
	dust_at(at, reach, game)
	var m: Vehicle = game.me()
	if m and m.global_position.distance_to(at) < 45.0:
		game.shake = maxf(game.shake, 0.55)
	if not game.host():
		return
	for v: Vehicle in game.vehicles.values():
		var away := v.global_position - at
		away.y = 0.0
		if v.state != Vehicle.DEAD and away.length() < reach + 1.2 and v.global_position.y < at.y + reach + 2.0:
			var out := away.normalized() if away.length() > 0.3 else Vector3.BACK
			game.damage(v, dmg, -1, Arsenal.WALL, Vector3.ZERO, at)
			v.linear_velocity = out * 11.0 + Vector3.UP * 5.0


func dust_at(at: Vector3, size: float, game: Node3D) -> void:
	var p := Fx._burst(Fx.puffs(9 if mobile else 16, 3.0, size * 0.95, [Fx.soil(1.05, 0.0), Fx.soil(1.12, 0.85), Fx.soil(1.05, 0.5), Fx.soil(1.0, 0.0)]), 0.85)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size * 0.55
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = size * 0.35
	p.initial_velocity_max = size * 0.8
	p.damping_min = size * 0.2
	p.damping_max = size * 0.4
	p.gravity = Vector3(0.4, 0.7, 0)
	Fx._once(game.fx, p, at + Vector3.UP * size * 0.2, 3.4)


# --- Streugut ----------------------------------------------------------------

func free_spot(gap: float) -> Vector3:
	for attempt in 60:
		var p := Vector3(rng.randf_range(-98, 98), 0, rng.randf_range(-98, 98))
		if not open_at(p):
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


## Felsen und Geröll am Rand und auf der Fläche, je Modell ein Draw Call und ohne Kollision.
func _stones(foot := 46, field := 96) -> void:
	for kind in 3:
		var xfs: Array[Transform3D] = []
		for i in foot * 3 + field:
			var p: Vector3
			var s: float
			if i < foot * 3:
				# Schutthalde: große Brocken an der Wand, kleine weiter vorn
				var out := pow(rng.randf(), 1.6) * 9.0
				var at := rim(WALL + 1.5 - out, rng.randf() * rim_long(WALL))
				p = Vector3(at[0].x, 0, at[0].y)
				s = rng.randf_range(0.5, 1.0) * (3.6 if i < foot else 1.3) * (1.0 - out * 0.07)
			else:
				p = Vector3(rng.randf_range(-104, 104), 0, rng.randf_range(-104, 104))
				s = rng.randf_range(0.1, 0.42)
			p.y = height(p.x, p.z) - s * (0.3 if s > 0.6 else 0.0)
			var turn := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)))
			xfs.append(Transform3D(turn * Basis.from_scale(Vector3(s, s * rng.randf_range(0.6, 1.1), s * rng.randf_range(0.7, 1.3))), p))
		_many(Models.mesh("fels%d" % kind, {"stein": Color([look.rock_light, look.rock_dark.lightened(0.12), look.rock_pale][kind]).to_html(false)}), xfs, 0.0)


func _grass() -> void:
	# In Kacheln, damit ferne Büschel gar nicht erst gezeichnet werden
	var tiles := {}
	var patch := FastNoiseLite.new()
	patch.seed = noise.seed + 5
	patch.frequency = 0.03
	for i in int((2600 if mobile else 6500) * (quality + 1) / 3 * look.grass):
		var p := Vector3(rng.randf_range(-106, 106), 0, rng.randf_range(-106, 106))
		if patch.get_noise_2d(p.x, p.z) < 0.05 or bare(p):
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


## Steinchen, Scherben und Blechfetzen in kleinen Gruppen, damit der Boden aus der Nähe nicht leer wirkt.
func _litter() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = noise.seed + 31
	var kinds: Array[Mesh] = [_clump(r, false), _clump(r, false), _clump(r, true)]
	var tiles := {}
	for i in int((1100 if mobile else 2600) * (quality + 1) / 3.0):
		var p := Vector3(r.randf_range(-106, 106), 0, r.randf_range(-106, 106))
		# Auf der Straße liegt weniger, am Rand der Wege am meisten
		var road := paved(p.x, p.z)
		if r.randf() < road * 0.75:
			continue
		p.y = height(p.x, p.z)
		var up := Vector3(height(p.x - 1.0, p.z) - height(p.x + 1.0, p.z), 2.0, height(p.x, p.z - 1.0) - height(p.x, p.z + 1.0)).normalized()
		if up.y < 0.8:
			continue
		var key := Vector3i(floori(p.x / 40.0), floori(p.z / 40.0), 2 if r.randf() < look.get("scrap", 0.22) else i % 2)
		if not tiles.has(key):
			tiles[key] = [] as Array[Transform3D]
		var turn := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, r.randf() * TAU)
		tiles[key].append(Transform3D(turn * Basis.from_scale(Vector3.ONE * r.randf_range(0.6, 1.5)), p))
	for key in tiles:
		_many(kinds[key.z], tiles[key], 58.0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _clump(r: RandomNumberGenerator, scrap: bool) -> Mesh:
	var k := MeshKit.new()
	for i in 7:
		var at := Vector3(r.randf_range(-0.8, 0.8), 0, r.randf_range(-0.8, 0.8))
		var turn := Basis(Vector3.UP, r.randf() * TAU)
		if scrap and i % 3 > 0:
			# Verbogener Blechfetzen
			var w := r.randf_range(0.04, 0.13)
			var l := r.randf_range(0.08, 0.26)
			var h := r.randf_range(0.02, 0.10)
			var col: Color = [Color("3e2519"), Color("45413b"), Color("272421"), Color("55311d")][r.randi() % 4]
			var a := at + turn * Vector3(-w, 0.015, -l)
			var b := at + turn * Vector3(w, h, -l * 0.7)
			var c := at + turn * Vector3(w * 0.8, 0.02, l)
			var d := at + turn * Vector3(-w * 0.9, h * 0.7, l * 0.8)
			k.tri(a, b, c, col, at + Vector3.DOWN)
			k.tri(a, c, d, col.lightened(0.08), at + Vector3.DOWN)
			continue
		var s := r.randf_range(0.035, 0.13) * (1.5 if i == 0 else 1.0)
		var stone: Color = look.rock_pale.lerp(look.rock_dark, r.randf()).lerp(look.light, 0.25)
		var ring: Array[Vector3] = []
		for q in 5:
			var way := Vector2.from_angle(TAU * q / 5.0 + r.randf_range(-0.3, 0.3)) * s * r.randf_range(0.8, 1.25)
			ring.append(at + turn * Vector3(way.x, s * r.randf_range(0.0, 0.25), way.y))
		var top := at + Vector3(r.randf_range(-0.3, 0.3) * s, s * r.randf_range(0.5, 0.9), r.randf_range(-0.3, 0.3) * s)
		for q in 5:
			var foot := Vector3(ring[q].x, -0.03, ring[q].z)
			var foot2 := Vector3(ring[(q + 1) % 5].x, -0.03, ring[(q + 1) % 5].z)
			k.tri(ring[q], ring[(q + 1) % 5], top, stone, at)
			k.tri(foot, foot2, ring[q], stone.darkened(0.35), at)
			k.tri(foot2, ring[(q + 1) % 5], ring[q], stone.darkened(0.35), at)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = k.verts
	arr[Mesh.ARRAY_NORMAL] = k.norms
	arr[Mesh.ARRAY_COLOR] = k.cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	return mesh


## Bodenkarte: weiche Schatten rund um alles, was steht, und Fahrspuren. Eine Textur für die ganze Arena, deshalb auch auf dem Handy billig.
func _footprint() -> void:
	const N := 512
	const T := 1024
	var px := HALF * 2.0 / N
	var shade := PackedByteArray()
	shade.resize(N * N)
	var things := []
	for cs in solid.get_children():
		if cs is CollisionShape3D:
			things.append([cs.shape, cs.transform])
	for p in props:
		if is_instance_valid(p.get("node")):
			for cs in p.node.get_children():
				if cs is CollisionShape3D:
					things.append([cs.shape, p.node.transform * cs.transform])
	for t in things:
		var half := Vector3.ZERO
		var disc := false
		if t[0] is BoxShape3D:
			half = t[0].size * 0.5
		elif t[0] is CylinderShape3D:
			half = Vector3(t[0].radius, t[0].height * 0.5, t[0].radius)
			disc = true
		else:
			continue
		if half.y > 30.0:
			continue
		var xf: Transform3D = t[1]
		var b := xf.basis
		var low: float = xf.origin.y - (absf(b.x.y) * half.x + absf(b.y.y) * half.y + absf(b.z.y) * half.z)
		var gap: float = low - height(xf.origin.x, xf.origin.z)
		if gap > 6.0:
			continue
		var deep := 0.8 * smoothstep(6.0, 0.2, gap)
		var soft := 0.75 + maxf(gap, 0.0) * 0.5 + minf(half.y, 3.0) * 0.18
		# Achsen auf den Boden gelegt; gekippte Teile zählen mit ihrer Länge
		var ax := Vector2(b.x.x, b.x.z)
		var az := Vector2(b.z.x, b.z.z)
		if ax.length() < 0.2 or az.length() < 0.2:
			continue
		var hx := half.x * ax.length()
		var hz := half.z * az.length()
		ax = ax.normalized()
		az = az.normalized()
		var reach := Vector2(hx, hz).length() + soft * 3.0
		var mid := Vector2(xf.origin.x, xf.origin.z)
		for j in range(maxi(0, int((mid.y - reach + HALF) / px)), mini(N - 1, int((mid.y + reach + HALF) / px)) + 1):
			for i in range(maxi(0, int((mid.x - reach + HALF) / px)), mini(N - 1, int((mid.x + reach + HALF) / px)) + 1):
				var d := Vector2((i + 0.5) * px - HALF, (j + 0.5) * px - HALF) - mid
				var out: float
				if disc:
					out = maxf(0.0, d.length() - hx)
				else:
					out = Vector2(maxf(0.0, absf(d.dot(ax)) - hx), maxf(0.0, absf(d.dot(az)) - hz)).length()
				if out < soft * 3.0:
					var at := j * N + i
					var k := deep * exp(-out / soft)
					# Mehrere Dinge nebeneinander verstärken sich, laufen aber nie voll
					var was := shade[at] / 255.0
					shade[at] = int(255.0 * (was + k - was * k))
	var marks := PackedByteArray()
	marks.resize(T * T)
	var fine := HALF * 2.0 / T
	var r := RandomNumberGenerator.new()
	r.seed = noise.seed + 77
	for n in 34:
		var p := Vector2(r.randf_range(-90, 90), r.randf_range(-90, 90))
		var way := r.randf() * TAU
		var bend := 0.0
		var power := r.randf_range(0.35, 0.95)
		var long := r.randi_range(180, 620)
		var spin := n % 9 == 0  # Donuts
		for i in long:
			if spin:
				bend = 0.045
			elif i % 40 == 0:
				bend = r.randf_range(-0.014, 0.014)
			if not spin and rim_of(p.x, p.y) > WALL - 12.0:
				bend = 0.04 * signf(Vector2.from_angle(way).cross(-p))
			way += bend
			var dir := Vector2.from_angle(way)
			p += dir * fine
			var fade := power * minf(1.0, minf(i, long - i) / 60.0)
			for s in [-0.82, 0.82]:
				var w: Vector2 = p + dir.orthogonal() * s
				var x := int((w.x + HALF) / fine)
				var y := int((w.y + HALF) / fine)
				if x < 1 or y < 1 or x > T - 2 or y > T - 2 or shade[(y / 2) * N + x / 2] > 110:
					continue
				var at := y * T + x
				marks[at] = maxi(marks[at], int(255.0 * fade))
				# Zweite Reihe quer zur Fahrt, sonst reißt die Spur auf
				at += 1 if absf(dir.y) > absf(dir.x) else T
				marks[at] = maxi(marks[at], int(170.0 * fade))
	for m in [["ground_shade", shade, N], ["ground_marks", marks, T]]:
		var img := Image.create_from_data(m[2], m[2], false, Image.FORMAT_L8, m[1])
		img.generate_mipmaps()
		ground_mat.set_shader_parameter(m[0], ImageTexture.create_from_image(img))


## Schatten in der Ferne: Der Schattenwurf der Sonne reicht nur ein Stück weit, auf dem Handy 60 Meter. Dahinter hilft eine Karte,
## einmal je Partie über Strahlen zur Sonne berechnet und auf viele Bilder verteilt.
func _far_shadows() -> void:
	if quality == 0 or look.night > 0.5 and look.power < 1.0:
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	const N := 240
	var dark := PackedByteArray()
	dark.resize(N * N)
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 1
	q.exclude = [fence.get_rid()]
	var way := sun.global_basis.z * 160.0
	var px := HALF * 2.0 / N
	for j in N:
		if j % 3 == 0:
			await get_tree().physics_frame
			if not is_inside_tree():
				return
		var space := get_world_3d().direct_space_state
		for i in N:
			var x := (i + 0.5) * px - HALF
			var z := (j + 0.5) * px - HALF
			q.from = Vector3(x, height(x, z) + 0.25, z)
			q.to = q.from + way
			if not space.intersect_ray(q).is_empty():
				dark[j * N + i] = 255
	var img := Image.create_from_data(N, N, false, Image.FORMAT_L8, dark)
	img.generate_mipmaps()
	ground_mat.set_shader_parameter("ground_sun", ImageTexture.create_from_image(img))
	ground_mat.set_shader_parameter("sun_edge", sun.directional_shadow_max_distance)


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
	_prop(Models.mesh("faesser"), p, rng.randf() * 360.0, Vector3(1.9, 1.2, 1.5), Vector3(0.2, 0.6, 0), 12.0, "fass")


## Großer Treibstofftank als einmaliges Kettenreaktions-Ziel pro Arena.
func _megatank(p: Vector3, rot := 0.0) -> void:
	_prop(Models.mesh("tanklaster", {"lack": "a62a1c", "lack2": "d9981c", "rost": "5e2e1e"}), p, rot, Vector3(3.2, 2.8, 10.6), Vector3(0, 1.1, 0), 90.0, "megatank")
	keep.append(Vector3(p.x, p.z, 7.0))


func _tyres(p: Vector3) -> void:
	_prop(Models.mesh("reifenstapel"), p, rng.randf() * 360.0, Vector3(2.4, 1.0, 1.8), Vector3(0.1, 0.5, 0.1), 24.0, "reifen")


func _barricade(p: Vector3, rot: float) -> void:
	if rng.randf() < 0.45:
		_wall_piece(p, rot)
		return
	_prop(Models.mesh("barrikade", {"lack": "6a6f62", "lack2": "7c3a24"}), p, rot, Vector3(5.0, 1.8, 0.8), Vector3(0, 0.9, 0.1), 30.0, "blech")


## Betonwände von der alten Straße.
func _wall_piece(p: Vector3, rot: float) -> void:
	_prop(Models.mesh("betonwand"), p, rot, Vector3(5.0, 1.4, 0.7), Vector3(0, 0.7, 0), 60.0, "beton")


## Zurückgelassenes: Kisten, Kanister, Stromerzeuger, Stämme, abgedeckte Wagen. weights: Lostopf mit Modellnamen.
const JUNK := {
	"planenwagen": [Vector3(1.8, 1.4, 4.3), 40.0], "kanister": [Vector3(1.4, 0.5, 0.6), 6.0], "stromerzeuger": [Vector3(1.1, 0.8, 0.8), 14.0],
	"faesser2": [Vector3(1.9, 1.2, 1.5), 18.0], "munitionskiste": [Vector3(2.6, 0.7, 1.9), 14.0], "holzkiste": [Vector3(1.5, 1.2, 1.6), 10.0], "stamm": [Vector3(4.0, 0.9, 0.9), 26.0],
}


func _junk(count: int, pot: Array[String]) -> void:
	for i in count:
		var p := free_spot(4.5)
		if p == Vector3.INF:
			continue
		var name := pot[rng.randi() % pot.size()]
		var size: Vector3 = JUNK[name][0]
		_prop(Models.mesh(name), p - Vector3(0, 0.05, 0), rng.randf() * 360.0, size, Vector3(0, size.y * 0.5, 0), JUNK[name][1], {"kanister": "fass", "faesser2": "blech", "stromerzeuger": "blech"}.get(name, "holz"))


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
	props.append({"node": b, "hp": hp, "explosive": kind in ["fass", "megatank"], "mega": kind == "megatank", "kind": kind, "pos": p + mid})
