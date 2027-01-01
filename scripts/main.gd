extends Node
## Menü, Lobby mit Chat, Einstellungen und der Wechsel ins Spiel.

const CFG := "user://settings.cfg"

@onready var game: Node3D = $Game
var layer: CanvasLayer
var hud: Hud
var controls: Controls
var stage: Node3D
var favorites: Array = [{}, {}, {}]
var model: Node3D
var stage_cam: Camera3D
var stage_place := ""
var workshop: Workshop  # nur solange die Werkstatt offen ist
var built := {}
var return_camera := false
var cam_shift := 0.0
var sharp := 1.0
var slow_t := 0.0
var calm_t := 0.0
var settle := 8.0
var turn := 0.5
var screen: Control
var popup: Control
var photo: PhotoMode
var talk_box: Control
var updater: ReleaseUpdater
var lobby_list: VBoxContainer
var ready_button: Button
var chat_text: RichTextLabel
var hosts_box: VBoxContainer
var hosts := {}
var status: Label
var info: Label
var reward: Array = []
var invite: VBoxContainer
var fresh_card := Callable()
var flip_car := Callable()  # blättert auf dieser Seite die Wagen
var page_back := Callable()  # wohin „Zurück“ von dieser Seite führt, sonst ins Hauptmenü
var quit_back := Callable()  # schließt die Rückfrage vor dem Beenden
var quit_button: Button
var leave_button: Button
var at_home := false
var pad: MenuPad
var test: Node


func _ready() -> void:
	if not UpdateInstall.target().is_empty():
		var install := UpdateInstall.new()
		add_child(install)
		install.apply(UpdateInstall.target())
		return
	get_tree().auto_accept_quit = true
	if OS.has_feature("mobile"):
		# Starke Handhelds und Handys (Adreno ab 730) beginnen gleich mit der schönen Stufe
		var chip := RenderingServer.get_video_adapter_name()
		Arena.quality = 2 if chip.contains("Adreno") and int(chip.get_slice(")", 1)) >= 730 else 1
	_load()
	layer = CanvasLayer.new()
	add_child(layer)
	controls = Controls.new()
	controls.theme = Ui.theme()
	hud = Hud.new()
	hud.theme = Ui.theme()
	hud.game = game
	hud.controls = controls
	controls.hud = hud
	layer.add_child(hud)
	layer.add_child(controls)
	var curtain := Curtain.new()
	curtain.game = game
	layer.add_child(curtain)
	pad = MenuPad.new()
	pad.main = self
	add_child(pad)
	hud.hide()
	controls.hide()
	game.controls = controls
	game.ended.connect(_ended)
	controls.pause_pressed.connect(_pause)
	controls.chat_pressed.connect(_talk)
	controls.spec_step.connect(game.step_spec)
	Net.begin.connect(_begin)
	Net.left.connect(_net_left)
	Net.lobby_changed.connect(_fill_lobby)
	Net.internet.changed.connect(_fill_invite)
	Net.chatted.connect(_chatted)
	Net.found.connect(_found)
	multiplayer.peer_disconnected.connect(game.peer_left)
	_home()
	RenderingServer.frame_post_draw.connect(func() -> void: print("Startbereit nach %.1f s" % (Time.get_ticks_msec() / 1000.0)), CONNECT_ONE_SHOT)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test="):
			test = load("res://tests/runner.gd").new()
			test.main = self
			test.kind = a.trim_prefix("--test=")
			add_child(test)
			return
	updater = ReleaseUpdater.new()
	add_child(updater)


func in_match() -> bool:
	return game.active


func _load() -> void:
	var c := ConfigFile.new()
	if c.load(CFG) == OK:
		var saved_favorites: Variant = c.get_value("me", "favorites", [])
		if saved_favorites is Array:
			for i in mini(3, saved_favorites.size()):
				if saved_favorites[i] is Dictionary:
					favorites[i] = saved_favorites[i]
		Net.me.name = str(c.get_value("me", "name", "Spieler"))
		Net.me.kind = clampi(int(c.get_value("me", "kind", 1)), 0, Data.VEHICLES.size() - 1)
		Garage.scrap = maxi(0, int(c.get_value("werkstatt", "schrott", 0)))
		Garage.spent = clampi(int(c.get_value("werkstatt", "verbaut", 0)), 0, Garage.scrap)
		for i in Data.VEHICLES.size():
			Garage.ups[i] = Garage.tidy_ups(c.get_value("ausbau", Data.VEHICLES[i].name, []))
			Garage.tunes[i] = clampi(int(c.get_value("abstimmung", Data.VEHICLES[i].name, 0)), 0, Data.TUNES.size() - 1)
		Garage.rounds = maxi(0, int(c.get_value("werkstatt", "runden", 0)))
		Garage.wins = maxi(0, int(c.get_value("werkstatt", "siege", 0)))
		Garage.kills = maxi(0, int(c.get_value("werkstatt", "abschuesse", 0)))
		Garage.best_wave = maxi(0, int(c.get_value("werkstatt", "welle", 0)))
		Garage.total_damage = maxi(0, int(c.get_value("werkstatt", "schaden", 0)))
		Garage.best_combo = maxi(1, int(c.get_value("werkstatt", "kombo", 1)))
		Garage.bosses_slain = maxi(0, int(c.get_value("werkstatt", "bosse", 0)))
		var aw: Variant = c.get_value("werkstatt", "arenen", {})
		if aw is Dictionary:
			Garage.arena_wins = aw
		var cr: Variant = c.get_value("werkstatt", "wagen", {})
		if cr is Dictionary:
			Garage.car_rounds = cr
		var un: Variant = c.get_value("werkstatt", "meilensteine", {})
		if un is Dictionary:
			Garage.unlocked = un
		var foe: Variant = c.get_value("werkstatt", "rivale", {})
		if foe is Dictionary and str(foe.get("name", "")) in Data.BOT_NAMES:
			Garage.rival = {"name": str(foe.name), "kind": clampi(int(foe.get("kind", 0)), 0, Data.VEHICLES.size() - 1), "paint": clampi(int(foe.get("paint", 0)), 0, Garage.PAINTS.size() - 1)}
		var ch: Variant = c.get_value("werkstatt", "aufgaben", {})
		if ch is Dictionary:
			Challenges.done = ch
		Lang.code = "en" if str(c.get_value("me", "sprache", "de")) == "en" else "de"
		for k in [["paint", Garage.PAINTS], ["extra", Garage.EXTRAS]]:
			var i := clampi(int(c.get_value("me", k[0], 0)), 0, k[1].size() - 1)
			Net.me[k[0]] = i if Garage.open(k[1], i) else 0
		var modes := Data.MODES.keys()
		Net.settings.mode = c.get_value("regeln", "mode", "gefecht") if c.get_value("regeln", "mode", "") in modes else "gefecht"
		Net.settings.arena = clampi(int(c.get_value("regeln", "arena", -1)), -1, Data.ARENAS.size() - 1)
		Net.settings.bots = clampi(int(c.get_value("regeln", "bots", 3)), 0, 7)
		Net.settings.diff = clampi(int(c.get_value("regeln", "diff", 1)), 0, 2)
		Net.settings.tuning = bool(c.get_value("regeln", "tuning", true))
		Net.settings.back = int(c.get_value("regeln", "back", 5)) if int(c.get_value("regeln", "back", 5)) in Data.COMEBACK else 5
		Net.settings.tod = clampi(int(c.get_value("regeln", "tod", 0)), 0, Data.TIMES.size() - 1)
		Net.settings.mutator = clampi(int(c.get_value("regeln", "mutator", 0)), 0, Data.MUTATORS.size() - 1)
		Hud.hud_scale = clampf(float(c.get_value("me", "hud_scale", 1.0)), 0.85, 1.25)
		Sfx.volume = float(c.get_value("me", "volume", 0.8))
		Sfx.music = float(c.get_value("me", "music", 0.6))
		Voice.volume = clampf(float(c.get_value("me", "stimmen", 1.0)), 0.0, 1.0)
		Voice.muted = bool(c.get_value("me", "stumm", false))
		Voice.ptt = bool(c.get_value("me", "ptt", false))
		Voice.gate_scale = clampf(float(c.get_value("me", "gate", 1.0)), 0.3, 2.5)
		Controls.vibration = bool(c.get_value("steuerung", "vibration", true))
		Controls.deadzone = clampf(float(c.get_value("steuerung", "totzone", 0.18)), 0.05, 0.4)
		Controls.steer_sens = clampf(float(c.get_value("steuerung", "lenkung", 1.0)), 0.5, 1.6)
		Controls.mouse_cam = bool(c.get_value("steuerung", "mauskam", false))
		var ck: Variant = c.get_value("steuerung", "tasten", {})
		if ck is Dictionary:
			Controls.custom_keys = ck
		var cp: Variant = c.get_value("steuerung", "pad", {})
		if cp is Dictionary:
			Controls.custom_pad = cp.duplicate()
		Controls.apply_bindings()
		var ear := str(c.get_value("me", "mikrofon", "Default"))
		if ear != "Default" and ear in AudioServer.get_input_device_list():
			AudioServer.input_device = ear
		Arena.quality = clampi(int(c.get_value("me", "grafik", Arena.quality)), 0, 2)
		if c.get_value("me", "vollbild", false) and not OS.has_feature("mobile"):
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	Livery.load_all("user://lack.cfg")
	_graphics()


## Auflösung, Schatten und Kantenglättung nach Stufe. Handys rechnen das Bild immer etwas kleiner.
func _graphics() -> void:
	var q := Arena.quality
	Arena.lean = false
	var phone := OS.has_feature("mobile")
	var v := get_viewport()
	v.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if phone or RenderingServer.get_current_rendering_method() != "forward_plus" else Viewport.SCALING_3D_MODE_FSR
	v.scaling_3d_scale = [0.6, 0.8, 1.0][q]
	sharp = v.scaling_3d_scale
	if phone:
		# Zeilenzahl statt Anteil, damit hochauflösende Bildschirme nicht mehr kosten
		sharp = clampf([540.0, 720.0, 1080.0][q] / maxf(1.0, minf(DisplayServer.screen_get_size().x, DisplayServer.screen_get_size().y)), 0.3, 1.0)
		v.scaling_3d_scale = sharp
		Engine.max_fps = 60
	slow_t = 0.0
	calm_t = 0.0
	v.msaa_3d = Viewport.MSAA_2X if q == 2 else Viewport.MSAA_DISABLED
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	RenderingServer.directional_shadow_atlas_set_size(([1024, 1536, 2048] if phone else [1536, 2560, 4096])[q], true)


