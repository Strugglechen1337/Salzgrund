class_name Ui
## Aussehen der Oberfläche: Stahlplatten mit Nieten, Bernstein und Rost. Alles aus Code gerechnet.

const AMBER := Color("ffb13d")
const RUST := Color("e2582a")
const SAND := Color("efe4cf")
const MUTED := Color("a89c88")
const GREEN := Color("9bd35a")
const DARK := Color("14110f")

static var _theme: Theme
static var _font: FontVariation
static var _worn: ShaderMaterial


## Schmal und fett gestellte Grundschrift.
static func font() -> Font:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = ThemeDB.fallback_font
		_font.variation_embolden = 0.55
		_font.variation_transform = Transform2D(Vector2(0.86, 0), Vector2(0, 1), Vector2.ZERO)
	return _font


## Blechplatte als Neun-Felder-Textur: gebürstet, zerkratzt, Kanten gebrochen, wahlweise mit Nieten.
static func plate(col: Color, edge: Color, rivets := false, pad := 14, glow := 0.0) -> StyleBoxTexture:
	var n := 96
	var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.05
	var cut := 9.0
	for y in n:
		for x in n:
			var ex := minf(x, n - 1 - x)
			var ey := minf(y, n - 1 - y)
			var d := minf(minf(ex, ey), (ex + ey - cut) * 0.7071)
			var c := col
			var brushed := noise.get_noise_2d(x * 0.6, y * 9.0) * 0.5 + noise.get_noise_2d(x * 3.0 + 50.0, y * 3.0) * 0.5
			c = c.lightened(clampf(brushed * 0.09 + 0.05 * (1.0 - float(y) / n), 0.0, 1.0)) if brushed > 0.0 else c.darkened(-brushed * 0.22)
			if noise.get_noise_2d(x * 1.4 - 90.0, y * 1.4) > 0.34:
				c = c.lerp(Color("5a3420"), 0.35)
			if d < 1.5:
				c = Color(edge, maxf(col.a, 0.95))
			elif d < 3.5:
				c = c.lightened(0.16) if y < n / 2 else c.darkened(0.35)
			elif glow > 0.0 and d < 16.0:
				c = c.lerp(edge, glow * (1.0 - d / 16.0))
			if rivets:
				var r := Vector2(ex - 13.0, ey - 13.0)
				if r.length() < 3.6:
					c = Color("8d867a").lightened(clampf(-(x - (13.0 if x < n / 2 else n - 14.0) + y - (13.0 if y < n / 2 else n - 14.0)) * 0.07, 0.0, 0.5)).darkened(0.15)
				elif r.length() < 4.8:
					c = c.darkened(0.6)
			c.a = col.a if d >= 1.5 else c.a
			c.a *= clampf(d + 1.0, 0.0, 1.0)
			im.set_pixel(x, y, c)
	var s := StyleBoxTexture.new()
	s.texture = ImageTexture.create_from_image(im)
	s.set_texture_margin_all(22)
	s.set_content_margin_all(pad)
	return s


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 20
	var steel := Color("2c2a27")
	for c in ["Button", "OptionButton"]:
		t.set_stylebox("normal", c, plate(steel, Color("6a5f50"), false, 12))
		t.set_stylebox("hover", c, plate(Color("3b342b"), AMBER, false, 12, 0.18))
		t.set_stylebox("focus", c, plate(Color(0.62, 0.36, 0.06, 0.42), Color("ffd27a"), false, 12, 0.6))
		t.set_stylebox("pressed", c, plate(Color("5c3413"), AMBER, false, 12, 0.3))
		t.set_stylebox("disabled", c, plate(Color(0.13, 0.12, 0.11, 0.8), Color("3c3730"), false, 12))
		t.set_color("font_color", c, SAND)
		for s in ["hover", "focus", "pressed", "hover_pressed"]:
			t.set_color("font_%s_color" % s, c, Color("fff3da"))
		t.set_color("font_disabled_color", c, Color("6e6557"))
		t.set_font_size("font_size", c, 21)
	t.set_stylebox("normal", "LineEdit", plate(Color("100e0ce6"), Color("5a5145"), false, 12))
	t.set_stylebox("focus", "LineEdit", plate(Color("1a140ce6"), AMBER, false, 12))
	t.set_color("font_color", "LineEdit", SAND)
	t.set_color("font_placeholder_color", "LineEdit", Color("7d7465"))
	t.set_color("caret_color", "LineEdit", AMBER)
	t.set_stylebox("panel", "PanelContainer", plate(Color(0.11, 0.1, 0.09, 0.93), Color("7a6c58"), true, 24))
	t.set_stylebox("panel", "PopupMenu", plate(Color("1d1a17"), Color("7a6c58"), false, 10))
	t.set_stylebox("hover", "PopupMenu", plate(Color("5c3413"), AMBER, false, 6))
	t.set_color("font_color", "PopupMenu", SAND)
	t.set_constant("v_separation", "PopupMenu", 14)
	var bar := StyleBoxFlat.new()
	bar.bg_color = Color("0c0a09")
	bar.set_border_width_all(2)
	bar.border_color = Color("5a5145")
	var fill := StyleBoxFlat.new()
	fill.bg_color = AMBER
	fill.set_border_width_all(2)
	fill.border_color = Color("0c0a09")
	t.set_stylebox("background", "ProgressBar", bar)
	t.set_stylebox("fill", "ProgressBar", fill)
	t.set_stylebox("slider", "HSlider", bar)
	t.set_stylebox("grabber_area", "HSlider", fill)
	var hot := fill.duplicate()
	hot.bg_color = Color("ffe2a0")
	hot.border_color = AMBER
	t.set_stylebox("grabber_area_highlight", "HSlider", hot)
	t.set_stylebox("focus", "CheckButton", plate(Color(0.62, 0.36, 0.06, 0.3), Color("ffd27a"), false, 6))
	t.set_color("font_color", "Label", SAND)
	t.set_color("default_color", "RichTextLabel", SAND)
	_theme = t
	return t


