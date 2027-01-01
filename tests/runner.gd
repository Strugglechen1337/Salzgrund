extends Node
## Testläufe über die Kommandozeile: -- --test=bots | host | join | shots | seiten | lauf [--out=Ordner] [--mode=...] [--seed=n]

var main: Node
var kind := ""
var out := ""
var mode := "gefecht"
var t := 0.0
var stats := {"air": 0.0, "stuck": 0.0, "max": 0.0, "sum": 0.0, "samples": 0}
var used := {}
var said := 0
var lost := false
var pic := 0


func _ready() -> void:
	out = _arg("out", "user://bilder")
	mode = _arg("mode", "gefecht")
	main.game.feed.connect(func(s: String, _c: Color) -> void: print("[%6.1f] %s" % [main.game.time, s]))
	main.game.banner.connect(func(s: String, _c: Color) -> void: print("[%6.1f] == %s ==" % [main.game.time, s]))
	main.game.killed.connect(func(a: Vehicle, b: Vehicle, w: int) -> void: print("[%6.1f] %s > %s mit %d" % [main.game.time, a.pname if a else "-", b.pname, w]))
	main.game.ended.connect(_end)
	Net.left.connect(func(r: String) -> void:
		print("GETRENNT: ", r)
		if kind == "join" and lost == false and main.game.time > 0.0:
			lost = true)
	Net.chatted.connect(func(who: String, text: String, id: int) -> void: print("CHAT %d %s: %s" % [id, who, text]))
	main.game.autopilot = true
	Voice.fake = true  # nie das echte Mikrofon
	Voice.muted = false
	if kind in ["host", "join"]:
		_dress()
	Net.settings = {"mode": mode, "bots": 5, "diff": 1, "arena": int(_arg("arena", "0")), "back": int(_arg("back", "0")), "mutator": int(_arg("mutator", "0"))}
	seed(int(_arg("seed", "11")))
	if kind == "bots" and _arg("wagen", "") != "":
		Net.settings.kinds = Array(_arg("wagen", "").split(",")).map(func(k: String) -> int: return int(k))
		Net.me.kind = Net.settings.kinds[-1]
	match kind:
		"bots", "orte":
			Net.start_match.call_deferred()
		"shots":
			_shots()
		"pad":
			_pad.call_deferred()
		"fahrt":
			_track.call_deferred()
		"stimme":
			_codec.call_deferred()
		"netz":
			_web.call_deferred()
		"seiten":
			_pages()
		"arena":
			_views.call_deferred()
		"pokal":
			_cup.call_deferred()
		"kopfgeld":
			_bounty.call_deferred()
		"spezial":
			_special_shot.call_deferred()
		"ereignis":
			_event.call_deferred()
		"kamera":
			_survey.call_deferred()
		"finale":
			_finale.call_deferred()
		"anzeige":
			_signs.call_deferred()
		"aufgaben":
			_tasks.call_deferred()
		"host":
			Net.me.name = "Windows-Gast"
			Net.me.kind = 3
			print("host: ", Net.host())
			main._lobby()
			Net.lobby_changed.connect(func() -> void:
				if Net.players.size() >= 2 and not Net.in_match:
					for p in Net.players.values():
						if p.ready:
							Net.settings = {"mode": mode, "bots": 3, "diff": 1, "arena": int(_arg("arena", "0")), "back": int(_arg("back", "0")), "kinds": Array(_arg("wagen", "11,12,13").split(",")).map(func(k: String) -> int: return int(k))}
							print("Lobby: ", Net.players)
							Net.chat("Alle da, ich starte.")
							Net.start_match.call_deferred()
							return)
		"einladen", "folgen":
			_invite.call_deferred()
		"join":
			Net.me.name = "Android-Gast"
			Net.me.kind = 0
			Net.start_search()
			var ip := _arg("ip", "")
			Net.found.connect(func(h: Dictionary) -> void:
				if not Net.online:
					print("gefunden: ", h)
					Net.join(h.ip)
					main._lobby()
					await get_tree().create_timer(1.0).timeout
					for i in 6:
						Net.chat("Nachricht %d\nmit Umbruch" % i)
					Net.me.ready = true
					Net.changed_me())
			if ip != "":
				Net.found.emit({"ip": ip})


## Ruckler: Bilder, die nach dem Startschuss länger als 50 ms brauchen
var last_ms := 0
var hitches := []
var shown := 0
func _process(_dt: float) -> void:
	var now := Time.get_ticks_msec()
	if main.game.running and last_ms > 0:
		shown += 1
		_lens()
		if now - last_ms > 50:
			hitches.append("%.1f s: %d ms" % [main.game.time, now - last_ms])
	last_ms = now


## Steckt die Linse in Bauten oder in einem Wagen? Dritter Wert: Sie klebt am Blech des eigenen Wagens.
var inside := [0, 0, 0]
var glued := {}  # Ort auf 10 m genau -> Bilder
func _lens() -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.2
	q.shape = ball
	q.transform.origin = main.game.cam.global_position
	for i in 2:
		q.collision_mask = i + 1
		if not main.game.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			inside[i] += 1
	var v: Vehicle = main.game.watching()
	if v and v.visual.visible:
		var s: Vector3 = Data.VEHICLES[v.kind].size * 0.5
		var l := v.to_local(main.game.cam.global_position)
		if absf(l.x) < s.x + 0.9 and l.y > -s.y and l.y < s.y + 1.3 and absf(l.z) < s.z + 0.9:
			inside[2] += 1
			var spot := Vector2i(roundi(v.global_position.x / 10.0) * 10, roundi(v.global_position.z / 10.0) * 10)
			glued[spot] = glued.get(spot, 0) + 1


## Wie lange ein Wagen am selben Fleck (11 m) bleibt
var spots := {}
var longest := 0.0
var spells := 0
var doing := {}
var pace := {}
var stops := {}
func _spot(v: Vehicle) -> void:
	var now: float = main.game.time
	var p := Vector2(v.global_position.x, v.global_position.z)
	if not spots.has(v.vid) or p.distance_to(spots[v.vid][0]) > 11.0 or v.state != Vehicle.ALIVE:
		if spots.has(v.vid) and now - spots[v.vid][1] > 6.0:
			spells += 1
		spots[v.vid] = [p, now]
	var since: float = now - spots[v.vid][1]
	longest = maxf(longest, since)
	if _arg("spur", "") != "" and Engine.get_physics_frames() % 24 == 0 and v.state == Vehicle.ALIVE:
		var a: Dictionary = v.ai
		print("SPUR %s %.1f %s v %.1f gas %.1f lenk %.1f will %s flucht %.1f zurück %.1f fest %.1f nah %.0f ziel %s über %s stun %.1f netz %.1f rad %d an %s" % [v.pname, now, Vector2(v.global_position.x, v.global_position.z).round(), v.speed_fwd(), v.throttle, v.steer, a.get("want"), a.get("flee", 0), a.get("back", 0), a.get("stuck", 0), a.get("near", 0), Vector2(a.goal.x, a.goal.z).round() if a.has("goal") else 0, Vector2(a.aim.x, a.aim.z).round() if a.has("aim") else 0, v.stun_t, v.snare_t, v.bare, v.get_colliding_bodies().map(func(b: Node) -> String: return str(b.get_path()).right(40) + str(b.get_meta_list()))])
	# Ruckartige Stopps zählen: mehr als 5 m/s in einem Zehntel weg, ohne Treffer durch andere Wagen
	var had: Array = pace.get_or_add(v.vid, [])
	had.append(v.linear_velocity.length())
	if had.size() > 6:
		var gone: float = had.pop_front() - had[-1]
		if gone > 5.0 and v.contact_monitor and v.state == Vehicle.ALIVE:
			var on := v.get_colliding_bodies()
			var what: String = "nichts" if on.is_empty() else ("Wagen" if on[0] is Vehicle else ("Gerät" if on[0].has_meta("prop") else "Fels"))
			if what == "Fels":
				var hits := []
				for x in [-0.95, 0.0, 0.95]:
					var from := v.to_global(Vector3(x * Data.VEHICLES[v.kind].size.x * 0.5, 0.1, 0))
					var q := PhysicsRayQueryParameters3D.create(from, from + v.forward() * 4.5 * signf(v.speed_fwd() + 0.1), 1)
					hits.append(not v.get_world_3d().direct_space_state.intersect_ray(q).is_empty())
				what = "frontal" if hits[1] else ("Ecke" if hits[0] or hits[2] else "Seite")
			stops[what] = stops.get(what, 0) + 1
			had.clear()
	if v.contact_monitor and since > 8.0 and fmod(since, 4.0) < 0.016:
		var touch := v.get_colliding_bodies().map(func(b: Node) -> String: return str(b.name) + str(b.get_meta_list()))
		print("KLEMMT %s seit %.0f s bei %s, oben %.2f, Räder %d, Gas %.1f, Lenkung %.1f, Tempo %.1f, stun %.1f, will %s, Berührt %s" % [v.pname, since, v.global_position.round(), v.global_basis.y.y, v.grounded, v.throttle, v.steer, v.speed_fwd(), v.stun_t, v.ai.get("want", "-"), touch])


