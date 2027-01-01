class_name Hud
extends Control
## Anzeige im Spiel: Schadensbild des Wagens, Tacho, Radar, Waffenplätze, Abschüsse, Meldungen, Chat.

const STATES := [["burn_t", "flamme", "e2582a"], ["stun_t", "stoer", "9a8aff"], ["snare_t", "netz", "c9c2ae"], ["flat_t", "kraehe", "e2582a"], ["tow_t", "winde", "e2582a"], ["slick_t", "oel", "c9c2ae"]]
const CAUSES := {Arsenal.RAM: "ramme", Arsenal.BURN: "flamme", Arsenal.AROUND: "explosion", Arsenal.WALL: "schaedel", Arsenal.BOLT: "blitz", Arsenal.AIR: "luft"}
const CAUSE_NAMES := {Arsenal.RAM: "Rammstoß", Arsenal.BURN: "Feuer", Arsenal.AROUND: "Explosion", Arsenal.WALL: "Aufprall", Arsenal.BOLT: "Blitz", Arsenal.AIR: "Luftschlag"}

static var hud_scale := 1.0  # 0.85..1.25 für Handhelds (z. B. AYN Thor) und große Bildschirme

var game: Node3D
var controls: Controls
var lines: Array[Dictionary] = []
var talk: Array[Dictionary] = []
var kills: Array[Dictionary] = []
var numbers: Array[Dictionary] = []
var hits: Array[Dictionary] = []  # Schadensrichtungs-Bögen: {p, life, power}
var big := {"t": "", "c": Color.WHITE, "life": 0.0, "s": ""}
var chain := 0  # eigene Abschüsse kurz hintereinander
var chain_t := 0.0
var mult := 1.0
var mult_t := 0.0
var combo_t := 0.0  # Restzeit (max 2.2 s), um mit einer anderen Waffe eine Kombo zu landen
var hit_t := 0.0
var hurt := 0.0
var last_armor := 0.0
var shown_armor := 1.0
var sweep := 0.0
var needle := 0.0
var font: Font
var dark: StyleBox
var slot_off: StyleBox
var slot_on: StyleBox
var inset := Vector2.ZERO
var touch := false
var effects := false  # unter der Schadenstafel läuft gerade etwas


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = Ui.font()
	dark = Ui.plate(Color(0.1, 0.09, 0.08, 0.82), Color("7a6c58"), true)
	slot_off = Ui.plate(Color(0.1, 0.09, 0.08, 0.72), Color("5a5145"))
	slot_on = Ui.plate(Color(0.3, 0.18, 0.07, 0.9), Ui.AMBER, false, 14, 0.25)
	game.feed.connect(func(t: String, c: Color) -> void:
		lines.append({"t": t, "c": c, "life": 4.0})
		if lines.size() > 4:
			lines.pop_front())
	game.banner.connect(func(t: String, c: Color) -> void: big = {"t": t, "c": c, "life": 2.6})
	game.killed.connect(_killed)
	game.combo_shown.connect(_combo)
	game.hit_from.connect(func(pos: Vector3, amount: float) -> void:
		hits.append({"p": pos, "life": 1.1, "power": clampf(amount / 28.0, 0.35, 1.0)})
		if hits.size() > 6:
			hits.pop_front())
	Net.chatted.connect(func(who: String, text: String, id: int) -> void:
		talk.append({"who": who, "t": text, "c": Ui.MUTED if id == 0 else (Ui.AMBER if id == Net.my_id() else Color("8fd4ff")), "life": 9.0})
		if talk.size() > 5:
			talk.pop_front())


func reset() -> void:
	lines.clear()
	kills.clear()
	numbers.clear()
	hits.clear()
	talk.clear()
	big.life = 0.0
	chain = 0
	chain_t = 0.0
	mult_t = 0.0
	combo_t = 0.0
	hurt = 0.0
	last_armor = 0.0
	shown_armor = 1.0
	inset = Ui.notch(self)


func _killed(killer: Vehicle, victim: Vehicle, weapon: int) -> void:
	kills.append({"a": killer.pname if killer and killer != victim else "", "ac": _team_color(killer), "b": victim.pname, "bc": _team_color(victim),
		"i": CAUSES.get(weapon, Data.WEAPONS[weapon].icon if weapon >= 0 and weapon < Data.WEAPONS.size() else "schaedel"), "life": 6.0})
	if kills.size() > 5:
		kills.pop_front()
	if killer and killer.vid == game.local_vid and killer != victim:
		chain = chain + 1 if chain_t > 0.0 else 1
		chain_t = 9.0
		big = {"t": Lang.t(["STILLGELEGT", "DOPPELSCHLAG", "DREIERPACK", "SCHROTTFEST"][mini(chain, 4) - 1]), "c": Ui.RUST if chain < 2 else Ui.AMBER, "life": 1.3 if chain < 2 else 1.9, "s": victim.pname}
		if chain > 1:
			Sfx.ui("combo", -3.0)


func _team_color(v: Vehicle) -> Color:
	if v == null:
		return Ui.MUTED
	return Ui.AMBER if v.vid == game.local_vid else (Ui.GREEN if game.is_friend(v) else Color("ff8a6a"))


func _combo(m: float, dmg: float, vid: int) -> void:
	hit_t = 0.22
	combo_t = 2.2
	if m >= 2.0:
		mult = m
		mult_t = 1.5
	if dmg >= 4.0 and game.vehicles.has(vid):
		var at: Vector3 = game.vehicles[vid].global_position + Vector3(randf_range(-1, 1), 1.8, randf_range(-1, 1))
		numbers.append({"p": at, "t": str(roundi(dmg)), "life": 1.0, "s": clampf(18.0 + dmg * 0.4, 18.0, 44.0), "c": Color("ffe9c0").lerp(Color("ff5a2a"), clampf(dmg / 70.0, 0.0, 1.0))})


