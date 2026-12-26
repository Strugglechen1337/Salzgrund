extends Node3D
## Schauraum für die Effekte: godot res://tests/effekte.tscn -- --was=knall --out=C:/bild --zeiten=0.05,0.2,0.5
var was := "knall"
var out := ""
var zeiten: Array[float] = [0.04, 0.15, 0.35, 0.7, 1.2, 2.0]
var fx: Node3D


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--was="): was = a.substr(6)
		if a.begins_with("--out="): out = a.substr(6)
		if a.begins_with("--zeiten="):
			zeiten.assign(Array(a.substr(9).split_floats(",")))
	var arena := Arena.make(0)
	add_child(arena)
	arena.build(3)
	Fx.warm()
	fx = Node3D.new()
	add_child(fx)
	var cam := Camera3D.new()
	cam.fov = 60
	add_child(cam)
	var at: Vector3 = arena.spawns[0].origin - Vector3.UP * 0.7
	cam.global_position = at + Vector3(0, 6, 24)
	cam.look_at(at + Vector3(0, 3, 0))
	cam.make_current()
	for i in 12:
		await get_tree().process_frame
	_spawn(at)
	var t := 0.0
	var k := 0
	while k < zeiten.size():
		await get_tree().process_frame
		t += get_process_delta_time()
		if t >= zeiten[k]:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s_%d.jpg" % [out, k], 0.92)
			k += 1
	get_tree().quit()


func _spawn(at: Vector3) -> void:
	match was:
		"knall":
			Fx.boom(fx, at + Vector3(-9, 0.6, 0), 4.0)
			Fx.boom(fx, at + Vector3(4, 0.6, -4), 9.0)
		"krater":
			Fx.boom(fx, at + Vector3(-6, 0.3, 0), 5.0, true)
			Fx.boom(fx, at + Vector3(7, 0.3, 0), 2.5)
		"feuer":
			for i in 3:
				var f := Fx.flame([0.55, 1.15, 3.2][i], [14, 28, 46][i])
				fx.add_child(f)
				f.global_position = at + Vector3([-8, -4, 5][i], 0, 0)
			var b := Fx.fire()
			fx.add_child(b)
			b.global_position = at + Vector3(12, 0.5, 0)
			var j := Fx.jet_flame()
			fx.add_child(j)
			j.global_position = at + Vector3(-13, 1.0, 5)
			j.rotation.y = -PI * 0.5
			Fx.emit(j, true)
		"waffen":
			for i in 5:
				Fx.muzzle(fx, at + Vector3(-9 + i * 4, 1.5, 8), Vector3.RIGHT, [0.75, 1.0, 1.5, 2.6, 4.0][i])
			Fx.bolt(fx, at + Vector3(-8, 4, 4), at + Vector3(6, 5, 4), Color(0.45, 0.75, 1.0, 0.95), 0.13, 0.4)
			for i in 5:
				Fx.wave(fx, at + Vector3(-6 + i * 1.4, 8, 0), 2.6 + i * 1.0, Color(1.0, 0.9, 0.72, 0.8), 0.34 + i * 0.07, Vector3.RIGHT, Vector3.RIGHT * (5.0 + i * 2.0))
			Fx.casing(fx, at + Vector3(0, 2, 16), Vector3.RIGHT, Vector3.ZERO)
			Fx.chips(fx, at + Vector3(2, 2, 12), Vector3.ZERO, Color("c9952a"), 12)