func _arg(key: String, other: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + key + "="):
			return a.get_slice("=", 1)
	return other


func _physics_process(dt: float) -> void:
	t += dt
	var g: Node = main.game
	if not g.active:
		if t > float(_arg("warten", "40")) and not kind in ["seiten", "shots", "pad"]:
			print("ZEIT ABGELAUFEN ohne Spiel")
			get_tree().quit(1)
		return
	if kind == "orte" and g.running and g.nav:
		_places(g)
		return
	if kind == "join" and g.running:
		# Der Gast fährt Kreise und schießt, damit seine Eingaben geprüft werden
		if g.me():
			g._input_from.rpc_id(1, 1.0 if fmod(t, 7.0) < 5.0 else -1.0, sin(t * 0.7), 2 | 4 | 16 | (32 if int(t) % 4 == 0 else 0), int(t / 6.0))
		if int(t) / 8 > said:
			said = int(t) / 8
			Net.chat("Runde läuft, Sekunde %d" % g.time)
	for v: Vehicle in g.vehicles.values():
		if v.state == Vehicle.ALIVE and g.running:
			stats.samples += 1
			if v.grounded == 0:
				stats.air += 1
			if absf(v.speed_fwd()) < 1.0:
				stats.stuck += 1
			_spot(v)
			var why := "steht" if absf(v.speed_fwd()) < 1.0 else ("rückwärts" if v.speed_fwd() < 0.0 else "vorwärts")
			why += " %s%s" % [v.ai.get("want", "-"), " Flucht" if v.ai.get("flee", 0.0) > 0.0 else ""]
			doing[why] = doing.get(why, 0) + 1
			stats.sum += absf(v.speed_fwd())
			stats.max = maxf(stats.max, v.speed_fwd())
			if not v.global_position.is_finite():
				print("FEHLER: Position ungültig")
				get_tree().quit(1)
	for s in g.arms.shots.values():
		used[Data.WEAPONS[s.w].name] = true
	if kind == "host" and _arg("out", "") != "" and g.running and g.time > pic * 6.0 + 3.0:
		pic += 1
		get_viewport().get_texture().get_image().save_jpg("%s/host%02d.jpg" % [out, pic], 0.9)
	if kind in ["host", "join"] and int(t * 60) % 300 == 0:
		var line := []
		for v: Vehicle in g.vehicles.values():
			line.append("%s %s %d Z%s" % [v.pname, str(v.global_position.round()), v.armor, str((v.zones * 100.0).round())])
		print("%s t=%.0f %s" % [kind, g.time, " | ".join(line)])
	if kind == "bots" and g.limit > 0.0 and int(t * 60) % 1800 == 0:
		print("STAND %.0f s: %s" % [g.time, ", ".join(g.vehicles.values().map(func(v: Vehicle) -> String: return "%s %d/%d" % [v.pname, v.kills, v.rung]))])
	if kind == "bots" and g.mode == "konvoi" and int(t * 60) % 60 == 0 and g.active_convoy():
		var cv: Vehicle = g.active_convoy()
		for v: Vehicle in g.vehicles.values():
			if not v.convoy and v.state == Vehicle.ALIVE:
				var k: Array = hunt.get_or_add(v.team, [0, 0.0, 0])
				var far: float = v.global_position.distance_to(cv.global_position)
				k[0] += 1
				k[1] += far
				k[2] += 1 if far < 40.0 else 0
		if _arg("laster", "") != "":
			print("LASTER %.0f %s %.0f m/s wp %d | %s" % [g.time, str(cv.global_position.round()), cv.linear_velocity.length(), cv.ai.get("wp", 0), " | ".join(g.vehicles.values().filter(func(v: Vehicle) -> bool: return not v.convoy).map(func(v: Vehicle) -> String: return "%d%s %.0fm %.0f/s %s%s>%s ziel %.0f" % [v.vid, "AE"[v.team], v.global_position.distance_to(cv.global_position), v.speed_fwd(), v.ai.get("want", "-"), "!" if v.ai.get("flee", 0.0) > 0.0 else "", v.ai.get("foe", -1), v.global_position.distance_to(v.ai.get("aim", Vector3.ZERO))]))])
		if int(t * 60) % 1800 == 0:
			var hurt: float = g.weapon_damage.keys().reduce(func(sum: float, id: int) -> float: return sum + (g.tally[id][1] if g.tally.has(id) and g.vehicles[id].team == 0 else 0.0), 0.0)
			print("KONVOI %.0f s: Panzerung %.0f von %.0f, Schaden der Angreifer gesamt %.0f, %s" % [g.time, cv.armor, cv.armor_max, hurt, ", ".join(hunt.keys().map(func(tm: int) -> String: return "%s im Mittel %.0f m, nah %d %%" % [["Angreifer", "Eskorte"][tm], hunt[tm][1] / hunt[tm][0], 100 * hunt[tm][2] / hunt[tm][0]]))])
	if kind in ["bots", "host", "join"] and g.time > float(_arg("dauer", "260" if kind == "bots" else "28")):
		_report("Zeitgrenze")