static func label(text: String, size := 20, col := SAND) -> Label:
	var l := Label.new()
	l.text = Lang.t(text)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


## Überschrift wie aufgesprüht und abgewetzt: Verlauf, Kratzer, ausgefranste Ränder.
static func title(text: String, size := 46) -> Label:
	var l := label(text, size, Color.WHITE)
	if _worn == null:
		var sh := Shader.new()
		sh.code = """shader_type canvas_item;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec2 p;
void vertex(){ p = VERTEX; }
void fragment(){
	float a = texture(TEXTURE, UV).a;
	vec3 g = texture(grain, p * 0.0045).rgb;
	float fine = texture(grain, p * vec2(0.012, 0.035)).g;
	float worn = smoothstep(0.30, 0.42, g.r * 0.55 + fine * 0.5);
	float scratch = smoothstep(0.02, 0.05, texture(grain, vec2(p.x * 0.0016 + p.y * 0.004, p.y * 0.0009)).b);
	vec3 c = mix(vec3(1.0, 0.74, 0.30), vec3(0.88, 0.30, 0.12), clamp(p.y / 74.0, 0.0, 1.0));
	COLOR = vec4(c * (0.72 + 0.5 * fine), a * mix(0.12, 1.0, worn * scratch));
}"""
		_worn = ShaderMaterial.new()
		_worn.shader = sh
		_worn.set_shader_parameter("grain", Models.grain())
	l.material = _worn
	return l


## Schmaler Warnstreifen als Trenner.
static func stripes(width := 0.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(width, 7)
	c.draw.connect(func() -> void: hazard(c, Rect2(Vector2.ZERO, c.size)))
	return c


static func hazard(c: CanvasItem, r: Rect2, col := AMBER) -> void:
	c.draw_rect(r, Color("17130f"))
	var h := r.size.y
	var x := r.position.x
	while x < r.end.x - h * 0.5:
		var a := minf(x + h * 1.6, r.end.x)
		c.draw_colored_polygon(PackedVector2Array([Vector2(minf(x + h, r.end.x), r.position.y), Vector2(minf(a + h, r.end.x), r.position.y), Vector2(a, r.end.y), Vector2(x, r.end.y)]), Color(col, 0.85))
		x += h * 3.2


static func button(text: String, action: Callable, width := 0, icon := "") -> Button:
	var b := Button.new()
	b.text = Lang.t(text)
	b.custom_minimum_size = Vector2(width, 54)
	if icon != "":
		b.icon = Data.icon(icon)
		b.add_theme_constant_override("icon_max_width", 28)
		b.add_theme_constant_override("h_separation", 12)
		b.add_theme_color_override("icon_normal_color", AMBER)
	b.mouse_entered.connect(func() -> void: Sfx.ui("tick", -14.0))
	b.focus_entered.connect(func() -> void: Sfx.ui("tick", -14.0))
	b.pressed.connect(func() -> void:
		Sfx.ui("klick", -5.0)
		action.call())
	return b


static func icon(name: String, size: float, col := SAND) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Data.icon(name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(size, size)
	t.modulate = col
	return t


## Rand für Kameralöcher und runde Ecken, umgerechnet in Bildpunkte der Oberfläche: x links, y rechts.
static func notch(c: Control) -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	var win := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if win.x <= 0 or safe.size.x <= 0:
		return Vector2.ZERO
	var k := c.get_viewport_rect().size.x / win.x
	return Vector2(maxf(0.0, safe.position.x), maxf(0.0, win.x - safe.end.x)) * k
