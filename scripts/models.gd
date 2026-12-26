class_name Models
## Lädt die Blender-Modelle. Alle Werkstoffe teilen sich ein Material, so bleibt es bei einem Draw Call je Teil.

# Reihenfolge wie IDS in tools/blender/models.py: Farbe, Metall, Rauheit, Abrieb, Rost, Staub, Relief, Maßstab, Leuchten
const LOOK := {
	"lack": ["7a8488", 0.0, 0.36, 0.8, 0.5, 0.3, 0.07, 0.55, 0.0],
	"lack2": ["8a3a28", 0.0, 0.38, 0.8, 0.5, 0.3, 0.07, 0.55, 0.0],
	"weiss": ["b9b3a4", 0.0, 0.55, 0.9, 0.3, 0.3, 0.07, 0.55, 0.0],
	"stahl": ["5a5e60", 0.8, 0.4, 0.0, 0.35, 0.3, 0.06, 0.8, 0.0],
	"dunkel": ["1d2022", 0.5, 0.45, 0.0, 0.2, 0.3, 0.1, 0.9, 0.0],
	"messing": ["b08a48", 0.95, 0.28, 0.0, 0.05, 0.22, 0.05, 0.7, 0.0],
	"gummi": ["1b1b1c", 0.0, 0.88, 0.0, 0.0, 0.45, 0.14, 0.9, 0.0],
	"felge": ["6d685c", 0.5, 0.45, 0.8, 0.6, 0.3, 0.08, 0.8, 0.0],
	"glas": ["0b1518", 0.35, 0.06, 0.0, 0.0, 0.14, 0.0, 0.4, 0.0],
	"holz": ["6b5138", 0.0, 0.85, 0.0, 0.0, 0.3, 0.22, 0.9, 0.0],
	"seil": ["8d7d60", 0.0, 0.95, 0.0, 0.0, 0.2, 0.8, 2.0, 0.0],
	"rost": ["5a3524", 0.25, 0.85, 0.0, 0.85, 0.3, 0.16, 0.6, 0.0],
	"stein": ["857061", 0.0, 0.95, 0.0, 0.0, 0.25, 1.0, 0.3, 0.0],
	"plane": ["5b5a44", 0.0, 0.92, 0.0, 0.0, 0.35, 0.16, 1.3, 0.0],
	"beton": ["8b8378", 0.0, 0.92, 0.0, 0.12, 0.25, 0.2, 0.3, 0.0],
	"asphalt": ["3b3936", 0.0, 0.9, 0.0, 0.0, 0.3, 0.14, 0.35, 0.0],
	"licht": ["ffd68a", 0.0, 0.3, 0.0, 0.0, 0.0, 0.0, 0.5, 2.6],
	"rueck": ["ff2a14", 0.0, 0.3, 0.0, 0.0, 0.1, 0.0, 0.5, 1.1],
	"gras": ["a88a52", 0.0, 0.95, 0.0, 0.0, 0.0, 0.0, 0.5, 0.0],
	"warn": ["c78a1e", 0.0, 0.5, 0.9, 0.6, 0.3, 0.07, 0.55, 0.0],
	"putz": ["b7a27f", 0.0, 0.94, 0.45, 0.0, 0.3, 0.12, 0.22, 0.0],
	"ziegel": ["7d5241", 0.0, 0.92, 0.0, 0.0, 0.25, 0.1, 0.3, 0.0],
}
const PAINT := [
	{"lack": "c9952a", "lack2": "23262a"},
	{"lack": "6b6a4a", "lack2": "8c3b22"},
	{"lack": "7e2a1c", "lack2": "3a3d3e"},
	{"lack": "4a5654", "lack2": "a5661f"},
	{"lack": "33383f", "lack2": "a3301c"},
	{"lack": "b5532a", "lack2": "b7ab8e"},
]

static var _parts := {}
static var _meshes := {}
static var _engine: Mesh
static var _mats := {}
static var _still: Shader
static var _surface: Shader
static var _grain: Texture2D


## Rot: grobe Wolken, Grün: feines Korn, Blau: Abstand zum Zellrand (Risse und Löcher).
static func grain() -> Texture2D:
	if _grain == null:
		_grain = load("res://assets/koernung.png")
	return _grain