## Liegt etwas, das man erreichen soll, in einem Hindernis? Fundstücke, Kanister, Konvoi-Strecke und Startplätze.
func _places(g: Node) -> void:
	set_physics_process(false)
	var n: Nav = g.nav
	var home: Vector2i = n.open_cell(g.arena.spawns[0].origin)
	var bad := [0]
	var look := func(what: String, p: Vector3, reach: float) -> void:
		# Ein Wagen muss mit der Mitte auf reach Meter herankommen
		var best := INF
		for j in range(-2, 3):
			for i in range(-2, 3):
				var c := n.cell(p) + Vector2i(i, j)
				if n.grid.is_in_boundsv(c) and not n.grid.is_point_solid(c) and not n.grid.get_id_path(home, c).is_empty():
					best = minf(best, n.grid.get_point_position(c).distance_to(Vector2(p.x, p.z)))
		var high: float = p.y - g.arms.floor_at(Vector3(p.x, p.y + 0.5, p.z)).y
		var q := PhysicsPointQueryParameters3D.new()
		q.position = p + Vector3.UP * 0.3
		q.collision_mask = 1
		var within: bool = not g.get_world_3d().direct_space_state.intersect_point(q, 1).is_empty()
		if best > reach or within:
			bad[0] += 1
			print("ORT %s %s: nächster befahrbarer Punkt %.1f m, im Hindernis %s, %.1f m über Grund, Gelände %.1f" % [what, p.round(), best, within, high, g.arena.height(p.x, p.z)])
	look.call("Kanister", g.canister_pos, 3.0)
	for p: Vector3 in g.arena.pickup_spots:
		look.call("Fundstück", p, 3.0)
	for p: Vector3 in g.convoy_route():
		look.call("Konvoi", Vector3(p.x, g.arena.height(p.x, p.z) + 0.8, p.z), 6.0)
	for x: Transform3D in g.arena.spawns:
		look.call("Start", x.origin, 2.5)
	# Großtanks dürfen in nichts stecken
	for t: Dictionary in g.arena.props:
		if t.kind != "megatank":
			continue
		for cs in t.node.get_children():
			if cs is CollisionShape3D:
				var o := PhysicsShapeQueryParameters3D.new()
				o.shape = cs.shape
				o.transform = cs.global_transform.translated(Vector3.UP * 0.4)
				o.collision_mask = 1
				o.exclude = [t.node.get_rid(), g.arena.soil.get_rid()]
				var hits: Array = g.get_world_3d().direct_space_state.intersect_shape(o, 4)
				if not hits.is_empty():
					bad[0] += 1
					print("ORT Tank %s steckt in %s" % [t.pos.round(), hits.map(func(h: Dictionary) -> String: return str(h.collider.name) + str(h.collider.get_meta_list()))])
	print("ORTE %s geprüft, auffällig %d" % [Data.ARENAS[g.cfg.arena].id, bad[0]])
	get_tree().quit()


## Sprachchat: Klangtreue, Rechenzeit und ob das Mikrofon Daten liefert (gezählt wird nur, nichts gespeichert oder verschickt).
func _codec() -> void:
	var x := PackedFloat32Array()
	for i in Voice.FRAMES:
		var q := i / 16000.0
		x.append(sin(q * TAU * 210.0) * 0.2 + sin(q * TAU * 1300.0) * 0.08 + sin(q * TAU * 2900.0) * 0.03)
	var t0 := Time.get_ticks_usec()
	var d: PackedByteArray
	for i in 25:
		d = Voice.encode(x, 1.0)
	var t1 := Time.get_ticks_usec()
	var y: PackedVector2Array
	for i in 25:
		y = Voice.decode(d)
	var t2 := Time.get_ticks_usec()
	var s := 0.0
	var e := 0.0
	for i in Voice.FRAMES:
		s += x[i] * x[i]
		e += pow(x[i] * 32000.0 / 32768.0 - y[i].x, 2.0)
	print("STIMME Rauschabstand %.1f dB, Paket %d Bytes, je Sekunde: packen %.1f ms, auspacken %.1f ms" % [10.0 * log(s / e) / log(10.0), d.size(), (t1 - t0) / 1000.0, (t2 - t1) / 1000.0])
	if _arg("mikro", "") != "":
		var ok := AudioServer.set_input_device_active(true)
		await _wait(1.0)
		print("MIKROFON %s, %d Werte in einer Sekunde bei %d Hz" % [error_string(ok), AudioServer.get_input_frames_available(), AudioServer.get_input_mix_rate()])
		AudioServer.set_input_device_active(false)
	get_tree().quit()


## Für die Netzwerktests ein selbst bemalter, ausgebauter Wagen.
func _dress() -> void:
	var k: int = 3 if kind == "host" else 0
	var im := Image.create_empty(Livery.W, Livery.H, false, Image.FORMAT_RGBA8)
	for i in 60:
		im.fill_rect(Rect2i(randi() % 700, randi() % 440, 40, 24), Color.from_hsv(randf(), 0.8, 0.9))
	Livery.arts[k] = Livery.encode(im)
	Livery.skins[k] = Livery.plain(k)
	Livery.skins[k].on = true
	Livery.skins[k].c = ["1f3f8f", "f2efe6", "f4d93a", "c8281c"]
	Garage.ups[k] = [3, 1, 2, 3, 1, 5, 0]


func _end(title: String, _won: bool) -> void:
	if not kind in ["shots", "seiten", "pad", "fahrt", "pokal", "kopfgeld", "finale", "anzeige", "aufgaben"]:
		_report(title)


func _report(why: String) -> void:
	var n := maxf(1.0, stats.samples)
	if DisplayServer.get_name() != "headless":
		print("RUCKLER %d von %d Bildern: %s" % [hitches.size(), shown, ", ".join(hitches.slice(0, 30))])
	print("KAMERA in Bauten %d, in Wagen %d, am eigenen Blech %d von %d Bildern %s" % [inside[0], inside[1], inside[2], shown, glued if not glued.is_empty() else ""])
	print("FEST längstens %.1f s, über 6 s: %d mal" % [longest, spells])
	var shares := doing.keys().map(func(k: String) -> String: return "%s %.0f%%" % [k, 100.0 * doing[k] / n])
	print("STOPPS je Wagen und Minute: ", ", ".join(stops.keys().map(func(k: String) -> String: return "%s %.1f" % [k, stops[k] * 3600.0 / n])))
	print("TUN ", ", ".join(shares))
	print("ENDE %s | Dauer %.0f s | Luft %.1f %% | Stillstand %.1f %% | Schnitt %.0f, Spitze %.0f km/h" % [why, main.game.time, 100.0 * stats.air / n, 100.0 * stats.stuck / n, stats.sum / n * 3.6, stats.max * 3.6])
	print("Geschosse: ", ", ".join(used.keys()))
	if kind in ["host", "join"]:
		print("STIMMEN empfangen: %s" % Voice.heard)
		for v: Vehicle in main.game.vehicles.values():
			var mat: ShaderMaterial = v.body.get_active_material(0)
			print("WAGEN %s Ausbau %s Lack %s Bild %s" % [v.pname, v.ups, v.skin.get("c", "-") if v.skin.get("on", false) else "Vorlage", mat.get_shader_parameter("has_art") if mat else "?"])
	set_physics_process(false)
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(0)


## Auf Bildern für die Öffentlichkeit steht nie die echte Adresse dieses Rechners.
func _mask(n: Node) -> void:
	if n is Label and (n.text.contains("Heimnetz: ") or n.text.contains("Adresse: ")):
		n.text = n.text.get_slice(": ", 0) + ": 192.168.0.10"
	for c in n.get_children():
		_mask(c)


func _snap(file: String) -> void:
	_mask(main)
	if _arg("nackt", "") != "":
		main.hud.visible = false
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out.path_join(file + ".jpg"), 0.9)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


## Internetspiel gegen den nachgebauten Router aus tests/router.py, nur über die eigene Maschine.
func _invite() -> void:
	Online.pretend = "127.0.0.1"
	Online.ways = ["127.0.0.1"]
	var bad := 0
	for i in 2000:
		var ip := "%d.%d.%d.%d" % [randi() % 256, randi() % 256, randi() % 256, randi() % 256]
		var port := randi() % 65535 + 1
		var secret := randi() % (1 << 20)
		var code := Online.encode(ip, port, secret)
		var back := Online.decode(code.to_lower().replace("-", " "))
		if back.is_empty() or back.address != "%s:%d" % [ip, port] or back.key != secret:
			bad += 1
		var at := randi() % 5
		var typo := code.substr(0, at) + Online.LETTERS[(Online.LETTERS.find(code[at]) + 1 + randi() % 30) % 32] + code.substr(at + 1)
		if not Online.decode(typo).is_empty():
			slips += 1
	print("CODES falsch: %d von 2000, unbemerkte Tippfehler: %d" % [bad, slips])
	if kind == "einladen":
		Net.me.name = "Gastgeber"
		print("host: ", Net.host())
		main._lobby()
		Net.internet.changed.connect(func() -> void:
			print("ZUSTAND %d CODE %s %s" % [Net.internet.state, Net.internet.code, Net.internet.note])
			if not Net.internet.code.is_empty():
				FileAccess.open(out + "/code.txt", FileAccess.WRITE).store_string(Net.internet.code))
		Net.lobby_changed.connect(func() -> void: print("LOBBY ", Net.players.values().map(func(p: Dictionary) -> String: return p.name)))
		Net.internet.open()
		await _wait(float(_arg("dauer", "30")))
		Net.leave()
		await _wait(1.0)
	else:
		Net.me.name = _arg("name", "Gast")
		Net.lobby_changed.connect(func() -> void: print("DRIN mit ", Net.players.values().map(func(p: Dictionary) -> String: return p.name)))
		print("join: ", Net.join(_arg("code", "")))
		await _wait(float(_arg("dauer", "9")))
	get_tree().quit()


