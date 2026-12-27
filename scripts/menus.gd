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
			"%s  ·  %s  ·  %s" % [veh.name, Lang.t(str(Data.ARENAS[int(c.arena)].name)), Lang.t(str(Data.MODES[c.mode]))],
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
