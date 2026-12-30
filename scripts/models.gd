class_name Models
## Lädt die Blender-Modelle. Alle Werkstoffe teilen sich ein Material, so bleibt es bei einem Draw Call je Teil.

# Reihenfolge wie IDS in tools/blender/models.py: Farbe, Metall, Rauheit, Abrieb, Rost, Staub, Relief, Maßstab, Leuchten
const LOOK := {
	"lack": ["7a8488", 0.0, 0.36, 0.8, 0.5, 0.3, 0.022, 0.55, 0.0],
	"lack2": ["8a3a28", 0.0, 0.38, 0.8, 0.5, 0.3, 0.022, 0.55, 0.0],
	"weiss": ["b9b3a4", 0.0, 0.55, 0.9, 0.3, 0.3, 0.025, 0.55, 0.0],
	"stahl": ["5a5e60", 0.8, 0.4, 0.0, 0.35, 0.3, 0.028, 0.8, 0.0],
	"dunkel": ["1d2022", 0.5, 0.45, 0.0, 0.2, 0.3, 0.04, 0.9, 0.0],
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
	"rueck": ["e01206", 0.0, 0.3, 0.0, 0.0, 0.1, 0.0, 0.5, 0.75],
	"gras": ["a88a52", 0.0, 0.95, 0.0, 0.0, 0.0, 0.0, 0.5, 0.0],
	"warn": ["c78a1e", 0.0, 0.5, 0.9, 0.6, 0.3, 0.07, 0.55, 0.0],
	"putz": ["b7a27f", 0.0, 0.94, 0.45, 0.0, 0.3, 0.12, 0.22, 0.0],
	"ziegel": ["7d5241", 0.0, 0.92, 0.0, 0.0, 0.25, 0.1, 0.3, 0.0],
}
## Fotografierter Werkstoff dazu: Lage im Stapel (tools/fotos.py), Meter je Kachel, Kraft der Farbe, Kraft des Reliefs
const PHOTO := {
	"lack": [0, 1.6, 0.55, 0.25], "lack2": [0, 1.6, 0.55, 0.25], "weiss": [0, 1.6, 0.6, 0.3], "stahl": [2, 1.2, 0.8, 0.5],
	"dunkel": [2, 1.0, 0.8, 0.5], "messing": [2, 0.9, 0.5, 0.3], "felge": [2, 0.8, 0.8, 0.4], "holz": [6, 1.6, 1.0, 1.0],
	"rost": [1, 1.6, 1.0, 0.8], "stein": [8, 2.6, 1.0, 1.0], "beton": [3, 2.8, 0.5, 1.0], "asphalt": [3, 2.4, 0.8, 0.8],
	"warn": [0, 1.4, 0.7, 0.3], "putz": [4, 3.0, 1.0, 1.0], "ziegel": [5, 2.0, 1.0, 1.0],
}
## Fotografierte Modelle bringen eigene Bilder mit (assets/fotos)
const OWN := {
	"fels0": "stein0", "fels1": "stein1", "fels2": "stein2", "brocken0": "stein0", "brocken1": "stein1", "brocken2": "stein2",
	"reifenstapel": "reifen", "faesser": "fass", "faesser2": "fass2", "betonwand": "beton", "planenwagen": "plane", "kanister": "kanister",
	"stromerzeuger": "strom", "munitionskiste": "munition", "holzkiste": "kiste", "stamm": "stamm",
}
const PAINT := [
	{"lack": "c9952a", "lack2": "23262a"},
	{"lack": "6b6a4a", "lack2": "8c3b22"},
	{"lack": "7e2a1c", "lack2": "3a3d3e"},
	{"lack": "4a5654", "lack2": "a5661f"},
	{"lack": "33383f", "lack2": "a3301c"},
	{"lack": "b5532a", "lack2": "b7ab8e"},
	{"lack": "9a3d1b", "lack2": "232326"},
	{"lack": "4f5b4a", "lack2": "8c3a22"},
	{"lack": "c4521a", "lack2": "1f2226"},
	{"lack": "2f5f66", "lack2": "b8872e"},
	{"lack": "3b3440", "lack2": "b3201c"},
	{"lack": "b98a1c", "lack2": "2b2d2f"},
	{"lack": "5b978a", "lack2": "7a2f1e"},
	{"lack": "5d6440", "lack2": "a34e1f"},
]