var slips := 0
var hunt := {}  # Bande -> [Messungen, Summe der Abstände zum Konvoi, davon nah]


## Drei Pokalrunden im Zeitraffer: Teilnehmer und Punkte müssen erhalten bleiben.
func _cup() -> void:
	Net.settings = {"mode": "gefecht", "bots": 5, "diff": 1, "arena": -1, "back": 3}
	Net.start_cup()
	var crew := ""
	var sum := 0
	for n in 3:
		await _until_end(25.0)
		var now := " ".join(Net.last_cfg.roster.map(func(e: Dictionary) -> String: return "%d:%s/%d" % [e.vid, e.name, e.kind]))
		var got := 0
		for p in Net.cup_points.values():
			got += int(p)
		print("POKAL Runde %d %s, Arena %d, Feld gleich: %s, Punkte %s" % [Net.cup_round, Net.last_cfg.mode, Net.last_cfg.arena, crew in ["", now], Net.cup_points])
		if got != sum + 26 or not crew in ["", now]:
			print("POKAL FEHLER: Punkte %d statt %d, %s" % [got, sum + 26, now])
		crew = now
		sum = got
		await _wait(3.0)
		if n < 2:
			Net.next_cup_round()
	get_tree().quit()


## Eine Kopfgeld-Runde bis zur Auswertung, danach muss der Rivale in der nächsten Runde stehen.
func _bounty() -> void:
	Net.settings = {"mode": "kopfgeld", "bots": 5, "diff": 2, "arena": int(_arg("arena", "0")), "back": 3}
	Net.start_match()
	await _until_end(100.0)
	var g: Node = main.game
	print("KOPFGELD Punkte %s, Abschüsse %s, Schaden %s, Rivale %s" % [g.bounty_scores, g.vehicles.values().map(func(v: Vehicle) -> int: return v.kills), g.weapon_damage.get(g.local_vid, {}), Garage.rival])
	await _wait(3.0)
	print("KOPFGELD Lohn: ", main.reward)
	Net.start_match()
	await _wait(0.5)
	print("RIVALE wieder dabei: ", Net.last_cfg.roster.map(func(e: Dictionary) -> String: return e.name + ("*" if e.get("rival", false) else "")))
	get_tree().quit()


func _until_end(sec: float) -> void:
	var g: Node = main.game
	while not g.running:
		await get_tree().physics_frame
	g.limit = sec
	while not g.over:
		await get_tree().physics_frame


func _pages() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	await _wait(0.8)
	await _snap("menue_start")
	for i in [0, 2, 3, 4, 5, 7, 8, 9, 10, 11, 12, 13] if _arg("nur", "") == "" else []:
		Net.me.kind = i
		main.fresh_card.call()
		main._show_model()
		await _wait(0.2)
		await _snap("menue_wagen%d" % i)
	main._credits()
	await _wait(0.5)
	await _snap("mitwirkende")
	Net.me.kind = 1
	main._handbook()
	await _wait(0.3)
	await _snap("handbuch")
	Garage.scrap = 2600
	var kind := int(_arg("wagen", "6"))
	Net.me.kind = kind
	main._workshop()
	await _wait(1.2)
	await _snap("werkstatt_serie")
	for i in 3:
		Garage.spent = [120, 800, 1500][i]
		Garage.ups[kind] = [[1, 1, 1, 1, 1, 1, 1], [3, 3, 2, 3, 3, 3, 2], [5, 5, 5, 5, 5, 5, 5]][i]
		main._show_model()
		main.workshop._fill()
		await _wait(0.6)
		await _snap("werkstatt_ausbau%d" % i)
	main.workshop.tab = 1
	main.workshop._fill()
	await _wait(0.3)
	await _snap("werkstatt_lack")
	Garage.ups[6] = [1, 1, 0, 1, 0, 1, 0]
	var w: Workshop = main.workshop
	w._own().merge({"c": ["1f3f8f", "f2efe6", "f4d93a", "c8281c"], "p": 1, "f": 3, "w": 0}, true)
	w._start_painting()
	w._remember()
	w.im.fill(Color(0, 0, 0, 0))
	w.mirror = false
	# Rechte Seite, linke Seite, Dach: Zahl muss überall richtig herum stehen
	for q in [[1.2, Vector3(0.95, -0.12, 0.35), "rechts"], [-1.4, Vector3(-0.95, -0.12, 0.35), "links"], [0.0, Vector3(0.45, 0.2, -1.7), "oben"], [PI, Vector3(0.45, 0.2, -1.7), "hinten"]]:
		main.turn = q[0]
		w.pitch = 0.85 if q[2] in ["oben", "hinten"] else 0.15
		await _wait(1.0)
		var mid: Vector2 = main.stage_cam.unproject_position(main.model.to_global(q[1]))
		w.tool = 0
		w.brush = 0.06
		w.ink = Color("f4d93a")
		if q[2] != "hinten":
			w._begin_stroke(mid + Vector2(-90, 34))
			w._stroke_to(mid + Vector2(90, 34))
			w.stroke = false
			w.tool = 2
			w.stick = 15
			w.brush = 0.26
			w.ink = Color("f2efe6")
			w._begin_stroke(mid)
			w.stroke = false
		await _wait(0.2)
		await _snap("werkstatt_malen_" + q[2])
	w._done()
	print("Bild: %d Bytes" % Livery.arts[6].size())
	main.turn = 2.4
	await _wait(0.5)
	await _snap("werkstatt_bemalt")
	w.tab = 2
	w._fill()
	await _wait(0.3)
	await _snap("werkstatt_teile")
	if _arg("nur", "") == "werkstatt":
		get_tree().quit()
		return
	main._solo()
	await _wait(0.3)
	await _snap("menue_solo")
	main._network()
	await _wait(0.3)
	await _snap("menue_netz")
	print(Net.host())
	main._lobby()
	Net.players[7] = {"name": "Rosti", "kind": 4, "ready": true, "sys": "handy"}
	Net.players[9] = {"name": "Kolben-Kai", "kind": 2, "ready": false, "sys": "pc"}
	Net._chat(0, "", "Rosti ist dabei.")
	Net._chat(7, "Rosti", "Moin! Bin am Handy, läuft butterweich.")
	Net.chat("Perfekt, noch eben den Wagen tauschen.")
	Net._chat(9, "Kolben-Kai", "Ich nehme den Glutofen, zieht euch warm an!")
	main._fill_lobby()
	await _wait(0.3)
	await _snap("menue_lobby")
	for i in range(2, 9):
		Net.players[20 + i] = {"name": "Fahrer %d" % i, "kind": i % 6, "ready": i % 2 == 0, "sys": "pc"}
	Net.internet.state = Online.OPEN
	Net.internet.code = Online.encode("203.0.113.7", 47810, 123456)
	main._fill_invite()
	main._fill_lobby()
	await _wait(0.3)
	await _snap("menue_einladung")
	Net.internet.state = Online.FAILED
	Net.internet.note = "Dein Anschluss hat keine eigene öffentliche IPv4-Adresse, von außen kommt niemand herein. Lass jemand anderen die Lobby eröffnen."
	main._fill_invite()
	await _wait(0.3)
	await _snap("menue_einladung_nein")
	Net.online = false
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	main._challenges()
	await _wait(0.3)
	await _snap("menue_herausforderungen")
	Lang.code = "en"
	main._home()
	await _wait(0.3)
	await _snap("menue_en_home")
	main._options()
	await _wait(0.3)
	await _snap("menue_en_options")
	Lang.code = "de"
	main._options()
	await _wait(0.3)
	await _snap("menue_optionen")
	Net.settings = {"mode": "gefecht", "bots": 7, "diff": 1, "arena": 1, "back": 5}
	Net.start_match()
	await _wait(0.15)
	await _snap("menue_laden")
	await _wait(6.0)
	var g: Node = main.game
	for v: Vehicle in g.vehicles.values():
		g.tally[v.vid] = [randi() % 4, randi() % 700, randi() % 400, randi() % 14, float(1 + randi() % 4), randi() % 3000]
		v.kills = g.tally[v.vid][0]
	g.e_end("Rostfaust gewinnt!", 0, g.tally, [], false, {}, {}, {g.local_vid: {0: 210.0, 3: 96.0, Arsenal.RAM: 54.0, Arsenal.BURN: 31.0}})
	await _wait(3.2)
	await _snap("menue_ende")
	get_tree().quit()