func _save() -> void:
	var c := ConfigFile.new()
	c.load(CFG)
	c.set_value("me", "favorites", favorites)
	c.set_value("me", "name", Net.me.name)
	c.set_value("me", "kind", Net.me.kind)
	c.set_value("me", "paint", Net.me.paint)
	c.set_value("me", "extra", Net.me.extra)
	for k in [["schrott", Garage.scrap], ["verbaut", Garage.spent], ["runden", Garage.rounds], ["siege", Garage.wins], ["abschuesse", Garage.kills], ["welle", Garage.best_wave], ["schaden", Garage.total_damage], ["kombo", Garage.best_combo], ["bosse", Garage.bosses_slain], ["arenen", Garage.arena_wins], ["wagen", Garage.car_rounds], ["meilensteine", Garage.unlocked]]:
		c.set_value("werkstatt", k[0], k[1])
	for i in Data.VEHICLES.size():
		c.set_value("ausbau", Data.VEHICLES[i].name, Garage.ups[i])
		c.set_value("abstimmung", Data.VEHICLES[i].name, Garage.tunes[i])
	if not Net.online or Net.is_host():
		for k in ["mode", "arena", "bots", "diff", "tuning", "back", "tod", "mutator"]:
			c.set_value("regeln", k, Net.settings.get(k))
	c.set_value("me", "hud_scale", Hud.hud_scale)
	c.set_value("me", "sprache", Lang.code)
	c.set_value("werkstatt", "aufgaben", Challenges.done)
	c.set_value("werkstatt", "rivale", Garage.rival)
	c.set_value("me", "volume", Sfx.volume)
	c.set_value("me", "music", Sfx.music)
	c.set_value("me", "stimmen", Voice.volume)
	c.set_value("me", "stumm", Voice.muted)
	c.set_value("me", "ptt", Voice.ptt)
	c.set_value("me", "gate", Voice.gate_scale)
	c.set_value("me", "mikrofon", AudioServer.input_device)
	c.set_value("me", "grafik", Arena.quality)
	c.set_value("me", "vollbild", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	c.set_value("steuerung", "vibration", Controls.vibration)
	c.set_value("steuerung", "totzone", Controls.deadzone)
	c.set_value("steuerung", "lenkung", Controls.steer_sens)
	c.set_value("steuerung", "mauskam", Controls.mouse_cam)
	c.set_value("steuerung", "tasten", Controls.custom_keys)
	c.set_value("steuerung", "pad", Controls.custom_pad)
	c.save(CFG)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		back()


## Eine Ebene zurück: Zurück-Taste am Handy, B am Controller, Esc an der Tastatur.
func back() -> void:
	if updater and is_instance_valid(updater.overlay):
		updater.go_back()
	elif is_instance_valid(photo):
		photo.close()
	elif is_instance_valid(talk_box):
		_talk_close()
	elif quit_back.is_valid():
		quit_back.call()
	elif game.active:
		_pause()
	elif is_instance_valid(workshop):
		workshop.back()
	elif page_back.is_valid():
		page_back.call()
	elif Net.online:
		# Nicht aus Versehen aus der Lobby fallen: erst zum Knopf springen, dann gehen
		if is_instance_valid(leave_button) and not leave_button.has_focus():
			leave_button.grab_focus()
		else:
			Net.leave()
	elif not at_home:
		_home()
	else:
		_ask_quit()


## Rückfrage vor dem Beenden, damit ein falscher Druck niemanden aus der Partie wirft.
func _ask_quit() -> void:
	var box := _dialog("SPIEL BEENDEN?")
	var note := ""
	if Net.online:
		note = "Du verlässt damit auch die Runde deiner Mitspieler."
		if Net.is_host():
			note = "Du bist Gastgeber: Die Runde endet für alle."
	elif game.active:
		note = "Die laufende Runde geht verloren."
	if note != "":
		var l := Ui.label(note, 17, Ui.MUTED)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(l)
	quit_back = func() -> void:
		quit_back = Callable()
		popup.queue_free()
		popup = null
		if game.active:
			_pause()
		elif is_instance_valid(quit_button):
			quit_button.grab_focus()
	var stay := Ui.button("Weiterspielen", func() -> void: quit_back.call())
	box.add_child(stay)
	box.add_child(Ui.button("Beenden", _quit_app))
	_focus(stay)


func _quit_app() -> void:
	_save()
	if Net.online:
		# Den Mitspielern noch Bescheid geben, statt sie auf eine Zeitüberschreitung warten zu lassen
		Net.leave()
		await get_tree().create_timer(0.3).timeout
	get_tree().quit()


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_F11:
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		_save()


func _process(dt: float) -> void:
	if is_instance_valid(model):
		if not (is_instance_valid(workshop) and workshop.holding()):
			turn += dt * 0.35
		model.rotation.y = turn
	if is_instance_valid(stage_cam):
		var t := Time.get_ticks_msec() * 0.0002
		# In der Lobby stehen links und rechts Tafeln: der Wagen rückt nach hinten in die Mitte
		cam_shift = lerpf(cam_shift, 1.0 if is_instance_valid(lobby_list) and not is_instance_valid(workshop) else 0.0, 1.0 - exp(-4.0 * dt))
		if is_instance_valid(workshop):
			workshop.frame(stage_cam, dt)
			return_camera = true
		elif return_camera:
			stage_cam.fov = 42
			return_camera = false
		if not is_instance_valid(workshop):
			stage_cam.h_offset = lerpf(-1.75, 0.15, cam_shift)
			stage_cam.look_at_from_position(Vector3(0.6 + sin(t) * 0.35, 1.1 + sin(t * 1.7) * 0.08 + cam_shift * 0.6, -10.4 - cam_shift * 8.0), Vector3(0.6 * (1.0 - cam_shift), -1.05 + cam_shift * 0.9, 0))
	_lift_for_keyboard()
	_drop_hosts()
	if game.active:
		_adapt(dt)


## Hält die 60 Bilder: Wird es zäh, sinkt die Auflösung in kleinen Schritten, nach ruhigen Phasen steigt sie wieder.
func _adapt(dt: float) -> void:
	var v := get_viewport()
	var fps := Engine.get_frames_per_second()
	# Bildschirme mit 50 oder 30 Hz liefern nie 60 Bilder, das ist kein Ruckeln
	var hz := DisplayServer.screen_get_refresh_rate()
	var goal := minf(60.0, hz) if hz > 1.0 else 60.0
	slow_t = slow_t + dt if fps < goal * 0.92 else maxf(0.0, slow_t - dt)
	calm_t = calm_t + dt if fps >= goal * 0.98 else 0.0
	var e := v.find_world_3d().environment
	if slow_t > 0.9 and e and (e.ssil_enabled or e.ssr_enabled):
		# Erst die teuren Lichteffekte weglassen, ein scharfes Bild ist mehr wert
		slow_t = 0.0
		Arena.lean = true
		e.ssil_enabled = false
		e.ssr_enabled = false
		return
	var least := 0.55 if OS.has_feature("mobile") else 0.75
	if slow_t > 0.9 and v.scaling_3d_scale > sharp * (least + 0.01):
		slow_t = 0.0
		settle = minf(settle * 2.0, 120.0)
		v.scaling_3d_scale = maxf(sharp * least, v.scaling_3d_scale - sharp * 0.08)
	elif calm_t > settle and v.scaling_3d_scale < sharp:
		calm_t = 0.0
		v.scaling_3d_scale = minf(sharp, v.scaling_3d_scale + sharp * 0.08)


## Auf dem Handy die Seite hochschieben, wenn die Bildschirmtastatur das Eingabefeld verdeckt.
func _lift_for_keyboard() -> void:
	var up := 0.0
	var f := get_viewport().gui_get_focus_owner()
	var keys := DisplayServer.virtual_keyboard_get_height() if OS.has_feature("mobile") else 0
	var root: Control = talk_box if is_instance_valid(talk_box) else screen
	if not is_instance_valid(root):
		return
	if keys > 0 and f is LineEdit:
		var view := get_viewport().get_visible_rect().size.y
		var free := view * (1.0 - float(keys) / maxf(1.0, DisplayServer.window_get_size().y))
		up = maxf(0.0, f.get_global_rect().end.y - root.position.y + 12.0 - free)
	root.position.y = lerpf(root.position.y, -up, 0.3)


# --- Bausteine ---------------------------------------------------------------

## Neue Seite: links eine Blechtafel, rechts bleibt Platz für Wagen, Chat und Wagenkarte.
func _page(width := 440, card := true, place := "hof") -> VBoxContainer:
	if is_instance_valid(screen):
		screen.queue_free()
	if is_instance_valid(popup):
		popup.queue_free()
	lobby_list = null
	ready_button = null
	chat_text = null
	hosts_box = null
	status = null
	info = null
	invite = null
	fresh_card = Callable()
	flip_car = Callable()
	page_back = Callable()
	quit_back = Callable()
	leave_button = null
	at_home = false
	Voice.testing = false
	if is_instance_valid(workshop):
		workshop.free()
	workshop = null
	Net.stop_search()
	Sfx.play_music("menue")
	screen = Control.new()
	screen.theme = Ui.theme()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(screen)
	var inset := Ui.notch(screen)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 28 + inset.x
	panel.offset_top = 22
	panel.offset_bottom = -22
	screen.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = width
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 9)
	panel.add_child(box)
	_stage(place)
	if card:
		_car_card(inset.y)
	var keys := [["A", Lang.t("Wählen")], ["B", Lang.t("Zurück")]]
	if card or place == "halle":
		keys.append([Controls.pad_name(["btn", JOY_BUTTON_LEFT_SHOULDER]) + " " + Controls.pad_name(["btn", JOY_BUTTON_RIGHT_SHOULDER]), Lang.t("Wagen")])
	var hint := pad.hint(keys)
	screen.add_child(hint)
	var place_hint := func() -> void: hint.position = Vector2(panel.get_rect().end.x + 14, screen.size.y - 28 - hint.custom_minimum_size.y)
	panel.resized.connect(place_hint)
	place_hint.call_deferred()
	return box


func _head(box: Container, text: String, size := 46) -> void:
	var l := Ui.title(text, size)
	box.add_child(l)
	box.add_child(Ui.stripes())


func _focus(c: Control) -> void:
	c.grab_focus.call_deferred()