func _process(dt: float) -> void:
	if not visible:
		return
	touch = controls.device == "touch"
	for list in [lines, talk, kills]:
		for l in list.duplicate():
			l.life -= dt
			if l.life <= 0.0:
				list.erase(l)
	for n in numbers.duplicate():
		n.life -= dt * 1.2
		n.p += Vector3.UP * dt * 2.2 * n.life
		if n.life <= 0.0:
			numbers.erase(n)
	for h in hits.duplicate():
		h.life -= dt
		if h.life <= 0.0:
			hits.erase(h)
	big.life = maxf(0.0, big.life - dt)
	mult_t = maxf(0.0, mult_t - dt)
	chain_t = maxf(0.0, chain_t - dt)
	combo_t = maxf(0.0, combo_t - dt)
	hit_t = maxf(0.0, hit_t - dt)
	hurt = maxf(0.0, hurt - dt * 1.6)
	sweep = fposmod(sweep + dt * 2.2, TAU)
	var v: Vehicle = game.me()
	if v:
		if v.armor < last_armor - 0.5:
			hurt = minf(1.0, hurt + (last_armor - v.armor) / 25.0)
		last_armor = v.armor
		shown_armor = lerpf(shown_armor, v.armor / v.armor_max, 1.0 - exp(-4.0 * dt))
		needle = lerpf(needle, absf(v.speed_fwd()) * 3.6, 1.0 - exp(-9.0 * dt))
	queue_redraw()