## Alle Seiten nur mit Controller-Eingaben ablaufen. Meldet jeden Knopf, der so nicht erreichbar ist.
func _press(button: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 3
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame


func _name(c: Control) -> String:
	return "%s „%s“" % [c.get_class(), str(c.get("text") if c.get("text") != null else "").substr(0, 28)]


func _reach(page: String) -> void:
	await _wait(0.25)
	var root: Control = main.pad.root()
	var first := get_viewport().gui_get_focus_owner()
	if first == null:
		print("PAD %s: am Anfang nichts ausgewählt" % page)
		await _press(JOY_BUTTON_DPAD_DOWN)
		first = get_viewport().gui_get_focus_owner()
	var seen := {first: true}
	var open := [first]
	while not open.is_empty():
		var at: Control = open.pop_back()
		for b in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			at.grab_focus()
			if at is Range and b in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
				continue
			await _press(b)
			var now := get_viewport().gui_get_focus_owner()
			if now and not seen.has(now):
				seen[now] = true
				open.append(now)
	var all := MenuPad.choices(root)
	var miss := all.filter(func(c: Control) -> bool: return not seen.has(c))
	print("PAD %s: %d von %d erreichbar%s" % [page, all.size() - miss.size(), all.size(), "" if miss.is_empty() else ", FEHLT: " + ", ".join(miss.map(_name))])
	first.grab_focus()


func _pad() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	await _wait(0.6)
	await _press(JOY_BUTTON_DPAD_DOWN)
	print("PAD Gerät: ", main.controls.device)
	await _press(JOY_BUTTON_DPAD_UP)
	await _reach("Hauptmenü")
	await _snap("pad_start")
	var k: int = Net.me.kind
	await _press(JOY_BUTTON_RIGHT_SHOULDER)
	print("PAD RB blättert: ", Net.me.kind == (k + 1) % Data.VEHICLES.size())
	await _press(JOY_BUTTON_A)
	await _wait(0.2)
	print("PAD A öffnet: ", not main.at_home)
	await _reach("Gegen die KI")
	var o: OptionButton = MenuPad.choices(main.screen).filter(func(c: Control) -> bool: return c is OptionButton)[1]
	o.grab_focus()
	var was := o.selected
	await _press(JOY_BUTTON_A)
	await _wait(0.2)
	await _snap("pad_liste")
	print("PAD Liste offen: ", o.get_popup().visible)
	await _press(JOY_BUTTON_DPAD_DOWN)
	await _press(JOY_BUTTON_A)
	await _wait(0.2)
	print("PAD Liste gewählt: ", o.selected == was + 1, ", zu: ", not o.get_popup().visible)
	o.grab_focus()
	await _press(JOY_BUTTON_A)
	await _wait(0.2)
	await _press(JOY_BUTTON_B)
	await _wait(0.2)
	print("PAD B schließt nur die Liste: ", not o.get_popup().visible and not main.at_home)
	await _press(JOY_BUTTON_B)
	await _wait(0.2)
	print("PAD B zurück: ", main.at_home)
	await _press(JOY_BUTTON_B)
	await _reach("Beenden im Menü")
	await _snap("pad_beenden")
	await _press(JOY_BUTTON_B)
	await _wait(0.2)
	print("PAD Beenden abgebrochen: ", not is_instance_valid(main.popup) and main.at_home and main.quit_button.has_focus())
	main._challenges()
	await _wait(0.3)
	await _snap("menue_herausforderungen")
	Lang.code = "en"
	main._home()
	await _wait(0.3)
	await _snap("menue_en_home")
	main._options()
	await _wait(0.3)
	await _snap("menue_en_options")
	Lang.code = "de"
	main._options()
	await _reach("Einstellungen")
	await _snap("pad_optionen")
	var s: HSlider = MenuPad.choices(main.screen)[0]
	s.grab_focus()
	var v := s.value
	await _press(JOY_BUTTON_DPAD_LEFT)
	print("PAD Regler: ", s.value < v)
	main._credits()
	await _wait(0.2)
	await _press(JOY_BUTTON_B)
	await _wait(0.2)
	print("PAD Mitwirkende zurück zu Einstellungen: ", not main.at_home)
	# Controller-Taste neu belegen: Drift auf RB, dort lag der Waffenwechsel, die beiden tauschen
	main._keybinds()
	await _reach("Belegung")
	var row: Array = MenuPad.choices(main.screen).filter(func(c: Control) -> bool: return c is Button and c.text == "B")
	row[0].grab_focus()
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_RIGHT_SHOULDER)
	await _wait(0.1)
	print("PAD Belegung getauscht: ", Controls.pad_label("drift") == "RB" and Controls.pad_label("swap") == "B" and not main.at_home)
	await _snap("pad_tasten")
	Controls.reset_bindings()
	print("PAD Belegung zurück: ", Controls.pad_label("drift") == "B" and Controls.pad_label("gun") == "X" and Controls.pad_label("weapon") == "LB")
	main._challenges()
	await _reach("Herausforderungen")
	main._handbook(0)
	await _reach("Karriere")
	main._handbook(1)
	await _reach("Arsenal")
	main._network()
	await _reach("Netzwerk")
	var ed: LineEdit = MenuPad.choices(main.screen)[0]
	ed.grab_focus()
	await _press(JOY_BUTTON_A)
	print("PAD Eingabefeld: ", ed.is_editing())
	await _press(JOY_BUTTON_B)
	print("PAD Eingabefeld verlassen: ", not ed.is_editing() and not main.at_home)
	Garage.scrap = 3000
	main._workshop()
	for i in 3:
		main.workshop.tab = i
		main.workshop._fill()
		await _reach("Werkstatt %d" % i)
	await _snap("pad_werkstatt")
	main.workshop._start_painting()
	await _reach("Malen")
	await _press(JOY_BUTTON_B)
	await _wait(0.2)
	print("PAD Malen zurück: ", not main.workshop.painting)
	Net.host()
	main._lobby()
	Net.players[7] = {"name": "Rosti", "kind": 4, "ready": true, "sys": "handy"}
	main._fill_lobby()
	await _reach("Lobby")
	await _snap("pad_lobby")
	await _press(JOY_BUTTON_B)
	print("PAD Lobby bleibt offen: ", Net.online)
	Net.leave()
	await _wait(0.3)
	Net.settings = {"mode": "gefecht", "bots": 2, "diff": 1, "arena": 1, "back": 5}
	main._solo()
	await _wait(0.2)
	await _press(JOY_BUTTON_A)
	await _wait(9.0)
	print("PAD Partie läuft: ", main.game.running)
	await _press(JOY_BUTTON_START)
	await _reach("Pause")
	await _snap("pad_pause")
	# Volle Netzwerkrunde: Die Tafel muss ganz ins Bild passen
	Net.online = true
	Net.players = {1: {"name": "Ich"}}
	for i in 7:
		Net.players[i + 10] = {"name": "Mitspieler Nr. %d" % i}
	main.popup.free()
	main._pause()
	await _reach("Pause im Netz")
	print("PAD Pause passt ins Bild: ", main.popup.get_child(0).size.y, " von ", main.popup.size.y)
	await _snap("pad_pause_netz")
	Net.online = false
	Net.players = {}
	main.popup.free()
	main._pause()
	main._ask_quit()
	await _reach("Beenden in der Runde")
	await _snap("pad_beenden_runde")
	await _press(JOY_BUTTON_B)
	await _wait(0.2)
	print("PAD zurück zur Pause: ", is_instance_valid(main.popup) and not main.quit_back.is_valid())
	await _press(JOY_BUTTON_B)
	await _wait(0.2)
	print("PAD Pause zu: ", not is_instance_valid(main.popup))
	await _press(JOY_BUTTON_START)
	await _wait(0.2)
	await _press(JOY_BUTTON_START)
	await _wait(0.2)
	print("PAD Start schließt Pause: ", not is_instance_valid(main.popup))
	main.game.e_end("Rostfaust gewinnt!", 0, main.game.tally)
	await _wait(3.0)
	await _reach("Ende")
	main._ask_quit()
	await _wait(0.2)
	print("PAD beendet sich jetzt selbst")
	main._quit_app()


