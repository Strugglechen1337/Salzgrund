class_name Controls
extends Control
## Tastatur, Controller und Touch. Die Touch-Flächen erscheinen nur, wenn wirklich getippt wird.

## Der rechte Zeigefinger bleibt am Gas: Alles, was man dabei abfeuert, liegt beim Daumen oder links.
const PAD := {
	"gas": [["axis", JOY_AXIS_TRIGGER_RIGHT, 1.0]], "back": [["axis", JOY_AXIS_TRIGGER_LEFT, 1.0]],
	"left": [["axis", JOY_AXIS_LEFT_X, -1.0], ["btn", JOY_BUTTON_DPAD_LEFT]], "right": [["axis", JOY_AXIS_LEFT_X, 1.0], ["btn", JOY_BUTTON_DPAD_RIGHT]],
	"drift": [["btn", JOY_BUTTON_B]], "gun": [["btn", JOY_BUTTON_X]], "weapon": [["btn", JOY_BUTTON_LEFT_SHOULDER]],
	"alt": [["btn", JOY_BUTTON_Y]], "special": [["btn", JOY_BUTTON_DPAD_UP], ["btn", JOY_BUTTON_LEFT_STICK]], "turbo": [["btn", JOY_BUTTON_A]],
	"swap": [["btn", JOY_BUTTON_RIGHT_SHOULDER]], "look": [["btn", JOY_BUTTON_RIGHT_STICK]], "chat": [["btn", JOY_BUTTON_DPAD_DOWN]], "pause": [["btn", JOY_BUTTON_START]], "mute": [["btn", JOY_BUTTON_BACK]], "ptt": [],
}
const KEYS := {
	"gas": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "drift": [KEY_SPACE],
	"gun": [KEY_J], "weapon": [KEY_K], "alt": [KEY_L], "special": [KEY_F], "turbo": [KEY_SHIFT], "swap": [KEY_E, KEY_TAB], "look": [KEY_C], "chat": [KEY_T, KEY_ENTER], "pause": [KEY_ESCAPE], "mute": [KEY_M], "ptt": [KEY_V],
}
const REBINDABLE: Array[Array] = [
	["gas", "Gas"], ["back", "Bremse / Rückwärts"], ["left", "Links"], ["right", "Rechts"],
	["turbo", "Turbo"], ["drift", "Drift"], ["gun", "Bord-MG"], ["weapon", "Waffe"],
	["alt", "Alternativschuss"], ["special", "Spezialwaffe"], ["swap", "Waffe wechseln"],
	["look", "Rückspiegel"], ["chat", "Chat"], ["mute", "Mikrofon stumm"], ["ptt", "Push-to-Talk"],
]
const PAD_FIXED: Array[String] = ["left", "right", "pause"]  # Lenken und Pause bleiben, wo jeder sie sucht
const PAD_HELP: Array[Array] = [["gas", "Gas"], ["back", "Bremse"], ["turbo", "Turbo"], ["drift", "Drift"], ["gun", "MG"], ["weapon", "Waffe"],
	["alt", "Alternativschuss"], ["special", "Spezial"], ["swap", "Wechsel"], ["", "Rechter Stick Kamera"], ["chat", "Chat"], ["mute", "Mikro"]]
const HELP := {
	"keys": "WASD Fahren · Umschalt Turbo · Leertaste Drift · Maus/J MG · Rechtsklick/K Waffe · L Alternativschuss · F Spezial · E Wechsel · C Rückspiegel · T Chat · M/V Mikro",
	"touch": "Links lenken und Gas geben, rechts schießen",
}

signal pause_pressed
signal device_changed(device: String)
signal chat_pressed
signal spec_step(dir: int)

static var vibration := true
static var deadzone := 0.18
static var steer_sens := 1.0
static var mouse_cam := false
static var custom_keys := {}  # action -> physical_keycode
static var custom_pad := {}  # action -> [Art, Nummer, Richtung] oder [] für unbelegt