func _text(p: Vector2, t: String, s: int, c: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string_outline(font, p, t, align, w, s, clampi(s / 5, 3, 12), Color(0.05, 0.035, 0.025, 0.85 * c.a))
	draw_string(font, p, t, align, w, s, c)


## Größte Schrift bis s, mit der der Text in die Breite w passt.
func _fit(t: String, s: int, w: float) -> int:
	while s > 8 and font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > w:
		s -= 1
	return s


func _icon(name: String, at: Vector2, s: float, c: Color) -> void:
	draw_texture_rect(Data.icon(name), Rect2(at - Vector2(s, s) * 0.5, Vector2(s, s)), false, c)


func _draw() -> void:
	if not game.active:
		return
	var v: Vehicle = game.me()
	if not game.finale.is_empty():
		_closing()
		return
	if game.arena.storm > 0.05:
		_vignette(Color(0.35, 0.17, 0.06), game.arena.storm * 0.55)
	if hurt > 0.01:
		_vignette(Color(0.9, 0.12, 0.04), hurt * 0.5)
	if game.flash > 0.01:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.85, 0.9, 1.0, game.flash * 0.4))
	if v and v.turbo_on:
		_speed_lines()
	_numbers()
	_names(v)
	var sc := clampf(hud_scale, 0.85, 1.25)
	_scaled(Vector2(size.x - inset.y, 0), sc, func() -> void: _radar(v))
	_scaled(Vector2(size.x * 0.5, 0), sc, func() -> void: _top(); _boss_bar())
	_scaled(Vector2(size.x - inset.y, 0), sc, func() -> void: _kill_list())
	if Net.online and not Net.is_host() and Net.ping_ms > 0:
		var pc := Ui.GREEN if Net.ping_ms < 55 else (Ui.AMBER if Net.ping_ms < 110 else Ui.RUST)
		_text(Vector2(size.x - 184 - inset.y, 204 * sc), "%d ms" % Net.ping_ms, 13, Color(pc, 0.85), HORIZONTAL_ALIGNMENT_RIGHT, 160)
	if v and v.state == Vehicle.ALIVE:
		_scaled(Vector2(inset.x, 0), sc, func() -> void: _car(v))
		_scaled(Vector2(size.x * 0.5, 0.0 if touch else size.y), sc, func() -> void: _slots(v))
		_reticle(v)
		_damage_arcs(v)
		_incoming(v)
		_warnings(v)
		if not touch:
			_scaled(Vector2(size.x - inset.y, size.y), sc, func() -> void: _speedo(v))
	elif game.running and not game.over:
		var t := Lang.t("Laufende Runde – du schaust zu (nächste Runde dabei)") if v == null else Lang.t("Ausgeschieden, du schaust zu")
		var w: Vehicle = game.watching()
		if v and game.kill_cam_t > 0.0 and game.vehicles.has(game.kill_by):
			var kv: Vehicle = game.vehicles[game.kill_by]
			var kw: int = game.kill_weapon
			var wn: String = Lang.t(CAUSE_NAMES.get(kw, Data.WEAPONS[kw].name if kw >= 0 and kw < Data.WEAPONS.size() else "Treffer"))
			var bw := minf(560.0, size.x * 0.72)
			var br := Rect2((size.x - bw) * 0.5, size.y * 0.74, bw, 58)
			draw_rect(br, Color(0.08, 0.04, 0.03, 0.84))
			draw_rect(Rect2(br.position, Vector2(6, br.size.y)), Ui.RUST)
			_text(Vector2(br.position.x, br.position.y + 24), Lang.t("ABSCHUSS-RÜCKBLICK"), 13, Ui.MUTED, HORIZONTAL_ALIGNMENT_CENTER, bw)
			var by_fmt := "Eliminated by %s  ·  %s" if Lang.code == "en" else "Erledigt von %s  ·  %s"
			_text(Vector2(br.position.x, br.position.y + 47), by_fmt % [kv.pname, wn], 21, Ui.AMBER, HORIZONTAL_ALIGNMENT_CENTER, bw)
			t = ""
		elif v and v.state == Vehicle.WRECK:
			t = Lang.t("Dein Wagen brennt aus")
		elif v and game.limit > 0.0:
			t = ("Respawn in %d" if Lang.code == "en" else "Weiter in %d") % maxi(1, ceili(v.back_at - game.time))
		elif v and game.mode == "wellen":
			t = Lang.t("Zur nächsten Welle bist du wieder dabei")
		elif w and w != v:
			var hint := "LB/RB" if controls.device == "pad" else (Lang.t("links/rechts tippen") if touch else "%s/%s" % [Controls.key_label("left"), Controls.key_label("right")])
			if Lang.code == "en":
				t = ("Spectating (joining next round): %s  ·  Switch: %s" % [w.pname, hint]) if v == null else ("Spectating: %s  ·  Switch: %s" % [w.pname, hint])
			else:
				t = ("Zuschauen (%s): %s  ·  Wechseln: %s" % ["nächste Runde dabei", w.pname, hint]) if v == null else ("Zuschauen: %s  ·  Wechseln: %s" % [w.pname, hint])
		if t != "":
			_text(Vector2(0, size.y * 0.8), t, 22, Ui.RUST, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var y := (140.0 + (44.0 if effects else 0.0)) * (clampf(hud_scale, 0.85, 1.25) if v and v.state == Vehicle.ALIVE else 1.0)
	for l in lines:
		_text(Vector2(26 + inset.x, y), l.t, 19, Color(l.c, clampf(l.life, 0, 1)))
		y += 26.0
	y = (size.y * 0.5 if touch else size.y - 130.0) - talk.size() * 25.0
	for l in talk:
		var a := clampf(l.life, 0, 1)
		var x := 26.0 + inset.x
		if l.who != "":
			_text(Vector2(x, y), l.who + ":", 18, Color(l.c, a))
			x += font.get_string_size(l.who + ":", HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 8.0
		_text(Vector2(x, y), l.t, 18, Color(Ui.SAND if l.who != "" else l.c, a))
		y += 25.0
	if Net.online:
		_voices()
	_center()


## Schlussszene: schwarze Balken wie im Kino, dazu wer wen zuletzt erwischt hat.
func _closing() -> void:
	var f: Dictionary = game.finale
	var h := size.y * 0.11 * smoothstep(0.0, 0.5, f.t)
	draw_rect(Rect2(0, 0, size.x, h), Color(0.02, 0.015, 0.01))
	draw_rect(Rect2(0, size.y - h, size.x, h), Color(0.02, 0.015, 0.01))
	var a := smoothstep(0.2, 0.6, f.t)
	var w: Vehicle = game.vehicles.get(f.who)
	if w == null:
		return
	if f.shot and f.who == game.last_down.vid:
		var by: Vehicle = game.vehicles.get(game.last_down.by)
		_text(Vector2(0, size.y * 0.8), Lang.t("LETZTER ABSCHUSS"), 34, Color(Ui.RUST, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		_text(Vector2(0, size.y * 0.8 + 32), "%s  ›  %s" % [by.pname, w.pname] if by and by != w else w.pname, 22, Color(Ui.SAND, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	else:
		_text(Vector2(0, size.y * 0.84), w.pname.to_upper(), 40, Color(Ui.AMBER, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _scaled(anchor: Vector2, sc: float, fn: Callable) -> void:
	if is_equal_approx(sc, 1.0):
		fn.call()
		return
	draw_set_transform(anchor * (1.0 - sc), 0.0, Vector2.ONE * sc)
	fn.call()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Dunkler oder roter Schleier vom Rand her, aus vier Verläufen.
func _vignette(c: Color, a: float) -> void:
	var o := Color(c, a)
	var n := Color(c, 0.0)
	var w := size.x * 0.24
	var h := size.y * 0.3
	for q in [[Vector2(0, 0), Vector2(w, 0), Vector2(w, size.y), Vector2(0, size.y)], [Vector2(size.x, 0), Vector2(size.x - w, 0), Vector2(size.x - w, size.y), Vector2(size.x, size.y)]]:
		draw_polygon(PackedVector2Array(q), PackedColorArray([o, n, n, o]))
	for q in [[Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x, h), Vector2(0, h)], [Vector2(0, size.y), Vector2(size.x, size.y), Vector2(size.x, size.y - h), Vector2(0, size.y - h)]]:
		draw_polygon(PackedVector2Array(q), PackedColorArray([Color(o, a * 0.7), Color(o, a * 0.7), n, n]))


func _center() -> void:
	if mult_t > 0.0:
		var s := int(58 + 44 * maxf(0.0, mult_t - 1.25) * 4.0)
		var col: Color = [Ui.AMBER, Color("ff8a2a"), Color("ff4a2a")][clampi(int(mult) - 2, 0, 2)]
		var m_fmt := "%dX COMBO" if Lang.code == "en" else "%d-FACH"
		_text(Vector2(0, maxf(size.y * (0.36 if touch else 0.27), (330.0 if touch else 226.0) if big.life > 0.0 else 0.0)), m_fmt % int(mult), s, Color(col, minf(1.0, mult_t * 2.0)), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if big.life > 0.0:
		# Oben im Himmel, damit Ziele und Namen frei bleiben
		var a := clampf(big.life * 2.0, 0.0, 1.0)
		var sub_: String = big.get("s", "")
		var w := font.get_string_size(big.t, HORIZONTAL_ALIGNMENT_LEFT, -1, 42).x + 64.0
		var r := Rect2(size.x * 0.5 - w * 0.5, 196.0 if touch else 98.0, w, 58)
		draw_rect(r, Color(0.05, 0.04, 0.03, 0.55 * a))
		Ui.hazard(self, Rect2(r.position - Vector2(0, 6), Vector2(w, 6)), Color(big.c, a))
		Ui.hazard(self, Rect2(Vector2(r.position.x, r.end.y), Vector2(w, 6)), Color(big.c, a))
		_text(r.position + Vector2(0, 44), big.t, 42, Color(big.c, a), HORIZONTAL_ALIGNMENT_CENTER, w)
		if sub_ != "" and mult_t <= 0.0:
			_text(r.position + Vector2(0, 84), sub_, 18, Color(Ui.SAND, a), HORIZONTAL_ALIGNMENT_CENTER, w)
	if game.countdown > 0.0 and game.countdown <= 3.0:
		var f := fposmod(game.countdown, 1.0)
		_text(Vector2(0, size.y * 0.45), str(ceili(game.countdown)), int(110 + 70 * f), Color(Ui.AMBER, 0.3 + 0.7 * f), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	elif game.time > 0.0 and game.time < 0.9:
		_text(Vector2(0, size.y * 0.45), Lang.t("VOLLGAS!"), 104, Color(Ui.RUST, 1.0 - maxf(0.0, game.time - 0.5) * 2.5), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if game.countdown > 0.0:
		_text(Vector2(0, size.y * 0.58), Controls.help(controls.device), 17, Ui.SAND, HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _speed_lines() -> void:
	var c := size * 0.5
	for i in 26:
		var a := randf() * TAU
		var d := Vector2(cos(a), sin(a) * 0.75)
		var r := size.x * randf_range(0.36, 0.5)
		draw_line(c + d * r, c + d * (r + randf_range(60, 200)), Color(1, 0.9, 0.75, randf_range(0.06, 0.26)), randf_range(1.5, 4.0), true)


static func heat_color(f: float) -> Color:
	return Color("86c65a").lerp(Color("ffb13d"), clampf(f * 2.2, 0, 1)).lerp(Color("ff3d1e"), clampf(f * 2.0 - 0.8, 0, 1)).lerp(Color("4a1a12"), clampf(f * 5.0 - 4.0, 0, 1))


## Wagen von oben, jede Seite nach ihrem Schaden gefärbt, daneben Panzerung und Turbo.
func _car(v: Vehicle) -> void:
	var o := Vector2(20 + inset.x, 18)
	draw_style_box(dark, Rect2(o, Vector2(282, 96)))
	var s: Vector3 = Data.VEHICLES[v.kind].size
	var h := 76.0
	var w := clampf(h * s.x / s.z, 34.0, 48.0) * 0.5
	var c := o + Vector2(46, 48)
	var t := -h * 0.5
	var b := h * 0.5
	var z := v.zones
	# Räder: 0 vorn links, 1 vorn rechts, 2 hinten links, 3 hinten rechts; fehlendes Rad blinkt rot
	var wheel_coords := [Vector2(-w - 1.0, t * 0.62 - 9), Vector2(w - 6.0, t * 0.62 - 9), Vector2(-w - 1.0, b * 0.6 - 9), Vector2(w - 6.0, b * 0.6 - 9)]
	for wi in 4:
		var wr := Rect2(c + wheel_coords[wi], Vector2(7, 18))
		if v.bare == wi:
			var blink := 0.5 + 0.5 * sin(sweep * 4.5)
			draw_rect(wr, Color(Ui.RUST, 0.35 + 0.55 * blink), false, 2.0)
			draw_line(wr.position, wr.end, Color(Ui.RUST, 0.6 + 0.4 * blink), 2.0)
			draw_line(Vector2(wr.end.x, wr.position.y), Vector2(wr.position.x, wr.end.y), Color(Ui.RUST, 0.6 + 0.4 * blink), 2.0)
		else:
			draw_rect(wr, Color("0d0c0b"))
	var iw := w * 0.55
	var parts := [
		[z.x, [Vector2(-w * 0.8, t), Vector2(w * 0.8, t), Vector2(w, t + 14), Vector2(iw, t * 0.36), Vector2(-iw, t * 0.36), Vector2(-w, t + 14)]],
		[z.y, [Vector2(-w * 0.9, b), Vector2(w * 0.9, b), Vector2(w, b - 12), Vector2(iw, b * 0.45), Vector2(-iw, b * 0.45), Vector2(-w, b - 12)]],
		[z.z, [Vector2(-w, t + 16), Vector2(-iw - 2, t * 0.34), Vector2(-iw - 2, b * 0.43), Vector2(-w, b - 14)]],
		[z.w, [Vector2(w, t + 16), Vector2(iw + 2, t * 0.34), Vector2(iw + 2, b * 0.43), Vector2(w, b - 14)]],
	]
	for p in parts:
		var pts := PackedVector2Array(p[1].map(func(q: Vector2) -> Vector2: return c + q))
		var col := heat_color(p[0])
		if p[0] > 0.8 and fmod(sweep, 0.7) < 0.35:
			col = col.lightened(0.35)
		draw_colored_polygon(pts, col)
		pts.append(pts[0])
		draw_polyline(pts, Color("17130f"), 2.0, true)
	draw_rect(Rect2(c + Vector2(-iw + 1, t * 0.33), Vector2(iw * 2 - 2, (b * 0.42 - t * 0.33))), Color("26221d"))
	var f := clampf(v.armor / v.armor_max, 0.0, 1.0)
	var x0 := o.x + 92
	_text(Vector2(x0, o.y + 34), Data.VEHICLES[v.kind].name.to_upper(), 17, Ui.MUTED)
	_text(Vector2(x0, o.y + 34), str(ceili(v.armor)), 26, heat_color(1.0 - f) if f < 0.5 else Ui.SAND, HORIZONTAL_ALIGNMENT_RIGHT, 172)
	_bar(Rect2(x0, o.y + 44, 172, 17), f, heat_color(1.0 - f), shown_armor, 12)
	_bar(Rect2(x0, o.y + 68, 172, 9), v.turbo, Color("bdf0ff") if v.turbo_on else Color("4ab4dc"), 0.0, 1)
	# Laufende Wirkungen hängen als Reihe unter der Tafel, die Meldungen rücken dann nach
	var x := o.x + 20.0
	effects = false
	for e in Data.TIMED:
		var n: Array = Data.TIMED[e]
		if v.get(n[0]) > 0.0:
			_timer(Vector2(x, o.y + 118), Data.drop_icon(e), Data.drop_color(e), v.get(n[0]) / n[1])
			x += 38.0
			effects = true
	for e in STATES:
		if v.get(e[0]) > 0.0:
			_timer(Vector2(x, o.y + 118), e[1], Color(e[2]), 1.0)
			x += 38.0
			effects = true
	if touch:
		_text(Vector2(o.x + 294, o.y + 40), "%d" % needle, 34, Ui.SAND)
		_text(Vector2(o.x + 294, o.y + 58), "km/h", 14, Ui.MUTED)


func _bar(r: Rect2, f: float, c: Color, ghost: float, cells: int) -> void:
	draw_rect(r.grow(2), Color("0c0a09"))
	if ghost > f:
		draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(ghost, 0, 1), r.size.y)), Color(1, 0.95, 0.85, 0.6))
	draw_rect(Rect2(r.position, Vector2(r.size.x * f, r.size.y)), c)
	draw_rect(Rect2(r.position, Vector2(r.size.x * f, r.size.y * 0.35)), Color(1, 1, 1, 0.18))
	for i in range(1, cells):
		draw_rect(Rect2(r.position + Vector2(r.size.x * i / cells - 1, 0), Vector2(2, r.size.y)), Color("0c0a09"))


func _timer(p: Vector2, icon: String, c: Color, f: float) -> void:
	draw_circle(p, 17, Color(0.05, 0.04, 0.03, 0.9))
	draw_arc(p, 15.5, -PI / 2.0, -PI / 2.0 + TAU * clampf(f, 0, 1), 24, c, 3, true)
	if f > 0.25 or fmod(sweep, 0.5) < 0.3:
		_icon(icon, p, 20, c.lightened(0.2))


func _speedo(v: Vehicle) -> void:
	var c := Vector2(size.x - 118 - inset.y, size.y - 104)
	var r := 86.0
	var a0 := deg_to_rad(145)
	var span := deg_to_rad(250)
	draw_circle(c, r + 6, Color(0.1, 0.09, 0.08, 0.82))
	draw_arc(c, r + 6, 0, TAU, 60, Color("7a6c58"), 4, true)
	draw_arc(c, r + 1, 0, TAU, 60, Color("17130f"), 5, true)
	for i in 21:
		var a := a0 + span * i / 20.0
		var d := Vector2.from_angle(a)
		var main := i % 4 == 0
		draw_line(c + d * (r - 6), c + d * (r - (18 if main else 12)), Color(Ui.RUST if i >= 16 else Ui.SAND, 0.95 if main else 0.5), 3.0 if main else 1.5, true)
		if main:
			_text(c + d * (r - 31) + Vector2(-20, 5), str(i * 10), 13, Ui.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 40)
	if v.turbo > 0.01:
		draw_arc(c, r - 2, a0, a0 + span * v.turbo, 40, Color("bdf0ff") if v.turbo_on else Color("4ab4dc"), 5, true)
	var n := Vector2.from_angle(a0 + span * clampf(needle / 200.0, 0.0, 1.04))
	draw_line(c - n * 12, c + n * (r - 16), Ui.RUST, 4, true)
	draw_circle(c, 9, Color("8d867a"))
	draw_circle(c, 5, Color("2c2a27"))
	_text(c + Vector2(-50, 46), "%d" % needle, 34, Ui.SAND, HORIZONTAL_ALIGNMENT_CENTER, 100)
	_text(c + Vector2(-50, 64), "km/h", 13, Ui.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 100)


func _slots(v: Vehicle) -> void:
	var w := 128.0
	var h := 64.0
	var x := size.x * 0.5 - w * 2.0 - 12.0
	var y := size.y - h - 18.0
	if touch:
		# Oben, damit die Daumen nichts verdecken
		w = 92.0
		h = 50.0
		x = size.x * 0.5 - w * 2.0 - 12.0
		y = 76.0
	# Leere Plätze bleiben weg, die belegten rücken zur Mitte
	var used: Array = range(v.slots.size()) + [3]
	x = size.x * 0.5 - (used.size() * (w + 8) - 8) * 0.5
	for n in used.size():
		var i: int = used[n]
		var r := Rect2(x + n * (w + 8), y, w, h)
		if game.mode == "leiter":
			# Nur die eine Waffe, in der Mitte
			if i > 0:
				break
			r.position.x = (size.x - w) * 0.5
		var filled := i < v.slots.size()
		var on := filled and i == v.slot
		var ammo := ""
		var icon := ""
		var name_ := ""
		var col := Color("5a5145")
		if i == 3:
			filled = v.special > 0
			ammo = "×%d" % v.special
			icon = Data.VEHICLES[v.kind].icon
			name_ = Lang.t(Data.VEHICLES[v.kind].special)
			col = Ui.AMBER if filled else col
		elif filled:
			var d: Dictionary = Data.WEAPONS[v.slots[i][0]]
			ammo = str(v.slots[i][1]) if game.mode != "leiter" else ""
			icon = d.icon
			name_ = Lang.t(d.name)
			col = d.color.lightened(0.1)
		draw_style_box(slot_on if on else slot_off, r)
		_icon(icon, r.position + Vector2(h * 0.52, h * 0.46), h * 0.62, Color(col, 1.0) if filled else Color(Ui.MUTED, 0.6))
		_text(r.position + Vector2(h, h * 0.46 + (10 if touch else 6)), ammo, 24 if not touch else 21, Ui.SAND if filled else Color("6e6557"), HORIZONTAL_ALIGNMENT_RIGHT, w - h - 12)
		if not touch:
			_text(r.position + Vector2(8, h - 8), name_, _fit(name_, 12, w - 14), Color(Ui.SAND if on else Ui.MUTED, 0.95), HORIZONTAL_ALIGNMENT_CENTER, w - 16)
			var badge := ""
			if i == 3:
				badge = Controls.pad_label("special") if controls.device == "pad" else Controls.key_label("special")
			elif on:
				badge = Controls.pad_label("weapon") if controls.device == "pad" else "RMB"
			elif filled and i < 3:
				badge = Controls.pad_label("swap") if controls.device == "pad" else Controls.key_label("swap")
			if badge != "":
				_text(r.position + Vector2(6, 14), badge, 11, Color(Ui.AMBER if on or i == 3 else Ui.MUTED, 0.8))
			if on and v.cd_wpn > 0.0 and i < v.slots.size():
				var max_cd := maxf(0.15, float(Data.WEAPONS[v.slots[i][0]].cd))
				draw_rect(Rect2(r.position + Vector2(8, h - 5), Vector2((w - 16) * clampf(v.cd_wpn / max_cd, 0, 1), 3)), Ui.AMBER)
	if v.slots.size() > 0 and Data.WEAPONS[v.slots[v.slot][0]].alt != "" and not touch:
		var d: Dictionary = Data.WEAPONS[v.slots[v.slot][0]]
		var kname := Controls.pad_label("alt") if controls.device == "pad" else Controls.key_label("alt")
		var alt_fmt := "Alt [%s]: %s (%d)" if Lang.code == "en" else "Alternativ [%s]: %s (%d)"
		var txt := alt_fmt % [kname, Lang.t(d.alt), d.cost]
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 22.0
		var ok: bool = v.slots[v.slot][1] >= d.cost
		draw_rect(Rect2((size.x - tw) * 0.5, y - 27, tw, 22), Color(0.06, 0.05, 0.04, 0.72))
		_text(Vector2(0, y - 11), txt, 14, Color(Ui.SAND if ok else Ui.MUTED, 0.95 if ok else 0.55), HORIZONTAL_ALIGNMENT_CENTER, size.x)


## Richtungsbögen um die Bildmitte zeigen, aus welcher Richtung Treffer kamen.
func _damage_arcs(v: Vehicle) -> void:
	if hits.is_empty():
		return
	var center := size * 0.5
	var rad := minf(size.x, size.y) * 0.24
	var f := v.forward()
	f.y = 0
	var base_ang := atan2(f.x, -f.z)
	for h in hits:
		var d: Vector3 = h.p - v.global_position
		if Vector2(d.x, d.z).length() < 0.8:
			continue
		var dir_ang := atan2(d.x, -d.z) - base_ang - PI * 0.5
		var pwr: float = float(h.power)
		var a := clampf(float(h.life) * 1.4, 0.0, 1.0) * pwr
		draw_arc(center, rad, dir_ang - 0.34, dir_ang + 0.34, 16, Color(1.0, 0.22, 0.12, a * 0.9), 7.0 + 4.0 * pwr, true)


## Pfeil im Kreis zeigt auf anfliegende Raketen, die gerade nicht im Bild sind. Je näher, desto kräftiger.
func _incoming(v: Vehicle) -> void:
	var f := v.forward()
	var turn := atan2(f.x, -f.z)
	for s in game.arms.shots.values():
		if s.target != v.vid or s.by == v.vid or s.stuck:
			continue
		var d: Vector3 = s.pos - v.global_position
		var far := Vector2(d.x, d.z).length()
		if far > 60.0 or far < 1.0:
			continue
		var dir := Vector2.from_angle(atan2(d.x, -d.z) - turn - PI * 0.5)
		var k := 1.0 - far / 60.0
		var p := size * 0.5 + dir * minf(size.x, size.y) * 0.29
		var wide := dir.orthogonal() * (17.0 + 11.0 * k)
		var tip := p + dir * (24.0 + 16.0 * k)
		var a := (0.55 + 0.45 * k) * (0.6 + 0.4 * sin(Time.get_ticks_msec() * (0.012 + 0.03 * k)))
		draw_colored_polygon(PackedVector2Array([tip, p + wide, p - wide]), Color(1.0, 0.25, 0.1, a))
		draw_polyline(PackedVector2Array([tip, p + wide, p - wide, tip]), Color(0.05, 0.03, 0.02, a), 2.0, true)


## Lebensbalken für den Boss-Laster im Überfall oder den gepanzerten Konvoi.
func _boss_bar() -> void:
	var boss: Vehicle = game.active_boss()
	var conv: Vehicle = game.active_convoy() if boss == null else null
	var target_v: Vehicle = boss if boss != null else conv
	if target_v == null:
		return
	var is_conv := boss == null
	var w := minf(420.0, size.x * 0.45)
	var x := (size.x - w) * 0.5
	var y := 180.0 if touch else 58.0
	draw_rect(Rect2(x - 8, y - 4, w + 16, 40), Color(0.08, 0.05, 0.04, 0.82))
	var col := Ui.AMBER if is_conv else Ui.RUST
	var conv_lbl := "CONVOY" if Lang.code == "en" else "KONVOI"
	var lbl := ("%s: %s  (%d %%)" % [conv_lbl, target_v.pname, ceili(100.0 * target_v.armor / target_v.armor_max)]) if is_conv else ("BOSS: %s" % target_v.pname)
	_text(Vector2(x, y + 13), lbl, 15, col.lightened(0.15), HORIZONTAL_ALIGNMENT_CENTER, w)
	_bar(Rect2(x, y + 18, w, 12), clampf(target_v.armor / target_v.armor_max, 0.0, 1.0), col, 0.0, 10)


func _reticle(v: Vehicle) -> void:
	var cam: Camera3D = game.cam
	var t: Vehicle = game.vehicles.get(v.target)
	var locked := t != null and t.state != Vehicle.DEAD
	var p3 := t.global_position + Vector3.UP * 0.5 if locked else v.global_position + v.forward() * 40.0 + Vector3.UP * 1.5
	if cam.is_position_behind(p3):
		return
	var p := cam.unproject_position(p3)
	var c := Color("ff6a3a") if locked else Color(1, 0.95, 0.85, 0.65)
	if locked:
		var r := clampf(900.0 / maxf(6.0, cam.global_position.distance_to(p3)), 22.0, 74.0)
		for i in 4:
			var d := Vector2(1, 1).rotated(PI / 2.0 * i)
			var k := p + d * r
			draw_polyline(PackedVector2Array([k - Vector2(d.x * r * 0.45, 0), k, k - Vector2(0, d.y * r * 0.45)]), c, 3.0, true)
		_bar(Rect2(p + Vector2(-34, r + 10), Vector2(68, 6)), clampf(t.armor / t.armor_max, 0, 1), c, 0.0, 1)
		_text(p + Vector2(-60, r + 34), "%d m" % v.global_position.distance_to(t.global_position), 14, Ui.SAND, HORIZONTAL_ALIGNMENT_CENTER, 120)
		if t.state == Vehicle.WRECK:
			_text(p + Vector2(-100, r + 54), Lang.t("WRACK: draufhalten!"), 15, Ui.RUST, HORIZONTAL_ALIGNMENT_CENTER, 200)
	else:
		for i in 4:
			var d := Vector2.UP.rotated(PI / 2.0 * i)
			draw_line(p + d * 9, p + d * 20, c, 2.5, true)
	draw_circle(p, 2.5, c)
	if hit_t > 0.0:
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(p + d * 9, p + d * 20, Color(1, 1, 1, hit_t * 4.5), 4, true)
	# Ablaufender Kombo-Timer: zeigt, wie viel Zeit für einen Waffenwechsel-Treffer bleibt
	if combo_t > 0.0:
		var cf := clampf(combo_t / 2.2, 0.0, 1.0)
		var bar_y := p.y + (56.0 if locked else 28.0)
		draw_rect(Rect2(p.x - 28, bar_y, 56, 4), Color(0.06, 0.05, 0.04, 0.72))
		draw_rect(Rect2(p.x - 28, bar_y, 56 * cf, 4), Ui.AMBER.lerp(Ui.RUST, 1.0 - cf))


func _warnings(v: Vehicle) -> void:
	var out := []
	if v.bare >= 0:
		out.append([Lang.t("RAD AB, ZIEHT NACH %s" % ("LINKS" if v.bare % 2 == 0 else "RECHTS")), Ui.RUST])
	if v.armor < v.armor_max * 0.3:
		out.append([Lang.t("PANZERUNG NIEDRIG"), Ui.RUST])
	if v.engine_hurt() > 0.75:
		out.append([Lang.t("MOTORSCHADEN"), Ui.RUST])
	for s in game.arms.shots.values():
		if s.target == v.vid and s.by != v.vid and s.pos.distance_to(v.global_position) < 60.0:
			out.append([Lang.t("RAKETE IM ANFLUG"), Color("ff4a2a")])
			break
	for s in game.arms.shots.values():
		if s.stuck and s.on == v.vid:
			out.append([Lang.t("HAFTLADUNG AM WAGEN"), Color("ff4a2a")])
			break
	if v.flat_t > 0.0:
		out.append([Lang.t("REIFEN PLATT"), Ui.AMBER])
	if v.stun_t > 0.5:
		out.append([Lang.t("ELEKTRIK GESTÖRT"), Color("b7a8ff")])
	if game.devil_on and v.global_position.distance_to(game.devil_pos) < 26.0:
		out.append([Lang.t("STAUBTEUFEL NAHE!"), Ui.AMBER])
	# Oben unter der Restanzeige, damit der eigene Wagen frei bleibt
	out = out.slice(0, 3)
	var wide := 0.0
	for o in out:
		wide += font.get_string_size(o[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 38.0
	var x := (size.x - wide) * 0.5
	var y := 172.0 if touch else 60.0
	var blink := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.012)
	for o in out:
		var w := font.get_string_size(o[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 30.0
		draw_rect(Rect2(x, y, w, 28), Color(0.07, 0.05, 0.04, 0.72))
		draw_rect(Rect2(x, y, 4, 28), Color(o[1], blink))
		_text(Vector2(x + 16, y + 20), o[0], 17, Color(o[1].lightened(0.15), blink))
		x += w + 8.0


func _radar(v: Vehicle) -> void:
	var c := Vector2(size.x - 104 - inset.y, 104)
	var r := 80.0
	draw_circle(c, r + 5, Color(0.09, 0.08, 0.06, 0.85))
	for i in 2:
		draw_arc(c, r * (i + 1) / 3.0, 0, TAU, 36, Color(Ui.AMBER, 0.13), 1.5, true)
	if v and game.cam:
		var f := v.forward()
		var ang := atan2(f.x, -f.z)
		for l: Array in game.arena.lines:
			var pts: PackedVector2Array = l[0]
			for i in pts.size() - 1:
				_way(c, r, _map(v, ang, r, Vector3(pts[i].x, 0, pts[i].y)), _map(v, ang, r, Vector3(pts[i + 1].x, 0, pts[i + 1].y)), l[1], l[2])
	for i in 10:
		draw_arc(c, r * 0.5, sweep - i * 0.06, sweep - i * 0.06 + 0.06, 2, Color(Ui.AMBER, 0.14 - i * 0.014), r)
	draw_arc(c, r + 5, 0, TAU, 60, Color("7a6c58"), 4, true)
	draw_arc(c, r + 1, 0, TAU, 60, Color("17130f"), 4, true)
	for i in 8:
		draw_circle(c + Vector2.from_angle(TAU * i / 8.0 + 0.39) * (r + 5), 2.5, Color("b9ad98"))
	if v == null or game.cam == null:
		return
	var f2 := v.forward()
	var ang2 := atan2(f2.x, -f2.z)
	if game.mode == "zone":
		var zd := _map(v, ang2, r, game.zone_pos).limit_length(r - 8.0)
		var zr: float = float(game.ZONE_R) * (r / 90.0)
		draw_circle(c + zd, zr, Color(Ui.AMBER, 0.18))
		draw_arc(c + zd, zr, 0, TAU, 24, Ui.AMBER, 2.0, true)
	elif game.mode == "kanister":
		var kd := _map(v, ang2, r, game.canister_pos).limit_length(r - 7.0)
		draw_circle(c + kd, 7.0, Color("ff9a2e"))
		draw_arc(c + kd, 9.0, 0, TAU, 16, Color.WHITE, 1.8, true)
	for p in game.pickups.values():
		var d := _map(v, ang2, r, p.pos)
		if d.length() < r - 5.0:
			draw_rect(Rect2(c + d - Vector2(2, 2), Vector2(4, 4)), Color(Data.drop_color(p.type), 0.75))
	for o: Vehicle in game.vehicles.values():
		if o == v or o.state == Vehicle.DEAD or (o.fog_t > 0.0 and o.team != v.team):
			continue
		var d := _map(v, ang2, r, o.global_position).limit_length(r - 7.0)
		var rad := 8.0 if o.convoy else (7.5 if o.boss else 4.5)
		draw_circle(c + d, rad + 1.5, Color("17130f"))
		var dot_c := Color("8d867a") if o.state == Vehicle.WRECK else (Ui.AMBER if o.convoy else (Color("ff2010") if o.boss else (Ui.GREEN if o.team == v.team else Color("ff4a2a"))))
		draw_circle(c + d, rad, dot_c)
		if game.mode == "kopfgeld" and o.vid == game.bounty_target and o.state == Vehicle.ALIVE:
			draw_arc(c + d, rad + 4.0, 0, TAU, 20, Ui.AMBER, 2.0, true)
		if o.convoy and o.state == Vehicle.ALIVE:
			draw_arc(c + d, rad + 2.5, 0, TAU, 16, Color.WHITE, 1.5, true)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -10), c + Vector2(7, 8), c + Vector2(0, 4), c + Vector2(-7, 8)]), Ui.AMBER)


## Linie im Radar, am Rand des Kreises abgeschnitten.
func _way(c: Vector2, r: float, a: Vector2, b: Vector2, width: float, col: Color) -> void:
	var from := Geometry2D.segment_intersects_circle(a, b, Vector2.ZERO, r - 2)
	var to := Geometry2D.segment_intersects_circle(b, a, Vector2.ZERO, r - 2)
	var inside := a.length() < r - 2
	if not inside and from < 0.0:
		return
	draw_line(c + (a if inside else a.lerp(b, from)), c + (b if b.length() < r - 2 else b.lerp(a, to)), col, width)


func _map(v: Vehicle, ang: float, r: float, p: Vector3) -> Vector2:
	return Vector2(p.x - v.global_position.x, p.z - v.global_position.z).rotated(-ang) * (r / 90.0)


## Wer gerade spricht, dazu der Zustand des eigenen Mikrofons.
func _voices() -> void:
	var x := 40.0 + inset.x
	var y := size.y - 34.0
	var off := Voice.muted or Voice.state == Voice.DENIED
	_icon("mikro_aus" if off else "mikro", Vector2(x, y), 24, Ui.RUST if off else (Ui.GREEN if Voice.talking else Color(Ui.SAND, 0.55)))
	x += 26.0
	for id in Net.players:
		if id != Net.my_id() and Voice.speaks(id) and not Voice.silenced.get(id, false):
			var n: String = Net.players[id].name
			var w := font.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			draw_rect(Rect2(x, y - 15, w + 40, 30), Color(0.05, 0.04, 0.03, 0.6))
			_icon("laut", Vector2(x + 16, y), 20, Ui.GREEN)
			_text(Vector2(x + 32, y + 6), n, 18, Ui.SAND)
			x += w + 50.0


func _kill_list() -> void:
	var y := 216.0
	for k in kills:
		var a := clampf(k.life, 0.0, 1.0)
		var x: float = size.x - 24.0 - inset.y
		var wb := font.get_string_size(k.b, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var wa := font.get_string_size(k.a, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		draw_rect(Rect2(x - wb - wa - 50, y - 19, wb + wa + 58, 27), Color(0.05, 0.04, 0.03, 0.55 * a))
		_text(Vector2(x - wb, y), k.b, 17, Color(k.bc, a))
		_icon(k.i, Vector2(x - wb - 20, y - 6), 21, Color(Ui.SAND, a))
		_text(Vector2(x - wb - wa - 40, y), k.a, 17, Color(k.ac, a))
		y += 31.0


func _top() -> void:
	var t := ""
	if game.mode == "probe":
		t = Lang.t("PROBEFAHRT  ·  PAUSE FÜR WERKSTATT")
	elif game.mode == "wellen":
		t = ("WAVE %d  ·  %d HOSTILES LEFT" if Lang.code == "en" else "WELLE %d  ·  NOCH %d GEGNER") % [game.wave, game.alive(2)]
	elif game.mode in ["zone", "kanister", "konvoi"] or game.limit > 0.0:
		t = _standing()
	elif game.mode == "banden":
		t = "%s %d  :  %d %s" % [Lang.t(Net.GANGS[0]).to_upper(), game.alive(0), game.alive(1), Lang.t(Net.GANGS[1]).to_upper()]
	else:
		t = ("%d LEFT ALIVE" if Lang.code == "en" else "NOCH %d FAHREN") % game.alive()
	var cup: Dictionary = game.cfg.get("cup", {})
	if cup.get("active", false):
		t = ("%s %d/%d  ·  %s") % ["CUP" if Lang.code == "en" else "POKAL", int(cup.get("round", 1)), Data.CUP_MODES.size(), t]
	if game.mutator > 0 and game.mutator < Data.MUTATORS.size():
		t = "%s  ·  %s" % [Lang.t(Data.MUTATORS[game.mutator].name).to_upper(), t]
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 44.0
	if touch:
		_text(Vector2(0, 158), t, 17, Ui.SAND, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		return
	draw_style_box(slot_off, Rect2(size.x * 0.5 - w * 0.5, 14, w, 36))
	_text(Vector2(0, 39), t, 19, Ui.SAND, HORIZONTAL_ALIGNMENT_CENTER, size.x)


## Zwischenstand mit Restzeit: wer führt und wo man selbst steht.
func _standing() -> String:
	var left := maxi(0, ceili(game.limit - game.time))
	var clock := "%d:%02d" % [left / 60, left % 60]
	if game.mode == "kopfgeld":
		var target: Vehicle = game.vehicles.get(game.bounty_target)
		var mine: Vehicle = game.me()
		return "%s  ·  %s %d  ·  %s %s (%d)" % [clock, "YOU" if Lang.code == "en" else "DU", int(game.score(mine.team)) if mine else 0, "BOUNTY" if Lang.code == "en" else "KOPFGELD", ("DU!" if Lang.code != "en" else "YOU!") if target and target == mine else (target.pname.to_upper() if target else "–"), game.bounty_value]
	if game.mode == "konvoi":
		var conv: Vehicle = game.active_convoy()
		var m_c: Vehicle = game.me()
		var role := Lang.t("ANGREIFER" if (m_c == null or m_c.team == 0) else "ESKORTE")
		var hp_pct := ceili(100.0 * conv.armor / conv.armor_max) if conv else 0
		return "%s %d %%  ·  %s  ·  %s" % ["CONVOY" if Lang.code == "en" else "KONVOI", hp_pct, clock, role]
	if game.mode in ["zone", "kanister"]:
		var m: Vehicle = game.me()
		var my_s := int(game.score(m.team)) if m else 0
		var top_v: Vehicle = null
		var top_s := -1.0
		for v: Vehicle in game.vehicles.values():
			if v != m and game.score(v.team) > top_s:
				top_s = game.score(v.team)
				top_v = v
		var tag := ""
		if game.mode == "kanister":
			var holder: Vehicle = game.vehicles.get(game.canister_by)
			tag = ("%s: %s  ·  ") % ["FUEL" if Lang.code == "en" else "SPRIT", holder.pname.to_upper() if holder else Lang.t("FREI")]
		elif game.zone_owner == -2:
			tag = Lang.t("ZONE UMKÄMPFT") + "  ·  "
		var you_s := "YOU" if Lang.code == "en" else "DU"
		return "%s%s  ·  %s %d/%d%s" % [tag, clock, you_s, my_s, int(game.OBJ_GOAL), "  ·  %s %d" % [top_v.pname.to_upper(), int(top_s)] if top_v else ""]
	if game.mode == "banden":
		return "%s %d  :  %d %s  ·  %s" % [Lang.t(Net.GANGS[0]).to_upper(), int(game.score(0)), int(game.score(1)), Lang.t(Net.GANGS[1]).to_upper(), clock]
	var ladder: bool = game.mode == "leiter"
	var m: Vehicle = game.me()
	var first: Vehicle = null
	for v: Vehicle in game.vehicles.values():
		if v != m and (first == null or (v.rung if ladder else v.kills) > (first.rung if ladder else first.kills)):
			first = v
	var t := clock
	if m:
		if ladder:
			t += ("  ·  YOU: WEAPON %d/%d" if Lang.code == "en" else "  ·  DU: WAFFE %d VON %d") % [mini(m.rung + 1, Data.LADDER.size()), Data.LADDER.size()]
		else:
			t += ("  ·  YOU %d" if Lang.code == "en" else "  ·  DU %d") % m.kills
	if first:
		t += "  ·  %s %d" % [first.pname.to_upper(), first.rung + 1 if ladder else first.kills]
	return t


func _numbers() -> void:
	for n in numbers:
		if not game.cam.is_position_behind(n.p):
			_text(game.cam.unproject_position(n.p) - Vector2(60, 0), n.t, int(n.s * (0.8 + 0.4 * maxf(0.0, n.life - 0.7) * 3.0)), Color(n.c, clampf(n.life * 2.0, 0, 1)), HORIZONTAL_ALIGNMENT_CENTER, 120)


func _names(v: Vehicle) -> void:
	for o: Vehicle in game.vehicles.values():
		if o == v or o.state == Vehicle.DEAD or o.fog_t > 0.0:
			continue
		var p := o.global_position + Vector3.UP * 3.0
		var d: float = game.cam.global_position.distance_to(p)
		if d > 60.0 or game.cam.is_position_behind(p):
			continue
		var s: Vector2 = game.cam.unproject_position(p)
		var a := clampf(1.4 - d / 50.0, 0.2, 0.9)
		var foe_name := o.pname
		var foe_col := Ui.GREEN if v and o.team == v.team else Ui.SAND
		if o.rival and Net.is_host():
			foe_name = Lang.t("Rivale") + " · " + foe_name
			foe_col = Color("ff6a3a")
		_text(s - Vector2(80, 0), foe_name, 15, Color(foe_col, a), HORIZONTAL_ALIGNMENT_CENTER, 160)
		if o.state == Vehicle.ALIVE:
			var f := clampf(o.armor / o.armor_max, 0, 1)
			draw_rect(Rect2(s + Vector2(-26, 5), Vector2(52, 5)), Color(0, 0, 0, 0.6 * a))
			draw_rect(Rect2(s + Vector2(-25, 6), Vector2(50 * f, 3)), Color(heat_color(1.0 - f), a))
