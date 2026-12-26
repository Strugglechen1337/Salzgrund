class_name Curtain
extends Control
## Ladebild vor jeder Runde. Dahinter entsteht die Arena und alle Effekte laufen einmal zur Probe,
## damit im Gefecht nichts ruckelt, wenn etwas zum ersten Mal explodiert.

const TIPS := [
	"Treffer an der Front kosten Motorleistung. Dreh dem Gegner lieber die Seite zu.",
	"Die zweite Schussart kostet mehr Munition, trifft aber oft gleich mehrere.",
	"Driften und Treffer füllen den Turbo schneller auf.",
	"Rote und gelbe Fässer explodieren. Warte, bis jemand danebensteht.",
	"Minen und Krähenfüße wirken am besten, wenn dir jemand folgt.",
	"Wer immer dieselbe Ecke trifft, schießt dem Gegner ein Rad ab.",
	"Rad verloren? Der Wagen zieht zur Seite, bis du eine Reparatur findest.",
	"Der Stahlmantel hält auch Rammstöße aus. Nutze ihn zum Angriff.",
]

var game: Node3D
var art: Texture2D = load("res://assets/startbild.png")
var tip := ""
var a := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Ui.theme()
	hide()


func _process(dt: float) -> void:
	var on: bool = game.active and game.hold
	if on and a < 1.0:
		tip = TIPS[randi() % TIPS.size()]
		a = 1.0
	elif not on:
		a = maxf(0.0, a - dt * 2.5) if game.active else 0.0
	visible = a > 0.0
	mouse_filter = MOUSE_FILTER_STOP if on else MOUSE_FILTER_IGNORE
	if visible:
		queue_redraw()


func _draw() -> void:
	modulate.a = a
	draw_rect(Rect2(Vector2.ZERO, size), Color("12110d"))
	var w := minf(size.x * 0.5, 720.0)
	var h := w * art.get_height() / art.get_width()
	draw_texture_rect(art, Rect2((size.x - w) * 0.5, size.y * 0.42 - h * 0.6, w, h), false)
	var font := get_theme_default_font()
	var place: Dictionary = Data.ARENAS[game.cfg.get("arena", 0)]
	draw_string(font, Vector2(0, size.y * 0.69), place.name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, size.x, 40, Ui.SAND)
	draw_string(font, Vector2(0, size.y * 0.69 + 30), place.text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, Ui.MUTED)
	var what := "Arena wird geladen" if not game.told else "Warte auf Mitfahrer"
	draw_string(font, Vector2(0, size.y * 0.60), what + ".".repeat(1 + int(Time.get_ticks_msec() / 400.0) % 3), HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, Ui.AMBER)
	draw_multiline_string(font, Vector2(size.x * 0.15, size.y * 0.86), tip, HORIZONTAL_ALIGNMENT_CENTER, size.x * 0.7, 20, -1, Ui.SAND)
