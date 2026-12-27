extends Node
## Erzeugt das Startbild. Die Oberflächen kommen aus tools/flaechen.py. Aufruf: tools/run.sh vor res://tools/vorbereiten.tscn


func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1000, 260)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var box := VBoxContainer.new()
	box.theme = Ui.theme()
	box.position = Vector2(60, 20)
	box.custom_minimum_size.x = 880
	box.add_child(Ui.title("SALZGRUND", 132))
	box.add_child(Ui.stripes(880))
	vp.add_child(box)
	for i in 6:
		await get_tree().process_frame
	vp.get_texture().get_image().save_png("res://assets/startbild.png")
	print("Startbild angelegt")
	get_tree().quit()