## Fahrgefühl auf einer ebenen Platte messen: Anfahren, Turbo, Bremsen, Einlenken, Kurve, Loslassen.
func _track() -> void:
	Net.settings.bots = 1
	Net.me.kind = int(_arg("wagen", "1"))
	main.game.autopilot = false
	Net.start_match()
	await _wait(1.0)
	var g: Node = main.game
	while not g.running:
		await get_tree().physics_frame
	var floor_box := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4000, 2, 4000)
	cs.shape = bs
	floor_box.add_child(cs)
	floor_box.position.y = 300
	g.add_child(floor_box)
	g.controls.process_mode = Node.PROCESS_MODE_DISABLED
	g.controls = null
	for k in Data.VEHICLES.size() if _arg("wagen", "") == "" else [int(_arg("wagen", "1"))]:
		var v: Vehicle = g.me()
		v.kind = k
		v.mass = Data.VEHICLES[k].mass
		v.top_v = Data.top_speed(k)
		v.pull_v = Data.acceleration(k)
		v.turn_v = Data.turn_rate(k)
		v.linear_velocity = Vector3.ZERO
		v.angular_velocity = Vector3.ZERO
		v.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 303, 0))
		v.throttle = 0.0
		v.steer = 0.0
		v.bits = 0
		await _wait(1.5)
		v.armor = v.armor_max
		v.shield_t = 60.0
		var line := "FAHRT %-9s" % Data.VEHICLES[k].name
		v.throttle = 1.0
		var c := 0.0
		var marks := {}
		while c < 7.0:
			await get_tree().physics_frame
			c += 1.0 / 60.0
			for m in [30, 50, 70]:
				if v.speed_fwd() * 3.6 >= m and not marks.has(m):
					marks[m] = c
		line += " 0-30 %.1f s, 0-50 %.1f s, 0-70 %.1f s, Ende %.0f km/h" % [marks.get(30, -1), marks.get(50, -1), marks.get(70, -1), v.speed_fwd() * 3.6]
		v.turbo = 1.0
		v.bits = 32
		c = 0.0
		var most := 0.0
		while v.turbo > 0.03:
			await get_tree().physics_frame
			c += 1.0 / 60.0
			most = maxf(most, v.speed_fwd())
		v.bits = 0
		line += " | Turbo %.1f s bis %.0f km/h" % [c, most * 3.6]
		await _wait(3.0)
		v.steer = 1.0
		c = 0.0
		var half := -1.0
		var turn_max := 0.0
		var slip := 0.0
		while c < 2.5:
			await get_tree().physics_frame
			c += 1.0 / 60.0
			var w := absf(v.angular_velocity.y)
			turn_max = maxf(turn_max, w)
			slip = maxf(slip, absf(v.linear_velocity.dot(v.global_basis.x)))
			if half < 0.0 and w > 0.6:
				half = c
		var pace := v.linear_velocity.length()
		line += " | Lenken: spürbar nach %.2f s, Kurvenradius %.0f m bei %.0f km/h, Heck %.1f m/s" % [half, pace / maxf(0.01, absf(v.angular_velocity.y)), pace * 3.6, slip]
		await _snap("fahrt%d" % k) if _arg("out", "") != "" else null
		v.steer = 0.0
		c = 0.0
		while absf(v.angular_velocity.y) > 0.1 and c < 3.0:
			await get_tree().physics_frame
			c += 1.0 / 60.0
		line += ", gerade nach %.2f s" % c
		await _wait(2.0)
		v.throttle = -1.0
		var from := v.global_position
		c = 0.0
		var v0 := v.speed_fwd()
		while v.speed_fwd() > 0.5 and c < 5.0:
			await get_tree().physics_frame
			c += 1.0 / 60.0
		line += " | Bremsen aus %.0f km/h: %.1f s, %.0f m" % [v0 * 3.6, c, from.distance_to(v.global_position)]
		print(line)
	get_tree().quit()


