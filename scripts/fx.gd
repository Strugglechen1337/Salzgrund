class_name Fx
## Kurzlebige Effekte. Feuer, Explosionen und Rauch sind Bildfolgen aus einer Gassimulation (tools/effects).

static var _puff: Texture2D
static var _smoke: Texture2D
static var _crater_n: Texture2D
static var _shield: ShaderMaterial
static var _grow: Curve
static var _jet_grow: Curve
static var _disc: QuadMesh
static var _brass: CylinderMesh
static var scorch: Array[Decal] = []


## Weicher Lichtfleck für Glut, Funken und Mündungsfeuer.
static func puff() -> Texture2D:
	if _puff == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_puff = t
	return _puff


## Zerfranste Wolke für Rauch, Staub und Feuerbälle.
static func cloud() -> Texture2D:
	if _smoke == null:
		var n := 96
		var f := FastNoiseLite.new()
		f.seed = 21
		f.frequency = 0.035
		f.fractal_octaves = 4
		var im := Image.create(n, n, true, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var p := Vector2(x - n * 0.5, y - n * 0.5) / (n * 0.5)
				var v := f.get_noise_2d(x, y) * 0.5 + 0.5
				var a := smoothstep(1.0, 0.25, p.length() + (0.5 - v) * 0.9)
				var l := clampf(0.55 + (v - 0.5) * 1.1 - p.y * 0.28, 0.0, 1.0)
				im.set_pixel(x, y, Color(l, l, l, a * smoothstep(1.0, 0.86, p.length())))
		im.generate_mipmaps()
		_smoke = ImageTexture.create_from_image(im)
	return _smoke


static func grow() -> Curve:
	if _grow == null:
		_grow = Curve.new()
		_grow.add_point(Vector2(0, 0.35))
		_grow.add_point(Vector2(0.35, 0.85))
		_grow.add_point(Vector2(1, 1.0))
	return _grow


## Bildfolgen: Datei, Raster, erste Seite, Seiten, Abspielart, um die Achse drehen, liegend, Leuchtkraft
const BOOKS := {
	"feuer": ["feuer", Vector2(8, 8), 0, 64, 1, true, false, 0.1],
	"strahl": ["strahl", Vector2(4, 8), 0, 32, 1, true, true, 0.1],
	"knall0": ["knall0", Vector2(8, 8), 0, 64, 0, false, false, 0.8],
	"knall1": ["knall1", Vector2(8, 8), 0, 64, 0, false, false, 0.8],
	"knall2": ["knall2", Vector2(8, 8), 0, 64, 0, false, false, 0.8],
	"krater": ["krater", Vector2(6, 6), 0, 36, 0, false, false, 0.7],
	"rauch": ["rauch", Vector2(3, 3), 0, 9, 2, false, false, 0.0],
	"glut": ["glut", Vector2(3, 3), 0, 9, 2, false, false, 0.5],
	"blitz": ["blitz", Vector2(4, 2), 0, 4, 2, true, true, 1.0],
	"stern": ["blitz", Vector2(4, 2), 4, 4, 2, false, false, 1.0],
}
static var _mats := {}


## Bilder und Shader einmal vor der ersten Runde laden, damit der erste Knall nicht ruckelt.
static func warm() -> void:
	for k: String in BOOKS:
		mat(k)
	disc()
	brass()


static var _dim := 1.0


## Helligkeit von Rauch und Staub an die Tageszeit anpassen.
static func set_dim(value: float) -> void:
	_dim = value
	for m: ShaderMaterial in _mats.values():
		m.set_shader_parameter("dim", value)


## Farbe des aufgewirbelten Bodens; jede Arena setzt ihre eigene.
static var earth := Color("b8804f")
static var lean := false  # Mobilgerät: weniger und kleinere Wolken


static func soil(light: float, alpha: float) -> Color:
	return Color(earth.r * light, earth.g * light, earth.b * light, alpha)


static func mat(key: String, side := 1.0, loops := 1.0) -> ShaderMaterial:
	var id := "%s%d%.2f" % [key, side, loops]
	if not _mats.has(id):
		var b: Array = BOOKS[key]
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/folge.gdshader")
		m.set_shader_parameter("book", load("res://assets/effekte/%s.%s" % [b[0], "webp" if b[0].begins_with("knall") else "png"]))
		m.set_shader_parameter("grid", b[1])
		m.set_shader_parameter("first", float(b[2]))
		m.set_shader_parameter("pages", float(b[3]))
		m.set_shader_parameter("play", b[4])
		m.set_shader_parameter("axis", b[5])
		m.set_shader_parameter("lying", b[6])
		m.set_shader_parameter("glow", b[7])
		m.set_shader_parameter("side", side)
		m.set_shader_parameter("lift", 1.0 if key.begins_with("knall") else 0.0)
		m.set_shader_parameter("dim", _dim)
		m.set_shader_parameter("pull", 0.45 if key in ["knall0", "knall1", "knall2", "krater"] else (0.35 if key in ["rauch", "glut"] else 0.0))
		m.set_shader_parameter("shy", 1.0 if key.begins_with("knall") else 0.0)
		m.set_shader_parameter("loops", loops)
		_mats[id] = m
	return _mats[id]


## Partikel mit einer Bildfolge. foot: Anteil der Höhe unter dem Ursprung (0.5 = mittig).
static func book(key: String, amount: int, life: float, size: Vector2, ramp := [], foot := 0.5, loops := 1.0) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(1, amount)
	p.lifetime = life
	var q := QuadMesh.new()
	q.size = size
	q.center_offset = Vector3(0, size.y * (0.5 - foot), 0)
	q.material = mat(key, -1.0 if randf() < 0.5 and key != "strahl" and key != "blitz" else 1.0, loops)
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.anim_offset_max = 1.0
	p.layers = 2  # Brandflecken sollen nicht auf Rauch und Feuer landen
	p.gravity = Vector3.ZERO
	p.initial_velocity_max = 0.0
	if not ramp.is_empty():
		p.color_ramp = ramp_of(ramp)
	return p


## Rauch- oder Staubwolken, die wachsen und sich langsam drehen.
static func puffs(amount: int, life: float, size: float, ramp: Array) -> CPUParticles3D:
	var p := book("rauch", amount, life, Vector2(size, size), ramp)
	p.angle_max = 360.0
	p.angular_velocity_min = -14.0
	p.angular_velocity_max = 14.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	p.scale_amount_curve = grow()
	return p


static func parts(amount: int, life: float, size: float, ramp: Array, add: bool) -> CPUParticles3D:
	if not add:
		return puffs(amount, life, size, ramp)
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = puff()
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.layers = 2
	p.color_ramp = ramp_of(ramp)
	return p


static func ramp_of(ramp: Array) -> Gradient:
	var g := Gradient.new()
	var cols := PackedColorArray()
	var offs := PackedFloat32Array()
	for i in ramp.size():
		cols.append(ramp[i])
		offs.append(float(i) / maxf(1.0, ramp.size() - 1.0))
	g.colors = cols
	g.offsets = offs
	return g


static func dust() -> CPUParticles3D:
	var p := parts(30 if lean else 44, 1.5 if lean else 2.1, 2.4 if lean else 3.1, [soil(1.0, 0.0), soil(1.0, 0.55), soil(0.96, 0.24), soil(0.92, 0.0)], false)
	p.direction = Vector3(0, 1, 0.6)
	p.spread = 40
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 4.2
	p.damping_min = 0.8
	p.damping_max = 1.6
	p.gravity = Vector3(0, 0.7, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	p.scale_amount_curve = grow()
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.9, 0.1, 0.2)
	p.emitting = false
	return p


## Stehende Flamme, z. B. Fackel oder Feuertonne. Die Achse des Knotens gibt die Richtung vor.
static func flame(size: float, amount: int) -> CPUParticles3D:
	var f := book("feuer", clampi(roundi(amount / 11.0), 2, 4), 1.5, Vector2(size, size) * 3.6, [], 0.06, 0.75)
	f.local_coords = true
	f.scale_amount_min = 0.75
	f.scale_amount_max = 1.15
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = size * 0.12
	f.preprocess = 1.5
	return f


## Strahl des Flammenwerfers, zeigt nach vorn (-Z): Kernstrahl, rollende Feuerballen, Ruß am Ende.
static func jet_flame() -> Node3D:
	var n := Node3D.new()
	var core := book("strahl", 3, 0.7, Vector2(6.0, 13.0), [], 0.0, 0.65)
	core.local_coords = true
	core.scale_amount_min = 0.85
	core.scale_amount_max = 1.1
	core.rotation.x = -PI * 0.5
	n.add_child(core)
	var p := book("glut", 26, 0.52, Vector2(2.6, 2.6), [Color(1, 1, 1, 0.0), Color(1, 0.95, 0.9, 0.55), Color(1, 0.72, 0.6, 0.7), Color(0.7, 0.3, 0.2, 0.35), Color(0.3, 0.1, 0.05, 0)])
	_stream(p, 19.0, 27.0, 7.0)
	n.add_child(p)
	var s := puffs(14, 1.1, 3.4, [Color(0.05, 0.045, 0.04, 0.0), Color(0.05, 0.045, 0.04, 0.0), Color(0.07, 0.06, 0.055, 0.42), Color(0.16, 0.15, 0.14, 0)])
	_stream(s, 15.0, 21.0, 8.0)
	s.damping_min = 8.0
	s.damping_max = 12.0
	n.add_child(s)
	emit(n, false)
	return n


static func _stream(p: CPUParticles3D, slow: float, fast: float, spread: float) -> void:
	p.direction = Vector3(0, 0.03, -1)
	p.spread = spread
	p.gravity = Vector3(0, 4.0, 0)
	p.initial_velocity_min = slow
	p.initial_velocity_max = fast
	p.angle_max = 360.0
	p.angular_velocity_min = -90.0
	p.angular_velocity_max = 90.0
	p.scale_amount_curve = jet_grow()
	p.scale_amount_min = 0.75
	p.scale_amount_max = 1.35


static func jet_grow() -> Curve:
	if _jet_grow == null:
		_jet_grow = Curve.new()
		_jet_grow.add_point(Vector2(0, 0.12))
		_jet_grow.add_point(Vector2(1, 1.0))
	return _jet_grow


static func emit(n: Node3D, on: bool) -> void:
	for c in n.get_children():
		if c is CPUParticles3D:
			c.emitting = on


## Brennendes Auto: Flammen aus dem Blech, dunkler Rauch, Glutfunken.
static func fire() -> Node3D:
	var n := Node3D.new()
	var f := flame(1.15, 28)
	f.name = "flamme"
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	f.emission_box_extents = Vector3(0.55, 0.05, 0.75)
	n.add_child(f)
	var s := puffs(22, 2.3, 3.3, [Color(0.05, 0.045, 0.04, 0.0), Color(0.06, 0.054, 0.05, 0.8), Color(0.10, 0.093, 0.088, 0.55), Color(0.2, 0.19, 0.18, 0)])
	s.direction = Vector3.UP
	s.spread = 11
	s.initial_velocity_min = 3.0
	s.initial_velocity_max = 5.0
	s.gravity = Vector3(0.8, 1.5, 0)
	s.position.y = 1.2
	n.add_child(s)
	n.add_child(embers(12, 1.4, 4.0, false))
	return n


## Glut, die langsam aufsteigt und verglimmt.
static func embers(count: int, life: float, speed: float, once := true) -> CPUParticles3D:
	var p := parts(count, life, 0.13, [Color(1, 0.8, 0.4, 1), Color(1, 0.42, 0.1, 1), Color(0.8, 0.12, 0.02, 0.7), Color(0.3, 0.02, 0, 0)], true)
	p.direction = Vector3.UP
	p.spread = 60
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.damping_min = speed * 0.4
	p.damping_max = speed * 0.6
	p.gravity = Vector3(0.7, 1.6, 0.3)
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.4
	return _burst(p) if once else p


static func shield_mat() -> ShaderMaterial:
	if _shield == null:
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 op;
void vertex(){ op = VERTEX; }
void fragment(){
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.5);
	float hex = smoothstep(0.12, 0.02, texture(grain, vec2(atan(op.x, op.z) * 0.5, op.y * 0.45) + vec2(TIME * 0.03, 0.0)).b);
	ALBEDO = mix(vec3(0.25, 0.55, 1.0), vec3(0.8, 0.92, 1.0), hex);
	ALPHA = clamp(rim * 0.5 + hex * 0.16 * (0.3 + rim), 0.0, 1.0);
}"""
		_shield = ShaderMaterial.new()
		_shield.shader = sh
		_shield.set_shader_parameter("grain", Models.grain())
	return _shield


static func _once(parent: Node, n: Node3D, pos: Vector3, life: float) -> void:
	# Erst die Lage, dann einhängen: einmalige Partikel entstehen sofort
	n.position = pos
	parent.add_child(n)
	expire(n, life)


## Knoten nach einer Weile löschen. Der Zähler hängt am Knoten und stirbt mit ihm.
static func expire(n: Node, life: float) -> void:
	var tw := n.create_tween()
	tw.tween_interval(life)
	tw.tween_callback(n.queue_free)


static func _burst(p: CPUParticles3D, amount := 1.0) -> CPUParticles3D:
	p.one_shot = true
	p.explosiveness = amount
	return p


## Längliche, schnelle Funken entlang ihrer Flugbahn.
static func streaks(count: int, life: float, speed: float, col: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(1, count)
	p.lifetime = life
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.75)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = puff()
	q.material = m
	p.mesh = q
	p.particle_flag_align_y = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.color_ramp = ramp_of([Color(1, 0.95, 0.8, 1), col, Color(col.r, col.g * 0.4, 0.0, 0)])
	p.direction = Vector3.UP
	p.spread = 80
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -18, 0)
	return _burst(p)


## Explosion. dirt: Einschlag im Sand mit Fontäne, sonst Feuerball.
static func boom(parent: Node, pos: Vector3, size: float, dirt := false) -> void:
	var n := Node3D.new()
	var big := size >= 7.0
	# Zündblitz
	n.add_child(_burst(book("stern", 1, 0.09, Vector2.ONE * size * 2.4)))
	n.add_child(_burst(parts(1, 0.14, size * 3.2, [Color(1, 0.8, 0.5, 0.8), Color(1, 0.5, 0.15, 0)], true)))
	# Feuerball aus der Simulation, beim Totalschaden zünden weitere nach
	if dirt:
		n.add_child(_burst(book("krater", 1, 1.0 + size * 0.09, Vector2.ONE * size * 2.9, [Color(1.3, 0.98, 0.7), Color(1.3, 0.98, 0.7)], 0.06)))
	for i in (4 if big else 1):
		var s := size * (2.3 if i == 0 else randf_range(1.0, 1.5)) * (0.55 if dirt else 1.0)
		var b := _burst(book("knall%d" % (randi() % 3), 1, (1.25 + size * 0.09) * (1.0 if i == 0 else 0.85), Vector2.ONE * s * 1.55, [Color(1.05, 0.95, 0.86), Color(1.0, 0.95, 0.9)], 0.35))
		b.rotation.y = randf() * TAU
		if i > 0:
			b.position = Vector3(randf_range(-0.4, 0.4), randf_range(0.0, 0.42), randf_range(-0.4, 0.4)) * size
			b.emitting = false
			later(b, 0.07 + i * 0.09, func() -> void: b.emitting = true)
		n.add_child(b)
	# Rauch, der stehen bleibt und abzieht
	var s := _burst(puffs(int(4 + size * 0.9), 1.9 + size * 0.16, size * 0.95, [Color(0.05, 0.045, 0.04, 0.0), Color(0.07, 0.06, 0.055, 0.0), Color(0.09, 0.08, 0.075, 0.62), Color(0.2, 0.18, 0.165, 0.3), Color(0.3, 0.27, 0.25, 0)] if not dirt else [soil(0.6, 0.0), soil(0.6, 0.55), soil(0.68, 0.28), soil(0.76, 0.0)]), 0.9)
	s.direction = Vector3.UP
	s.spread = 75
	s.initial_velocity_min = size * 0.25
	s.initial_velocity_max = size * 0.75
	s.damping_min = size * 0.25
	s.damping_max = size * 0.45
	s.gravity = Vector3(0.9, 2.0, 0)
	s.position.y = size * 0.25
	n.add_child(s)
	# Staubring am Boden
	var d := _burst(puffs(int(9 + size * 1.5), 1.0 + size * 0.05, size * 0.62, [soil(0.85, 0.62), soil(0.83, 0.34), soil(0.8, 0.0)]))
	d.direction = Vector3(1, 0.05, 0)
	d.spread = 180
	d.flatness = 0.94
	d.initial_velocity_min = size * 1.6
	d.initial_velocity_max = size * 2.5
	d.damping_min = size * 1.7
	d.damping_max = size * 2.3
	n.add_child(d)
	n.add_child(streaks(int(6 + size * 2.5), 0.8, size * 3.6, Color(1, 0.6, 0.2, 0.9)))
	n.add_child(embers(int(4 + size * 2.5), 1.8, size * 1.4))
	var l := OmniLight3D.new()
	l.light_color = Color("ff9a48")
	l.omni_range = size * 4.5
	l.light_energy = 8.0
	l.position.y = size * 0.3
	n.add_child(l)
	_once(parent, n, pos, 3.6 + size * 0.1)
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 2.6, 0.15)
	tw.tween_property(l, "light_energy", 0.0, 0.5)
	tw.tween_callback(l.queue_free)
	debris(parent, pos, int(clampf(size * (4.0 if dirt else 1.5), 4, 26)), Color("5a4530") if dirt else Color("3a3029"), size * (3.0 if dirt else 2.2), dirt)
	if size >= 4.0:
		_comets(n, size, dirt)
	if size >= 3.0:
		wave(parent, pos + Vector3.UP * 0.35, size * 2.3, Color(1.0, 0.86, 0.66, 0.5), 0.32)
		_scorch(parent, pos, size)


## Brocken, die im hohen Bogen davonfliegen und einen Rauchschweif hinter sich herziehen.
static func _comets(n: Node3D, size: float, dirt: bool) -> void:
	for i in (3 if lean else 6) if size >= 7.0 else (2 if lean else 3):
		var c := MeshInstance3D.new()
		c.mesh = chunk(dirt, i % 4)
		c.material_override = _chunk_mat(Color("5a4530") if dirt else Color("2a2420"), dirt)
		c.scale = Vector3.ONE * randf_range(1.0, 1.9)
		n.add_child(c)
		var t := puffs(22 if lean else 40, 0.95, 0.6 + size * 0.07, [Color(1.0, 0.55, 0.2, 0.0), Color(0.16, 0.12, 0.1, 0.6), Color(0.16, 0.15, 0.14, 0.36), Color(0.3, 0.28, 0.26, 0)] if not dirt else [soil(0.6, 0.0), soil(0.6, 0.55), soil(0.7, 0.3), soil(0.8, 0.0)])
		t.gravity = Vector3(0.3, 0.5, 0)
		c.add_child(t)
		var a := TAU * (i + randf()) / 6.0
		var v := Vector3(cos(a), 0, sin(a)) * size * randf_range(0.7, 1.5) + Vector3.UP * (6.0 + size * randf_range(0.6, 1.2))
		var spin := Vector3(randf(), randf(), randf()).normalized()
		var tw := c.create_tween()
		tw.tween_method(func(q: float) -> void:
			c.position = v * q + Vector3.DOWN * 7.5 * q * q
			c.basis = Basis(spin, q * 11.0) * Basis.from_scale(Vector3.ONE * 1.4), 0.0, 1.55, 1.55)
		tw.tween_callback(func() -> void:
			t.emitting = false
			c.mesh = null)


static func later(n: Node, wait: float, f: Callable) -> void:
	n.ready.connect(func() -> void:
		var tw := n.create_tween()
		tw.tween_interval(wait)
		tw.tween_callback(f))


static func disc() -> QuadMesh:
	if _disc == null:
		_disc = QuadMesh.new()
		_disc.size = Vector2(2, 2)
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/druck.gdshader")
		_disc.material = m
	return _disc


## Druckwelle: Ring, der sich schnell ausdehnt. axis ist die Richtung, um die er liegt.
static func wave(parent: Node, pos: Vector3, radius: float, col: Color, life := 0.4, axis := Vector3.UP, travel := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = disc()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_once(parent, mi, pos, life + 0.05)
	mi.global_basis = Basis.looking_at(axis, Vector3.RIGHT if absf(axis.y) > 0.9 else Vector3.UP)
	mi.scale = Vector3.ONE * radius * 0.12
	var tw := mi.create_tween().set_parallel()
	tw.tween_property(mi, "scale", Vector3.ONE * radius, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if travel != Vector3.ZERO:
		tw.tween_property(mi, "global_position", pos + travel, life)
	tw.tween_method(func(a: float) -> void: mi.set_instance_shader_parameter("tint", Color(col.r, col.g, col.b, col.a * a)), 1.0, 0.0, life)


## Krater-Normalmap für Explosions-Brandflecken am Boden.
static func crater_normal() -> Texture2D:
	if _crater_n == null:
		var n := 64
		var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var p := Vector2(x - n * 0.5, y - n * 0.5) / (n * 0.5)
				var r := p.length()
				# Mulde in der Mitte, leichter aufgeworfener Rand bei r ~ 0.65
				var slope := (-smoothstep(0.0, 0.55, r) + 1.4 * smoothstep(0.45, 0.72, r)) * (1.0 - smoothstep(0.72, 1.0, r))
				var d := p.normalized() * slope * 0.55 if r > 0.01 else Vector2.ZERO
				im.set_pixel(x, y, Color(d.x * 0.5 + 0.5, d.y * 0.5 + 0.5, 1.0, 1.0))
		_crater_n = ImageTexture.create_from_image(im)
	return _crater_n


## Brandfleck am Boden, höchstens 16 gleichzeitig; alte verblassen sanft statt abrupt zu verschwinden.
static func _scorch(parent: Node, pos: Vector3, size: float) -> void:
	scorch = scorch.filter(func(x: Variant) -> bool: return is_instance_valid(x))
	if scorch.size() >= 16:
		var old: Decal = scorch.pop_front()
		if is_instance_valid(old):
			var tw := old.create_tween()
			tw.tween_property(old, "modulate:a", 0.0, 1.2)
			tw.tween_callback(old.queue_free)
	var d := Decal.new()
	d.texture_albedo = cloud()
	d.texture_normal = crater_normal()
	d.normal_fade = 0.45
	d.modulate = Color(0.03, 0.025, 0.02, 0.96)
	d.size = Vector3(size * 1.55, 3.5, size * 1.55)
	d.rotation.y = randf() * TAU
	d.cull_mask = 1
	parent.add_child(d)
	d.global_position = pos
	scorch.append(d)


static func debris(parent: Node, pos: Vector3, count: int, col: Color, speed: float, stone := false) -> void:
	# Zwei Formen durcheinander, sonst sieht jeder Brocken gleich aus
	for half in 2:
		var p := CPUParticles3D.new()
		p.mesh = chunk(stone, half + 2 * (randi() % 2))
		p.material_override = _chunk_mat(col, stone)
		p.amount = maxi(1, (count + 1 - half) / 2)
		p.lifetime = 1.4
		p.direction = Vector3.UP
		p.spread = 75
		p.initial_velocity_min = speed * 0.5
		p.initial_velocity_max = speed * 1.2
		p.gravity = Vector3(0, -18, 0)
		p.angle_max = 360
		p.angular_velocity_min = -500
		p.angular_velocity_max = 500
		p.particle_flag_rotate_y = true
		p.scale_amount_min = 0.35
		p.scale_amount_max = 1.7 if stone else 1.5
		_once(parent, _burst(p), pos, 1.6)


static var _chunks := {}
static var _chunk_mats := {}


static func _chunk_mat(col: Color, stone: bool) -> StandardMaterial3D:
	var key := col.to_html() + str(stone)
	if not _chunk_mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.vertex_color_use_as_albedo = true
		m.metallic = 0.0 if stone else 0.4
		m.roughness = 0.95 if stone else 0.6
		m.cull_mode = BaseMaterial3D.CULL_BACK if stone else BaseMaterial3D.CULL_DISABLED
		_chunk_mats[key] = m
	return _chunk_mats[key]


## Bruchstück: kantiger Stein aus einer verbeulten Kugel oder ein geknickter Blechfetzen. Vier Formen, einmal gebaut.
static func chunk(stone: bool, form: int) -> Mesh:
	var key := form + (10 if stone else 0)
	if _chunks.has(key):
		return _chunks[key]
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 40 + key
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var face := func(a: Vector3, b: Vector3, c: Vector3) -> void:
		var shade := rnd.randf_range(0.72, 1.12)
		for q in [a, b, c]:
			st.set_color(Color(shade, shade, shade))
			st.add_vertex(q)
	if stone:
		var ball := SphereMesh.new()
		ball.radius = 0.15
		ball.height = 0.3
		ball.radial_segments = 6
		ball.rings = 3
		var flat_by := Vector3(rnd.randf_range(0.7, 1.3), rnd.randf_range(0.5, 0.9), rnd.randf_range(0.8, 1.4))
		var moved := {}
		var f := ball.get_faces()
		for i in range(0, f.size(), 3):
			var t := []
			for q in 3:
				var at := f[i + q].snapped(Vector3.ONE * 0.002)
				if not moved.has(at):
					moved[at] = at * rnd.randf_range(0.62, 1.3) * flat_by
				t.append(moved[at])
			face.call(t[0], t[1], t[2])
	else:
		var rows := []
		for i in 4:
			var z := (i / 3.0 - 0.5) * 0.5
			var up := rnd.randf_range(-0.07, 0.07)
			rows.append([Vector3(-rnd.randf_range(0.04, 0.2), up + rnd.randf_range(-0.03, 0.03), z), Vector3(rnd.randf_range(0.04, 0.2), up, z + rnd.randf_range(-0.05, 0.05))])
		for i in 3:
			face.call(rows[i][0], rows[i][1], rows[i + 1][0])
			face.call(rows[i][1], rows[i + 1][1], rows[i + 1][0])
	st.generate_normals()
	_chunks[key] = st.commit()
	return _chunks[key]


static func sparks(parent: Node, pos: Vector3, col := Color("ffd27a"), count := 5) -> void:
	_once(parent, streaks(count, 0.32, 9.0, col), pos, 0.5)


## Mündungsfeuer mit Stichflamme und Stern; große Rohre bekommen Rauchring und Pulverdampf.
static func muzzle(parent: Node, pos: Vector3, dir: Vector3, size := 0.7) -> void:
	var n := Node3D.new()
	var b := book("blitz", 1, 0.05 + size * 0.012, Vector2(size * 1.15, size * 1.9), [], 0.02)
	b.local_coords = true
	n.add_child(_burst(b))
	var st := book("stern", 1, 0.05, Vector2.ONE * size * 1.05)
	st.angle_max = 360.0
	n.add_child(_burst(st))
	if size >= 1.4:
		var s := _burst(puffs(int(4 + size), 0.8, size * 0.7, [Color(0.55, 0.47, 0.4, 0.5), Color(0.5, 0.44, 0.38, 0.3), Color(0.5, 0.45, 0.4, 0)]))
		s.direction = Vector3.UP
		s.spread = 24
		s.initial_velocity_min = size * 0.8
		s.initial_velocity_max = size * 4.0
		s.damping_min = size * 2.5
		s.damping_max = size * 4.0
		n.add_child(s)
		var l := OmniLight3D.new()
		l.light_color = Color("ffb060")
		l.omni_range = size * 4.0
		l.light_energy = 4.0
		n.add_child(l)
		l.ready.connect(func() -> void: l.create_tween().tween_property(l, "light_energy", 0.0, 0.1))
		wave(parent, pos + dir * size * 0.4, size * 0.9, Color(0.9, 0.72, 0.5, 0.5), 0.28, dir, dir * size * 1.6)
	n.basis = Basis(Quaternion(Vector3.UP, dir)) if dir.y > -0.999 else Basis(Vector3.RIGHT, PI)
	_once(parent, n, pos, 1.0 if size >= 1.4 else 0.15)


static func brass() -> CylinderMesh:
	if _brass == null:
		_brass = CylinderMesh.new()
		_brass.top_radius = 0.022
		_brass.bottom_radius = 0.026
		_brass.height = 0.15
		_brass.radial_segments = 6
		_brass.rings = 0
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("d9a441")
		m.metallic = 0.9
		m.roughness = 0.3
		_brass.material = m
	return _brass


## Ausgeworfene Patronenhülse.
static func casing(parent: Node, pos: Vector3, right: Vector3, vel: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.mesh = brass()
	p.amount = 1
	p.lifetime = 0.7
	var v := vel + right * randf_range(2.5, 4.5) + Vector3.UP * randf_range(2.0, 3.5)
	p.direction = v.normalized()
	p.spread = 4
	p.initial_velocity_min = v.length()
	p.initial_velocity_max = v.length()
	p.gravity = Vector3(0, -16, 0)
	p.angle_max = 360.0
	p.angular_velocity_min = 500.0
	p.angular_velocity_max = 1100.0
	p.particle_flag_rotate_y = true
	_once(parent, _burst(p), pos, 0.75)


## Lacksplitter und Glas, die ein Treffer vom Auto reißt.
static func chips(parent: Node, pos: Vector3, vel: Vector3, col: Color, count: int, glass := false) -> void:
	var p := CPUParticles3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.09, 0.012, 0.11) if glass else Vector3(0.17, 0.02, 0.24)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.7, 0.8, 0.82) if glass else col
	m.metallic = 0.2 if glass else 0.6
	m.roughness = 0.08 if glass else 0.45
	b.material = m
	p.mesh = b
	p.amount = maxi(1, count)
	p.lifetime = 1.1
	p.direction = (vel * 0.5 + Vector3.UP * 4.0).normalized()
	p.spread = 55
	p.initial_velocity_min = vel.length() * 0.4 + 2.0
	p.initial_velocity_max = vel.length() * 0.6 + 6.5
	p.gravity = Vector3(0, -17, 0)
	p.angle_max = 360
	p.angular_velocity_min = -900
	p.angular_velocity_max = 900
	p.particle_flag_rotate_y = true
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.5
	_once(parent, _burst(p), pos, 1.2)


## Rauch- und Feuerschweif für weggeschleuderte Teile.
static func burning_tail(size: float) -> Node3D:
	var n := Node3D.new()
	var f := book("glut", 16, 0.4, Vector2.ONE * size, [Color(1, 1, 1, 0.9), Color(1, 0.7, 0.5, 0.75), Color(0.6, 0.2, 0.1, 0)])
	f.angle_max = 360.0
	f.gravity = Vector3(0, 3, 0)
	n.add_child(f)
	var s := puffs(26, 1.5, size * 1.5, [Color(0.06, 0.05, 0.045, 0.0), Color(0.06, 0.055, 0.05, 0.7), Color(0.12, 0.11, 0.1, 0.4), Color(0.2, 0.19, 0.18, 0)])
	s.gravity = Vector3(0.5, 1.2, 0)
	s.initial_velocity_max = 0.6
	n.add_child(s)
	return n


static func line(parent: Node, a: Vector3, b: Vector3, col: Color, width: float, life: float) -> void:
	var d := a.distance_to(b)
	if d < 0.2:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, width, d)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	bm.material = m
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_once(parent, mi, (a + b) * 0.5, life)
	var dir := (b - a).normalized()
	mi.global_basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
	if life > 0.15:
		mi.create_tween().tween_property(m, "albedo_color:a", 0.0, life)


## Zuckender Blitz zwischen zwei Punkten, mit weichem Schein, hellem Kern und Ästen.
static func bolt(parent: Node, a: Vector3, b: Vector3, col: Color, width := 0.09, life := 0.16) -> void:
	var n := clampi(int(a.distance_to(b) / 1.6), 3, 16)
	var step := a.distance_to(b) / n
	for strand in 2:
		var last := a
		for i in range(1, n + 1):
			var p := a.lerp(b, float(i) / n)
			if i < n:
				p += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * step * 0.34
			if strand == 0:
				line(parent, last, p, Color(col.r, col.g, col.b, col.a * 0.22), width * 4.5, life)
				line(parent, last, p, Color(0.9, 0.95, 1.0, 0.95), width * 0.55, life)
				if i < n and randf() < 0.45:
					var tip := p + (b - a).normalized() * step * 0.8 + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * step * 0.8
					line(parent, p, tip, col, width * 0.4, life * 0.8)
			else:
				line(parent, last, p, col, width * 0.6, life * 0.8)
			last = p


static func ring(parent: Node, pos: Vector3, radius: float, col: Color, life := 0.6) -> void:
	wave(parent, pos, radius, col, life)


## Einschlagwarnung: fester Außenring, der innere zieht sich bis zum Einschlag zusammen.
static func marker(parent: Node, pos: Vector3, radius: float, life: float, col: Color) -> void:
	for inner in 2:
		var mi := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.93
		t.outer_radius = 1.0
		t.rings = 40
		t.ring_segments = 4
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.no_depth_test = true
		m.albedo_color = col
		t.material = m
		mi.mesh = t
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_once(parent, mi, pos + Vector3.UP * 0.25, life)
		mi.scale = Vector3(radius, 0.4, radius) * (1.0 if inner == 0 else 1.6)
		if inner == 1:
			mi.create_tween().tween_property(mi, "scale", Vector3(0.2, 0.4, 0.2), life)


static var _beacon: Texture2D
static var _beacons := {}


## Schwache Lichtsäule über Fundstücken, damit man sie von Weitem sieht.
static func beacon(col: Color) -> MeshInstance3D:
	if _beacon == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.5)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill_from = Vector2(0, 0)
		t.fill_to = Vector2(0, 1)
		t.width = 4
		t.height = 64
		_beacon = t
	var key := col.to_html()
	if not _beacons.has(key):
		var q := QuadMesh.new()
		q.size = Vector2(0.5, 9.0)
		q.center_offset = Vector3(0, 3.6, 0)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_texture = _beacon
		m.albedo_color = Color(col, 0.42)
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = 3.0
		m.distance_fade_max_distance = 14.0
		q.material = m
		_beacons[key] = q
	var mi := MeshInstance3D.new()
	mi.mesh = _beacons[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 110.0
	return mi