var device := "keys"
var hud: Control  # liefert die Symbole der geladenen Waffen
var stick_id := -1
var stick_base := Vector2.ZERO
var stick := Vector2.ZERO
var held := {}  # Finger -> Knopfname
var tapped_swap := false
var cam_yaw := 0.0
var _mouse_yaw := 0.0


## Dual-Motor-Rumble für Controller/Handhelds (z. B. AYN Thor) und Handy-Vibration als Fallback.
static func rumble(ms: int, weak := 0.45, strong := 0.75) -> void:
	if not vibration:
		return
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var sec := clampf(ms / 1000.0, 0.03, 0.8)
		for id in pads:
			Input.start_joy_vibration(id, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), sec)
	else:
		Input.vibrate_handheld(ms)


static func key_label(action: String) -> String:
	var code: int = custom_keys.get(action, KEYS[action][0] if KEYS.has(action) and not KEYS[action].is_empty() else 0)
	match code:
		KEY_SPACE: return "Leer"
		KEY_SHIFT: return "Umschalt"
		KEY_CTRL: return "Strg"
		KEY_TAB: return "Tab"
		KEY_ENTER: return "Enter"
		KEY_ESCAPE: return "Esc"
		_: return OS.get_keycode_string(code)


static func pad_inputs(action: String) -> Array:
	if custom_pad.has(action):
		return [custom_pad[action]] if not custom_pad[action].is_empty() else []
	return PAD.get(action, [])


## Aufschrift einer Controller-Taste; Handhelds beschriften die Schultertasten mit L1 bis R2.
static func pad_name(p: Array) -> String:
	var hand := OS.has_feature("mobile")
	if p[0] == "axis":
		match int(p[1]):
			JOY_AXIS_TRIGGER_RIGHT: return "R2" if hand else "RT"
			JOY_AXIS_TRIGGER_LEFT: return "L2" if hand else "LT"
			JOY_AXIS_RIGHT_Y: return "RS ↓" if p[2] > 0.0 else "RS ↑"
		return "Stick"
	match int(p[1]):
		JOY_BUTTON_A: return "A"
		JOY_BUTTON_B: return "B"
		JOY_BUTTON_X: return "X"
		JOY_BUTTON_Y: return "Y"
		JOY_BUTTON_LEFT_SHOULDER: return "L1" if hand else "LB"
		JOY_BUTTON_RIGHT_SHOULDER: return "R1" if hand else "RB"
		JOY_BUTTON_LEFT_STICK: return "L3" if hand else "LS"
		JOY_BUTTON_RIGHT_STICK: return "R3" if hand else "RS"
		JOY_BUTTON_DPAD_UP: return "▲"
		JOY_BUTTON_DPAD_DOWN: return "▼"
		JOY_BUTTON_DPAD_LEFT: return "◀"
		JOY_BUTTON_DPAD_RIGHT: return "▶"
		JOY_BUTTON_BACK: return "Select"
		JOY_BUTTON_START: return "Start"
	return Lang.t("Taste %d") % int(p[1])


static func pad_label(action: String) -> String:
	var p := pad_inputs(action)
	return "–" if p.is_empty() else pad_name(p[0])


static func help(kind: String) -> String:
	if kind != "pad":
		return Lang.t(HELP[kind])
	var out := []
	for q in PAD_HELP:
		if q[0] == "":
			out.append(Lang.t(q[1]))
		elif not pad_inputs(q[0]).is_empty():
			out.append(pad_label(q[0]) + " " + Lang.t(q[1]))
	return " · ".join(out)


