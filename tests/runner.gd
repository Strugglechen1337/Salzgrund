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
	Net.settings = {"mode": mode, "bots": 5, "diff": 1, "arena": int(_arg("arena", "0"))}
	seed(int(_arg("seed", "11")))
	match kind:
		"bots":
			Net.start_match.call_deferred()
		"shots":
			_shots()
		"stimme":
			_codec.call_deferred()
		"seiten":
			_pages()
		"arena":
			_views.call_deferred()
		"host":
			Net.me.name = "Windows-Gast"
			Net.me.kind = 3
			print("host: ", Net.host())
			main._lobby()
			Net.lobby_changed.connect(func() -> void:
				if Net.players.size() >= 2 and not Net.in_match:
					for p in Net.players.values():
						if p.ready:
							Net.settings = {"mode": mode, "bots": 2, "diff": 1, "arena": int(_arg("arena", "0"))}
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


## Steckt die Linse in Bauten oder in einem Wagen?
var inside := [0, 0]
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


## Wie lange ein Wagen am selben Fleck (11 m) bleibt
var spots := {}
var longest := 0.0
var spells := 0
func _spot(v: Vehicle) -> void:
	var now: float = main.game.time
	var p := Vector2(v.global_position.x, v.global_position.z)
	if not spots.has(v.vid) or p.distance_to(spots[v.vid][0]) > 11.0 or v.state != Vehicle.ALIVE:
		if spots.has(v.vid) and now - spots[v.vid][1] > 6.0:
			spells += 1
		spots[v.vid] = [p, now]
	var since: float = now - spots[v.vid][1]
	longest = maxf(longest, since)
	if v.contact_monitor and since > 8.0 and fmod(since, 2.0) < 0.017:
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
		if t > float(_arg("warten", "40")) and kind != "seiten" and kind != "shots":
			print("ZEIT ABGELAUFEN ohne Spiel")
			get_tree().quit(1)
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
	if kind in ["bots", "host", "join"] and g.time > float(_arg("dauer", "260" if kind == "bots" else "28")):
		_report("Zeitgrenze")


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
	if kind != "shots" and kind != "seiten":
		_report(title)


func _report(why: String) -> void:
	var n := maxf(1.0, stats.samples)
	if DisplayServer.get_name() != "headless":
		print("RUCKLER %d von %d Bildern: %s" % [hitches.size(), shown, ", ".join(hitches.slice(0, 30))])
	print("KAMERA in Bauten %d, in Wagen %d von %d Bildern" % [inside[0], inside[1], shown])
	print("FEST längstens %.1f s, über 6 s: %d mal" % [longest, spells])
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


func _pages() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	await _wait(0.8)
	await _snap("menue_start")
	for i in [0, 2, 3, 4, 5] if _arg("nur", "") == "" else []:
		Net.me.kind = i
		main.fresh_card.call()
		main._show_model()
		await _wait(0.2)
		await _snap("menue_wagen%d" % i)
	main._credits()
	await _wait(0.5)
	await _snap("mitwirkende")
	Net.me.kind = 1
	Garage.scrap = 2600
	Net.me.kind = 6
	main._workshop()
	await _wait(1.2)
	await _snap("werkstatt_serie")
	for i in 3:
		Garage.spent = [120, 800, 1500][i]
		Garage.ups[6] = [[1, 1, 1, 1, 1, 1, 1], [3, 3, 2, 3, 3, 3, 2], [5, 5, 5, 5, 5, 5, 5]][i]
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
	main._options()
	await _wait(0.3)
	await _snap("menue_optionen")
	Net.settings = {"mode": "gefecht", "bots": 7, "diff": 1, "arena": 1}
	Net.start_match()
	await _wait(0.15)
	await _snap("menue_laden")
	await _wait(6.0)
	var g: Node = main.game
	for v: Vehicle in g.vehicles.values():
		g.tally[v.vid] = [randi() % 4, randi() % 700, randi() % 400, randi() % 14, float(1 + randi() % 4), randi() % 3000]
		v.kills = g.tally[v.vid][0]
	g.e_end("Rostfaust gewinnt!", 0, g.tally)
	await _wait(3.2)
	await _snap("menue_ende")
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
	var eyes := _arg("sicht", "70,5,70,0,3,0;-70,5,70,0,3,0;-70,5,-70,0,3,0;70,5,-70,0,3,0;0,4,60,0,6,120;60,3,0,120,8,20;-85,3,0,-110,8,-25;0,70,95,0,0,0").split(";")
	for i in eyes.size():
		var e := eyes[i].split_floats(",")
		cam.position = Vector3(e[0], a.height(e[0], e[2]) + e[1], e[2])
		cam.look_at(Vector3(e[3], a.height(e[3], e[5]) + e[4], e[5]))
		for q in int(float(_arg("zeit", "0.6")) * 60.0):
			a.act(1.0 / 60.0, null)
			await get_tree().process_frame
		await _snap(_arg("name", "arena") + str(i))
	print("FPS %d, Draw Calls %d" % [Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	get_tree().quit()