func _shots() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	Net.me.kind = int(_arg("wagen", "1"))
	Net.settings.bots = 7
	if _arg("touch", "") != "":
		main.controls.device = "touch"
	Net.start_match()
	var n := int(_arg("n", "10"))
	await _wait(4.2)
	for i in n:
		if _arg("sturm", "") != "" and i == 0:
			main.game.storm_wait = 0.0
		await _wait(float(_arg("alle", "3.0")))
		await _snap(_arg("name", "spiel") + "%02d" % i)
		print("Bild %d, FPS %d, Draw Calls %d" % [i, Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	get_tree().quit()


## Rundblick durch eine Arena ohne Partie: --sicht="x,y,z,zielx,ziely,zielz;..." oder acht feste Blicke. --zeit=s lässt die Fallen so lange laufen.
## Das Ereignis der Arena aus fester Sicht: --sicht=x,y,z,zu_x,zu_y,zu_z --zeiten=-1,1,3
func _event() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	Net.start_match()
	var g: Node3D = main.game
	while not g.running:
		await get_tree().process_frame
	g.event_wait = 0.3
	while g.arena.event_at == INF:
		await get_tree().process_frame
	var e := _arg("sicht", "0,60,60,0,0,0").split_floats(",")
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 420
	main.add_child(cam)
	cam.position = Vector3(e[0], e[1], e[2])
	cam.look_at(Vector3(e[3], e[4], e[5]))
	for t in _arg("zeiten", "-1,1,3").split_floats(","):
		while g.time - g.arena.event_at < t:
			cam.make_current()
			await get_tree().process_frame
		await _snap("e%s_%s" % [_arg("arena", "0"), t])
	print("EREIGNIS fertig, Panzerung: ", g.vehicles.values().map(func(v: Vehicle) -> int: return int(v.armor)))
	get_tree().quit()


## Jede Herausforderung einmal starten: Wagen, Arena, Regeln und Banden müssen stimmen, jeder Wagen kommt vor.
func _tasks() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	main._solo()
	await _wait(0.4)
	await _snap("regeln_einfach")
	Net.settings.merge({"mode": "konvoi", "arena": 5, "mutator": 4}, true)
	main._keep_rules()
	await _wait(0.2)
	await _snap("regeln_voll")
	main._challenges()
	await _wait(0.4)
	await _snap("aufgaben")
	var bad := 0
	var kinds := {}
	var half := int(_arg("teil", "-1"))
	for c: Dictionary in Challenges.LIST:
		if half >= 0 and Challenges.LIST.find(c) % 2 != half:
			continue
		Net.start_challenge(c)
		var g: Node3D = main.game
		while not g.running or g.time < 1.5:
			await get_tree().process_frame
		var me: Vehicle = g.me()
		var sides := {}
		for v: Vehicle in g.vehicles.values():
			sides[v.team] = sides.get(v.team, 0) + 1
		kinds[me.kind] = true
		var fine: bool = me.kind == int(c.kind) and g.mode == c.mode and g.mutator == int(c.get("mutator", 0)) and g.vehicles.size() >= 2
		if c.mode == "banden":
			fine = fine and sides.size() == 2
		if c.mode == "konvoi":
			# Reparaturkiste direkt am Laster: Sie muss liegen bleiben
			var cv: Vehicle = g.active_convoy()
			cv.armor = cv.armor_max * 0.5
			g._spawn_pickup(Data.P_VOLL, cv.global_position, -1, false)
			await _wait(0.3)
			fine = fine and cv.armor < cv.armor_max * 0.6
			print("LASTER nach Reparaturkiste: %.0f von %.0f" % [cv.armor, cv.armor_max])
		bad += 0 if fine else 1
		print("AUFGABE %s: %s, %s, %d Wagen in %d Seiten, Mutator %d, %s" % [c.id, Data.VEHICLES[me.kind].name, g.mode, g.vehicles.size(), sides.size(), g.mutator, "gut" if fine else "FEHLER"])
		main._leave_game()
		await _wait(0.2)
	print("AUFGABEN fertig, Fehler: %d, verschiedene Wagen: %d" % [bad, kinds.size()])
	get_tree().quit(1 if bad else 0)


## Raketenpfeil von hinten und der Fahrerwechsel beim Zuschauen per Touch.
func _signs() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	Net.start_match()
	var g: Node3D = main.game
	while not g.running or g.time < 2.0:
		await get_tree().process_frame
	var me: Vehicle = g.me()
	var foe: Vehicle = g.vehicles[1]
	var from := me.global_position - me.forward() * 34.0 + Vector3.UP * 3.0 + me.global_basis.x * 12.0
	g.arms._shot(Data.SPUER, foe, from, (me.global_position - from).normalized() * 20.0, me.vid)
	await _wait(0.5)
	await _snap("pfeil")
	main.controls.device = "touch"
	g.ev("state", [me.vid, Vehicle.DEAD, foe.vid, -1])
	await _wait(1.5)
	var seen := []
	for x in [0.8, 0.8, 0.2]:
		seen.append(g.watching().vid)
		main.controls._touch(0, Vector2(main.controls.size.x * x, main.controls.size.y * 0.5), true)
		main.controls._touch(0, Vector2.ZERO, false)
	seen.append(g.watching().vid)
	print("ZUSCHAUEN %s, Wechsel %s" % [seen, "gut" if seen[0] != seen[1] and seen[1] != seen[2] and seen[3] == seen[1] else "FEHLER"])
	await _wait(0.5)
	await _snap("zuschauen")
	get_tree().quit()


## Letztes Duell, Doppelschlag und Schlussszene als Bilder: drei Gegner fallen nacheinander.
func _finale() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	Net.me.kind = int(_arg("wagen", "6"))
	Net.settings.bots = 3
	if _arg("touch", "") != "":
		main.controls.device = "touch"
	Net.start_match()
	var g: Node3D = main.game
	while not g.running or g.time < 3.0:
		await get_tree().process_frame
	g.autopilot = false
	var me: Vehicle = g.me()
	for i in range(1, 4):
		var foe: Vehicle = g.vehicles[i]
		foe.global_transform = Transform3D(me.global_basis, g.arms.floor_at(me.global_position + me.forward() * 13.0) + Vector3.UP * 1.2)
		foe.linear_velocity = me.linear_velocity
		await _wait(0.3)
		g.damage(foe, 9999.0, me.vid, Data.ROHR, Vector3.UP * foe.mass * 5.0, me.global_position)
		await _wait(0.25)
		await _snap("finale%d" % i)
		if i < 3:
			await _wait(1.6)
	print("FINALE Tempo %.2f, Szene %s" % [Engine.time_scale, g.finale])
	for q in [0.9, 1.2, 2.2]:
		await get_tree().create_timer(q, true, false, true).timeout
		await _snap("finale_%.1f" % q)
		print("FINALE Tempo %.2f" % Engine.time_scale)
	get_tree().quit()


## Kamera an jedem befahrbaren Fleck der Arena, je zwei Fahrtrichtungen: Wo klebt sie am Wagen, wo verdeckt etwas die Sicht?
func _survey() -> void:
	set_physics_process(false)
	Net.me.kind = int(_arg("wagen", "3"))
	Net.settings.bots = 1
	Net.start_match()
	var g: Node3D = main.game
	while not g.running or not g.nav:
		await get_tree().process_frame
	var v: Vehicle = g.me()
	var half: Vector3 = Data.VEHICLES[v.kind].size * 0.5
	var bad := {"am Blech": [], "verdeckt": [], "im Bau": []}
	var all := 0
	var near := 0.0
	var hidden := 0
	for j in range(0, Nav.N, 2):
		for i in range(0, Nav.N, 2):
			var c := Vector2i(i, j)
			if g.nav.grid.is_point_solid(c):
				continue
			var at: Vector2 = g.nav.grid.get_point_position(c)
			var p := Vector3(at.x, g.arena.height(at.x, at.y) + 1.0, at.y)
			for k in 2:
				var b := Basis(Vector3.UP, PI * 0.5 * (k + 2 * ((i / 2 + j / 2) % 2)))
				v.global_transform = Transform3D(b, p)
				v.xf_old = v.global_transform
				v.xf_new = v.global_transform
				g.cam_dir = -b.z
				g.cam_push = Vector3.ZERO
				g.cam_blocked = 0.0
				g.cam_over = 0.0
				g.cam.global_position = p + b.z * 9.0 + Vector3.UP * 3.0
				for n in 45:
					g._follow(v, 1.0 / 60.0)
				all += 1
				var eye: Vector3 = g.cam.global_position
				var l := v.to_local(eye)
				near += eye.distance_to(p)
				var spot := "%d,%d,%d" % [at.x, at.y, k]
				if not v.veiled and absf(l.x) < half.x + 0.9 and l.y < half.y + 1.3 and absf(l.z) < half.z + 0.9:
					bad["am Blech"].append(spot)
				if not v.veiled and not g.arms.ray(eye, p + Vector3.UP * (half.y + 0.4), 1).is_empty():
					bad["verdeckt"].append(spot)
				hidden += 1 if v.veiled else 0
				if g._touches(eye, 0.2, 1, v):
					bad["im Bau"].append(spot)
	print("BLICK %s: %d Stellen, Abstand im Mittel %.1f m, Wagen ausgeblendet %d, %s" % [Data.ARENAS[g.cfg.arena].id, all, near / all, hidden, "; ".join(bad.keys().map(func(q: String) -> String: return "%s %d (%s)" % [q, bad[q].size(), " ".join(bad[q].slice(0, 12))]))])
	get_tree().quit()


## Spezialwaffe aus der Nähe: --wagen=9 --ort=x,z --blick=Grad --zeiten=0.5,1.5; die Witwe zündet ihr Öl nach zwei Sekunden an.
func _special_shot() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	Net.me.kind = int(_arg("wagen", "9"))
	Net.settings.bots = 3
	Net.start_match()
	var g: Node3D = main.game
	while not g.running or g.time < (2.6 if Net.me.kind > 10 else 0.5):
		await get_tree().process_frame
	var me: Vehicle = g.me()
	var foe: Vehicle = g.vehicles[1]
	var at := _arg("ort", "0,0").split_floats(",")
	var way := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(float(_arg("blick", "0"))))
	for q in [[me, 0.0], [foe, {9: 13.0, 11: 11.0, 12: 16.0, 13: 7.0}.get(me.kind, -26.0)]]:
		var p: Vector3 = g.arms.floor_at(Vector3(at[0], 0, at[1]) + way * q[1]) + Vector3.UP * 1.2
		q[0].global_transform = Transform3D(Basis.looking_at(way), p)
		q[0].linear_velocity = way * 14.0
	me.target = foe.vid
	g.autopilot = false
	for v: Vehicle in g.vehicles.values():
		v.shield_t = 0.0
		if v != me:
			v.stun_t = 9.0
	if mode == "kopfgeld":
		g.ev("bounty", [foe.vid, 4, 38.0, {me.vid: 6, foe.vid: 5}])
	var cam := Camera3D.new()
	cam.fov = 60
	cam.far = 420
	main.add_child(cam)
	g.arms._special(me)
	var t0: float = g.time
	var lit := false
	for z in _arg("zeiten", "0.4,1.2,2.0").split_floats(","):
		while g.time - t0 < z:
			if g.time - t0 > 0.5 and me.kind < 12:
				me.linear_velocity = way.rotated(Vector3.UP, 0.5 if me.kind == 9 else 0.0) * 15.0 + Vector3.UP * me.linear_velocity.y
			var mid := me.global_position.lerp(foe.global_position, 0.35)
			cam.position = me.global_position - way.rotated(Vector3.UP, 0.75) * 9.0 + Vector3.UP * 3.4 if me.kind == 9 else g.arms.floor_at(Vector3(at[0], 0, at[1]) + way * 9.0 + way.cross(Vector3.UP) * 11.0) + Vector3.UP * 5.0
			if me.kind > 10:
				# Die drei Schweren und der Geier aus der Verfolgung, sonst fahren sie aus dem Bild
				cam.position = me.global_position + way.rotated(Vector3.UP, 2.3 if me.kind == 13 else -0.75) * (8.5 if me.kind != 12 else 10.5) + Vector3.UP * (3.0 if me.kind != 12 else 2.2)
				cam.look_at(me.global_position.lerp(foe.global_position, 0.25) + Vector3.UP * (2.0 if me.kind == 12 else 0.4))
				cam.make_current()
				await get_tree().process_frame
				continue
			cam.look_at(mid if me.kind == 9 else g.arms.floor_at(Vector3(at[0], 0, at[1]) + way * 7.0))
			cam.make_current()
			if me.kind == 10 and not lit and g.time - t0 > 2.0:
				lit = true
				g.arms.light_oil(me.vid)
			await get_tree().process_frame
		await _snap("s%d_%s" % [me.kind, z])
	print("SPEZIAL Tempo %.1f, Gegner %s" % [me.speed_fwd(), g.vehicles.values().map(func(v: Vehicle) -> int: return int(v.armor))])
	print("SPEZIAL fertig: Seil %.1f, Öl %d, Gegner rutscht %.1f, Panzerung %d" % [foe.tow_t, g.arms.oils.size(), foe.slick_t, foe.armor])
	get_tree().quit()


func _views() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	main.screen.queue_free()
	if is_instance_valid(main.stage):
		main.stage.free()
	var t0 := Time.get_ticks_msec()
	var a := Arena.make(int(_arg("arena", "0")))
	main.add_child(a)
	a.build(int(_arg("seed", "5")))
	print("Arena in %d ms, %d Fundstellen, %d Teile zum Zerlegen" % [Time.get_ticks_msec() - t0, a.pickup_spots.size(), a.props.size()])
	var cam := Camera3D.new()
	cam.fov = 68
	cam.far = 420
	main.add_child(cam)
	cam.make_current()
	if _arg("sturm", "") != "":
		a.set_storm(1.0)
	if _arg("schlank", "") != "":
		get_viewport().find_world_3d().environment.ssil_enabled = false
		get_viewport().find_world_3d().environment.ssr_enabled = false
		for l in a.find_children("*", "DirectionalLight3D", true, false):
			if _arg("schlank", "") in ["2", "3"]:
				l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				l.directional_shadow_blend_splits = false
				l.directional_shadow_max_distance = 95.0
		if _arg("schlank", "") == "3":
			get_viewport().scaling_3d_scale = 0.77
	# Einzelne Effekte abschalten, um ihre Kosten zu messen: --ohne=volumetric_fog,ssil,ssr,ssao,glow,lampen
	for k in _arg("ohne", "").split(",", false):
		if k == "lampen":
			for l in a.find_children("*", "OmniLight3D", true, false) + a.find_children("*", "SpotLight3D", true, false):
				l.queue_free()
		elif k == "lampennebel":
			for l in a.find_children("*", "OmniLight3D", true, false) + a.find_children("*", "SpotLight3D", true, false):
				l.light_volumetric_fog_energy = 0.0
		else:
			get_viewport().find_world_3d().environment.set(k + "_enabled", false)
	var eyes := _arg("sicht", "70,5,70,0,3,0;-70,5,70,0,3,0;-70,5,-70,0,3,0;70,5,-70,0,3,0;0,4,60,0,6,120;60,3,0,120,8,20;-85,3,0,-110,8,-25;0,70,95,0,0,0").split(";")
	for i in eyes.size():
		var e := eyes[i].split_floats(",")
		cam.position = Vector3(e[0], a.height(e[0], e[2]) + e[1], e[2])
		cam.look_at(Vector3(e[3], a.height(e[3], e[5]) + e[4], e[5]))
		for q in int(float(_arg("zeit", "0.6")) * 60.0):
			a.act(1.0 / 60.0, null)
			await get_tree().process_frame
		if _arg("mess", "") != "":
			# Ruhiges Bild: mittlere Zeit je Bild über gut eine Sekunde
			await _wait(0.4)
			var n0 := Engine.get_frames_drawn()
			var u0 := Time.get_ticks_usec()
			await _wait(1.2)
			print("MESS %d: %.1f ms, %d Aufrufe" % [i, (Time.get_ticks_usec() - u0) / 1000.0 / (Engine.get_frames_drawn() - n0), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
			continue
		await _snap(_arg("name", "arena") + str(i))
	print("FPS %d, Draw Calls %d" % [Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	get_tree().quit()


## Verschlüsselte Verbindung zur Update-Suche: dreimal fragen, Antwort und Dauer nennen.
func _web() -> void:
	for i in 3:
		var r := HTTPRequest.new()
		r.timeout = 12.0
		add_child(r)
		var t0 := Time.get_ticks_msec()
		r.request(ReleaseUpdater.API_URL, ["User-Agent: Salzgrund-Updater"])
		var a: Array = await r.request_completed
		print("NETZ %d: Ergebnis %d, Antwort %d, %d Zeichen, %d ms" % [i, a[0], a[1], a[3].size(), Time.get_ticks_msec() - t0])
		r.queue_free()
	get_tree().quit()