## Neue Controller-Taste; lag dort schon etwas, tauschen die beiden ihre Plätze.
static func rebind_pad(action: String, input: Array) -> void:
	var old := pad_inputs(action)
	for other: String in PAD:
		if other == action or other in PAD_FIXED:
			continue
		var kept := pad_inputs(other).filter(func(p: Array) -> bool: return not (p[0] == input[0] and int(p[1]) == int(input[1]) and signf(p[2] if p.size() > 2 else 0.0) == signf(input[2] if input.size() > 2 else 0.0)))
		if kept.size() < pad_inputs(other).size():
			custom_pad[other] = kept[0] if not kept.is_empty() else (old[0] if not old.is_empty() else [])
	custom_pad[action] = input
	apply_bindings()


static func apply_bindings() -> void:
	for a in KEYS:
		if InputMap.has_action(a):
			InputMap.erase_action(a)
		InputMap.add_action(a, deadzone)
		if custom_keys.has(a) and int(custom_keys[a]) > 0:
			var e := InputEventKey.new()
			e.physical_keycode = int(custom_keys[a])
			InputMap.action_add_event(a, e)
		else:
			for k in KEYS[a]:
				var e := InputEventKey.new()
				e.physical_keycode = k
				InputMap.action_add_event(a, e)
		for p in pad_inputs(a):
			if p[0] == "btn":
				var e := InputEventJoypadButton.new()
				e.device = -1
				e.button_index = p[1]
				InputMap.action_add_event(a, e)
			else:
				var e := InputEventJoypadMotion.new()
				e.device = -1
				e.axis = p[1]
				e.axis_value = p[2]
				InputMap.action_add_event(a, e)
	for m in [["gun", MOUSE_BUTTON_LEFT], ["weapon", MOUSE_BUTTON_RIGHT], ["alt", MOUSE_BUTTON_MIDDLE]]:
		var e := InputEventMouseButton.new()
		e.button_index = m[1]
		InputMap.action_add_event(m[0], e)


static func rebind(action: String, keycode: int) -> void:
	custom_keys[action] = keycode
	apply_bindings()


static func reset_bindings() -> void:
	custom_keys.clear()
	custom_pad.clear()
	apply_bindings()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	apply_bindings()
	# Die Engine kennt fürs Menü nur das Steuerkreuz: Bestätigen und Zurück gehören auf A und B
	for q in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var e := InputEventJoypadButton.new()
		e.device = -1
		e.button_index = q[1]
		if not InputMap.action_has_event(q[0], e):
			InputMap.action_add_event(q[0], e)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not Input.get_connected_joypads().is_empty():
		device = "pad"
	elif DisplayServer.is_touchscreen_available() and OS.has_feature("mobile"):
		device = "touch"


## Knöpfe rechts unten, Abstände vom Rand aus gemessen.
func buttons() -> Dictionary:
	var s := size - Vector2(Ui.notch(self).y, 0)
	return {
		"gun": [Vector2(s.x - 110, s.y - 120), 66.0, "mg", Color("ffd27a")],
		"weapon": [Vector2(s.x - 250, s.y - 90), 52.0, "rakete", Ui.RUST],
		"alt": [Vector2(s.x - 232, s.y - 210), 42.0, "hagel", Color("ffb59e")],
		"special": [Vector2(s.x - 122, s.y - 262), 50.0, "spezial", Ui.AMBER],
		"turbo": [Vector2(s.x - 368, s.y - 78), 48.0, "nitro", Color("7fd4ff")],
		"drift": [Vector2(s.x - 344, s.y - 186), 42.0, "drift", Ui.SAND],
		"swap": [Vector2(s.x - 232, s.y - 312), 36.0, "lader", Ui.SAND],
	}


