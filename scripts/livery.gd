class_name Livery
## Eigener Lack: Farben, Muster, Oberfläche und ein selbst gemaltes Bild je Wagen. Das Bild liegt von oben, von beiden
## Seiten und von vorn und hinten auf dem Wagen (siehe spots und shaders/surface.gdshader) und reist als kleine WebP-Datei
## zu den Mitspielern.

const W := 768
const H := 480
const TOP := 156
const SIDE := 108
const MAX_BYTES := 60000
const FINISH := [["Glanz", 0.2, 0.0], ["Seidenmatt", 0.5, 0.0], ["Matt", 0.86, 0.0], ["Metallic", 0.3, 0.6], ["Chrom", 0.12, 1.0]]
const WEAR := [["Neu", 0.05, 0.03, 0.1], ["Gebraucht", 0.8, 0.5, 0.3], ["Schrottreif", 1.25, 1.0, 0.4]]
const PATTERNS := ["Ohne", "Streifen", "Tarnung", "Balken", "Zweifarbig", "Flammen", "Tiger"]
const SWATCHES: Array[String] = ["f2efe6", "9b9a94", "4a4c4e", "151617", "7a1712", "c8281c", "e2561a", "f0a01c", "f4d93a", "9ac43a", "2f6b35", "1d5a5e", "2f9ad0", "1f3f8f", "6b2f8f", "d84a8a"]

const MAX_TEX := 32
const SLOTS := 3

static var skins: Array[Dictionary] = []
static var arts: Array[PackedByteArray] = []
static var active_slot: Array[int] = []  # aktiver Lack-Speicherplatz 0..2 je Wagen
static var slot_skins: Array = []  # [kind][slot] -> Dictionary
static var slot_arts: Array = []   # [kind][slot] -> PackedByteArray
static var _tex := {}
static var _tex_order: Array[int] = []


static func _static_init() -> void:
	for i in Data.VEHICLES.size():
		skins.append(plain(i))
		arts.append(PackedByteArray())
		active_slot.append(0)
		var ss: Array[Dictionary] = []
		var sa: Array[PackedByteArray] = []
		for _s in SLOTS:
			ss.append(plain(i))
			sa.append(PackedByteArray())
		slot_skins.append(ss)
		slot_arts.append(sa)


static func select_slot(kind: int, idx: int) -> void:
	idx = clampi(idx, 0, SLOTS - 1)
	var prev: int = active_slot[kind]
	slot_skins[kind][prev] = skins[kind].duplicate(true)
	slot_arts[kind][prev] = arts[kind]
	active_slot[kind] = idx
	skins[kind] = slot_skins[kind][idx].duplicate(true)
	arts[kind] = slot_arts[kind][idx]


## Ausgangslage: die Werksfarben des Wagens. c: Grundfarbe, Zweitfarbe, Muster, Felgen
static func plain(kind: int) -> Dictionary:
	return {"on": false, "c": [Models.PAINT[kind].lack, Models.PAINT[kind].lack2, "1a1a1a", "6d685c"], "p": 0, "f": 0, "w": 1}


static func tidy(from: Variant, kind: int) -> Dictionary:
	var out := plain(kind)
	if not from is Dictionary:
		return out
	out.on = from.get("on", false) == true
	var c: Variant = from.get("c")
	if c is Array:
		for i in mini(4, c.size()):
			if c[i] is String and c[i].length() == 6 and c[i].is_valid_hex_number():
				out.c[i] = c[i]
	for k in [["p", PATTERNS.size()], ["f", FINISH.size()], ["w", WEAR.size()]]:
		if typeof(from.get(k[0])) in [TYPE_INT, TYPE_FLOAT]:
			out[k[0]] = clampi(int(from[k[0]]), 0, k[1] - 1)
	return out


## Farben für Models.material: eigener Lack oder die Vorlage aus der Werkstatt.
static func look(kind: int, paint: int, skin: Dictionary) -> Dictionary:
	if not skin.get("on", false):
		return Garage.look(kind, paint)
	return {"lack": skin.c[0], "lack2": skin.c[1], "accent": skin.c[2], "felge": skin.c[3], "pattern": skin.p, "finish": skin.f, "wear": skin.w}


## Ein Bild von außen erst öffnen, wenn Kopf, Größe und Maße stimmen.
static func decode(data: PackedByteArray) -> Image:
	if data.size() < 30 or data.size() > MAX_BYTES or data.slice(0, 4).get_string_from_ascii() != "RIFF" or data.slice(8, 16).get_string_from_ascii() != "WEBPVP8L" or data[20] != 0x2f:
		return null
	var bits := data.decode_u32(21)
	if (bits & 0x3fff) + 1 != W or (bits >> 14 & 0x3fff) + 1 != H:
		return null
	var im := Image.new()
	if im.load_webp_from_buffer(data) != OK or im.get_size() != Vector2i(W, H):
		return null
	im.convert(Image.FORMAT_RGBA8)
	return im


static func encode(im: Image) -> PackedByteArray:
	return PackedByteArray() if im.is_invisible() else im.save_webp_to_buffer(false)


static func texture(data: PackedByteArray) -> Texture2D:
	if data.is_empty():
		return null
	var key := hash(data)
	if not _tex.has(key):
		var im := decode(data)
		if im:
			im.generate_mipmaps()
		_tex[key] = ImageTexture.create_from_image(im) if im else null
		_tex_order.append(key)
		while _tex_order.size() > MAX_TEX:
			_tex.erase(_tex_order.pop_front())
	return _tex[key]


static func trim_cache() -> void:
	while _tex_order.size() > 8:
		_tex.erase(_tex_order.pop_front())


