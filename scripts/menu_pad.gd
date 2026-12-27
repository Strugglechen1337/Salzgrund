class_name MenuPad
extends Node
## Menüs mit dem Controller: A wählt, B geht zurück, LB und RB blättern die Wagen, gehaltene Richtung läuft weiter.

const DIRS := ["ui_up", "ui_down", "ui_left", "ui_right"]
const WAIT := 0.4  # so lange halten, bis die Auswahl weiterläuft
const STEP := 0.1

var main: Node
var last := Vector2.ZERO  # wo die Auswahl zuletzt stand, falls ihr Knopf verschwindet
var held := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_viewport().gui_focus_changed.connect(func(c: Control) -> void: last = c.get_global_rect().get_center())


## Das oberste offene Menü. Im laufenden Spiel ist keines offen.
func root() -> Control:
	if main.updater and is_instance_valid(main.updater.overlay):
		return main.updater.overlay
	for c: Variant in [main.talk_box, main.popup]:
		if is_instance_valid(c) and not c.is_queued_for_deletion():
			return c
	if not main.game.active and is_instance_valid(main.screen):
		return main.screen
	return null


func _input(e: InputEvent) -> void:
	var r := root()
	if r == null:
		return
	var pad := e is InputEventJoypadButton or e is InputEventJoypadMotion
	var owner_now := get_viewport().gui_get_focus_owner()
	if e.is_action_pressed("ui_cancel"):
		if owner_now is LineEdit and owner_now.is_editing():
			owner_now.unedit()
		else:
			main.back()
		get_viewport().set_input_as_handled()
		return
	if not pad:
		return
	if e is InputEventJoypadButton and e.pressed:
		if e.button_index == JOY_BUTTON_START and main.game.active:
			main.back()
			get_viewport().set_input_as_handled()
			return
		if e.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER] and r == main.screen and main.flip_car.is_valid():
			main.flip_car.call(-1 if e.button_index == JOY_BUTTON_LEFT_SHOULDER else 1)
			Sfx.ui("klick", -8.0)
			get_viewport().set_input_as_handled()
			return
	for a in DIRS + ["ui_accept"]:
		if e.is_action_pressed(a):
			if owner_now is LineEdit and owner_now.is_editing() and a in ["ui_up", "ui_down"]:
				owner_now.unedit()
			if owner_now == null or not r.is_ancestor_of(owner_now) or not owner_now.is_visible_in_tree():
				catch_up(r)
				get_viewport().set_input_as_handled()
			return


## Ohne Auswahl beginnt sie dort, wo sie zuletzt stand.
func catch_up(r: Control) -> void:
	var best: Control = null
	for c in choices(r):
		if best == null or c.get_global_rect().get_center().distance_to(last) < best.get_global_rect().get_center().distance_to(last):
			best = c
	if best:
		best.grab_focus()


## Zwei Knöpfe nebeneinander fest verbinden, wo die Suche nach dem Nachbarn sonst einen überspringt.
static func pair(a: Control, b: Control, above: Control = null) -> void:
	a.focus_neighbor_right = a.get_path_to(b)
	b.focus_neighbor_left = b.get_path_to(a)
	if above:
		above.focus_neighbor_bottom = above.get_path_to(a)


static func choices(n: Node) -> Array[Control]:
	var out: Array[Control] = []
	for c in n.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is Control and c.is_visible_in_tree() and c.focus_mode == Control.FOCUS_ALL and not (c is BaseButton and c.disabled):
			out.append(c)
		out.append_array(choices(c))
	return out


func _process(dt: float) -> void:
	if main.controls.device != "pad" or root() == null:
		held = 0.0
		return
	var dir := ""
	for d in DIRS:
		if Input.is_action_pressed(d):
			dir = d
	held = held + dt if dir != "" else 0.0
	if held > WAIT:
		held -= STEP
		var e := InputEventAction.new()
		e.action = dir
		e.pressed = true
		get_viewport().push_input(e)


## Kleine Hilfe neben der Tafel, nur zu sehen, wenn der Controller benutzt wird.
func hint(keys: Array) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := Ui.font()
	c.custom_minimum_size = Vector2(120, 31 * keys.size())
	c.draw.connect(func() -> void:
		var y := 0.0
		for k: Array in keys:
			var w := maxf(26.0, f.get_string_size(k[0], 0, -1, 14).x + 16.0)
			var box := StyleBoxFlat.new()
			box.bg_color = Color(0.08, 0.07, 0.06, 0.85)
			box.border_color = Ui.AMBER
			box.set_border_width_all(2)
			box.set_corner_radius_all(13)
			c.draw_style_box(box, Rect2(0, y + 1, w, 26))
			c.draw_string(f, Vector2(0, y + 19), k[0], HORIZONTAL_ALIGNMENT_CENTER, w, 14, Ui.AMBER)
			c.draw_string_outline(f, Vector2(w + 7.0, y + 20), k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0.05, 0.04, 0.03, 0.8))
			c.draw_string(f, Vector2(w + 7.0, y + 20), k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Ui.SAND)
			y += 31.0)
	c.visible = main.controls.device == "pad"
	main.controls.device_changed.connect(func(d: String) -> void: c.visible = d == "pad", CONNECT_REFERENCE_COUNTED)
	return c