func _input(e: InputEvent) -> void:
	var was := device
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.4):
		device = "pad"
	elif e is InputEventKey:
		device = "keys"
	elif e is InputEventMouseButton and e.device != InputEvent.DEVICE_ID_EMULATION:
		device = "keys"
	elif e is InputEventScreenTouch:
		device = "touch"
	if was != device:
		device_changed.emit(device)
		stick_id = -1
		stick = Vector2.ZERO
		held.clear()
		queue_redraw()
	if not is_visible_in_tree():
		return
	if e.is_action_pressed("pause"):
		pause_pressed.emit()
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("mute") and Net.online:
		Voice.toggle()
	elif e.is_action_pressed("chat") and Net.online:
		chat_pressed.emit()
		get_viewport().set_input_as_handled()
	elif hud and hud.game and hud.game.is_spectating():
		if e.is_action_pressed("left") or e.is_action_pressed("weapon"):
			spec_step.emit(-1)
		elif e.is_action_pressed("right") or e.is_action_pressed("swap") or e.is_action_pressed("gun"):
			spec_step.emit(1)
	if mouse_cam and e is InputEventMouseMotion and device == "keys":
		_mouse_yaw = clampf(_mouse_yaw - e.relative.x * 0.0035, -1.1, 1.1)
	if e is InputEventScreenTouch:
		_touch(e.index, e.position, e.pressed)
	elif e is InputEventScreenDrag and e.index == stick_id:
		stick = ((e.position - stick_base) / 95.0).limit_length(1.0)
		queue_redraw()


func _touch(id: int, p: Vector2, down: bool) -> void:
	queue_redraw()
	if not down:
		held.erase(id)
		if id == stick_id:
			stick_id = -1
			stick = Vector2.ZERO
		return
	if p.x < size.x * 0.42 and p.y > size.y * 0.3 and not _watching():
		stick_id = id
		stick_base = p
		stick = Vector2.ZERO
		return
	if p.distance_to(Vector2(size.x * 0.5, 34)) < 44.0:
		pause_pressed.emit()
		return
	if Net.online and p.distance_to(Vector2(size.x * 0.5 + 64, 34)) < 34.0:
		chat_pressed.emit()
		return
	if Net.online and p.distance_to(Vector2(size.x * 0.5 - 64, 34)) < 34.0:
		Voice.toggle()
		queue_redraw()
		return
	if _watching():
		spec_step.emit(-1 if p.x < size.x * 0.5 else 1)
		return
	var b := buttons()
	for n in b:
		if p.distance_to(b[n][0]) < b[n][1] * 1.15:
			held[id] = n
			if n == "swap":
				tapped_swap = true
			if n == "special" or n == "weapon":
				rumble(24, 0.5, 0.35)
			return


func _on(action: String) -> bool:
	return Input.is_action_pressed(action) or action in held.values()


func read() -> Dictionary:
	var out := {"throttle": 0.0, "steer": 0.0, "bits": 0, "swap": false}
	if not is_visible_in_tree():
		return out
	out.throttle = Input.get_action_strength("gas") - Input.get_action_strength("back")
	var x := Input.get_action_strength("right") - Input.get_action_strength("left")
	out.steer = clampf(signf(x) * pow(absf(x), 1.4) * steer_sens, -1.0, 1.0)
	if stick_id >= 0:
		out.steer = clampf(signf(stick.x) * pow(absf(stick.x), 1.3) * steer_sens, -1.0, 1.0)
		out.throttle = -1.0 if stick.y > 0.55 else 1.0
	elif device == "touch" and _on("turbo"):
		out.throttle = 1.0
	var b := 0
	for a in [["drift", 1], ["gun", 2], ["weapon", 4], ["alt", 8], ["special", 16], ["turbo", 32]]:
		if _on(a[0]):
			b |= a[1]
	out.bits = b
	out.swap = Input.is_action_just_pressed("swap") or tapped_swap
	tapped_swap = false
	return out


func look_yaw(dt: float) -> float:
	if not is_visible_in_tree():
		cam_yaw = 0.0
		_mouse_yaw = 0.0
		return 0.0
	var want := _mouse_yaw if mouse_cam else 0.0
	_mouse_yaw = lerpf(_mouse_yaw, 0.0, 1.0 - exp(-2.2 * dt))
	if not Input.get_connected_joypads().is_empty():
		var rx := Input.get_joy_axis(Input.get_connected_joypads()[0], JOY_AXIS_RIGHT_X)
		if absf(rx) > deadzone:
			want = -rx * 1.15
	cam_yaw = lerpf(cam_yaw, want, 1.0 - exp(-10.0 * dt))
	return cam_yaw


