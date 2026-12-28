class_name Workshop
extends Control
## Werkstatt: Wagen ausbauen, lackieren, selbst bemalen, Anbauteile wählen. Geht allein, aus der Lobby und zwischen zwei Runden.

const STICKERS: Array[String] = ["schaedel", "stern", "flamme", "blitz", "krone", "herz", "explosion", "ramme", "z0", "z1", "z2", "z3", "z4", "z5", "z6", "z7", "z8", "z9"]

var main: Node
var box: VBoxContainer
var body: VBoxContainer
var stats: Control
var who: Label
var rank: Label
var panel: Control  # Name und Werte rechts, beim Malen weg
var money: Label
var tab := 0
var part := -1  # Ausbau, dessen Wirkung gerade in den Balken steht
var focus_row := 0
# Lack-Editor
var painting := false
var tool := 0  # 0 Pinsel, 1 Radierer, 2 Aufkleber
var brush := 0.09
var ink := Color("151617")
var aim := 0  # welche der vier Farben die Regler ändern; beim Malen die Pinselfarbe
var mirror := true
var stick := 0
var stick_turn := 0
var im: Image
var tex: ImageTexture
var undo: Array[Image] = []
var shape: StaticBody3D
var stroke := false
var last_at := Vector2.INF
var last_hit := Vector3.INF
var cursor := Vector2.INF
var rest := 0.0  # so lange bleibt der Wagen nach dem Drehen stehen
var zoom := 1.0
var pitch := 0.12
var sliders: Array[HSlider] = []
var tint: Control


