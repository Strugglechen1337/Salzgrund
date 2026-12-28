extends "res://scripts/game.gd"
## Run with: godot --headless --path . res://tests/feature_regression.tscn

func ev(kind: String, args: Array) -> void:
	if kind == "bounty":
		e_bounty.callv(args)

func _ready() -> void:
	Net.start_cup()
	var line_up := func() -> Array: return Net.last_cfg.roster.map(func(e: Dictionary) -> Array: return [e.vid, e.name, e.kind, e.paint])
	var first_roster: Array = line_up.call()
	Net.next_cup_round()
	assert(line_up.call() == first_roster, "Pokal roster must remain stable")
	Net.cup_points.clear()
	Net.record_cup([{ "vid": 0, "pname": "Alex" }, { "vid": 1, "pname": "Alex" }])
	assert(Net.cup_points[0] == 10 and Net.cup_points[1] == 6, "Same names must keep separate scores")
	var a = Vehicle.new()
	var b = Vehicle.new()
	a.vid = 0
	a.pname = "Alex"
	b.vid = 1
	b.pname = "Alex"
	_bounty_kill(a, b)
	assert(bounty_target == 0 and bounty_scores[0] == 1 and bounty_value == 3)
	_bounty_kill(a, b)
	assert(bounty_value == 4 and bounty_scores[0] == 2)
	_bounty_kill(b, a)
	assert(bounty_scores[1] == 5 and bounty_target == 1)
	a.free()
	b.free()
	print("Feature regression tests passed")
	get_tree().quit()
