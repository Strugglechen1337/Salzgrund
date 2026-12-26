class_name Fx
## Kurzlebige Effekte. Alles aus Code, keine Bilddateien.

static var _puff: Texture2D
static var _smoke: Texture2D
static var _shield: ShaderMaterial
static var _grow: Curve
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


static func parts(amount: int, life: float, size: float, ramp: Array, add: bool) -> CPUParticles3D:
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
	m.albedo_texture = puff() if add else cloud()
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	else:
		p.angle_max = 360.0
		if RenderingServer.get_current_rendering_method() == "forward_plus":
			m.proximity_fade_enabled = true
			m.proximity_fade_distance = 0.8
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	var p := parts(34, 1.5, 2.4, [Color(0.72, 0.5, 0.31, 0.0), Color(0.72, 0.5, 0.31, 0.5), Color(0.68, 0.48, 0.31, 0.22), Color(0.64, 0.46, 0.31, 0.0)], false)
	p.direction = Vector3(0, 1, 0.6)
	p.spread = 40
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0, 0.6, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	p.scale_amount_curve = grow()
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.9, 0.1, 0.2)
	p.emitting = false
	return p


## Stehende Flamme, z. B. Fackel oder Feuertonne.
static func flame(size: float, amount: int) -> CPUParticles3D:
	var f := parts(amount, 0.75, size, [Color(1, 0.75, 0.3, 0.0), Color(1, 0.7, 0.25, 0.85), Color(1, 0.3, 0.06, 0.6), Color(0.35, 0.05, 0, 0)], true)
	f.direction = Vector3.UP
	f.spread = 14
	f.initial_velocity_min = size * 1.6
	f.initial_velocity_max = size * 3.2
	f.gravity = Vector3(size * 0.5, size * 1.5, 0)
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = size * 0.22
	f.preprocess = 1.0
	return f


## Strahl des Flammenwerfers, zeigt nach vorn (-Z).
static func jet_flame() -> CPUParticles3D:
	var p := parts(56, 0.55, 1.5, [Color(1, 0.95, 0.75, 0.9), Color(1, 0.62, 0.16, 0.85), Color(0.95, 0.25, 0.04, 0.6), Color(0.2, 0.04, 0.01, 0)], true)
	p.direction = Vector3(0, 0.05, -1)
	p.spread = 9
	p.gravity = Vector3(0, 3.0, 0)
	p.initial_velocity_min = 19.0
	p.initial_velocity_max = 27.0
	p.scale_amount_curve = grow()
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	p.emitting = false
	return p