func looking_back() -> bool:
	return is_visible_in_tree() and Input.is_action_pressed("look")


func _watching() -> bool:
	return hud != null and hud.game != null and hud.game.is_spectating()


func _draw() -> void:
	if device != "touch":
		return
	# Wer zuschaut, hat nichts zu lenken: nur tippen zum Wechseln
	if not _watching():
		var c := stick_base if stick_id >= 0 else Vector2(170 + Ui.notch(self).x, size.y - 170)
		draw_circle(c, 95, Color(0.08, 0.07, 0.06, 0.4))
		draw_arc(c, 95, 0, TAU, 40, Color(Ui.SAND, 0.4), 3, true)
		for i in 4:
			var d := Vector2.UP.rotated(i * PI / 2.0)
			draw_colored_polygon(PackedVector2Array([c + d * 84, c + d * 70 + d.orthogonal() * 9, c + d * 70 - d.orthogonal() * 9]), Color(Ui.SAND, 0.5))
		draw_circle(c + stick * 95.0, 40, Color(Ui.SAND, 0.5))
		draw_arc(c + stick * 95.0, 40, 0, TAU, 30, Color(Ui.DARK, 0.6), 3, true)
		var b := buttons()
		for n in b:
			_button(b[n][0], b[n][1], _icon(n, b[n][2]), b[n][3], n in held.values())
	_button(Vector2(size.x * 0.5, 34), 24, "pause", Ui.SAND, false)
	if Net.online:
		_button(Vector2(size.x * 0.5 + 64, 34), 24, "chat", Ui.SAND, false)
		_button(Vector2(size.x * 0.5 - 64, 34), 24, "mikro_aus" if Voice.muted else "mikro", Ui.RUST if Voice.muted else Ui.SAND, false)


## Waffenknöpfe zeigen, was gerade geladen ist.
func _icon(n: String, other: String) -> String:
	var v: Vehicle = hud.game.me() if hud else null
	if v == null:
		return other
	if n == "special":
		return Data.VEHICLES[v.kind].icon
	if n == "weapon" and not v.slots.is_empty():
		return Data.WEAPONS[v.slots[v.slot][0]].icon
	return other


func _button(p: Vector2, r: float, icon: String, col: Color, on: bool) -> void:
	draw_circle(p, r, Color(col, 0.45) if on else Color(0.08, 0.07, 0.06, 0.55))
	draw_arc(p, r, 0, TAU, 36, Color(col, 0.9), 3, true)
	draw_arc(p, r - 6.0, 0, TAU, 36, Color(col, 0.18), 2, true)
	var s := r * 1.05
	if icon == "drift":
		for i in 2:
			draw_polyline(PackedVector2Array([p + Vector2(-0.36 + i * 0.4, 0.45) * r, p + Vector2(-0.46 + i * 0.4, 0.1) * r, p + Vector2(-0.2 + i * 0.4, -0.2) * r, p + Vector2(0.02 + i * 0.4, -0.5) * r]), Color(col, 0.95), 7.0, true)
		return
	draw_texture_rect(Data.icon(icon), Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(1, 1, 1, 1) if on else col)


var was_watching := false

func _process(_dt: float) -> void:
	if _watching() != was_watching:
		was_watching = not was_watching
		held.clear()
		stick_id = -1
		stick = Vector2.ZERO
		queue_redraw()
	Voice.ptt_held = Input.is_action_pressed("ptt")
	if device == "touch" and is_visible_in_tree() and Engine.get_process_frames() % 10 == 0:
		queue_redraw()