func _option(box: Container, title: String, names: Array, index: int, changed: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	var l := Ui.label(title, 18, Ui.MUTED)
	l.custom_minimum_size.x = 120
	row.add_child(l)
	var o := OptionButton.new()
	for n in names:
		o.add_item(Lang.t(str(n)))
	o.select(index)
	o.custom_minimum_size = Vector2(0, 48)
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.item_selected.connect(changed)
	row.add_child(o)
	box.add_child(row)
	return o


## Bühne hinter dem Menü: der gewählte Wagen am Rand des Schrottplatzes.
func _stage(place := "hof") -> void:
	if is_instance_valid(stage):
		if stage_place == place:
			return
		stage.free()
	stage_place = place
	stage = Node3D.new()
	add_child(stage)
	if place == "halle":
		Workshop.furnish(stage)
		_stage_camera()
		return
	stage.add_child(Arena.environment())
	Fx.set_dim(1.0)
	var sun := Arena.sunlight()
	sun.rotation_degrees = Vector3(-24, 205, 0)
	stage.add_child(sun)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(400, 400)
	floor_mesh.subdivide_width = 8
	floor_mesh.subdivide_depth = 8
	floor_mesh.material = Arena.sand(Color("b08a62"))
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	ground.position.y = -1.32
	stage.add_child(ground)
	var y := -1.3
	for p in [["fahrbahn", Vector3(0.5, y + 0.03, 2), 8.0, {}], ["fahrbahn_bruch", Vector3(2.2, y + 0.02, 14), 8.0, {}], ["schrottstapel", Vector3(7.8, y, 6.5), 24.0, {"lack": "2f6f8f", "lack2": "a8321f"}], ["schrottstapel2", Vector3(8.6, y, 11.5), -12.0, {"lack": "3f7a58", "lack2": "d8d2c2"}],
			["feuertonne", Vector3(5.0, y, 3.2), 0.0, {}], ["reifenstapel", Vector3(-4.6, y, 5.2), 50.0, {}], ["kolonne", Vector3(-26, y, 62), 30.0, {"lack": "7a7c76", "lack2": "8f3a22"}], ["tank", Vector3(-44, y, 64), 0.0, {"lack": "8a7f6c", "lack2": "7c3a24"}],
			["mast", Vector3(20, y, 52), 35.0, {}], ["wachturm", Vector3(-13, y, 26), 160.0, {}], ["barrikade", Vector3(-7.5, y, 11), 30.0, {"lack": "6a6f62", "lack2": "7c3a24"}], ["nadel0", Vector3(30, y - 0.5, 70), 0.0, {}]]:
		stage.add_child(Models.node(p[0], MeshKit.at(p[1], Vector3(0, p[2], 0)), p[3]))
	var f := Fx.flame(0.55, 16)
	f.position = Vector3(5.0, y + 1.05, 3.2)
	stage.add_child(f)
	var far := Fx.flame(3.4, 30)
	far.position = Vector3(-26, y, 62) + Vector3(-3.1, 27.2, -2.4).rotated(Vector3.UP, deg_to_rad(30))
	stage.add_child(far)
	var l := OmniLight3D.new()
	l.light_color = Color("ff8a3a")
	l.light_energy = 3.0
	l.omni_range = 9.0
	l.position = Vector3(4.4, 0.6, 2.4)
	stage.add_child(l)
	_stage_camera()


func _stage_camera() -> void:
	stage_cam = Camera3D.new()
	stage_cam.fov = 42
	# Der Wagen steht rechts neben der Tafel
	stage_cam.h_offset = -1.75
	stage.add_child(stage_cam)
	stage_cam.make_current()
	_show_model()


func _show_model() -> void:
	if is_instance_valid(model):
		model.queue_free()
	if not is_instance_valid(stage):
		return
	var k: int = Net.me.kind
	built = VehicleBuilder.build(k, Net.me.paint, Net.me.extra, Garage.ups[k], Livery.skins[k], Livery.arts[k])
	model = built.root
	model.rotation.y = turn
	stage.add_child(model)
	model.position.y = Data.VEHICLES[Net.me.kind].size.y * 0.5 + 0.1 + VehicleBuilder.WHEELS[Net.me.kind][0] - (1.24 if stage_place == "halle" else 1.27)
	if is_instance_valid(workshop):
		workshop.new_model()


## Wagenkarte unten rechts: blättern, Werte, Spezialwaffe.
func _car_card(right: float) -> void:
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.offset_right = -28 - right
	p.offset_bottom = -22
	screen.add_child(p)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 396
	box.add_theme_constant_override("separation", 6)
	p.add_child(box)
	var row := HBoxContainer.new()
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", -4)
	var name_label := Ui.label("", 28, Ui.AMBER)
	var crew := Ui.label("", 15, Ui.MUTED)
	for l in [name_label, crew]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mid.add_child(l)
	var flip := func(by: int) -> void:
		Net.me.kind = posmod(Net.me.kind + by, Data.VEHICLES.size())
		fresh_card.call()
		_show_model()
		_save()
		Net.changed_me()
	flip_car = flip
	row.add_child(Ui.button("◀", flip.bind(-1), 56))
	row.add_child(mid)
	row.add_child(Ui.button("▶", flip.bind(1), 56))
	box.add_child(row)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	var bars := {}
	for s in [["speed", "Tempo"], ["accel", "Antritt"], ["armor", "Panzerung"], ["handling", "Lenkung"]]:
		grid.add_child(Ui.label(s[1], 15, Ui.MUTED))
		var b := ProgressBar.new()
		b.max_value = 10
		b.show_percentage = false
		b.custom_minimum_size = Vector2(96, 13)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(b)
		bars[s[0]] = b
	box.add_child(grid)
	var sp := HBoxContainer.new()
	sp.add_theme_constant_override("separation", 10)
	var ic := Ui.icon("schwarm", 34, Ui.AMBER)
	var text := Ui.label("", 15, Ui.SAND)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(350, 62)
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sp.add_child(ic)
	sp.add_child(text)
	box.add_child(sp)
	var favorites_row := HBoxContainer.new()
	box.add_child(favorites_row)
	# Leerer Platz: antippen merkt den Wagen. Belegter Platz: holt ihn, noch einmal gibt den Platz frei.
	var now_set := func() -> Dictionary:
		var k: int = Net.me.kind
		return {"kind": k, "paint": Net.me.paint, "extra": Net.me.extra, "tune": Garage.tunes[k], "livery": Livery.active_slot[k]}
	var stars: Array[Button] = []
	for slot in 3:
		var star := Ui.button("", func() -> void:
			var saved: Dictionary = favorites[slot]
			if saved.is_empty():
				favorites[slot] = now_set.call()
			elif saved == now_set.call():
				favorites[slot] = {}
			else:
				var k := clampi(int(saved.get("kind", 0)), 0, Data.VEHICLES.size() - 1)
				Net.me.kind = k
				var paint := clampi(int(saved.get("paint", 0)), 0, Garage.PAINTS.size() - 1)
				var extra := clampi(int(saved.get("extra", 0)), 0, Garage.EXTRAS.size() - 1)
				Net.me.paint = paint if Garage.open(Garage.PAINTS, paint) else 0
				Net.me.extra = extra if Garage.open(Garage.EXTRAS, extra) else 0
				Garage.tunes[k] = clampi(int(saved.get("tune", 0)), 0, Data.TUNES.size() - 1)
				Livery.select_slot(k, int(saved.get("livery", 0)))
				_show_model()
			fresh_card.call()
			_save()
			Net.changed_me())
		star.custom_minimum_size = Vector2(0, 44)
		star.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		star.clip_text = true
		star.add_theme_font_size_override("font_size", 16)
		favorites_row.add_child(star)
		stars.append(star)
	fresh_card = func() -> void:
		var d: Dictionary = Data.VEHICLES[Net.me.kind]
		name_label.text = d.name.to_upper()
		crew.text = "%s · %s" % [Lang.t(d.crew), Lang.t(d.special)]
		ic.texture = Data.icon(d.icon)
		text.text = Lang.t(d.text)
		for k in bars:
			bars[k].value = d[k]
		for i in stars.size():
			var saved: Dictionary = favorites[i]
			stars[i].text = "+ " + Lang.t("merken") if saved.is_empty() else "★ " + str(Data.VEHICLES[clampi(int(saved.get("kind", 0)), 0, Data.VEHICLES.size() - 1)].name)
			stars[i].modulate = Color.WHITE if saved.is_empty() or saved != now_set.call() else Color(1.35, 1.1, 0.7)
	fresh_card.call()


# --- Seiten ------------------------------------------------------------------

func _home() -> void:
	var box := _page()
	box.add_theme_constant_override("separation", 6)
	at_home = true
	var logo := TextureRect.new()
	logo.texture = load("res://assets/ui/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	logo.custom_minimum_size = Vector2(300, 112)
	box.add_child(logo)
	box.add_child(Ui.stripes())
	var l := Ui.label("Der Sprit ist knapp, die Straße gehört dem Letzten, der noch fährt.", 16, Ui.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	box.add_child(_gap(4))
	var b := Ui.button("Gegen die KI", _solo, 0, "wut")
	var btns: Array[Button] = [
		b,
		Ui.button("Herausforderungen", _challenges, 0, "stern"),
		Ui.button("Netzwerkspiel", _network, 0, "krone"),
		Ui.button("Werkstatt", _workshop, 0, "reparatur"),
		Ui.button("Karriere & Arsenal", _handbook, 0, "rakete"),
		Ui.button("Einstellungen", _options, 0, "lader"),
	]
	quit_button = Ui.button("Spiel beenden", _ask_quit)
	btns.append(quit_button)
	for btn: Button in btns:
		btn.custom_minimum_size.y = 48
		box.add_child(btn)
	box.add_child(_gap(4))
	box.add_child(Ui.label("Version " + ReleaseUpdater.version(), 14, Ui.MUTED))
	_nickname()
	_focus(b)


## Spitzname oben rechts im Hauptmenü, gilt für Anzeige und Mehrspieler
func _nickname() -> void:
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.offset_right = -28 - Ui.notch(screen).y
	p.offset_top = 22
	screen.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	p.add_child(row)
	row.add_child(Ui.label("Spitzname", 17, Ui.MUTED))
	var name_edit := LineEdit.new()
	name_edit.name = "Spitzname"
	name_edit.text = "" if Net.me.name == "Spieler" else str(Net.me.name)
	name_edit.placeholder_text = "Hier eintippen"
	name_edit.max_length = 16
	name_edit.custom_minimum_size.x = 220
	name_edit.text_changed.connect(func(t: String) -> void:
		Net.me.name = t.strip_edges() if not t.strip_edges().is_empty() else "Spieler"
		_save())
	name_edit.text_submitted.connect(func(_t: String) -> void: name_edit.release_focus())
	row.add_child(name_edit)


func _challenges() -> void:
	var box := _page(640, false)
	_head(box, "HERAUSFORDERUNGEN", 42)
	Menus.challenges(self, box)


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


func _workshop() -> void:
	var box := _page(474, false, "halle")
	workshop = Workshop.new()
	workshop.main = self
	screen.add_child(workshop)
	workshop.open(box)


func _match_options(box: Container, bots_text: String) -> void:
	var modes := Data.MODES.keys()
	var place := box
	var lobby := box.has_meta("lobby")
	if lobby:
		# In der Lobby zählt jede Zeile, dort gehört der Platz den Spielern
		place = HBoxContainer.new()
		place.add_theme_constant_override("separation", 8)
		box.add_child(place)
	var later := []  # Liste, weil Lambdas Zuweisungen von außen nicht sehen
	var fits := func() -> void:
		# Leiter läuft immer weiter, Überfall belebt zur nächsten Welle, Zielmodi haben Zeitlimit
		var free: bool = Net.settings.mode in ["gefecht", "banden", "zone", "kanister", "konvoi", "kopfgeld"]
		later[0].disabled = not free
		later[0].modulate.a = 1.0 if free else 0.4
	var kind := _option(place, "Modus", Data.MODES.values(), modes.find(Net.settings.mode), func(i: int) -> void:
		Net.settings.mode = modes[i]
		fits.call()
		_keep_rules())
	var where := _option(place, "Arena", ["Zufall"] + Data.ARENAS.map(func(a: Dictionary) -> String: return a.name), Net.settings.arena + 1, func(i: int) -> void:
		Net.settings.arena = i - 1
		_keep_rules())
	var slim := func(o: OptionButton) -> void:
		o.get_parent().get_child(0).hide()
		o.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		o.clip_text = true
		o.add_theme_font_size_override("font_size", 15)
		o.custom_minimum_size.y = 42
	if lobby:
		slim.call(kind)
		slim.call(where)
		kind.get_parent().size_flags_stretch_ratio = 1.15
		where.set_item_text(0, "Arena: Zufall")
	# KI-Zahl und Stärke teilen sich eine Zeile
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var left := HBoxContainer.new()
	row.add_child(left)
	var many := _option(left, bots_text, range(0, 8), Net.settings.bots, func(i: int) -> void:
		Net.settings.bots = i
		_keep_rules())
	many.custom_minimum_size.x = 84
	var right := HBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	var strength := _option(right, "", ["Leicht", "Normal", "Hart"], Net.settings.diff, func(i: int) -> void:
		Net.settings.diff = i
		_keep_rules())
	strength.get_parent().get_child(0).hide()
	MenuPad.pair.call_deferred(many, strength)
	strength.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var waits := Data.COMEBACK.keys()
	var again := func(i: int) -> void:
		Net.settings.back = waits[i]
		_keep_rules()
	if lobby:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 8)
		box.add_child(pair)
		var tuned := _option(pair, "Ausbau", ["Ausbau zählt", "Alle Wagen gleich"], 0 if Net.settings.get("tuning", true) else 1, func(i: int) -> void:
			Net.settings.tuning = i == 0
			_keep_rules())
		var back := _option(pair, "Nach K.o.", waits.map(func(m: int) -> String: return "K.o.: weiter, %d Min." % m if m > 0 else "K.o.: zuschauen"), maxi(0, waits.find(Net.settings.back)), again)
		slim.call(tuned)
		slim.call(back)
		back.get_parent().size_flags_stretch_ratio = 1.15
		later.append(back)
		var extra_row := HBoxContainer.new()
		extra_row.add_theme_constant_override("separation", 8)
		box.add_child(extra_row)
		var tod_opt := _option(extra_row, "Tageszeit", Data.TIMES, clampi(int(Net.settings.get("tod", 0)), 0, Data.TIMES.size() - 1), func(i: int) -> void:
			Net.settings.tod = i
			_keep_rules())
		var mut_opt := _option(extra_row, "Mutator", Data.MUTATORS.map(func(m: Dictionary) -> String: return m.name), clampi(int(Net.settings.get("mutator", 0)), 0, Data.MUTATORS.size() - 1), func(i: int) -> void:
			Net.settings.mutator = i
			_keep_rules())
		slim.call(tod_opt)
		slim.call(mut_opt)
		mut_opt.set_item_text(0, Lang.t("Mutator") + ": " + Lang.t("Aus"))
	else:
		later.append(_option(box, "Totalschaden", Data.COMEBACK.values(), maxi(0, waits.find(Net.settings.back)), again))
		_option(box, "Tageszeit", Data.TIMES, clampi(int(Net.settings.get("tod", 0)), 0, Data.TIMES.size() - 1), func(i: int) -> void:
			Net.settings.tod = i
			_keep_rules())
		_option(box, "Mutator", Data.MUTATORS.map(func(m: Dictionary) -> String: return m.name), clampi(int(Net.settings.get("mutator", 0)), 0, Data.MUTATORS.size() - 1), func(i: int) -> void:
			Net.settings.mutator = i
			_keep_rules())
	fits.call()


## Regeln an die Mitspieler geben und für das nächste Mal merken.
func _keep_rules() -> void:
	Net.push_settings()
	_save()
	if is_instance_valid(screen) and screen.has_meta("regeln"):
		screen.get_meta("regeln").call()


func _solo() -> void:
	var box := _page()
	box.add_theme_constant_override("separation", 7)
	_head(box, "GEGEN DIE KI")
	_match_options(box, "KI-Fahrer")
	Menus.rules_card(screen)
	box.add_child(_gap(2))
	var b := Ui.button("Motor an!", func() -> void:
		Net.cup_active = false
		Net.start_match(), 0, "flamme")
	box.add_child(b)
	box.add_child(Ui.button("3-Runden-Pokal", Net.start_cup, 0, "krone"))
	box.add_child(Ui.button("Zurück", _home))
	_focus(b)


func _network() -> void:
	var box := _page()
	_head(box, "NETZWERK")
	box.add_child(Ui.label("Windows, Linux und Android fahren zusammen, daheim oder übers Internet.", 15, Ui.MUTED))
	var row0 := HBoxContainer.new()
	var nl := Ui.label("Dein Name", 18, Ui.MUTED)
	nl.custom_minimum_size.x = 120
	row0.add_child(nl)
	var name_edit := LineEdit.new()
	name_edit.text = Net.me.name
	name_edit.max_length = 16
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_changed.connect(func(t: String) -> void:
		Net.me.name = t if not t.strip_edges().is_empty() else "Spieler"
		_save())
	row0.add_child(name_edit)
	box.add_child(row0)
	var b := Ui.button("Spiel eröffnen", func() -> void:
		var err := Net.host()
		if err.is_empty():
			_lobby()
		else:
			status.text = err, 0, "krone")
	box.add_child(b)
	box.add_child(Ui.label("Gefundene Spiele", 18, Ui.AMBER))
	hosts = {}
	hosts_box = VBoxContainer.new()
	hosts_box.custom_minimum_size.y = 60
	hosts_box.add_child(Ui.label("Suche läuft ...", 16, Ui.MUTED))
	box.add_child(hosts_box)
	var row := HBoxContainer.new()
	var ip := LineEdit.new()
	ip.placeholder_text = "Einladungscode oder Adresse"
	ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip.text_submitted.connect(func(t: String) -> void: _join(t))
	row.add_child(ip)
	row.add_child(Ui.button("Beitreten", func() -> void: _join(ip.text), 120))
	box.add_child(row)
	status = Ui.label("", 16, Ui.RUST)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status)
	box.add_child(Ui.button("Zurück", _home))
	Net.start_search()
	_focus(b)


func _found(h: Dictionary) -> void:
	if not is_instance_valid(hosts_box):
		return
	var key: Variant = h.id if h.id else h.ip
	if hosts.has(key):
		var known: Dictionary = hosts[key]
		known.seen = Time.get_ticks_msec()
		if not h.ip in known.ips:
			known.ips.append(h.ip)
		if is_instance_valid(known.button):
			known.button.text = "%s  ·  %d dabei" % [h.name, h.n]
		return
	if hosts.is_empty():
		for c in hosts_box.get_children():
			c.queue_free()
	var ips: Array = [h.ip]
	var b := Ui.button("%s  ·  %d dabei" % [h.name, h.n], func() -> void: _join(ips[0], ips), 0, "ok")
	hosts[key] = {"ips": ips, "button": b, "seen": Time.get_ticks_msec()}
	hosts_box.add_child(b)


## Wer nicht mehr antwortet, verschwindet aus der Liste.
func _drop_hosts() -> void:
	if not is_instance_valid(hosts_box):
		return
	for key in hosts.keys():
		if Time.get_ticks_msec() - hosts[key].seen > 6000:
			if is_instance_valid(hosts[key].button):
				hosts[key].button.queue_free()
			hosts.erase(key)
			if hosts.is_empty():
				hosts_box.add_child(Ui.label("Suche läuft …", 16, Ui.MUTED))


func _join(address: String, others := []) -> void:
	if address.strip_edges().is_empty():
		status.text = "Bitte einen Einladungscode oder eine Adresse eingeben."
		return
	var err := Net.join(address, others)
	if err.is_empty():
		_lobby()
	else:
		status.text = err


func _lobby() -> void:
	var box := _page()
	_head(box, "LOBBY")
	if Net.is_host():
		invite = VBoxContainer.new()
		invite.add_theme_constant_override("separation", 4)
		box.add_child(invite)
		_fill_invite()
	lobby_list = VBoxContainer.new()
	lobby_list.add_theme_constant_override("separation", 4)
	lobby_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var roll := ScrollContainer.new()
	roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.add_child(lobby_list)
	box.add_child(roll)
	var b: Button
	if Net.is_host():
		box.set_meta("lobby", true)
		_match_options(box, "KI dazu")
		var go_row := HBoxContainer.new()
		go_row.add_theme_constant_override("separation", 8)
		b = Ui.button("Spiel starten", func() -> void:
			Net.cup_active = false
			Net.start_match(), 0, "flamme")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cup_b := Ui.button("3er-Pokal", Net.start_cup, 0, "krone")
		cup_b.custom_minimum_size.x = 148
		cup_b.add_theme_font_size_override("font_size", 17)
		go_row.add_child(b)
		go_row.add_child(cup_b)
		box.add_child(go_row)
		MenuPad.pair(b, cup_b)
	else:
		info = Ui.label("", 16, Ui.MUTED)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(info)
		b = Ui.button("Bereit", func() -> void:
			Net.me.ready = not Net.me.ready
			Net.changed_me(), 0, "ok")
		ready_button = b
		box.add_child(b)
	var low := HBoxContainer.new()
	low.add_theme_constant_override("separation", 10)
	for q in [["Werkstatt", _workshop, "reparatur"], ["Verlassen", func() -> void: Net.leave(), ""]]:
		var x := Ui.button(q[0], q[1], 0, q[2])
		x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		low.add_child(x)
		leave_button = x
	box.add_child(low)
	MenuPad.pair(low.get_child(0), low.get_child(1), b)
	_chat_panel()
	_focus(b)
	_fill_lobby()


## Zeile unter der Überschrift: Adresse im Heimnetz und auf Wunsch der Einladungscode fürs Internet.
func _fill_invite() -> void:
	if not is_instance_valid(invite):
		return
	for c in invite.get_children():
		c.queue_free()
	var net := Net.internet
	var row := HBoxContainer.new()
	invite.add_child(row)
	var a := Net.addresses()
	var home := Ui.label("Im Heimnetz: " + (a[0] if not a.is_empty() else "kein Netz gefunden"), 16, Ui.MUTED)
	home.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(home)
	if net.state in [Online.OFF, Online.FAILED]:
		var b := Ui.button("Internet öffnen" if net.state == Online.OFF else "Nochmal", net.open)
		b.custom_minimum_size.y = 40
		b.add_theme_font_size_override("font_size", 16)
		row.add_child(b)
	elif net.state == Online.ASKING:
		row.add_child(Ui.label("Router wird gefragt …", 16, Ui.AMBER))
	else:
		var line := HBoxContainer.new()
		invite.add_child(line)
		var code := Ui.label(net.code, 24, Ui.AMBER)
		code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(code)
		var copy: Button
		copy = Ui.button("Kopieren", func() -> void:
			DisplayServer.clipboard_set(net.code)
			copy.text = "Kopiert")
		copy.custom_minimum_size.y = 40
		copy.add_theme_font_size_override("font_size", 16)
		line.add_child(copy)
	var hint := net.note
	if net.state == Online.OPEN:
		hint = "Nur an Freunde geben, der Code enthält deine Internetadresse. Er gilt, solange die Lobby offen ist."
	if not hint.is_empty():
		var l := Ui.label(hint, 14, Ui.MUTED if net.state == Online.OPEN else Ui.RUST.lightened(0.2))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 430
		invite.add_child(l)


## Chat oben rechts: Verlauf, Eingabezeile, dazu Kurztexte für Controller und Touch.
func _chat_panel() -> void:
	var inset := Ui.notch(screen)
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.offset_right = -28 - inset.y
	p.offset_top = 22
	screen.add_child(p)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 396
	box.add_theme_constant_override("separation", 6)
	p.add_child(box)
	var top := HBoxContainer.new()
	top.add_child(Ui.icon("chat", 24, Ui.AMBER))
	top.add_child(Ui.label(" Chat", 20, Ui.AMBER))
	_mic(top)
	box.add_child(top)
	chat_text = RichTextLabel.new()
	chat_text.custom_minimum_size.y = 172
	chat_text.scroll_following = true
	chat_text.add_theme_font_size_override("normal_font_size", 17)
	box.add_child(chat_text)
	for m in Net.chat_log:
		_chatted(m.who, m.text, m.id)
	var row := HBoxContainer.new()
	var edit := LineEdit.new()
	edit.placeholder_text = "Nachricht schreiben"
	edit.max_length = 120
	edit.keep_editing_on_text_submit = true
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var send := func(_t := "") -> void:
		Net.chat(edit.text)
		edit.clear()
	edit.text_submitted.connect(send)
	row.add_child(edit)
	row.add_child(Ui.button("▶", send, 54))
	box.add_child(row)
	box.add_child(_quick(func(t: String) -> void: Net.chat(t)))


func _quick(say: Callable) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 3
	for t in Net.QUICK:
		var b := Ui.button(t, say.bind(t))
		b.custom_minimum_size = Vector2(128, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 15)
		g.add_child(b)
	return g


func _chatted(who: String, text: String, id: int) -> void:
	if not is_instance_valid(chat_text):
		return
	if id == 0:
		chat_text.push_color(Ui.MUTED)
		chat_text.add_text(text + "\n")
	else:
		chat_text.push_color(Ui.AMBER if id == Net.my_id() else Color("8fd4ff"))
		chat_text.add_text(who + ": ")
		chat_text.pop()
		chat_text.push_color(Ui.SAND)
		chat_text.add_text(text + "\n")
		if id != Net.my_id():
			Sfx.ui("nachricht", -8.0)
	chat_text.pop()


## Lautsprecher vor dem Namen: leuchtet beim Sprechen, Antippen schaltet diesen Mitspieler stumm.
func _ear(id: int) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_ALL if id != Net.my_id() else Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(30, 30)
	b.tooltip_text = "Eigenes Mikrofon" if id == Net.my_id() else "Mitspieler stumm schalten"
	b.pressed.connect(func() -> void:
		if id == Net.my_id():
			Voice.toggle()
		else:
			Voice.silence(id))
	b.draw.connect(func() -> void:
		var own := id == Net.my_id()
		var off: bool = Voice.muted or Voice.state == Voice.DENIED if own else Voice.silenced.get(id, false)
		var icon := ("mikro_aus" if off else "mikro") if own else ("leise" if off else "laut")
		var col := Ui.RUST if off else (Ui.GREEN if Voice.speaks(id) else Color(Ui.SAND, 0.4))
		b.draw_texture_rect(Data.icon(icon), Rect2(b.size * 0.5 - Vector2(11, 11), Vector2(22, 22)), false, col))
	var t := Timer.new()
	t.wait_time = 0.1
	t.autostart = true
	t.timeout.connect(b.queue_redraw)
	b.add_child(t)
	return b


## Knopf für das eigene Mikrofon mit Klartext.
func _mic(row: HBoxContainer) -> void:
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	var b := Ui.button("", Voice.toggle, 0, "mikro")
	b.custom_minimum_size.y = 38
	b.add_theme_font_size_override("font_size", 15)
	var fresh := func() -> void:
		b.text = "Mikro stumm" if Voice.muted else {Voice.DENIED: "Mikro nicht erlaubt", Voice.ASKING: "Mikro erlauben?"}.get(Voice.state, "Mikro an")
		b.icon = Data.icon("mikro_aus" if Voice.muted or Voice.state == Voice.DENIED else "mikro")
		b.modulate = Color(1.0, 0.72, 0.62) if Voice.muted else Color.WHITE
	fresh.call()
	Voice.changed.connect(fresh)
	b.tree_exiting.connect(func() -> void: Voice.changed.disconnect(fresh))
	b.pressed.connect(_save)
	row.add_child(b)


func _fill_lobby() -> void:
	if not is_instance_valid(lobby_list):
		return
	for c in lobby_list.get_children():
		c.queue_free()
	if Net.players.is_empty():
		lobby_list.add_child(Ui.label("Verbinde ...", 18, Ui.MUTED))
	for id in Net.players:
		var p: Dictionary = Net.players[id]
		var plate := PanelContainer.new()
		plate.add_theme_stylebox_override("panel", Ui.plate(Color("241f1a"), Ui.AMBER if id == Net.my_id() else Color("5a5145"), false, 9))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		plate.add_child(row)
		row.add_child(Ui.icon(p.sys, 22, Ui.MUTED))
		var n := Ui.label(p.name, 19, Ui.SAND)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(_ear(id))
		row.add_child(n)
		if Net.settings.mode in ["banden", "konvoi"]:
			var t_idx: int = int(p.get("team", 0))
			var t_col := Ui.AMBER if t_idx == 0 else Color("58c4ff")
			var t_lbl: String = (["Angriff", "Eskorte"][t_idx]) if Net.settings.mode == "konvoi" else Net.GANGS[t_idx].substr(0, 6)
			if id == Net.my_id():
				var tb := Ui.button(t_lbl, func() -> void:
					Net.me.team = 1 - int(Net.me.get("team", 0))
					Net.changed_me())
				tb.custom_minimum_size = Vector2(78, 30)
				tb.add_theme_font_size_override("font_size", 13)
				tb.add_theme_color_override("font_color", t_col)
				row.add_child(tb)
			else:
				row.add_child(Ui.label(t_lbl, 14, t_col))
		if p.get("shop", false):
			row.add_child(Ui.icon("pinsel", 16, Ui.AMBER))
		row.add_child(Ui.label(Data.VEHICLES[p.kind].name, 16, Ui.MUTED))
		var built_up := Garage.total(p.get("ups", []))
		if built_up > 0:
			row.add_child(Ui.icon("reparatur", 16, Ui.AMBER))
			row.add_child(Ui.label(str(built_up), 16, Ui.AMBER if Net.settings.get("tuning", true) else Ui.MUTED))
		if Net.is_host() and id != 1 and Net.pings.has(id):
			row.add_child(Ui.label("%dms" % Net.pings[id], 13, Ui.MUTED))
		row.add_child(Ui.icon("krone" if id == 1 else "ok", 22, Ui.AMBER if id == 1 else (Ui.GREEN if p.ready else Color(1, 1, 1, 0.12))))
		if Net.is_host() and id != 1 and not is_instance_valid(workshop):
			var kb := Ui.button("✕", func() -> void: Net.kick(id), 34)
			kb.custom_minimum_size = Vector2(34, 30)
			kb.add_theme_font_size_override("font_size", 14)
			kb.tooltip_text = "Aus Lobby entfernen"
			row.add_child(kb)
		lobby_list.add_child(plate)
	if is_instance_valid(info):
		var place: int = Net.settings.get("arena", -1)
		var mut_i: int = clampi(int(Net.settings.get("mutator", 0)), 0, Data.MUTATORS.size() - 1)
		var mut_s := (" · " + Lang.t(Data.MUTATORS[mut_i].name)) if mut_i > 0 else ""
		info.text = "%s, %s, %d %s%s%s." % [Lang.t(Data.MODES[Net.settings.mode]), Lang.t("Arena: Zufall") if place < 0 else Lang.t(Data.ARENAS[place].name), Net.settings.bots, Lang.t("KI-Fahrer"), "" if Net.settings.get("tuning", true) else (", " + Lang.t("Alle Wagen gleich")), mut_s]
		if Net.settings.mode in ["gefecht", "banden"]:
			info.text += " %s: %s." % [Lang.t("Totalschaden"), Lang.t(Data.COMEBACK.get(int(Net.settings.get("back", 0)), "Zuschauen")).to_lower()]
	if is_instance_valid(ready_button):
		ready_button.text = Lang.t("Doch nicht bereit" if Net.me.ready else "Bereit")


func _net_left(reason: String) -> void:
	_talk_close()
	if game.active:
		game.clear()
	hud.hide()
	controls.hide()
	_network()
	status.text = reason


func _options() -> void:
	var box := _page(520, false)
	_head(box, "EINSTELLUNGEN")
	var page := box
	var roll := ScrollContainer.new()
	roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.follow_focus = true
	page.add_child(roll)
	box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 9)
	roll.add_child(box)
	for s in [["Effekte", "volume"], ["Musik", "music"], ["Mitspieler", ""]]:
		var row := HBoxContainer.new()
		var l := Ui.label(s[0], 18, Ui.MUTED)
		l.custom_minimum_size.x = 120
		row.add_child(l)
		var sl := HSlider.new()
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = Sfx.get(s[1]) if s[1] != "" else Voice.volume
		sl.custom_minimum_size.y = 36
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.value_changed.connect(func(v: float) -> void:
			if s[1] == "":
				Voice.volume = v
			else:
				Sfx.set(s[1], v)
			if s[1] == "volume":
				Sfx.ui("fund")
			_save())
		row.add_child(sl)
		box.add_child(row)
	_option(box, "Grafik", ["Schnell", "Ausgewogen", "Schön"], Arena.quality, func(i: int) -> void:
		Arena.quality = i
		_graphics()
		_save())
	_option(box, "Sprache", ["Deutsch", "English"], 1 if Lang.code == "en" else 0, func(i: int) -> void:
		Lang.code = "en" if i == 1 else "de"
		_save()
		_options())
	var hs_row := HBoxContainer.new()
	var hsl := Ui.label("HUD-Größe", 18, Ui.MUTED)
	hsl.custom_minimum_size.x = 120
	hs_row.add_child(hsl)
	var hss := HSlider.new()
	hss.min_value = 0.85
	hss.max_value = 1.25
	hss.step = 0.05
	hss.value = Hud.hud_scale
	hss.custom_minimum_size.y = 32
	hss.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hss.value_changed.connect(func(v: float) -> void:
		Hud.hud_scale = v
		_save())
	hs_row.add_child(hss)
	box.add_child(hs_row)
	_option(box, "Mikrofon", ["Offen im Netzwerkspiel", "Push-to-Talk (%s)" % Controls.key_label("ptt"), "Stumm"], 2 if Voice.muted else (1 if Voice.ptt else 0), func(i: int) -> void:
		Voice.ptt = i == 1
		var want_mute := i == 2
		if Voice.muted != want_mute:
			Voice.toggle()
		_save())
	var gate_row := HBoxContainer.new()
	var gl := Ui.label("Schwelle", 18, Ui.MUTED)
	gl.custom_minimum_size.x = 120
	gate_row.add_child(gl)
	var gsl := HSlider.new()
	gsl.min_value = 0.3
	gsl.max_value = 2.5
	gsl.step = 0.1
	gsl.value = Voice.gate_scale
	gsl.custom_minimum_size.y = 32
	gsl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gsl.value_changed.connect(func(v: float) -> void:
		Voice.gate_scale = v
		_save())
	gate_row.add_child(gsl)
	box.add_child(gate_row)
	# Live-Pegeltest für das eigene Mikrofon
	var mic_row := HBoxContainer.new()
	var ml := Ui.label("Pegeltest", 18, Ui.MUTED)
	ml.custom_minimum_size.x = 120
	mic_row.add_child(ml)
	var meter := ProgressBar.new()
	meter.max_value = 1.0
	meter.show_percentage = false
	meter.custom_minimum_size = Vector2(0, 18)
	meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mic_row.add_child(meter)
	var test_btn: Button
	test_btn = Ui.button("Test", func() -> void:
		Voice.testing = not Voice.testing
		test_btn.text = "Stopp" if Voice.testing else "Test", 86)
	test_btn.custom_minimum_size.y = 36
	test_btn.add_theme_font_size_override("font_size", 15)
	mic_row.add_child(test_btn)
	var mt := Timer.new()
	mt.wait_time = 0.06
	mt.autostart = true
	mt.timeout.connect(func() -> void:
		meter.value = clampf(Voice.level * 6.0, 0.0, 1.0)
		meter.modulate = Ui.GREEN if Voice.talking else Ui.SAND)
	meter.add_child(mt)
	box.add_child(mic_row)
	var ears := AudioServer.get_input_device_list()
	if ears.size() > 2 and not OS.has_feature("mobile"):
		_option(box, "Aufnahme", Array(ears).map(func(n: String) -> String: return "Standardgerät" if n == "Default" else n.substr(0, 40)), maxi(0, ears.find(AudioServer.input_device)), func(i: int) -> void:
			AudioServer.input_device = ears[i]
			_save())
	# Steuerung & Kamera
	box.add_child(Ui.label("Steuerung & Kamera", 18, Ui.AMBER))
	var vib := CheckButton.new()
	vib.text = Lang.t("Vibration (Handy / Controller)")
	vib.button_pressed = Controls.vibration
	vib.toggled.connect(func(on: bool) -> void:
		Controls.vibration = on
		_save())
	box.add_child(vib)
	if not OS.has_feature("mobile"):
		var mcam := CheckButton.new()
		mcam.text = Lang.t("Maus schwenkt Kamera")
		mcam.button_pressed = Controls.mouse_cam
		mcam.toggled.connect(func(on: bool) -> void:
			Controls.mouse_cam = on
			_save())
		box.add_child(mcam)
	for sl_cfg in [["Lenkstärke", "steer_sens", 0.5, 1.6, 0.05], ["Stick-Totzone", "deadzone", 0.05, 0.4, 0.02]]:
		var r := HBoxContainer.new()
		var lbl := Ui.label(sl_cfg[0], 18, Ui.MUTED)
		lbl.custom_minimum_size.x = 120
		r.add_child(lbl)
		var s := HSlider.new()
		s.min_value = sl_cfg[2]
		s.max_value = sl_cfg[3]
		s.step = sl_cfg[4]
		s.value = Controls.steer_sens if sl_cfg[1] == "steer_sens" else Controls.deadzone
		s.custom_minimum_size.y = 32
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.value_changed.connect(func(v: float) -> void:
			if sl_cfg[1] == "steer_sens":
				Controls.steer_sens = v
			else:
				Controls.deadzone = v
				Controls.apply_bindings()
			_save())
		r.add_child(s)
		box.add_child(r)
	if not OS.has_feature("mobile"):
		box.add_child(Ui.button("Tastenbelegung ändern", _keybinds))
	for h in [["Controller", "pad"], ["Tastatur und Maus", "keys"], ["Touch", "touch"]]:
		box.add_child(Ui.label(h[0], 18, Ui.AMBER))
		var l := Ui.label(Controls.help(h[1]), 16, Ui.SAND)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 490
		box.add_child(l)
	if updater:
		box.add_child(Ui.button("Nach Updates suchen", updater.check))
	box.add_child(Ui.button("Mitwirkende und Lizenzen", _credits))
	var b := Ui.button("Zurück", _home)
	page.add_child(b)
	_focus(b)