static func fire() -> Node3D:
	var n := Node3D.new()
	var f := flame(1.25, 20)
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	f.emission_box_extents = Vector3(0.6, 0.1, 0.8)
	n.add_child(f)
	var s := parts(20, 2.0, 2.6, [Color(0.05, 0.045, 0.04, 0.0), Color(0.06, 0.055, 0.05, 0.72), Color(0.14, 0.13, 0.12, 0.4), Color(0.2, 0.19, 0.18, 0)], false)
	s.direction = Vector3.UP
	s.spread = 12
	s.initial_velocity_min = 3.0
	s.initial_velocity_max = 5.0
	s.gravity = Vector3(0.6, 1.5, 0)
	s.scale_amount_curve = grow()
	s.position.y = 0.8
	n.add_child(s)
	return n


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
	ALPHA = clamp(rim * 0.75 + hex * 0.35 * (0.3 + rim), 0.0, 1.0);
}"""
		_shield = ShaderMaterial.new()
		_shield.shader = sh
		_shield.set_shader_parameter("grain", Models.grain())
	return _shield


static func _once(parent: Node, n: Node3D, pos: Vector3, life: float) -> void:
	parent.add_child(n)
	n.global_position = pos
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


static func boom(parent: Node, pos: Vector3, size: float) -> void:
	var n := Node3D.new()
	var flash := _burst(parts(1, 0.12, size * 2.6, [Color(1, 0.96, 0.85, 1), Color(1, 0.7, 0.3, 0)], true))
	n.add_child(flash)
	var f := _burst(parts(int(12 + size * 3), 0.6, size * 0.62, [Color(1, 0.95, 0.7, 1), Color(1, 0.52, 0.12, 0.95), Color(0.75, 0.16, 0.03, 0.6), Color(0.15, 0.03, 0.01, 0)], true))
	f.spread = 180
	f.initial_velocity_min = size * 0.6
	f.initial_velocity_max = size * 2.3
	f.damping_min = size * 2.0
	f.damping_max = size * 3.0
	f.gravity = Vector3(0, 4, 0)
	f.scale_amount_curve = grow()
	n.add_child(f)
	var s := _burst(parts(int(9 + size * 2.4), 2.1, size * 0.85, [Color(0.16, 0.09, 0.05, 0.0), Color(0.07, 0.06, 0.055, 0.85), Color(0.16, 0.14, 0.13, 0.5), Color(0.3, 0.27, 0.25, 0)], false), 0.92)
	s.spread = 180
	s.initial_velocity_min = size * 0.2
	s.initial_velocity_max = size * 1.1
	s.damping_min = size * 0.5
	s.damping_max = size
	s.gravity = Vector3(0, 3.2, 0)
	s.scale_amount_curve = grow()
	n.add_child(s)
	# Staubring am Boden
	var d := _burst(parts(int(10 + size * 1.6), 1.1, size * 0.55, [Color(0.7, 0.5, 0.32, 0.55), Color(0.66, 0.48, 0.32, 0.25), Color(0.6, 0.45, 0.32, 0)], false))
	d.direction = Vector3(1, 0.05, 0)
	d.spread = 180
	d.flatness = 0.94
	d.initial_velocity_min = size * 1.4
	d.initial_velocity_max = size * 2.4
	d.damping_min = size * 1.6
	d.damping_max = size * 2.2
	d.gravity = Vector3.ZERO
	d.scale_amount_curve = grow()
	n.add_child(d)
	n.add_child(streaks(int(6 + size * 2.5), 0.8, size * 3.6, Color(1, 0.6, 0.2, 0.9)))
	var l := OmniLight3D.new()
	l.light_color = Color("ff9a48")
	l.omni_range = size * 4.5
	l.light_energy = 7.0
	n.add_child(l)
	_once(parent, n, pos, 2.6)
	l.create_tween().tween_property(l, "light_energy", 0.0, 0.4)
	debris(parent, pos, int(clampf(size * 1.5, 4, 16)), Color("3a3029"), size * 2.2)
	if size >= 3.0:
		_scorch(parent, pos, size)


## Brandfleck am Boden, höchstens 14 gleichzeitig.
static func _scorch(parent: Node, pos: Vector3, size: float) -> void:
	scorch = scorch.filter(func(x: Variant) -> bool: return is_instance_valid(x))
	if scorch.size() >= 14:
		scorch.pop_front().queue_free()
	var d := Decal.new()
	d.texture_albedo = cloud()
	d.modulate = Color(0.03, 0.025, 0.02, 1.0)
	d.size = Vector3(size * 1.5, 3.5, size * 1.5)
	d.rotation.y = randf() * TAU
	d.cull_mask = 1
	parent.add_child(d)
	d.global_position = pos
	scorch.append(d)


static func debris(parent: Node, pos: Vector3, count: int, col: Color, speed: float) -> void:
	var p := CPUParticles3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.3, 0.06, 0.42)
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.4
	m.roughness = 0.6
	b.material = m
	p.mesh = b
	p.amount = maxi(1, count)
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
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.6
	_once(parent, _burst(p), pos, 1.6)


static func sparks(parent: Node, pos: Vector3, col := Color("ffd27a"), count := 5) -> void:
	_once(parent, streaks(count, 0.32, 9.0, col), pos, 0.5)


static func muzzle(parent: Node, pos: Vector3, dir: Vector3, size := 0.7) -> void:
	var p := _burst(parts(3, 0.06, size * 0.62, [Color(1, 0.72, 0.32, 0.9), Color(1, 0.42, 0.1, 0)], true))
	p.direction = dir
	p.spread = 6
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 12.0
	p.gravity = Vector3.ZERO
	_once(parent, p, pos, 0.15)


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


## Zuckender Blitz zwischen zwei Punkten.
static func bolt(parent: Node, a: Vector3, b: Vector3, col: Color, width := 0.09, life := 0.16) -> void:
	var n := clampi(int(a.distance_to(b) / 1.6), 3, 16)
	for strand in 2:
		var last := a
		for i in range(1, n + 1):
			var p := a.lerp(b, float(i) / n)
			if i < n:
				p += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.55
			line(parent, last, p, col if strand == 0 else Color(1, 1, 1, 0.8), width * (1.0 if strand == 0 else 0.4), life)
			last = p


static func ring(parent: Node, pos: Vector3, radius: float, col: Color, life := 0.6) -> void:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.9
	t.outer_radius = 1.0
	t.rings = 40
	t.ring_segments = 6
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	t.material = m
	mi.mesh = t
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_once(parent, mi, pos, life + 0.05)
	mi.scale = Vector3.ONE * 0.5
	var tw := mi.create_tween().set_parallel()
	tw.tween_property(mi, "scale", Vector3(radius, radius * 0.5, radius), life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, life)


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
