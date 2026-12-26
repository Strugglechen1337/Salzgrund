extends SceneTree
## Zeichnet die App-Symbole aus den SVG-Vorlagen: godot --headless -s tools/icon_png.gd


func _init() -> void:
	for t in [["res://icon.svg", "res://assets/icon_192.png", 192], ["res://assets/icon_vorne.svg", "res://assets/icon_vorne.png", 432], ["res://assets/icon_hinten.svg", "res://assets/icon_hinten.png", 432]]:
		var text := FileAccess.get_file_as_string(t[0])
		var img := Image.new()
		img.load_svg_from_string(text, 1.0)
		img.load_svg_from_string(text, float(t[2]) / img.get_width())
		img.resize(t[2], t[2], Image.INTERPOLATE_LANCZOS)
		img.save_png(t[1])
		print(t[1], " ", img.get_size())
	quit()
