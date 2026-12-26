class_name MeshKit
## Baut aus einfachen Körpern ein einziges Mesh mit Farben pro Ecke (ein Draw Call).

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()


static func at(p: Vector3, rot_deg := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot_deg * PI / 180.0), p)


## Dreieck, dessen Vorderseite von `center` wegzeigt.
func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, center: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	if n.dot((a + b + c) / 3.0 - center) < 0.0:
		n = -n
		var t := b
		b = c
		c = t
	var h := fposmod(sin(a.x * 12.9 + b.y * 78.2 + c.z * 37.7) * 437.5, 1.0)
	var k := col * (0.92 + 0.14 * h)
	k.a = 1.0
	verts.append_array([a, b, c])
	norms.append_array([n, n, n])
	cols.append_array([k, k, k])


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, center: Vector3) -> void:
	tri(a, b, c, col, center)
	tri(a, c, d, col, center)


## Quader, dessen Oberseite um `taper` schmaler sein kann.
func box(size: Vector3, xf: Transform3D, col: Color, taper := Vector2.ONE) -> void:
	var h := size * 0.5
	var p: Array[Vector3] = []
	for y in [-1.0, 1.0]:
		var tx := taper.x if y > 0.0 else 1.0
		var tz := taper.y if y > 0.0 else 1.0
		p.append(xf * Vector3(-h.x * tx, h.y * y, -h.z * tz))
		p.append(xf * Vector3(h.x * tx, h.y * y, -h.z * tz))
		p.append(xf * Vector3(h.x * tx, h.y * y, h.z * tz))
		p.append(xf * Vector3(-h.x * tx, h.y * y, h.z * tz))
	var c := xf.origin
	quad(p[0], p[1], p[2], p[3], col, c)
	quad(p[4], p[5], p[6], p[7], col, c)
	for i in 4:
		var j := (i + 1) % 4
		quad(p[i], p[j], p[j + 4], p[i + 4], col, c)


## Zylinder oder Kegelstumpf entlang der lokalen Y-Achse.
func cyl(r_bottom: float, r_top: float, h: float, xf: Transform3D, col: Color, seg := 10) -> void:
	var c := xf.origin
	for i in seg:
		var a := TAU * i / seg
		var b := TAU * (i + 1) / seg
		var b0 := xf * Vector3(cos(a) * r_bottom, -h * 0.5, sin(a) * r_bottom)
		var b1 := xf * Vector3(cos(b) * r_bottom, -h * 0.5, sin(b) * r_bottom)
		var t0 := xf * Vector3(cos(a) * r_top, h * 0.5, sin(a) * r_top)
		var t1 := xf * Vector3(cos(b) * r_top, h * 0.5, sin(b) * r_top)
		quad(b0, b1, t1, t0, col, c)
		tri(xf * Vector3(0, -h * 0.5, 0), b0, b1, col, c)
		tri(xf * Vector3(0, h * 0.5, 0), t0, t1, col, c)


func rod(a: Vector3, b: Vector3, r: float, col: Color, seg := 6) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.FORWARD).normalized()
	cyl(r, r, a.distance_to(b), Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5), col, seg)


func ball(radii: Vector3, xf: Transform3D, col: Color, rings := 6, seg := 10) -> void:
	for r in rings:
		var v0 := PI * r / rings - PI * 0.5
		var v1 := PI * (r + 1) / rings - PI * 0.5
		for s in seg:
			var u0 := TAU * s / seg
			var u1 := TAU * (s + 1) / seg
			quad(xf * (_sph(u0, v0) * radii), xf * (_sph(u1, v0) * radii), xf * (_sph(u1, v1) * radii), xf * (_sph(u0, v1) * radii), col, xf.origin)


func _sph(u: float, v: float) -> Vector3:
	return Vector3(cos(u) * cos(v), sin(v), sin(u) * cos(v))


## Offener Schiffsrumpf, Bug bei -Z, Boden bei y = 0. Beide Seiten sichtbar.
func hull(length: float, width: float, height: float, xf: Transform3D, low: Color, high: Color, pointed := true, sections := 10) -> void:
	var prev: Array[Vector3] = []
	for i in sections + 1:
		var t := float(i) / sections
		var w := width * 0.5
		var lift := 0.0
		if pointed:
			w *= clampf(sqrt(minf(t * 2.2, 1.0)), 0.04, 1.0)
			lift = height * 0.35 * pow(maxf(0.0, 1.0 - t * 2.5), 2.0)
		var z := -length * 0.5 + length * t
		var ring: Array[Vector3] = [
			Vector3(-w, height + lift, z), Vector3(-w * 0.94, height * 0.45, z), Vector3(-w * 0.68, 0, z),
			Vector3(w * 0.68, 0, z), Vector3(w * 0.94, height * 0.45, z), Vector3(w, height + lift, z)]
		for k in ring.size():
			ring[k] = xf * ring[k]
		if i > 0:
			for k in 5:
				var col := high if (k == 0 or k == 4) else low
				both(prev[k], prev[k + 1], ring[k + 1], ring[k], col)
		prev = ring


func both(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	var m := (a + b + c + d) * 0.25
	quad(a, b, c, d, col, m - n)
	quad(a, b, c, d, col.darkened(0.25), m + n)


func commit(emission := false) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, glow_mat() if emission else paint_mat())
	return mesh


static var _paint: StandardMaterial3D
static var _glow: StandardMaterial3D


static func paint_mat() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 0.72
		_paint.metallic = 0.15
	return _paint


static func glow_mat() -> StandardMaterial3D:
	if _glow == null:
		_glow = StandardMaterial3D.new()
		_glow.vertex_color_use_as_albedo = true
		_glow.vertex_color_is_srgb = true
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _glow