## Frei belegbare Tasten für Tastaturspieler.
func _keybinds() -> void:
	var box := _page(560, false)
	page_back = _options
	_head(box, "TASTEN")
	var waiting_for := [""]
	var hint := Ui.label("Wähle eine Aktion und drücke die gewünschte Taste.", 15, Ui.MUTED)
	box.add_child(hint)
	var heads := HBoxContainer.new()
	heads.add_theme_constant_override("separation", 8)
	for q in [["", 0], ["Tastatur", 150], ["Controller", 130]]:
		var hl := Ui.label(q[0], 14, Ui.AMBER)
		hl.custom_minimum_size.x = q[1]
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if q[1] == 0:
			hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heads.add_child(hl)
	box.add_child(heads)
	var roll := ScrollContainer.new()
	roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.follow_focus = true
	box.add_child(roll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	roll.add_child(list)
	var btns := {}
	var pads := {}
	var refresh := func() -> void:
		for a in btns:
			btns[a].text = Controls.key_label(a)
			if pads.has(a):
				pads[a].text = Controls.pad_label(a)
	for pair: Array in Controls.REBINDABLE:
		var act: String = pair[0]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var l := Ui.label(pair[1], 17, Ui.SAND)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var b := Ui.button(Controls.key_label(act), func() -> void:
			waiting_for[0] = act
			hint.text = Lang.t("Drücke jetzt eine Taste für „%s“ (Esc bricht ab) …") % Lang.t(pair[1])
			hint.add_theme_color_override("font_color", Ui.AMBER), 150)
		b.custom_minimum_size.y = 40
		b.add_theme_font_size_override("font_size", 16)
		btns[act] = b
		row.add_child(b)
		if act in Controls.PAD_FIXED:
			var fixed := Ui.label("Stick", 16, Ui.MUTED)
			fixed.custom_minimum_size.x = 130
			fixed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.add_child(fixed)
		else:
			var pb := Ui.button(Controls.pad_label(act), func() -> void:
				waiting_for[0] = "pad:" + act
				hint.text = Lang.t("Drücke am Controller die Taste für „%s“ (Start bricht ab) …") % Lang.t(pair[1])
				hint.add_theme_color_override("font_color", Ui.AMBER), 130)
			pb.custom_minimum_size.y = 40
			pb.add_theme_font_size_override("font_size", 16)
			pads[act] = pb
			row.add_child(pb)
			MenuPad.pair(b, pb)
		list.add_child(row)
	# Tastendruck abfangen, solange auf eine neue Belegung gewartet wird
	var cb := func(e: InputEvent) -> void:
		if waiting_for[0] == "":
			return
		var act: String = waiting_for[0].trim_prefix("pad:")
		if waiting_for[0].begins_with("pad:"):
			var hit := []
			if e is InputEventJoypadButton and e.pressed:
				hit = ["btn", e.button_index]
			elif e is InputEventJoypadMotion and absf(e.axis_value) > 0.6 and e.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
				hit = ["axis", e.axis, 1.0]
			elif not (e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE):
				# Alles andere bleibt so lange ohne Wirkung, sonst wandert die Auswahl im Menü mit
				if e is InputEventJoypadMotion or e is InputEventJoypadButton:
					get_viewport().set_input_as_handled()
				return
			if not hit.is_empty() and hit != ["btn", JOY_BUTTON_START]:
				Controls.rebind_pad(act, hit)
		elif e is InputEventKey and e.pressed and not e.echo:
			if e.physical_keycode != KEY_ESCAPE:
				Controls.rebind(act, e.physical_keycode)
		elif not (e is InputEventJoypadButton and e.pressed):
			return  # Controller-Taste bricht das Warten auf eine Tastaturtaste ab
		get_viewport().set_input_as_handled()
		waiting_for[0] = ""
		refresh.call()
		_save()
		hint.text = Lang.t("Wähle eine Aktion und drücke die gewünschte Taste.")
		hint.add_theme_color_override("font_color", Ui.MUTED)
	# Über einen kleinen Hilfsknoten mit _input abgreifen
	var trap := Node.new()
	trap.set_script(_key_trap_script())
	trap.set("on_key", cb)
	screen.add_child(trap)
	var low := HBoxContainer.new()
	low.add_theme_constant_override("separation", 8)
	var rst := Ui.button("Standard", func() -> void:
		Controls.reset_bindings()
		refresh.call()
		_save())
	rst.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back := Ui.button("Zurück", _options)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	low.add_child(rst)
	low.add_child(back)
	box.add_child(low)
	_focus(back)


static var _trap_script: GDScript
static func _key_trap_script() -> GDScript:
	if _trap_script == null:
		_trap_script = GDScript.new()
		_trap_script.source_code = "extends Node\nvar on_key: Callable\nfunc _input(e: InputEvent) -> void:\n\tif on_key.is_valid():\n\t\ton_key.call(e)\n"
		_trap_script.reload()
	return _trap_script


## Karriere-Statistiken, Meilensteine und kompaktes Waffen-/Regel-Handbuch.
func _handbook(tab_idx := 0) -> void:
	var box := _page(640, false)
	_head(box, "KARRIERE" if tab_idx == 0 else "ARSENAL")
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	for i in 2:
		var b := Ui.button(["Karriere & Meilensteine", "Arsenal & Regeln"][i], func() -> void: _handbook(i), 0, ["krone", "rakete"][i])
		b.custom_minimum_size.y = 44
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 17)
		if i == tab_idx:
			b.add_theme_stylebox_override("normal", Ui.plate(Color("5c3413"), Ui.AMBER, false, 10, 0.3))
		tabs.add_child(b)
	box.add_child(tabs)
	var roll := ScrollContainer.new()
	roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.follow_focus = true
	box.add_child(roll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	roll.add_child(list)
	if tab_idx == 0:
		var fav := "–"
		var fav_n := 0
		for cname in Garage.car_rounds:
			if int(Garage.car_rounds[cname]) > fav_n:
				fav_n = int(Garage.car_rounds[cname])
				fav = "%s (%d)" % [cname, fav_n]
		var stats_grid := GridContainer.new()
		stats_grid.columns = 2
		stats_grid.add_theme_constant_override("h_separation", 24)
		for row in [
			["Runden / Siege", "%d / %d" % [Garage.rounds, Garage.wins]],
			["Abschüsse", str(Garage.kills)],
			["Gesamtschaden", str(Garage.total_damage)],
			["Beste Waffenkombo", "%d-fach" % Garage.best_combo],
			["Beste Überfall-Welle", str(Garage.best_wave)],
			["Bosse bezwungen", str(Garage.bosses_slain)],
			["Lieblingswagen", fav],
			["Schrott gesamt", str(Garage.scrap)],
		]:
			stats_grid.add_child(Ui.label(row[0], 16, Ui.MUTED))
			stats_grid.add_child(Ui.label(row[1], 17, Ui.AMBER))
		list.add_child(stats_grid)
		list.add_child(Ui.label("Siege nach Arena", 18, Ui.AMBER))
		var ar_text := ", ".join(Data.ARENAS.map(func(a: Dictionary) -> String: return "%s: %d" % [Lang.t(a.name), int(Garage.arena_wins.get(a.id, 0))]))
		var al := Ui.label(ar_text, 15, Ui.SAND)
		al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		al.custom_minimum_size.x = 590
		list.add_child(al)
		list.add_child(Ui.label("Meilensteine (schalten Aufkleber im Lack-Editor frei)", 18, Ui.AMBER))
		for m in Garage.MILESTONES:
			var done: bool = Garage.unlocked.get(m.id, false)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			row.add_child(Ui.icon(m.sticker, 24, Ui.GREEN if done else Ui.MUTED))
			var col := VBoxContainer.new()
			col.add_child(Ui.label(Lang.t(m.name) + ("  ✓" if done else ""), 16, Ui.GREEN if done else Ui.SAND))
			col.add_child(Ui.label(m.text, 13, Ui.MUTED))
			row.add_child(col)
			list.add_child(row)
	else:
		list.add_child(Ui.label("Kampfmechaniken", 18, Ui.AMBER))
		for tip in [
			"• Waffenkombo (bis 4×): Triffst du denselben Gegner kurz hintereinander mit verschiedenen Waffen, wächst der Schaden und lädt deinen Turbo auf.",
			"• Wrack-Finisher: Ausgefallene Wagen brennen kurz aus – zerlegst du das Wrack komplett, wirft es drei Fundstücke ab.",
			"• Zonen-Schaden & Räder: Treffer am Motor bremsen dich, dauerhafter Schaden an einer Ecke reißt das Rad ab. Eine Reparatur bringt es zurück.",
			"• Kopfgeld: Abschüsse bringen Punkte. Auf den ersten erfolgreichen Fahrer wird ein Kopfgeld ausgesetzt. Wer ihn erwischt oder 45 Sekunden überlebt, kassiert die Prämie.",
			"• Arena-Ereignisse: In jeder Arena passiert etwas Eigenes, vom Felssturz bis zur Feuerwalze. Der Funk warnt rund fünf Sekunden vorher, rote Kreise zeigen die Gefahr.",
			"• Seilwinde (Schakal): Ein Treffer hängt den Gegner ans Seil. Gib Gas und schleif ihn gegen Felsen, bis das Seil reißt.",
			"• Ölspur (Witwe): Auf dem Öl rutscht jeder weg. Noch einmal die Spezialtaste zündet die eigene Spur, Explosionen und Feuer tun das auch.",
			"• Räumschild (Mammut): Sechs Sekunden lang fährt er schneller, wirft jeden vor der Schaufel beiseite und steckt von vorn kaum Schaden ein. Greif ihn von hinten an.",
			"• Angriffsdrohne (Geier): Sie sucht sich den nächsten Gegner, beschießt ihn von oben und stürzt sich am Ende auf ihn. Nebel und Störimpuls schütteln sie ab.",
			"• Bodenstoß (Maulwurf): Drei Stoßwellen laufen durch den Boden. Wer gerade springt, den erwischen sie nicht.",
			"• Rivalen: Welcher KI-Fahrer dich in einer Runde am öftesten erledigt, ist in der nächsten wieder dabei. Ihn zu erwischen bringt 25 Schrott extra.",
			"• Letztes Duell: Sind bei „Jeder gegen jeden“ nur noch zwei übrig, bekommen beide eine Ladung ihrer Spezialwaffe dazu.",
			"• Raketen im Anflug: Der rote Pfeil zeigt, woher sie kommen. Haken schlagen, Deckung suchen oder mit Turbo davonziehen hilft.",
			"• Drift & Turbo: Driften lädt den Turbo deutlich schneller. In der Werkstatt kannst du Ausbauten jederzeit ohne Verlust zurücksetzen.",
		]:
			var tl := Ui.label(tip, 14, Ui.SAND)
			tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tl.custom_minimum_size.x = 590
			list.add_child(tl)
		list.add_child(Ui.label("Waffen zum Aufsammeln", 18, Ui.AMBER))
		for w_id in Data.WEAPON_DROPS:
			var w: Dictionary = Data.WEAPONS[w_id]
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			row.add_child(Ui.icon(w.icon, 24, w.color))
			var alt_txt := " · Alt: %s (%d)" % [Lang.t(w.alt), w.cost] if w.alt != "" else ""
			var w_fmt := "%s  —  Damage %.0f, Ammo %d/%d%s" if Lang.code == "en" else "%s  —  Schaden %.0f, Munition %d/%d%s"
			var wl := Ui.label(w_fmt % [Lang.t(w.name), w.dmg, w.ammo, w.max, alt_txt], 14, Ui.SAND)
			wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			wl.custom_minimum_size.x = 540
			row.add_child(wl)
			list.add_child(row)
		list.add_child(Ui.label("Power-ups", 18, Ui.AMBER))
		for pid in Data.POWERS:
			var p: Array = Data.POWERS[pid]
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			row.add_child(Ui.icon(p[1], 24, p[2]))
			var pl := Ui.label("%s  —  %s" % [Lang.t(p[0]), Lang.t(Data.POWER_TEXT.get(pid, ""))], 14, Ui.SAND)
			pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			pl.custom_minimum_size.x = 540
			row.add_child(pl)
			list.add_child(row)
	var back := Ui.button("Zurück", _home)
	box.add_child(back)
	_focus(back)


## Nennt alle, deren freie Werke im Spiel stecken. Die CC-BY-Wagen verlangen das ausdrücklich.
func _credits() -> void:
	var box := _page(620, false)
	page_back = _options
	_head(box, "MITWIRKENDE")
	var roll := ScrollContainer.new()
	roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.focus_mode = Control.FOCUS_ALL
	box.add_child(roll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	roll.add_child(list)
	for part: Array in Credits.LIST:
		list.add_child(Ui.label(part[0], 18, Ui.AMBER))
		var l := Ui.label(part[1], 15, Ui.SAND)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 580
		list.add_child(l)
	roll.gui_input.connect(func(e: InputEvent) -> void:
		for d in [["ui_down", 70], ["ui_up", -70]]:
			if e.is_action_pressed(d[0], true) and (d[1] < 0 and roll.scroll_vertical > 0 or d[1] > 0 and roll.scroll_vertical < list.size.y - roll.size.y):
				roll.scroll_vertical += d[1]
				roll.accept_event())
	var b := Ui.button("Zurück", _options)
	box.add_child(b)
	_focus(b)


# --- Spiel -------------------------------------------------------------------

func _begin(cfg: Dictionary) -> void:
	if is_instance_valid(screen):
		screen.queue_free()
	if is_instance_valid(popup):
		popup.queue_free()
	if is_instance_valid(stage):
		stage.free()
	_talk_close()
	Net.stop_search()
	hud.reset()
	hud.show()
	controls.show()
	Sfx.play_music("kampf")
	game.start(cfg)


## Chat während der Partie: Kurztexte und Eingabezeile, der Wagen rollt solange aus.
func _talk() -> void:
	if not game.active or is_instance_valid(popup) or is_instance_valid(talk_box):
		return
	controls.hide()
	talk_box = CenterContainer.new()
	talk_box.theme = Ui.theme()
	talk_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(talk_box)
	var p := PanelContainer.new()
	talk_box.add_child(p)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 460
	p.add_child(box)
	var say := func(t: String) -> void:
		Net.chat(t)
		_talk_close()
	var edit := LineEdit.new()
	edit.placeholder_text = "Nachricht, Eingabetaste sendet"
	edit.max_length = 120
	edit.text_submitted.connect(say)
	box.add_child(edit)
	var g := _quick(say)
	box.add_child(g)
	box.add_child(Ui.button("Schließen", _talk_close))
	_focus(g.get_child(0) if controls.device != "keys" else edit)


func _talk_close() -> void:
	if is_instance_valid(talk_box):
		talk_box.queue_free()
		talk_box = null
		if game.active and not is_instance_valid(popup):
			controls.show()


func _dialog(title: String) -> VBoxContainer:
	if is_instance_valid(popup):
		popup.queue_free()
	quit_back = Callable()
	_talk_close()
	controls.hide()
	popup = CenterContainer.new()
	popup.theme = Ui.theme()
	popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(popup)
	var p := PanelContainer.new()
	popup.add_child(p)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 480
	box.add_theme_constant_override("separation", 10)
	p.add_child(box)
	var l := Ui.title(title, 36)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
	box.add_child(Ui.stripes())
	return box


func _pause() -> void:
	if not game.active or game.over:
		return
	if is_instance_valid(popup):
		_resume()
		return
	var box := _dialog("PAUSE")
	if Net.online:
		box.add_child(Ui.label("Im Netzwerk läuft das Spiel weiter.", 16, Ui.MUTED))
		# Direktes Stummschalten für sich und einzelne Mitspieler im laufenden Gefecht
		var mrow := HBoxContainer.new()
		mrow.add_child(Ui.label("Sprachchat", 17, Ui.AMBER))
		_mic(mrow)
		box.add_child(mrow)
		# Volle Lobby: zwei Spalten, sonst ragt die Tafel über den Bildrand
		var crew := GridContainer.new()
		crew.columns = 2 if Net.players.size() > 4 else 1
		crew.add_theme_constant_override("h_separation", 14)
		box.add_child(crew)
		for id in Net.players:
			if id == Net.my_id():
				continue
			var prow := HBoxContainer.new()
			prow.add_theme_constant_override("separation", 8)
			prow.add_child(_ear(id))
			var pl := Ui.label(Net.players[id].name, 16, Ui.SAND)
			pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pl.clip_text = true
			prow.add_child(pl)
			prow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			crew.add_child(prow)
	else:
		game.process_mode = Node.PROCESS_MODE_DISABLED
	var b := Ui.button("Weiter", _resume)
	box.add_child(b)
	if not Net.online:
		box.add_child(Ui.button("Fotomodus", _photo_mode, 0, "stern"))
	box.add_child(Ui.button("Einstellungen", _pause_options, 0, "lader"))
	var leave_txt := "Zurück zur Werkstatt" if game.mode == "probe" else "Ins Menü"
	var out := HBoxContainer.new()
	out.add_theme_constant_override("separation", 8)
	box.add_child(out)
	for q in [[leave_txt, _quit_match], ["Spiel beenden", _ask_quit]]:
		var o := Ui.button(q[0], q[1])
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		o.add_theme_font_size_override("font_size", 18)
		out.add_child(o)
	MenuPad.pair(out.get_child(0), out.get_child(1))
	_focus(b)


func _photo_mode() -> void:
	if not game.active or Net.online or is_instance_valid(photo):
		return
	photo = PhotoMode.new()
	layer.add_child(photo)
	photo.open(self)


## Schnelle Audio-/Grafik-/Steuerungseinstellungen direkt aus dem Pause-Menü.
func _pause_options() -> void:
	var box := _dialog("EINSTELLUNGEN")
	for s in [["Effekte", "volume"], ["Musik", "music"], ["Mitspieler", ""]]:
		var row := HBoxContainer.new()
		var l := Ui.label(s[0], 17, Ui.MUTED)
		l.custom_minimum_size.x = 120
		row.add_child(l)
		var sl := HSlider.new()
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = Sfx.get(s[1]) if s[1] != "" else Voice.volume
		sl.custom_minimum_size.y = 32
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.value_changed.connect(func(v: float) -> void:
			if s[1] == "":
				Voice.volume = v
			else:
				Sfx.set(s[1], v)
			_save())
		row.add_child(sl)
		box.add_child(row)
	_option(box, "Grafik", ["Schnell", "Ausgewogen", "Schön"], Arena.quality, func(i: int) -> void:
		Arena.quality = i
		_graphics()
		_save())
	_option(box, "Sprache", ["Deutsch", "English"], 1 if Lang.code == "en" else 0, func(i: int) -> void:
		Lang.code = "en" if i == 1 else "de"
		_save()
		_options())
	var hs_row := HBoxContainer.new()
	var hsl := Ui.label("HUD-Größe", 17, Ui.MUTED)
	hsl.custom_minimum_size.x = 120
	hs_row.add_child(hsl)
	var hss := HSlider.new()
	hss.min_value = 0.85
	hss.max_value = 1.25
	hss.step = 0.05
	hss.value = Hud.hud_scale
	hss.custom_minimum_size.y = 30
	hss.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hss.value_changed.connect(func(v: float) -> void:
		Hud.hud_scale = v
		_save())
	hs_row.add_child(hss)
	box.add_child(hs_row)
	var vib := CheckButton.new()
	vib.text = Lang.t("Vibration")
	vib.button_pressed = Controls.vibration
	vib.toggled.connect(func(on: bool) -> void:
		Controls.vibration = on
		_save())
	box.add_child(vib)
	if not OS.has_feature("mobile"):
		var mcam := CheckButton.new()
		mcam.text = Lang.t("Maus schwenkt Kamera")
		mcam.button_pressed = Controls.mouse_cam
		mcam.toggled.connect(func(on: bool) -> void:
			Controls.mouse_cam = on
			_save())
		box.add_child(mcam)
	var back := Ui.button("Zurück", func() -> void:
		if is_instance_valid(popup):
			popup.queue_free()
			popup = null
		_pause())
	box.add_child(back)
	_focus(back)


func _resume() -> void:
	game.process_mode = Node.PROCESS_MODE_INHERIT
	if is_instance_valid(popup):
		popup.queue_free()
		popup = null
	controls.show()


func _quit_match() -> void:
	var was_probe: bool = game.mode == "probe"
	_resume()
	if Net.online:
		Net.leave()
		return
	_leave_game()
	if was_probe:
		_workshop()
	else:
		_home()


func _leave_game() -> void:
	if is_instance_valid(photo):
		photo.queue_free()
		photo = null
	game.clear()
	Net.in_match = false
	hud.hide()
	controls.hide()


func _ended(title: String, won: bool) -> void:
	if game.mode == "probe":
		return
	reward = []
	var mine: Array = game.tally.get(game.local_vid, [])
	if mine.size() == 6:
		var arena_id: String = Data.ARENAS[clampi(int(game.cfg.get("arena", 0)), 0, Data.ARENAS.size() - 1)].id
		var my_v: Vehicle = game.me()
		reward = Garage.earn(mine, won, game.wave, game.difficulty, game.mode, arena_id, my_v.kind if my_v else -1, game.boss_killed, int(game.bounty_scores.get(game.local_vid, 0)) if game.mode == "kopfgeld" else 0, int(game.revenge_count.get(game.local_vid, 0)), game.rival_beaten)
		game.settle_rival()
		_save()
	var ch_id := Challenges.active_id
	var ch_bonus := 0
	if ch_id != "":
		ch_bonus = Challenges.complete(ch_id, won, game.boss_killed)
		if ch_bonus > 0:
			_save()
	if not game.finale.is_empty():
		controls.hide()
	await get_tree().create_timer(3.6 if game.finale.get("shot", false) else 2.4, true, false, true).timeout
	if not game.active or not game.over:
		return
	var box := _dialog("SIEG!" if won else "VORBEI")
	var t := Ui.label(title, 21, Ui.SAND)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(t)
	var list: Array = game.vehicles.values()
	list = list.filter(func(v: Vehicle) -> bool: return game.tally.has(v.vid))
	list.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return game.score(a.team) > game.score(b.team) if game.mode in ["zone", "kanister", "kopfgeld"] else (a.rung > b.rung or a.rung == b.rung and a.kills > b.kills or (a.rung == b.rung and a.kills == b.kills and game.tally[a.vid][1] > game.tally[b.vid][1])))
	var prizes := Garage.awards(game.tally)
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 3)
	box.add_child(grid)
	for h in ["", "", "", "Abschüsse", "Schaden", "Eingesteckt", "Fundstücke", ""]:
		grid.add_child(Ui.label(h, 14, Ui.MUTED))
	for v: Vehicle in list.slice(0, 8):
		var row: Array = game.tally[v.vid]
		var alive := v.state == Vehicle.ALIVE
		grid.add_child(Ui.icon("krone" if alive else "schaedel", 20, Ui.AMBER if alive else Ui.MUTED))
		grid.add_child(Ui.label(v.pname, 18, Ui.AMBER if v.vid == game.local_vid else Ui.SAND))
		grid.add_child(Ui.label(Data.VEHICLES[v.kind].name, 15, Ui.MUTED))
		for i in 4:
			var n := Ui.label(str(int(row[i])), 17, Ui.SAND)
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			grid.add_child(n)
		grid.add_child(Ui.label(Lang.t(prizes.get(v.vid, "")), 16, Ui.RUST.lightened(0.25)))
	var weapon_report: Dictionary = game.weapon_damage.get(game.local_vid, {})
	if not weapon_report.is_empty():
		var weapons := weapon_report.keys()
		weapons.sort_custom(func(a, b) -> bool: return float(weapon_report[a]) > float(weapon_report[b]))
		var parts: Array[String] = []
		for w in weapons.slice(0, 4):
			var weapon_name: String = Lang.t(Hud.CAUSE_NAMES.get(int(w), Data.WEAPONS[int(w)].name if int(w) < Data.WEAPONS.size() else "Sonstiges"))
			parts.append("%s %d" % [weapon_name, roundi(float(weapon_report[w]))])
		var report := Ui.label(("Damage: " if Lang.code == "en" else "Schaden: ") + ", ".join(parts), 15, Ui.SAND)
		report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(report)
	if not game.match_highlights.is_empty():
		var hl := Ui.label("  ·  ".join(game.match_highlights), 15, Ui.AMBER)
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(hl)
	if ch_bonus > 0:
		var ch_fmt := "Challenge completed! +%d Bonus Scrap" if Lang.code == "en" else "Herausforderung gemeistert! +%d Bonus-Schrott"
		var ch_lbl := Ui.label(ch_fmt % ch_bonus, 20, Ui.AMBER)
		ch_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(ch_lbl)
		Sfx.ui("fund", -1.0)
	if not reward.is_empty():
		var r_fmt := "+%d Scrap, you now have %d to spend" if Lang.code == "en" else "+%d Schrott, du hast jetzt %d zum Ausbauen"
		var r := Ui.label(r_fmt % [reward[0], Garage.money()], 19, Ui.GREEN)
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(r)
		if not reward[1].is_empty():
			var u_fmt := "Unlocked: " if Lang.code == "en" else "Neu freigeschaltet: "
			var f := Ui.label(u_fmt + ", ".join(reward[1]), 19, Ui.AMBER)
			f.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(f)
			Sfx.ui("fund", -2.0)
	if Net.cup_active:
		var stand := Net.cup_points.keys()
		stand.sort_custom(func(a, b) -> bool: return int(Net.cup_points[a]) > int(Net.cup_points[b]))
		var top_str := ", ".join(stand.slice(0, 4).map(func(n) -> String: return "%s %d" % [Net.cup_names.get(n, str(n)), int(Net.cup_points[n])]))
		var final := Net.cup_round >= Data.CUP_MODES.size()
		var cl := Ui.label((Lang.t("POKAL-ENDSTAND: ") if final else Lang.t("Pokal nach Runde %d/%d: ") % [Net.cup_round, Data.CUP_MODES.size()]) + top_str, 17, Ui.AMBER)
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(cl)
	var b := Ui.button("Wagen ausbauen", func() -> void:
		_leave_game()
		_workshop(), 0, "reparatur")
	box.add_child(b)
	if ch_id != "":
		var ch_def := Challenges.by_id(ch_id)
		if not ch_def.is_empty():
			var retry := Ui.button("Nochmal versuchen", func() -> void: Net.start_challenge(ch_def), 0, "flamme")
			box.add_child(retry)
			b = retry
		box.add_child(Ui.button("Herausforderungen", func() -> void:
			_leave_game()
			_challenges(), 0, "stern"))
	elif Net.is_host():
		if Net.cup_active and Net.cup_round < Data.CUP_MODES.size():
			var nb := Ui.button(Lang.t("Pokal-Runde %d starten") % (Net.cup_round + 1), Net.next_cup_round, 0, "krone")
			box.add_child(nb)
			b = nb
		else:
			if Net.cup_active:
				Net.cup_active = false
				Net.cup_round = 0
			box.add_child(Ui.button("Gleich weiter", Net.start_match, 0, "flamme"))
	else:
		box.add_child(Ui.label("Der Gastgeber kann gleich die nächste Runde starten.", 15, Ui.MUTED))
	var back := Ui.button("Zur Lobby" if Net.online else "Ins Menü", func() -> void:
		_leave_game()
		if Net.online:
			_lobby()
		else:
			_home())
	box.add_child(back)
	_focus(b)