static var _parts := {}
static var _meshes := {}
static var _engine: Mesh
static var _mats := {}
static var _still: Shader
static var _surface: Shader
static var _grain: Texture2D


## Rot: grobe Wolken, Grün: feines Korn, Blau: Abstand zum Zellrand (Risse und Löcher).
static var _earth := Color("ada083")
static var _fill := 1.0
static var _sky := {}  # Himmel der Arena für die Spiegelungen auf den Wagen


static func grain() -> Texture2D:
	if _grain == null:
		_grain = load("res://assets/koernung.png")
	return _grain


const TRIM := {"rahmen": "e4dcc8", "gesims": "e4dcc8", "leiste": "b9ac94", "laden": "d8d8d4", "werk": "ffffff"}
## Anstriche der Häuser: Putz, Sockel (accent), Markise und Farbtupfer (lack2), dazu die Holzteile
const HOUSES := [
	{"putz": "4f9a94", "accent": "2c5c60", "lack2": "b03a24", "rahmen": "efe6d0", "gesims": "efe6d0", "leiste": "e2d6bc", "laden": "f0b45a"},
	{"putz": "d9a441", "accent": "8c3b22", "lack2": "2f6f8f", "rahmen": "2f5d57", "gesims": "f0e4c6", "leiste": "f0e4c6", "laden": "9fc4c0"},
	{"putz": "c96f56", "accent": "6d2f2a", "lack2": "3f7a58", "rahmen": "f2ead8", "gesims": "f2ead8", "leiste": "e6d3b4", "laden": "e8e4da"},
	{"putz": "8fae8b", "accent": "4a6350", "lack2": "c4622a", "rahmen": "f0ead6", "gesims": "7c3a26", "leiste": "e4dcc4", "laden": "d86a4a"},
	{"putz": "e0d4b8", "accent": "3f6d86", "lack2": "a8321f", "rahmen": "3f6d86", "gesims": "3f6d86", "leiste": "cabb9a", "laden": "7fb0c4"},
	{"putz": "d68f8a", "accent": "7a4a52", "lack2": "d0a028", "rahmen": "f4ecdc", "gesims": "f4ecdc", "leiste": "ecd9c2", "laden": "b8d0a8"},
]


## Anstrich eines Hauses Nr. i. band: Höhe des farbigen Sockels
static func house(i: int, band := 0.0) -> Dictionary:
	var out: Dictionary = HOUSES[posmod(i, HOUSES.size())].duplicate()
	out["band"] = band
	return out


## Schrottwagen: Lack in den Farben alter Alltagswagen, mal mit fremder Haube (lack2)
const JUNK := [
	{"lack": "2f6f8f", "lack2": "b9b3a4"}, {"lack": "a8321f", "lack2": "a8321f"}, {"lack": "d0a028", "lack2": "3b4043"},
	{"lack": "3f7a58", "lack2": "3f7a58"}, {"lack": "d8d2c2", "lack2": "9c3322"}, {"lack": "c4622a", "lack2": "c4622a"},
	{"lack": "27406e", "lack2": "7f8a90"}, {"lack": "7fa9a6", "lack2": "7fa9a6"}, {"lack": "6b2233", "lack2": "c9b98c"},
]


## Material eines Schrottwagens Nr. i. burnt: ausgebrannt, der Lack ist ab
static func junk(i: int, burnt := false) -> Dictionary:
	var out: Dictionary = JUNK[posmod(i, JUNK.size())].duplicate()
	out["schrott"] = 0.9 if burnt else 0.03 + 0.06 * (i % 4)
	return out


