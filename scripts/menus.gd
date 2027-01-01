class_name Menus
## Ausgelagerte Menü-Seiten (Herausforderungen), damit main.gd übersichtlich bleibt.


static func challenges(main: Node, box: VBoxContainer) -> void:
	var done_n := 0
	for c: Dictionary in Challenges.LIST:
		if Challenges.done.get(c.id, false):
			done_n += 1
	var sub := Ui.label(
		"%s  (%d / %d)" % [Lang.t("Meistere feste Szenarien für Bonus-Schrott."), done_n, Challenges.LIST.size()],
		15, Ui.MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(sub)
	var roll := ScrollContainer.new()
	roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.follow_focus = true
	box.add_child(roll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	roll.add_child(list)
	var first_btn: Button = null
	for c: Dictionary in Challenges.LIST:
		var is_done: bool = Challenges.done.get(c.id, false)
		var plate := PanelContainer.new()
		plate.add_theme_stylebox_override(
			"panel",
			Ui.plate(Color("241f1a"), Ui.GREEN if is_done else Color("6a5f50"), false, 10))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		plate.add_child(row)
		var veh: Dictionary = Data.VEHICLES[int(c.kind)]
		row.add_child(Ui.icon(veh.icon, 32, Ui.GREEN if is_done else Ui.AMBER))
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 2)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		var title_l := Ui.label(Lang.t(str(c.name)) + ("  ✓" if is_done else ""), 19, Ui.GREEN if is_done else Ui.AMBER)
		title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title_l)
		var badge := Ui.label(
			Lang.t("Erledigt") if is_done else "+%d %s" % [int(c.reward), Lang.t("Schrott")],
			15, Ui.GREEN if is_done else Ui.SAND)
		head.add_child(badge)
		col.add_child(head)
		var desc := Ui.label(Lang.t(str(c.text)), 14, Ui.SAND)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size.x = 340
		col.add_child(desc)
		var meta := Ui.label(
			"%s  ·  %s  ·  %s" % [veh.name, Lang.t(str(Data.ARENAS[int(c.arena)].name)), Lang.t(str(Data.MODES[c.mode]))]
			+ ("  ·  " + Lang.t(str(Data.MUTATORS[int(c.mutator)].name)) if int(c.get("mutator", 0)) > 0 else ""),
			13, Ui.MUTED)
		col.add_child(meta)
		row.add_child(col)
		var go := Ui.button("Starten", func() -> void: Net.start_challenge(c), 112, "flamme")
		go.custom_minimum_size.y = 46
		go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		go.add_theme_font_size_override("font_size", 16)
		row.add_child(go)
		if first_btn == null and not is_done:
			first_btn = go
		list.add_child(plate)
	var back := Ui.button("Zurück", main._home)
	box.add_child(back)
	main._focus(first_btn if first_btn != null else back)
	(func() -> void: roll.scroll_vertical = 0).call_deferred()


## Karte oben rechts bei „Gegen die KI“: was die gewählte Spielart, Arena und der Mutator bedeuten.
static func rules_card(screen: Control) -> void:
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.offset_right = -28 - Ui.notch(screen).y
	p.offset_top = 22
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(p)
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 400
	col.add_theme_constant_override("separation", 3)
	p.add_child(col)
	var lines: Array[Label] = []
	for i in 3:
		lines.append(Ui.label("", 18, Ui.AMBER))
		lines.append(Ui.label("", 15, Ui.SAND))
		lines[-1].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines[-1].custom_minimum_size.x = 400
		col.add_child(lines[-2])
		col.add_child(lines[-1])
	var fill := func() -> void:
		var s: Dictionary = Net.settings
		var mut: int = clampi(int(s.get("mutator", 0)), 0, Data.MUTATORS.size() - 1)
		var arena: Dictionary = {"name": "Arena: Zufall", "text": "Jede Runde eine andere, nie zweimal dieselbe hintereinander."}
		if int(s.arena) >= 0:
			arena = Data.ARENAS[clampi(int(s.arena), 0, Data.ARENAS.size() - 1)]
		var texts := [Data.MODES[s.mode], Data.MODE_TEXT[s.mode], arena.name, arena.text, Data.MUTATORS[mut].name, Data.MUTATORS[mut].text]
		for i in 6:
			lines[i].text = Lang.t(str(texts[i]))
			lines[i].visible = i < 4 or mut > 0
		# Auf Mindestgröße zurück, der rechte Rand bleibt stehen
		p.offset_left = p.offset_right
		p.offset_bottom = p.offset_top
	fill.call()
	screen.set_meta("regeln", fill)
