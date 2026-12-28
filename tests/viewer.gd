extends SceneTree
## Modelle einzeln abbilden: godot -s tests/viewer.gd -- ORDNER Name[:Schaden] ...

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var root3 := Node3D.new()
	root.add_child(root3)
	root3.add_child(load("res://scripts/arena.gd").environment())
	root3.add_child(load("res://scripts/arena.gd").sunlight())
	var fm := PlaneMesh.new()
	fm.size = Vector2(300, 300)
	fm.material = load("res://scripts/arena.gd").sand(Color(0.62, 0.55, 0.5))
	var g := MeshInstance3D.new()
	g.mesh = fm
	root3.add_child(g)
	var cam := Camera3D.new()
	cam.fov = 38
	root3.add_child(cam)
	for a in args.slice(1):
		var bits := a.split(":")
		var hurt := float(bits[1]) if bits.size() > 1 else 0.0
		var n := Node3D.new()
		root3.add_child(n)
		var box := AABB()
		if bits[0].begins_with("fahrzeug"):
			var kind := int(bits[0].trim_prefix("fahrzeug"))
			var b: Dictionary = load("res://scripts/vehicle_builder.gd").build(kind, int(bits[2]) if bits.size() > 2 else 0, int(bits[3]) if bits.size() > 3 else 0, Array(bits[4].split("")).map(func(c: String) -> int: return int(c)) if bits.size() > 4 else [0, 0, 0, 0, 0, 0, 0])
			n.add_child(b.root)
			var s: Vector3 = load("res://scripts/data.gd").VEHICLES[kind].size
			b.root.position.y = s.y * 0.5 + 0.1 + b.radius
			for p in b.parts:
				p.node.visible = hurt < [0.3, 0.55, 0.8][p.level - 1]
				p.node.set_instance_shader_parameter("zones", Vector4.ONE * hurt)
			b.body.set_instance_shader_parameter("zones", Vector4.ONE * hurt)
			b.body.set_instance_shader_parameter("burnt", 1.0 if hurt >= 1.0 else 0.0)
			box = AABB(-s * 0.6, s * 1.2)
			box.position.y = 0.2
		else:
			var mi: MeshInstance3D = load("res://scripts/models.gd").node(bits[0], Transform3D.IDENTITY, Models.house(args.find(a), 1.3) if bits[0].begins_with("haus") or bits[0] == "kirche" or bits[0] == "fabrik" else (Models.junk(args.find(a) + 1) if bits[0].begins_with("wrack") or bits[0].begins_with("schrott") else {}))
			n.add_child(mi)
			box = mi.get_aabb()
			if box.position.y < -1.0 and box.end.y < 3.0:
				mi.position.y = -box.position.y
				box.position.y = 0
		var c := box.get_center()
		var r := box.size.length() * 0.5 * float(OS.get_environment("NAH") if OS.has_environment("NAH") else "1")
		for v in 2 if bits[0].begins_with("fahrzeug") or OS.has_environment("ZWEI") else 1:
			var dir: Vector3 = [Vector3(-0.62, 0.36, -1), Vector3(0.75, 0.5, 1)][v].normalized()
			cam.look_at_from_position(c + dir * (r / tan(deg_to_rad(19)) * 0.92 + 0.5), c)
			for i in 6:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(args[0].path_join("%s_%s%d.png" % [bits[0] + ("_%s_%s" % [bits[2], bits[3]] if bits.size() > 3 else "") + ("_" + bits[4] if bits.size() > 4 else ""), str(int(hurt * 100)), v]))
		n.free()
	quit()