## Rechnet die Struktur aus; tools/vorbereiten.gd legt sie als Bild ab, damit der Start schnell geht.
static func bake_grain() -> Image:
	var n := 256
	var im: Array[Image] = []
	for i in 3:
		var f := FastNoiseLite.new()
		f.seed = 3 + i
		f.frequency = [0.02, 0.07, 0.045][i]
		f.fractal_octaves = [5, 4, 1][i]
		if i == 2:
			f.noise_type = FastNoiseLite.TYPE_CELLULAR
			f.fractal_type = FastNoiseLite.FRACTAL_NONE
			f.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		im.append(f.get_seamless_image(n, n))
	var data := PackedByteArray()
	data.resize(n * n * 3)
	var r := im[0].get_data()
	var g := im[1].get_data()
	var b := im[2].get_data()
	for i in n * n:
		data[i * 3] = r[i]
		data[i * 3 + 1] = g[i]
		data[i * 3 + 2] = b[i]
	var out := Image.create_from_data(n, n, false, Image.FORMAT_RGB8, data)
	return out


static func material(paint := {}, half := Vector3.ZERO) -> ShaderMaterial:
	var key := str(paint) + str(half)
	if _mats.has(key):
		return _mats[key]
	if _surface == null:
		_surface = load("res://shaders/surface.gdshader")
		# Mobilgeräte haben nur Platz für 256 Objekte mit eigenen Werten: Landschaft und Gebäude kommen ohne aus
		_still = Shader.new()
		_still.code = _surface.code.replace("instance uniform", "uniform")
	var base := PackedColorArray()
	var a: Array[Vector4] = []
	var b: Array[Vector4] = []
	for id in LOOK:
		var l: Array = LOOK[id]
		base.append(Color(paint.get(id, l[0])))
		a.append(Vector4(l[1], l[2], l[3], l[4]))
		b.append(Vector4(l[5], l[6], l[7], l[8]))
	var m := ShaderMaterial.new()
	m.shader = _surface if half != Vector3.ZERO else _still
	m.set_shader_parameter("grain", grain())
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("look_a", a)
	m.set_shader_parameter("look_b", b)
	m.set_shader_parameter("half_size", half)
	m.set_shader_parameter("accent", Color(paint.get("accent", "1a1a1a")))
	m.set_shader_parameter("pattern", paint.get("pattern", 0))
	_mats[key] = m
	return m


## Alle Bauteile eines Modells als [Name, Mesh].
static func parts(name: String) -> Array:
	if not _parts.has(name):
		var root: Node = load("res://assets/models/%s.glb" % name).instantiate()
		var out := []
		for n in root.find_children("*", "MeshInstance3D", true, false):
			out.append([str(n.name), n.mesh])
		root.free()
		_parts[name] = out
	return _parts[name]


static func mesh(name: String, paint := {}) -> Mesh:
	var key := name + str(paint)
	if not _meshes.has(key):
		var m: Mesh = parts(name)[0][1].duplicate()
		m.surface_set_material(0, material(paint))
		_meshes[key] = m
	return _meshes[key]


## Motorblock, der beim Totalschaden davonfliegt.
static func engine() -> Mesh:
	if _engine == null:
		var k := MeshKit.new()
		k.box(Vector3(0.42, 0.4, 0.66), Transform3D.IDENTITY, Color("3b3d3e"), Vector2(0.8, 1.0))
		for x in [-1.0, 1.0]:
			k.box(Vector3(0.2, 0.14, 0.6), MeshKit.at(Vector3(x * 0.2, 0.24, 0), Vector3(0, 0, -34.0 * x)), Color("6d3322"))
			for z in 4:
				k.rod(Vector3(x * 0.24, 0.1, -0.24 + z * 0.16), Vector3(x * 0.42, -0.08, -0.2 + z * 0.14), 0.035, Color("5a4334"))
		k.cyl(0.17, 0.17, 0.1, MeshKit.at(Vector3(0, 0.38, 0)), Color("8d8f8f"), 14)
		k.cyl(0.13, 0.13, 0.06, MeshKit.at(Vector3(0, -0.02, -0.37), Vector3(90, 0, 0)), Color("9a9c9c"), 14)
		k.cyl(0.07, 0.07, 0.06, MeshKit.at(Vector3(0.17, 0.12, -0.37), Vector3(90, 0, 0)), Color("9a9c9c"), 10)
		_engine = k.commit()
	return _engine


static func node(name: String, xf := Transform3D.IDENTITY, paint := {}) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(name, paint)
	mi.transform = xf
	return mi