## keep: aufheben und teilen; im Lack-Editor entsteht bei jedem Schieben ein neues.
static func material(paint := {}, half := Vector3.ZERO, keep := true) -> ShaderMaterial:
	var key := str(paint) + str(half)
	if keep and _mats.has(key):
		return _mats[key]
	if _surface == null:
		_surface = load("res://shaders/surface.gdshader")
		# Mobilgeräte haben nur Platz für 256 Objekte mit eigenen Werten: Landschaft und Gebäude kommen ohne aus
		_still = Shader.new()
		_still.code = _surface.code.replace("instance uniform", "uniform")
	var base := PackedColorArray()
	var a: Array[Vector4] = []
	var b: Array[Vector4] = []
	var c: Array[Vector4] = []
	for id in LOOK:
		var l: Array = LOOK[id]
		base.append(Color(paint.get(id, l[0])))
		a.append(Vector4(l[1], l[2], l[3], l[4]))
		b.append(Vector4(l[5], l[6], l[7], l[8]))
		var f: Array = PHOTO.get(id, [-1, 1.0, 0.0, 0.0])
		c.append(Vector4(f[0], f[1], f[2], f[3]))
	if paint.has("finish"):
		var f: Array = Livery.FINISH[paint.finish]
		var w: Array = Livery.WEAR[paint.wear]
		for i in 2:
			a[i] = Vector4(f[2], f[1], w[1], w[2])
			b[i].x = w[3]
	var old: float = paint.get("schrott", 0.0)
	if old > 0.0:
		# Autolack mit Spiegelung wie bei den Wagen, aber ausgeblichen, verbeult und ohne Licht
		if not paint.has("fern"):
			half = Vector3(0.9, 0.72, 2.25)
		for i in 3:
			a[i] = Vector4(0.0, 0.36, 0.7, 0.42)
			b[i].x = 0.12
		b[16].w = 0.0
		b[17].w = 0.0
	elif paint.has("band"):
		# Häuser: Schilder, Markisen und Brüstungen sollen Farbe zeigen, nicht nur Staub
		for i in 3:
			a[i] = Vector4(0.0, 0.7, 0.45, 0.15)
			b[i].x = 0.10
	var m := ShaderMaterial.new()
	m.shader = _surface if half != Vector3.ZERO and old == 0.0 else _still
	m.set_shader_parameter("grain", grain())
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("look_a", a)
	m.set_shader_parameter("look_b", b)
	m.set_shader_parameter("look_c", c)
	m.set_shader_parameter("stoff_f", load("res://assets/flaechen/stoff_f.webp"))
	m.set_shader_parameter("stoff_n", load("res://assets/flaechen/stoff_n.png"))
	if paint.has("bild"):
		m.set_shader_parameter("eigen_f", load("res://assets/fotos/wagen_%s_f.webp" % paint.bild))
		m.set_shader_parameter("eigen_n", load("res://assets/fotos/wagen_%s_n.png" % paint.bild))
	m.set_shader_parameter("half_size", half)
	m.set_shader_parameter("accent", Color(paint.get("accent", "1a1a1a")))
	m.set_shader_parameter("pattern", paint.get("pattern", 0))
	m.set_shader_parameter("band", paint.get("band", 0.0))
	m.set_shader_parameter("raw", paint.get("raw", old))
	if old > 0.0:
		m.set_shader_parameter("low", paint.get("low", 0.72))
		m.set_shader_parameter("zones", Vector4(0.15, 0.13, 0.11, 0.14))
	m.set_shader_parameter("earth", _earth)
	m.set_shader_parameter("fill", _fill)
	if half != Vector3.ZERO:
		for k in _sky:
			m.set_shader_parameter(k, _sky[k])
	if keep:
		_mats[key] = m
	return m


