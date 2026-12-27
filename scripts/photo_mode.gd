class_name PhotoMode
extends Control
## Fotomodus aus dem Solo-Pause-Menü: freie Orbit-Kamera um das eingefrorene Gefecht.

var main: Node
var game: Node3D
var saved_xf := Transform3D.IDENTITY
var saved_fov := 68.0
var pivot := Vector3.ZERO
var yaw := 0.5
var pitch := 0.25
var dist := 12.0
var dragging := false
var show_ui := true
var toast := ""
var toast_t := 0.0
var bar: PanelContainer
var status_lbl: Label


func open(m: Node) -> void:
	main = m
	game = m.game
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	saved_xf = game.cam.global_transform
	saved_fov = game.cam.fov
	var focus_v: Vehicle = game.watching()
	pivot = focus_v.global_position + Vector3.UP * 1.1 if focus_v else (saved_xf.origin - saved_xf.basis.z * 10.0)
	var off := saved_xf.origin - pivot
	dist = clampf(off.length(), 4.5, 36.0)
	yaw = atan2(off.x, off.z)
	pitch = clampf(asin(clampf(off.y / maxf(0.1, dist), -0.9, 0.9)), -0.15, 1.35)
	main.hud.hide()
	main.controls.hide()
	if is_instance_valid(main.popup):
		main.popup.queue_free()
		main.popup = null
	_build_bar()
	_apply_cam()


func _build_bar() -> void:
	bar = PanelContainer.new()
	bar.theme = Ui.theme()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 24
	bar.offset_right = -24
	bar.offset_top = -78
	bar.offset_bottom = -16
	add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	bar.add_child(row)
	var hint := Ui.label("Maus/Stick: Drehen · Rad/Q/E: Zoom · WASD: Schwenken · H: UI aus", 15, Ui.SAND)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(hint)
	status_lbl = Ui.label("", 15, Ui.GREEN)
	row.add_child(status_lbl)
	var shot_b := Ui.button("Foto (F12)", _shoot, 128)
	shot_b.custom_minimum_size.y = 40
	shot_b.add_theme_font_size_override("font_size", 15)
	row.add_child(shot_b)
	var exit_b := Ui.button("Zurück", close, 106)
	exit_b.custom_minimum_size.y = 40
	exit_b.add_theme_font_size_override("font_size", 15)
	row.add_child(exit_b)


func close() -> void:
	if is_instance_valid(game) and is_instance_valid(game.cam):
		game.cam.global_transform = saved_xf
		game.cam.fov = saved_fov
	if is_instance_valid(main):
		main.photo = null
		main.hud.show()
		main._pause()
	queue_free()


func _shoot() -> void:
	var was := bar.visible
	bar.hide()
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://fotos")
	var fname := "salzgrund_%s.jpg" % Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var full := "user://fotos/" + fname
	get_viewport().get_texture().get_image().save_jpg(full, 0.92)
	bar.visible = was
	Sfx.ui("klick", -3.0)
	toast = Lang.t("Foto gespeichert:") + " " + fname
	toast_t = 3.0
	if is_instance_valid(status_lbl):
		status_lbl.text = toast


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			dragging = e.pressed
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			dist = clampf(dist * 0.9, 3.5, 42.0)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			dist = clampf(dist * 1.12, 3.5, 42.0)
	elif e is InputEventMouseMotion and dragging:
		yaw -= e.relative.x * 0.006
		pitch = clampf(pitch + e.relative.y * 0.005, -0.2, 1.42)


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close()
		elif e.keycode == KEY_H:
			show_ui = not show_ui
			bar.visible = show_ui
			get_viewport().set_input_as_handled()
		elif e.keycode in [KEY_F12, KEY_SPACE, KEY_ENTER]:
			get_viewport().set_input_as_handled()
			_shoot()
	elif e is InputEventJoypadButton and e.pressed:
		if e.button_index == JOY_BUTTON_B:
			get_viewport().set_input_as_handled()
			close()
		elif e.button_index == JOY_BUTTON_A:
			get_viewport().set_input_as_handled()
			_shoot()
		elif e.button_index == JOY_BUTTON_Y:
			show_ui = not show_ui
			bar.visible = show_ui
			get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.cam):
		queue_free()
		return
	if toast_t > 0.0:
		toast_t -= dt
		if toast_t <= 0.0 and is_instance_valid(status_lbl):
			status_lbl.text = ""
	# Tastatur & Controller-Sticks
	var rot_x := (1.0 if Input.is_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_key_pressed(KEY_LEFT) else 0.0)
	var rot_y := (1.0 if Input.is_key_pressed(KEY_UP) else 0.0) - (1.0 if Input.is_key_pressed(KEY_DOWN) else 0.0)
	var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if absf(rx) > 0.18:
		rot_x += rx
	if absf(ry) > 0.18:
		rot_y -= ry
	yaw -= rot_x * 1.9 * dt
	pitch = clampf(pitch + rot_y * 1.4 * dt, -0.2, 1.42)
	var zoom_d := (1.0 if Input.is_key_pressed(KEY_E) else 0.0) - (1.0 if Input.is_key_pressed(KEY_Q) else 0.0)
	zoom_d += Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT)
	dist = clampf(dist + zoom_d * 14.0 * dt, 3.5, 42.0)
	var move_x := (1.0 if Input.is_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) else 0.0)
	var move_z := (1.0 if Input.is_key_pressed(KEY_S) else 0.0) - (1.0 if Input.is_key_pressed(KEY_W) else 0.0)
	var lx := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	var ly := Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	if absf(lx) > 0.18:
		move_x += lx
	if absf(ly) > 0.18:
		move_z += ly
	if absf(move_x) > 0.01 or absf(move_z) > 0.01:
		var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		pivot += (right * move_x - fwd * move_z) * 14.0 * dt
		pivot.x = clampf(pivot.x, -105.0, 105.0)
		pivot.z = clampf(pivot.z, -105.0, 105.0)
	_apply_cam()


func _apply_cam() -> void:
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	var pos := pivot + offset
	if game.arena:
		pos.y = maxf(pos.y, game.arena.height(pos.x, pos.z) + 0.6)
	game.cam.look_at_from_position(pos, pivot)