## Halle hinter der Werkstattseite.
static func furnish(stage: Node3D) -> void:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("0b0d10")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("8fa3bd")
	e.ambient_light_energy = 0.32
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.08
	e.tonemap_white = 6.0
	e.glow_enabled = true
	e.glow_intensity = 0.65
	e.glow_bloom = 0.05
	e.fog_enabled = true
	e.fog_light_color = Color("39332c")
	e.fog_density = 0.012
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.06
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		e.ssao_enabled = Arena.quality > 0
		e.ssao_radius = 1.3
		e.ssao_intensity = 2.5
		e.ssil_enabled = Arena.quality > 1
		e.ssil_radius = 3.5
		e.ssil_intensity = 0.85
		e.ssr_enabled = Arena.quality > 1
		e.ssr_max_steps = 32
	# Spiegelung für Lack und Chrom: ein gemalter Hallenhimmel mit hellen Lampenfeldern
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type sky;
void sky(){
	vec3 d = EYEDIR;
	vec3 c = mix(vec3(0.05,0.042,0.036), vec3(0.16,0.13,0.11), smoothstep(-0.2,0.5,d.y));
	vec2 q = d.xz / max(d.y, 0.05);
	float bar = smoothstep(0.32,0.22,abs(abs(q.x)-1.1)) * smoothstep(2.6,2.2,abs(q.y)) * step(0.1,d.y);
	c += vec3(1.0,0.86,0.66) * bar * 2.4;
	c += vec3(0.55,0.68,0.85) * smoothstep(0.24,0.18,abs(d.y-0.28)) * step(0.5,d.z) * smoothstep(0.5,0.4,abs(d.x+0.3)) * 0.9;
	COLOR = c;
}"""
	sm.shader = sh
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256 if RenderingServer.get_current_rendering_method() == "forward_plus" else Sky.RADIANCE_SIZE_128
	e.sky = sky
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = e
	stage.add_child(we)
	stage.add_child(Models.node("werkstatt", Transform3D(Basis.IDENTITY, Vector3(0, -1.3, 0)), {"lack": "6d3a24", "lack2": "8c2418", "ziegel": "6b4335"}))
	# Abendlicht hinter den Fenstern
	for x in [-5.4, -2.7]:
		var pane := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2.0, 1.8)
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.albedo_color = Color(0.42, 0.52, 0.68)
		q.material = pm
		pane.mesh = q
		pane.position = Vector3(x, 2.1, 7.29)
		pane.rotation.y = PI
		stage.add_child(pane)
	Fx.set_dim(0.7)
	for l in [[Vector3(-2.6, 2.3, -1.8), 4.2, true], [Vector3(2.6, 2.3, -1.8), 4.2, true], [Vector3(0, 2.3, 2.6), 3.0, false], [Vector3(-5.0, 2.2, 5.0), 3.4, false], [Vector3(4.6, 2.2, 4.9), 2.6, false]]:
		var o := SpotLight3D.new()
		o.position = l[0]
		o.rotation_degrees.x = -90
		o.spot_angle = 68
		o.spot_range = 9.5
		o.spot_attenuation = 0.8
		o.light_energy = l[1]
		o.light_color = Color("ffd9a6")
		o.shadow_enabled = l[2]
		o.shadow_blur = 1.6
		stage.add_child(o)
	# Kühles Licht aus Kamerarichtung, damit die Farben des Lacks stimmen
	var key := SpotLight3D.new()
	key.position = Vector3(-3.6, 2.6, -8.6)
	key.look_at_from_position(key.position, Vector3(0, -0.6, 0))
	key.spot_angle = 34
	key.spot_range = 18.0
	key.spot_attenuation = 0.6
	key.light_energy = 3.4
	key.light_color = Color("e8eefc")
	key.shadow_enabled = true
	stage.add_child(key)
	# Hinten wird geschweißt
	var weld := OmniLight3D.new()
	weld.position = Vector3(1.9, -0.4, 5.6)
	weld.light_color = Color("a9d2ff")
	weld.omni_range = 7.0
	stage.add_child(weld)
	var spray := Fx.streaks(26, 0.55, 3.4, Color("ffc46a"))
	spray.position = weld.position
	spray.one_shot = false
	spray.explosiveness = 0.0
	spray.emitting = true
	stage.add_child(spray)
	var tick := Timer.new()
	tick.wait_time = 0.045
	tick.autostart = true
	tick.timeout.connect(func() -> void:
		var on := fmod(Time.get_ticks_msec() * 0.001, 6.5) < 2.6
		weld.light_energy = randf_range(1.5, 7.0) if on else 0.0
		spray.emitting = on)
	stage.add_child(tick)


func open(left: VBoxContainer) -> void:
	box = left
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	get_parent().move_child(self, 0)
	Net.me.shop = true
	Net.changed_me()
	_right_side()
	_fill()
	new_model()


func _exit_tree() -> void:
	if Net.me.get("shop", false):
		Net.me.shop = false
		Net.changed_me()


func holding() -> bool:
	return painting or rest > 0.0


## Kamera: Der Wagen steht rechts neben der Tafel, beim Malen näher und von oben oder unten zu betrachten.
func frame(cam: Camera3D, dt: float) -> void:
	rest = maxf(0.0, rest - dt)
	var far: float = (7.9 + 0.35 * (Data.VEHICLES[Net.me.kind].size.z - 4.0)) * zoom
	var mid := Vector3(0, -0.55 if painting else -0.95, 0)
	var to: Vector3 = mid + Vector3(0, sin(pitch), -cos(pitch)) * far
	to.y = clampf(to.y, -1.05, 3.0)
	cam.fov = lerpf(cam.fov, 44.0, 1.0 - exp(-6.0 * dt))
	cam.h_offset = lerpf(cam.h_offset, -0.172 * far, 1.0 - exp(-8.0 * dt))
	cam.look_at_from_position(cam.position.lerp(to, 1.0 - exp(-10.0 * dt)) if cam.position.length() > 1.0 else to, mid)


# --- Tafel links -------------------------------------------------------------

func _fill() -> void:
	for c in box.get_children():
		c.queue_free()
	sliders.clear()
	box.add_theme_constant_override("separation", 7)
	var top := HBoxContainer.new()
	var t := Ui.title("SELBST MALEN" if painting else "WERKSTATT", 38)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	top.add_child(Ui.icon("schrott", 26, Ui.AMBER))
	money = Ui.label("", 25, Ui.AMBER)
	top.add_child(money)
	box.add_child(top)
	box.add_child(Ui.stripes())
	if not painting:
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 6)
		var names := ["Ausbau", "Lack", "Anbauteile"]
		for i in 3:
			var b := Ui.button(names[i], func() -> void:
				tab = i
				part = -1
				_fill(), 0, ["reparatur", "pinsel", "krone"][i])
			b.custom_minimum_size.y = 46
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 17)
			if i == tab:
				b.add_theme_stylebox_override("normal", Ui.plate(Color("5c3413"), Ui.AMBER, false, 10, 0.3))
			tabs.add_child(b)
		box.add_child(tabs)
	var roll := ScrollContainer.new()
	roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.follow_focus = true
	box.add_child(roll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	roll.add_child(body)
	if painting:
		_brushes()
	else:
		[_upgrades, _paint, _extras][tab].call()
	var low := HBoxContainer.new()
	low.add_theme_constant_override("separation", 8)
	box.add_child(low)
	if painting:
		low.add_child(_wide(Ui.button("Fertig", _done, 0, "ok")))
	else:
		low.add_child(_wide(Ui.button("Zur Lobby" if Net.online else "Zurück", back)))
		if not Net.online:
			var pb := Ui.button("Probefahrt", func() -> void:
				_store()
				Net.start_probe(), 0, "motor")
			pb.add_theme_font_size_override("font_size", 18)
			low.add_child(_wide(pb))
		if Net.is_host():
			low.add_child(_wide(Ui.button("Nächste Runde" if Garage.rounds > 0 else "Losfahren", Net.start_match, 0, "flamme")))
		else:
			main.ready_button = Ui.button("Bereit", func() -> void:
				Net.me.ready = not Net.me.ready
				Net.changed_me(), 0, "ok")
			low.add_child(_wide(main.ready_button))
		for i in low.get_child_count() - 1:
			MenuPad.pair(low.get_child(i), low.get_child(i + 1))
	refresh()


func _wide(b: Control) -> Control:
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func refresh() -> void:
	panel.visible = not painting
	var k: int = Net.me.kind
	money.text = " %d" % Garage.money()
	who.text = Data.VEHICLES[k].name.to_upper()
	rank.text = "%s · %s %d / %d" % [Lang.t(Garage.rank(Garage.ups[k])), Lang.t("Ausbau"), Garage.total(Garage.ups[k]), Garage.UPGRADES.size() * Garage.COST.size()]
	stats.queue_redraw()


## Sieben Zeilen: Symbol, Wirkung, fünf Stufen, Preis.
func _upgrades() -> void:
	body.add_theme_constant_override("separation", 4)
	var k: int = Net.me.kind
	for i in Garage.UPGRADES.size():
		var u := Garage.UPGRADES[i]
		var b := Ui.button("", func() -> void: _buy(i))
		b.custom_minimum_size = Vector2(0, 56)
		b.draw.connect(func() -> void:
			var level: int = Garage.ups[k][i]
			var cost := Garage.price(k, i)
			var can := cost >= 0 and cost <= Garage.money()
			var f := Ui.font()
			b.draw_texture_rect(Data.icon(u.icon), Rect2(12, 11, 34, 34), false, Ui.AMBER if level > 0 or can else Ui.MUTED)
			b.draw_string(f, Vector2(58, 25), Lang.t(u.name), HORIZONTAL_ALIGNMENT_LEFT, 200, 20, Ui.SAND)
			b.draw_string(f, Vector2(58, 44), Lang.t(u.gain), HORIZONTAL_ALIGNMENT_LEFT, 370, 13, Ui.MUTED)
			for q in Garage.COST.size():
				var r := Rect2(b.size.x - 204 + q * 20, 13, 16, 11)
				b.draw_rect(r, Ui.AMBER if q < level else Color(0, 0, 0, 0.55))
				b.draw_rect(r, Ui.AMBER.darkened(0.2) if q < level else (Ui.GREEN if q == level and can else Color("5a5145")), false, 1.5)
			if cost < 0:
				b.draw_string(f, Vector2(b.size.x - 96, 27), Lang.t("VOLL"), HORIZONTAL_ALIGNMENT_RIGHT, 82, 18, Ui.GREEN)
			else:
				b.draw_texture_rect(Data.icon("schrott"), Rect2(b.size.x - 78, 11, 20, 20), false, Ui.GREEN if can else Color("7d6a5a"))
				b.draw_string(f, Vector2(b.size.x - 60, 28), str(cost), HORIZONTAL_ALIGNMENT_RIGHT, 46, 19, Ui.GREEN if can else Color("8a7868")))
		var show_gain := func() -> void:
			part = i
			focus_row = i
			stats.queue_redraw()
		b.mouse_entered.connect(show_gain)
		b.focus_entered.connect(show_gain)
		body.add_child(b)
		if i == focus_row:
			main._focus(b)
	var l := Ui.label("Schrott gibt es für jede Runde, für Schaden, Abschüsse und Siege. Jede Verbesserung sieht man dem Wagen an.", 14, Ui.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(l)
	# Abstimmung (Build-Entscheidung mit echtem Gegengewicht)
	var tune_opt: OptionButton = main._option(body, "Abstimmung", Data.TUNES.map(func(t: Dictionary) -> String: return t.name), Garage.tunes[k], func(idx: int) -> void:
		Garage.tunes[k] = idx
		_store()
		_fill())
	tune_opt.custom_minimum_size.y = 40
	var tnote := Ui.label(Data.TUNES[Garage.tunes[k]].text, 13, Ui.AMBER)
	tnote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(tnote)
	if Garage.total(Garage.ups[k]) > 0:
		var rb := Ui.button("Ausbau zurücksetzen (Schrott zurück)", func() -> void:
			var got := Garage.refund(k)
			if got > 0:
				Sfx.ui("blech", -5.0)
				main._show_model()
				_store()
				_fill())
		rb.custom_minimum_size.y = 40
		rb.add_theme_font_size_override("font_size", 15)
		body.add_child(rb)


func _buy(i: int) -> void:
	if not Garage.buy(Net.me.kind, i):
		Sfx.ui("aus", -14.0)
		return
	Sfx.ui("blech", -6.0)
	Sfx.ui("fund", -4.0)
	main._show_model()
	# Funken dort, wo geschraubt wurde
	var spots: Array = VehicleBuilder.FITTINGS[Net.me.kind]
	var at: Vector3 = {Garage.MOTOR: spots[0], Garage.DACH: spots[1], Garage.ROHRE: spots[2], Garage.RAMME: spots[3], Garage.TURBO: spots[4]}.get(i, Vector3(-1, 0, 0))
	for q in 3:
		Fx.sparks(main.stage, main.model.to_global(at + Vector3(randf_range(-0.5, 0.5), 0.1, 0)), Color("ffd27a"), 12)
	_store()
	for b in body.get_children():
		b.queue_redraw()
	refresh()


func _store() -> void:
	main._save()
	Livery.save_all("user://lack.cfg")
	Net.changed_me()


func _extras() -> void:
	var goal := Garage.goal()
	if not goal.is_empty():
		var g_fmt := "Collect %d more scrap to unlock %s" if Lang.code == "en" else "Noch %d Schrott sammeln bis %s"
		body.add_child(Ui.label(g_fmt % [goal.need - Garage.scrap, Lang.t(goal.name)], 15, Ui.MUTED))
	for i in Garage.EXTRAS.size():
		var e := Garage.EXTRAS[i]
		var free := Garage.open(Garage.EXTRAS, i)
		var b := Ui.button(Lang.t(e.name) + ("" if free else (("   at %d" if Lang.code == "en" else "   ab %d") % e.need)), func() -> void:
			if not free:
				Sfx.ui("aus", -14.0)
				return
			Net.me.extra = i
			main._show_model()
			_store()
			for c in body.get_children():
				c.queue_redraw())
		b.custom_minimum_size.y = 50
		if not free:
			b.add_theme_color_override("font_color", Color("6e6557"))
		b.draw.connect(func() -> void:
			if Net.me.extra == i:
				b.draw_rect(Rect2(Vector2.ZERO, b.size).grow(-3), Ui.AMBER, false, 3.0))
		body.add_child(b)
		if i == Net.me.extra:
			main._focus(b)
	var sum := ("%d matches, %d wins, %d kills" if Lang.code == "en" else "%d Runden, %d Siege, %d Abschüsse") % [Garage.rounds, Garage.wins, Garage.kills]
	body.add_child(Ui.label(sum + ((", best wave %d" if Lang.code == "en" else ", beste Welle %d") % Garage.best_wave if Garage.best_wave > 0 else ""), 15, Ui.MUTED))


# --- Lack --------------------------------------------------------------------

func _skin() -> Dictionary:
	return Livery.skins[Net.me.kind]


## Beim ersten Griff zum Farbtopf übernimmt der eigene Lack, was gerade drauf ist.
func _own() -> Dictionary:
	var s := _skin()
	if not s.on:
		var l := Garage.look(Net.me.kind, Net.me.paint)
		s.on = true
		s.c = [l.lack, l.lack2, l.get("accent", "1a1a1a"), s.c[3]]
		s.p = l.get("pattern", 0) if l.get("pattern", 0) < Livery.PATTERNS.size() else 0
		s.f = 4 if l.get("pattern", 0) == 7 else s.f
	return s


func _paint() -> void:
	var k: int = Net.me.kind
	body.add_child(Ui.label("Speicherplätze", 16, Ui.AMBER))
	var slots_row := _grid(Livery.SLOTS)
	for si in Livery.SLOTS:
		var sb := Ui.button("%s %d" % [Lang.t("Platz"), si + 1], func() -> void:
			Livery.select_slot(k, si)
			main._show_model()
			_store()
			_fill())
		sb.custom_minimum_size.y = 38
		sb.add_theme_font_size_override("font_size", 15)
		if Livery.active_slot[k] == si:
			sb.add_theme_stylebox_override("normal", Ui.plate(Color("5c3413"), Ui.AMBER, false, 8, 0.3))
		slots_row.add_child(_wide(sb))
	body.add_child(Ui.label("Vorlagen", 16, Ui.AMBER))
	var grid := _grid(5)
	for i in Garage.PAINTS.size():
		var free := Garage.open(Garage.PAINTS, i)
		var b := Ui.button("", func() -> void:
			if not free:
				Sfx.ui("aus", -14.0)
				return
			Net.me.paint = i
			_skin().on = false
			_changed())
		b.tooltip_text = Lang.t(Garage.PAINTS[i].name) + ("" if free else (", from %d scrap" if Lang.code == "en" else ", ab %d Schrott") % Garage.PAINTS[i].need)
		b.custom_minimum_size.y = 40
		b.draw.connect(func() -> void:
			var r := Rect2(Vector2.ZERO, b.size).grow(-8)
			var c := Garage.swatch(k, i)
			var dim := 1.0 if free else 0.3
			b.draw_rect(r, Color(c[0] * dim, 1.0))
			b.draw_colored_polygon(PackedVector2Array([Vector2(r.end.x - r.size.y, r.position.y), Vector2(r.end.x, r.position.y), r.end, Vector2(r.end.x - r.size.y * 1.7, r.end.y)]), Color(c[1] * dim, 1.0))
			if not free:
				var m := b.size * 0.5
				b.draw_arc(m - Vector2(0, 3), 5.0, PI, TAU, 10, Ui.SAND, 2.2, true)
				b.draw_rect(Rect2(m + Vector2(-7, -3), Vector2(14, 11)), Ui.SAND)
			if Net.me.paint == i and not _skin().on:
				b.draw_rect(Rect2(Vector2.ZERO, b.size).grow(-2), Ui.AMBER, false, 3.0))
		grid.add_child(_wide(b))
	body.add_child(Ui.button("Selbst bemalen", _start_painting, 0, "pinsel"))
	body.add_child(Ui.label("Farben", 16, Ui.AMBER))
	var row := _grid(4)
	for i in 4:
		var b := Ui.button(["Grund", "Zweite", "Muster", "Felgen"][i], func() -> void:
			aim = i
			_sync_sliders()
			for c in row.get_children():
				c.queue_redraw())
		b.custom_minimum_size.y = 44
		b.add_theme_font_size_override("font_size", 15)
		b.draw.connect(func() -> void:
			b.draw_rect(Rect2(10, b.size.y - 11, b.size.x - 20, 5), Color(_color(i)))
			if aim == i:
				b.draw_rect(Rect2(Vector2.ZERO, b.size).grow(-2), Ui.AMBER, false, 3.0))
		row.add_child(_wide(b))
	_colors(func(c: Color) -> void:
		_own().c[aim] = c.to_html(false)
		_changed())
	for q in [["Muster", "p", Livery.PATTERNS], ["Lack", "f", Livery.FINISH.map(func(x: Array) -> String: return x[0])], ["Zustand", "w", Livery.WEAR.map(func(x: Array) -> String: return x[0])]]:
		var o: OptionButton = main._option(body, q[0], q[2], _skin()[q[1]], func(i: int) -> void:
			_own()[q[1]] = i
			_changed())
		o.custom_minimum_size.y = 42
	main._focus(grid.get_child(Net.me.paint))


func _grid(n: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = n
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 5)
	body.add_child(g)
	return g


func _color(i: int) -> String:
	if _skin().on:
		return _skin().c[i]
	var l := Garage.look(Net.me.kind, Net.me.paint)
	return [l.lack, l.lack2, l.get("accent", "1a1a1a"), "6d685c"][i]


## Farbfelder und drei Regler: Farbton, Sättigung, Helligkeit.
func _colors(pick: Callable) -> void:
	var g := _grid(8)
	for h in Livery.SWATCHES:
		var b := Ui.button("", func() -> void:
			pick.call(Color(h))
			_sync_sliders())
		b.custom_minimum_size.y = 32
		b.draw.connect(func() -> void: b.draw_rect(Rect2(Vector2.ZERO, b.size).grow(-5), Color(h)))
		g.add_child(_wide(b))
	sliders.clear()
	for i in 3:
		var row := HBoxContainer.new()
		var l := Ui.label(["Farbton", "Kraft", "Helligkeit"][i], 15, Ui.MUTED)
		l.custom_minimum_size.x = 84
		row.add_child(l)
		var s := HSlider.new()
		s.max_value = 1.0
		s.step = 0.01
		s.custom_minimum_size.y = 26
		s.value_changed.connect(func(_v: float) -> void:
			pick.call(Color.from_hsv(sliders[0].value, sliders[1].value, sliders[2].value))
			for c in body.get_children():
				if c is GridContainer:
					for d in c.get_children():
						d.queue_redraw())
		row.add_child(_wide(s))
		body.add_child(row)
		sliders.append(s)
	_sync_sliders()


func _sync_sliders() -> void:
	if sliders.size() < 3:
		return
	var c := ink if painting else Color(_color(aim))
	for i in 3:
		sliders[i].set_value_no_signal([c.h, c.s, c.v][i])


var _late := false


## Beim Schieben höchstens einmal je Bild neu lackieren, gesichert wird kurz danach.
func _changed() -> void:
	if _late:
		return
	_late = true
	await get_tree().process_frame
	_late = false
	main._show_model()
	for c in body.get_children():
		if c is GridContainer:
			for d in c.get_children():
				d.queue_redraw()
	var stamp := Time.get_ticks_msec()
	set_meta("stamp", stamp)
	await get_tree().create_timer(0.4).timeout
	if get_meta("stamp") == stamp:
		_store()


# --- Selbst malen ------------------------------------------------------------

func _start_painting() -> void:
	_own()
	painting = true
	rest = 0.0
	zoom = 0.85
	undo.clear()
	var data := Livery.arts[Net.me.kind]
	im = Livery.decode(data)
	if im == null:
		im = Image.create_empty(Livery.W, Livery.H, false, Image.FORMAT_RGBA8)
	tex = ImageTexture.create_from_image(im)
	main._show_model()
	_fill()


func _done() -> void:
	_keep_art()
	painting = false
	zoom = 1.0
	pitch = 0.12
	cursor = Vector2.INF
	queue_redraw()
	main._show_model()
	_store()
	_fill()


func _keep_art() -> void:
	var data := Livery.encode(im)
	if data.size() <= Livery.MAX_BYTES:
		Livery.arts[Net.me.kind] = data


func _brushes() -> void:
	var row := _grid(3)
	for i in 3:
		var b := Ui.button(["Pinsel", "Radierer", "Aufkleber"][i], func() -> void:
			tool = i
			_fill(), 0, ["pinsel", "", "stern"][i])
		b.custom_minimum_size.y = 46
		b.add_theme_font_size_override("font_size", 16)
		if i == tool:
			b.add_theme_stylebox_override("normal", Ui.plate(Color("5c3413"), Ui.AMBER, false, 10, 0.3))
			main._focus(b)
		row.add_child(_wide(b))
	var size_row := HBoxContainer.new()
	var l := Ui.label("Größe", 15, Ui.MUTED)
	l.custom_minimum_size.x = 84
	size_row.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.02
	s.max_value = 0.6 if tool == 2 else 0.35
	s.step = 0.01
	s.value = brush
	s.custom_minimum_size.y = 28
	s.value_changed.connect(func(v: float) -> void: brush = v)
	size_row.add_child(_wide(s))
	body.add_child(size_row)
	if tool == 2:
		var all_sticks := _all_stickers()
		stick = clampi(stick, 0, all_sticks.size() - 1)
		var g := _grid(9)
		for i in all_sticks.size():
			var b := Ui.button("", func() -> void:
				stick = i
				for c in g.get_children():
					c.queue_redraw())
			b.custom_minimum_size.y = 44
			b.draw.connect(func() -> void:
				var q := minf(b.size.x, b.size.y) - 16
				b.draw_texture_rect(Data.icon(all_sticks[i]), Rect2((b.size - Vector2(q, q)) * 0.5, Vector2(q, q)), false, ink.lightened(0.25) if ink.v < 0.3 else ink)
				if stick == i:
					b.draw_rect(Rect2(Vector2.ZERO, b.size).grow(-2), Ui.AMBER, false, 3.0))
			g.add_child(_wide(b))
		var t := Ui.button("Vierteldrehung", func() -> void: stick_turn = (stick_turn + 1) % 4)
		t.custom_minimum_size.y = 40
		body.add_child(t)
	if tool != 1:
		_colors(func(c: Color) -> void:
			ink = c
			tint.queue_redraw())
	tint = Control.new()
	tint.custom_minimum_size.y = 14 if tool != 1 else 0
	tint.draw.connect(func() -> void: tint.draw_rect(Rect2(Vector2.ZERO, tint.size), ink))
	body.add_child(tint)
	var both := CheckButton.new()
	both.text = Lang.t("Beide Seiten zugleich")
	both.button_pressed = mirror
	both.add_theme_font_size_override("font_size", 17)
	both.toggled.connect(func(on: bool) -> void: mirror = on)
	body.add_child(both)
	var r2 := _grid(2)
	r2.add_child(_wide(Ui.button("Rückgängig", _undo)))
	r2.add_child(_wide(Ui.button("Alles weg", func() -> void:
		_remember()
		im.fill(Color(0, 0, 0, 0))
		tex.update(im))))
	var h := Ui.label({"touch": "Auf den Wagen tippen und ziehen malt. Daneben ziehen dreht ihn, zwei Finger zoomen.",
		"pad": "Rechter Stick bewegt den Pinsel, RT malt. LB und RB drehen den Wagen, linker Stick wählt links aus."}.get(main.controls.device, "Linke Maustaste malt. Daneben oder mit rechts ziehen dreht den Wagen, das Mausrad zoomt."), 14, Ui.MUTED)
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(h)


func _remember() -> void:
	undo.append(im.duplicate())
	if undo.size() > 15:
		undo.pop_front()


func _undo() -> void:
	if not undo.is_empty():
		im = undo.pop_back()
		tex.update(im)


## Jeder neu aufgebaute Wagen bekommt beim Malen das lebende Bild und eine Form zum Treffen.
func new_model() -> void:
	if not painting:
		return
	var mat: ShaderMaterial = main.built.mat
	mat.set_shader_parameter("has_art", true)
	mat.set_shader_parameter("art", tex)
	mat.set_shader_parameter("art_low", Livery.low(Net.me.kind))
	mat.set_shader_parameter("art_high", Livery.high(Net.me.kind))
	shape = StaticBody3D.new()
	shape.collision_layer = 1 << 9
	shape.collision_mask = 0
	main.model.add_child(shape)
	for mi: MeshInstance3D in [main.built.body] + main.built.parts.map(func(p: Dictionary) -> MeshInstance3D: return p.node):
		var cs := CollisionShape3D.new()
		var tri: ConcavePolygonShape3D = mi.mesh.create_trimesh_shape()
		tri.backface_collision = false
		cs.shape = tri
		cs.transform = mi.transform
		shape.add_child(cs)


func _hit(at: Vector2) -> Dictionary:
	var cam: Camera3D = main.stage_cam
	var from := cam.project_ray_origin(at)
	var q := PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(at) * 30.0, 1 << 9)
	return cam.get_world_3d().direct_space_state.intersect_ray(q)


func _all_stickers() -> Array[String]:
	var out: Array[String] = STICKERS.duplicate()
	for s in Garage.milestone_stickers():
		if not s in out:
			out.append(s)
	return out


## Einen Punkt bemalen. Liefert false, wenn dort kein Wagen ist.
func _touch(at: Vector2) -> bool:
	var h := _hit(at)
	if h.is_empty():
		return false
	var p: Vector3 = main.model.to_local(h.position)
	var n: Vector3 = main.model.global_basis.inverse() * h.normal
	var k: int = Net.me.kind
	var all_sticks := _all_stickers()
	for side in 2 if mirror else 1:
		if side == 1:
			p.x = -p.x
			n.x = -n.x
		if tool == 2:
			var pic := Data.icon(all_sticks[clampi(stick, 0, all_sticks.size() - 1)]).get_image()
			if pic.is_compressed():
				pic.decompress()
			Livery.sticker(im, pic, k, p, n, brush, ink, stick_turn)
		else:
			Livery.dab(im, k, p, n, brush, Color(0, 0, 0, 0) if tool == 1 else Color(ink, 1.0))
	return true


func _stroke_to(at: Vector2) -> void:
	if tool == 2:
		return
	var steps := clampi(ceili(at.distance_to(last_at) / 5.0), 1, 24)
	for i in range(1, steps + 1):
		_touch(last_at.lerp(at, float(i) / steps))
	last_at = at
	tex.update(im)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom = clampf(zoom * (0.92 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.08), 0.5, 1.25)
		elif e.button_index == MOUSE_BUTTON_LEFT and painting:
			if e.pressed:
				_begin_stroke(e.position)
			else:
				stroke = false
	elif e is InputEventMouseMotion:
		cursor = e.position if painting else Vector2.INF
		queue_redraw()
		if stroke:
			_stroke_to(e.position)
		elif e.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			_spin(e.relative)
	elif e is InputEventScreenDrag and e.index == 1:
		stroke = false
		zoom = clampf(zoom * (1.0 - e.relative.y * 0.003), 0.5, 1.25)
	elif e is InputEventMagnifyGesture:
		zoom = clampf(zoom / e.factor, 0.5, 1.25)


func _begin_stroke(at: Vector2) -> void:
	if _hit(at).is_empty():
		return
	_remember()
	stroke = true
	last_at = at
	_touch(at)
	tex.update(im)


func _spin(by: Vector2) -> void:
	main.turn += by.x * 0.008
	pitch = clampf(pitch + by.y * 0.005, -0.05, 0.95)
	rest = 5.0


func _process(dt: float) -> void:
	if not painting or Input.get_connected_joypads().is_empty():
		return
	# Controller: rechter Stick führt den Pinsel, RT malt, Schultertasten drehen
	var id: int = Input.get_connected_joypads()[0]
	var v := Vector2(Input.get_joy_axis(id, JOY_AXIS_RIGHT_X), Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y))
	var press := Input.get_joy_axis(id, JOY_AXIS_TRIGGER_RIGHT) > 0.4
	if v.length() > 0.18:
		if cursor == Vector2.INF:
			cursor = Vector2(size.x * 0.68, size.y * 0.55)
		cursor = (cursor + v * v.length() * 420.0 * dt).clamp(Vector2(size.x * 0.4, 10), size - Vector2(10, 10))
		queue_redraw()
	if cursor != Vector2.INF:
		if press and not stroke:
			_begin_stroke(cursor)
			set_meta("pad", true)
		elif press and v.length() > 0.18:
			_stroke_to(cursor)
		elif not press and has_meta("pad"):
			stroke = false
			remove_meta("pad")
	var q := float(Input.is_joy_button_pressed(id, JOY_BUTTON_RIGHT_SHOULDER)) - float(Input.is_joy_button_pressed(id, JOY_BUTTON_LEFT_SHOULDER))
	if q != 0.0:
		main.turn += q * 1.6 * dt


## Pinselkreis am Zeiger.
func _draw() -> void:
	if painting and cursor != Vector2.INF:
		var cam: Camera3D = main.stage_cam
		var px := brush / (tan(deg_to_rad(cam.fov * 0.5)) * maxf(2.0, cam.position.length() - 1.0)) * size.y * 0.5
		draw_arc(cursor, maxf(3.0, px), 0, TAU, 40, Color(0, 0, 0, 0.7), 3.5, true)
		draw_arc(cursor, maxf(3.0, px), 0, TAU, 40, Color.WHITE if tool == 1 else ink.lightened(0.3), 1.8, true)


# --- Rechte Seite ------------------------------------------------------------

func _right_side() -> void:
	var inset := Ui.notch(self)
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.offset_right = -28 - inset.y
	p.offset_bottom = -22
	add_child(p)
	panel = p
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 350
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var row := HBoxContainer.new()
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", -3)
	who = Ui.label("", 26, Ui.AMBER)
	rank = Ui.label("", 14, Ui.MUTED)
	for l in [who, rank]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mid.add_child(l)
	var flip := func(by: int) -> void:
		if painting:
			_done()
		Net.me.kind = posmod(Net.me.kind + by, Data.VEHICLES.size())
		main._show_model()
		_store()
		_fill()
	main.flip_car = func(by: int) -> void:
		# Beim Malen drehen die Schultertasten den Wagen
		if not painting:
			flip.call(by)
	row.add_child(Ui.button("◀", flip.bind(-1), 50))
	row.add_child(mid)
	row.add_child(Ui.button("▶", flip.bind(1), 50))
	v.add_child(row)
	stats = Control.new()
	stats.custom_minimum_size = Vector2(350, 7 * 21)
	stats.draw.connect(_draw_stats)
	v.add_child(stats)
	if Net.online:
		_others(inset.y)


## Balken in zehn Kästchen; die nächste Stufe der gewählten Zeile leuchtet grün vor.
func _draw_stats() -> void:
	var k: int = Net.me.kind
	var now := Garage.stats(k, Garage.ups[k])
	var plus: Array = Garage.ups[k].duplicate()
	if part >= 0 and tab == 0:
		plus[part] = mini(plus[part] + 1, Garage.COST.size())
	var then := Garage.stats(k, plus)
	var f := Ui.font()
	for i in now.size():
		var y := i * 21.0
		stats.draw_string(f, Vector2(0, y + 15), Lang.t(now[i][0]), HORIZONTAL_ALIGNMENT_LEFT, 110, 15, Ui.SAND)
		var x0 := 108.0
		var w := stats.size.x - x0 - 46.0
		stats.draw_rect(Rect2(x0, y + 4, w, 11), Color("0c0a09"))
		stats.draw_rect(Rect2(x0, y + 4, w * minf(1.0, then[i][1]), 11), Ui.GREEN)
		stats.draw_rect(Rect2(x0, y + 4, w * minf(1.0, now[i][1]), 11), Ui.AMBER)
		for q in range(1, 10):
			stats.draw_rect(Rect2(x0 + w * q / 10.0 - 1, y + 4, 2, 11), Color("14110f"))
		stats.draw_string(f, Vector2(x0 + w + 4, y + 15), "%d" % roundi(then[i][1] * 100), HORIZONTAL_ALIGNMENT_RIGHT, 40, 15, Ui.GREEN if then[i][1] > now[i][1] + 0.001 else Ui.MUTED)


## Wer noch schraubt und wer schon bereit ist.
func _others(right: float) -> void:
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.offset_right = -28 - right
	p.offset_top = 22
	add_child(p)
	main.lobby_list = VBoxContainer.new()
	main.lobby_list.custom_minimum_size.x = 350
	main.lobby_list.add_theme_constant_override("separation", 4)
	var v := VBoxContainer.new()
	p.add_child(v)
	var top := HBoxContainer.new()
	top.add_child(Ui.label("Mitspieler", 18, Ui.AMBER))
	main._mic(top)
	v.add_child(top)
	v.add_child(main.lobby_list)
	main._fill_lobby()


## Zurück: erst aus dem Malen, dann aus der Werkstatt.
func back() -> bool:
	if painting:
		_done()
	elif Net.online:
		main._lobby()
	else:
		main._home()
	return true