## Fenster, Türen, Gesimse, Rollläden und Feuertreppen (tools/blender/fassaden.py).
## Anstrich: rahmen (Fenster und Türen), gesims (Dachgesims), leiste (Sockel und Bänder), laden (Rollläden), eisen
static func trims(paint := {}) -> ShaderMaterial:
	var cols := {}
	for k in TRIM:
		cols[k] = paint.get(k, TRIM[k])
	var key := "zier" + str(cols)
	if not _mats.has(key):
		var tone: Array[Vector4] = []
		# Lage im Stapel: Anstrich, ob das Bild auf Grau gebracht ist, Abblättern
		for l in [["rahmen", true, 0.6], ["gesims", true, 0.5], ["leiste", true, 0.5], ["werk", false, 0.0], ["", false, 0.0], ["laden", false, 0.0], ["laden", false, 0.0], ["laden", false, 0.0], ["leiste", true, 0.3]]:
			var c := Color(cols[l[0]] if l[0] else "ffffff").srgb_to_linear()
			var g: float = 1.0 / 0.42 if l[1] else 1.0
			tone.append(Vector4(c.r * g, c.g * g, c.b * g, l[2]))
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/fassade.gdshader")
		m.set_shader_parameter("grain", grain())
		m.set_shader_parameter("bild_f", load("res://assets/flaechen/fassade_f.webp"))
		m.set_shader_parameter("bild_n", load("res://assets/flaechen/fassade_n.png"))
		m.set_shader_parameter("tone", tone)
		m.set_shader_parameter("earth", _earth)
		_mats[key] = m
	return _mats[key]


## Staubfarbe und Aufhellung der aktuellen Arena für alles Gebaute und alle Wagen.
static func tint(earth: Color, fill := 1.0) -> void:
	_earth = earth
	_fill = fill
	for m: ShaderMaterial in _mats.values():
		m.set_shader_parameter("earth", earth)
		m.set_shader_parameter("fill", fill)


static func mirror(look: Dictionary) -> void:
	_sky = {"sky": load("res://assets/himmel/%s.webp" % look.photo), "sky_tone": look.tone, "sky_low": look.low, "sky_gain": look.gain * (1.0 - 0.3 * look.night)}
	for m: ShaderMaterial in _mats.values():
		if m.get_shader_parameter("half_size") is Vector3 and m.get_shader_parameter("half_size") != Vector3.ZERO:
			for k in _sky:
				m.set_shader_parameter(k, _sky[k])


static func photo(pic: String, paint := {}) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/fotos/%s_f.jpg" % pic)
	if pic.begins_with("stein"):
		# Die Fotos sind auf mittleres Grau gebracht, den Farbton gibt die Arena vor
		var c := Color(paint.get("stein", "857061")).srgb_to_linear()
		m.albedo_color = Color(minf(c.r / 0.42, 1.0), minf(c.g / 0.42, 1.0), minf(c.b / 0.42, 1.0)).linear_to_srgb()
	m.normal_enabled = true
	m.normal_texture = load("res://assets/fotos/%s_n.jpg" % pic)
	var orm: Texture2D = load("res://assets/fotos/%s_r.jpg" % pic)
	m.ao_enabled = true
	m.ao_texture = orm
	m.ao_light_affect = 0.3
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic = 1.0
	m.metallic_texture = orm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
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
		if name.begins_with("wrack") or name.begins_with("schrottstapel") or name == "wuerfel":
			paint = junk(0).merged(paint, true)
			if name.begins_with("schrottstapel"):
				paint = paint.merged({"low": -2.0})
			if name == "wrack4":
				paint = paint.merged({"bild": "glutofen"})
		var m: Mesh = parts(name)[0][1].duplicate()
		m.surface_set_material(0, photo(OWN[name], paint) if OWN.has(name) else material(paint))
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
	for p in parts(name):
		if p[0] == "zier":
			var trim := MeshInstance3D.new()
			trim.mesh = p[1]
			trim.material_override = trims(paint)
			mi.add_child(trim)
	return mi