static func low(kind: int) -> Vector3:
	var s: Vector3 = Data.VEHICLES[kind].size
	return Vector3(-s.x * 0.6, -s.y * 0.5 - 0.4, -s.z * 0.56)


static func high(kind: int) -> Vector3:
	var s: Vector3 = Data.VEHICLES[kind].size
	return Vector3(s.x * 0.6, s.y * 0.5 + 0.6, s.z * 0.56)


## Wohin ein Punkt am Wagen auf dem Bild fällt: [Feld, Bildpunkt, Bildpunkte je Meter, läuft u rückwärts]. An Kanten sind es zwei Felder.
static func spots(kind: int, p: Vector3, n: Vector3) -> Array:
	var lo := low(kind)
	var span := high(kind) - lo
	var q := (p - lo) / span
	var out := []
	if n.y > 0.35:
		out.append([Rect2i(0, 0, W, TOP), Vector2(q.z * W, q.x * TOP), Vector2(W / span.z, TOP / span.x), false])
	if absf(n.x) > 0.35:
		out.append([Rect2i(0, TOP + (SIDE if n.x > 0.0 else 0), W, SIDE), Vector2(q.z * W, TOP + (SIDE if n.x > 0.0 else 0) + (1.0 - q.y) * SIDE), Vector2(W / span.z, SIDE / span.y), n.x > 0.0])
	if absf(n.z) > 0.45:
		var x := W / 2 if n.z > 0.0 else 0
		out.append([Rect2i(x, TOP + SIDE * 2, W / 2, SIDE), Vector2(x + q.x * W / 2, TOP + SIDE * 2 + (1.0 - q.y) * SIDE), Vector2(W / 2 / span.x, SIDE / span.y), n.z < 0.0])
	return out


## Runder Pinsel; Farbe mit Deckkraft 0 radiert.
static func dab(im: Image, kind: int, p: Vector3, n: Vector3, r: float, col: Color) -> void:
	for s in spots(kind, p, n):
		var c: Vector2 = s[1]
		var q: Vector2 = s[2] * r
		for y in range(floori(c.y - q.y), ceili(c.y + q.y) + 1):
			var k := (y + 0.5 - c.y) / maxf(q.y, 0.5)
			if absf(k) <= 1.0:
				var half := q.x * sqrt(1.0 - k * k)
				var bar := Rect2i(roundi(c.x - half), y, maxi(1, roundi(half * 2.0)), 1).intersection(s[0])
				if bar.has_area():
					im.fill_rect(bar, col)


## Aufkleber aus einem Symbol, aufrecht zum Betrachter; turn in Vierteldrehungen.
static func sticker(im: Image, icon: Image, kind: int, p: Vector3, n: Vector3, r: float, col: Color, turn: int) -> void:
	var list := spots(kind, p, n)
	if list.is_empty():
		return
	# Nur auf das Feld, das am besten passt
	var best: Array = list[0]
	if list.size() > 1 and absf(n.y) < 0.6:
		best = list[1]
	var c: Vector2 = best[1]
	var q: Vector2 = best[2] * r
	var is_top: bool = best[0].position.y == 0
	for y in range(floori(-q.y), ceili(q.y)):
		for x in range(floori(-q.x), ceili(q.x)):
			var at := Vector2i(roundi(c.x + x), roundi(c.y + y))
			if not best[0].has_point(at):
				continue
			var u := Vector2((x + 0.5) / q.x, (y + 0.5) / q.y)
			if is_top:
				# Von oben: lesbar aus der Sicht hinter dem Wagen, so sieht man ihn beim Fahren
				u = Vector2(u.y, u.x)
			elif best[3]:
				u.x = -u.x
			for i in turn:
				u = Vector2(-u.y, u.x)
			var px := Vector2i(((u + Vector2.ONE) * 0.5 * icon.get_width()).floor())
			if px.x >= 0 and px.y >= 0 and px.x < icon.get_width() and px.y < icon.get_height() and icon.get_pixelv(px).a > 0.5:
				im.set_pixelv(at, col)


static func save_all(path: String) -> void:
	var c := ConfigFile.new()
	for i in skins.size():
		var cur: int = active_slot[i]
		slot_skins[i][cur] = skins[i].duplicate(true)
		slot_arts[i][cur] = arts[i]
		var sec: String = Data.VEHICLES[i].name
		c.set_value(sec, "lack", skins[i])
		c.set_value(sec, "bild", arts[i])
		c.set_value(sec, "platz", cur)
		for s in SLOTS:
			c.set_value(sec, "lack_%d" % s, slot_skins[i][s])
			c.set_value(sec, "bild_%d" % s, slot_arts[i][s])
	c.save(path)


static func load_all(path: String) -> void:
	var c := ConfigFile.new()
	if c.load(path) != OK:
		return
	for i in skins.size():
		var sec: String = Data.VEHICLES[i].name
		var cur := clampi(int(c.get_value(sec, "platz", 0)), 0, SLOTS - 1)
		active_slot[i] = cur
		for s in SLOTS:
			var raw_s: Variant = c.get_value(sec, "lack_%d" % s, c.get_value(sec, "lack", {}) if s == 0 else {})
			slot_skins[i][s] = tidy(raw_s, i)
			var raw_b: Variant = c.get_value(sec, "bild_%d" % s, c.get_value(sec, "bild", PackedByteArray()) if s == 0 else PackedByteArray())
			slot_arts[i][s] = raw_b if raw_b is PackedByteArray and decode(raw_b) else PackedByteArray()
		skins[i] = slot_skins[i][cur].duplicate(true)
		arts[i] = slot_arts[i][cur]
