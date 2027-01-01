class_name Ai
## KI-Fahrer: Ziel wählen, Fundstücke holen, ausweichen, schießen. Läuft nur beim Gastgeber.

## Wann eine Waffe lohnt: größter Winkel (negativ: Gegner muss dahinter sein), kleinster und größter Abstand
const EDGE := 94.0
const ROLL := 9.0  # Reisetempo des Konvoi-Lasters in Metern je Sekunde
const FIX := [Data.P_FLICK, Data.P_VOLL, Data.P_SCHILD, Data.P_DROHNE, Data.P_ZAPFER]
const USE := {
	Data.MOERSER: [0.4, 14.0, 55.0], Data.MINE: [-1.0, 0.0, 26.0], Data.KRAEHE: [-1.0, 0.0, 30.0], Data.SCHROT: [0.25, 0.0, 19.0], Data.FLAMME: [0.3, 0.0, 16.0],
	Data.SAEGE: [0.25, 0.0, 45.0], Data.BLITZ: [0.45, 0.0, 34.0], Data.DREH: [0.3, 0.0, 60.0], Data.HARPUNE: [0.18, 6.0, 48.0], Data.HAGEL: [0.4, 18.0, 70.0],
	Data.SCHIENE: [0.18, 0.0, 78.0], Data.TURM: [3.2, 0.0, 30.0], Data.HAFT: [0.3, 5.0, 42.0], Data.ROHR: [0.25, 0.0, 55.0], Data.SPUER: [0.35, 8.0, 70.0],
}


## Fahrzeug-Persönlichkeit: [Flankenabstand, Rammfreude 0..1, Fluchtschwelle, Turbo-Schwelle]
const STYLE: Array[Array] = [
	[16.0, 0.1, 0.45, 0.45],  # 0 Wespe: flink, flankiert
	[10.0, 0.35, 0.35, 0.55], # 1 Dromedar: ausgewogen
	[4.0, 0.65, 0.30, 0.50],  # 2 Glutofen: Nahkampf für Feuersturm
	[0.0, 0.95, 0.22, 0.42],  # 3 Amboss: schwerer Rammbock
	[14.0, 0.75, 0.38, 0.35], # 4 Natter: schneller Rammstoß/Flanke
	[15.0, 0.25, 0.42, 0.48], # 5 Kojote: beweglicher Jäger
	[12.0, 0.40, 0.34, 0.52], # 6 Keiler: Breitseite auf mittlere Distanz
	[2.0, 0.85, 0.24, 0.50],  # 7 Bison: schwerer Anker & Rammbock
	[18.0, 0.20, 0.48, 0.32], # 8 Skorpion: rasender Hit-and-Run-Flankierer
	[13.0, 0.30, 0.40, 0.45], # 9 Schakal: Jäger, der sein Opfer am Seil hat
	[17.0, 0.20, 0.44, 0.40], # 10 Witwe: lockt Verfolger auf ihr Öl
	[0.0, 1.0, 0.18, 0.40],   # 11 Mammut: walzt geradeaus durch
	[16.0, 0.20, 0.42, 0.45], # 12 Geier: hält Abstand, die Drohne macht die Arbeit
	[1.0, 0.80, 0.26, 0.48],  # 13 Maulwurf: will mitten hinein
]


static func think(v: Vehicle, game: Node3D, dt: float) -> void:
	var a: Dictionary = v.ai
	if a.is_empty():
		a.merge({"t": 0.0, "goal": Vector3.ZERO, "foe": -1, "stuck": 0.0, "back": 0.0, "side": 1.0, "wob": randf() * TAU, "want": "foe", "react": 0.0, "item": -1, "chase": 0.0, "skip": {}, "look_t": 0.0, "was": v.global_position, "flee": 0.0, "aim": Vector3.ZERO, "aim_t": 0.0, "mate": -1, "near": 99.0, "tries": 0, "chased": false})
	if game.mode == "konvoi" and v.convoy:
		# Konvoi fährt seine Rundstrecke außen durch die Arena und feuert auf nahe Angreifer
		var wp: Array = game.convoy_route()
		var idx: int = int(a.get("wp", 0)) % wp.size()
		var wp_pos: Vector3 = wp[idx]
		if Vector2(v.global_position.x - wp_pos.x, v.global_position.z - wp_pos.z).length() < 16.0:
			idx = (idx + 1) % wp.size()
			a.wp = idx
			wp_pos = wp[idx]
		a.want = "roam"
		a.goal = wp_pos
		a.t = 0.4
		var near_f: Vehicle = null
		var near_d := 65.0
		for o: Vehicle in game.vehicles.values():
			if o.state == Vehicle.ALIVE and o.team != v.team and o.fog_t <= 0.0:
				var d_o := v.global_position.distance_to(o.global_position)
				if d_o < near_d:
					near_d = d_o
					near_f = o
		a.foe = near_f.vid if near_f else -1
	if game.mode == "probe":
		# Zielwagen in der Probefahrt drehen ruhig ihre Runden und schießen nicht zurück
		a.t -= dt
		if a.t <= 0.0 or v.global_position.distance_to(a.goal) < 12.0:
			a.t = 5.0
			a.goal = game.nav.random_spot() if game.nav else Vector3(randf_range(-50, 50), 0, randf_range(-50, 50))
		var to_p: Vector3 = a.goal - v.global_position
		to_p.y = 0
		var fp := v.forward()
		fp.y = 0
		var ang_p := fp.normalized().signed_angle_to(to_p.normalized(), Vector3.UP) if to_p.length() > 1.0 else 0.0
		v.steer = clampf(-ang_p * 1.4, -1.0, 1.0)
		v.throttle = 0.55
		v.bits = 0
		return
	var st: Array = STYLE[clampi(v.kind, 0, STYLE.size() - 1)]
	a.wob += dt
	a.t -= dt
	a.chase += dt
	if a.t <= 0.0:
		a.t = randf_range(0.5, 0.9)
		_decide(v, game, a)
	# Wer nach fünf Sekunden noch am selben Fleck kurvt, steckt in einer Felsecke: raus Richtung Arenamitte
	var p := v.global_position
	a.look_t += dt
	if Vector2(p.x - a.was.x, p.z - a.was.z).length() > 11.0:
		a.look_t = 0.0
		a.was = p
	if a.look_t > 6.0:
		a.look_t = 2.0
		if a.flee <= 0.0 and v.stun_t <= 0.0:
			a.flee = 4.5
			a.back = 2.0 if absf(v.speed_fwd()) < 3.0 else 0.0
			a.goal = game.nav.random_spot() if game.nav and randf() < 0.5 else _way_out(v)
			a.aim_t = 0.0
			if a.item >= 0:
				a.skip[a.item] = game.time + 25.0
	if a.flee > 0.0:
		a.flee -= dt
		a.want = "roam"
		a.t = 0.3
	var foe: Vehicle = game.vehicles.get(a.foe)
	if foe != null and (foe.state == Vehicle.DEAD or foe.fog_t > 0.0):
		foe = null
	var goal: Vector3 = a.goal
	if a.want == "foe" and foe != null:
		goal = _meet(v, foe, game) if foe.convoy else foe.global_position + foe.linear_velocity * 0.4
		var flank: float = st[0]
		if foe.convoy and v.global_position.distance_to(foe.global_position) > 40.0:
			pass  # Erst einmal hinkommen, um die Flanke geht es später
		elif a.mate >= 0 and v.global_position.distance_to(goal) > 20.0:
			goal += foe.global_basis.x * (18.0 if v.vid % 2 else -18.0)
		elif flank > 8.0 and v.global_position.distance_to(goal) > 16.0 and st[1] < 0.5:
			goal += foe.global_basis.x * (flank if v.vid % 2 else -flank)
	# Die Schluchtecken sind Fallen: niemandem bis ganz hinein folgen
	goal.x = clampf(goal.x, -EDGE, EDGE)
	goal.z = clampf(goal.z, -EDGE, EDGE)
	var to := goal - v.global_position
	to.y = 0
	var dist := to.length()
	# Hindernisse werden umfahren: Zielpunkt aus der Wegekarte, auf Brücken und in der Luft geradeaus
	a.aim_t -= dt
	if a.aim_t <= 0.0:
		a.aim_t = randf_range(0.2, 0.35)
		a.aim = goal
		if game.nav and v.global_position.y - game.arena.height(v.global_position.x, v.global_position.z) < 3.2:
			a.aim = game.nav.aim(v.global_position, goal)
	var detour: bool = Vector2(a.aim.x - goal.x, a.aim.z - goal.z).length() > 7.0
	if detour:
		to = a.aim - v.global_position
		to.y = 0
	var f := v.forward()
	f.y = 0
	f = f.normalized()
	var ang := f.signed_angle_to(to.normalized(), Vector3.UP) if dist > 0.5 else 0.0
	# Nach nahem Vorbeifahren erst Abstand gewinnen
	if a.want == "foe" and dist < 9.0 and absf(ang) > 1.0 and not detour:
		a.want = "loop"
		a.t = 1.6
		a.goal = v.global_position + f.rotated(Vector3.UP, a.side * 0.5) * 40.0
	var avoid := _avoid(v, f, foe, detour)
	# Der Wagen lenkt träge: rechtzeitig gegenhalten, sonst pendelt er
	var steer := clampf((v.angular_velocity.y * 0.3 - ang) * 1.9, -1.0, 1.0)
	if avoid != 0.0:
		steer = clampf(steer * 0.35 + avoid, -1.0, 1.0)
	var dodge := _dodge(v, game, a, f)
	if avoid == 0.0:
		steer = clampf(steer + dodge, -1.0, 1.0)
	v.steer = clampf(steer + sin(a.wob * 1.3) * 0.08, -1.0, 1.0)
	v.throttle = 1.0
	if absf(ang) > 1.3 and v.speed_fwd() > 10.0:
		v.throttle = 0.35
	# Ziel liegt im eigenen Wendekreis: vom Gas, sonst kreist man ewig darum
	var pace := v.speed_fwd()
	var circle := pace / (v.turn_v * lerpf(1.0, 0.78, clampf(pace / Data.FAST, 0.0, 1.0)))
	if pace > 8.5 and absf(ang) > 0.3 and minf(dist, to.length()) < 2.4 * circle * sin(minf(absf(ang), PI * 0.5)):
		v.throttle = -0.4
	# Etwas dicht vor der Schnauze: erst Tempo raus, dann herum. Geradeaus dagegen kostet mehr Zeit
	if pace > 5.0 and a.near < pace * 0.62:
		v.throttle = -0.6 if a.near < pace * 0.4 else 0.0
	# Der Panzerlaster rollt gleichmäßig durch, statt den Verfolgern davonzurasen
	if v.convoy and pace > ROLL:
		v.throttle = minf(v.throttle, 0.0)
	# Festgefahren: zurücksetzen und andersherum einschlagen
	if a.back > 0.0:
		a.back -= dt
		v.throttle = -1.0
		# Hinten ist auch etwas im Weg: gleich wieder nach vorn
		a.stuck = a.stuck + dt if absf(v.speed_fwd()) < 0.6 else 0.0
		if a.stuck > 0.9:
			a.stuck = 0.0
			a.back = 0.0
		# Beim Zurücksetzen so einschlagen, dass die Schnauze zum Ziel zeigt
		v.steer = signf(ang) if a.tries < 2 else a.side
		if a.tries < 2 and absf(ang) < 0.3 and a.back < 0.9:
			a.back = 0.0
	elif absf(v.speed_fwd()) < 1.5 and v.stun_t <= 0.0:
		# Steht etwas direkt vor der Schnauze, hilft Warten nicht
		a.stuck += dt * (3.0 if a.near < 3.6 else 1.0)
		if a.stuck > 0.95:
			a.stuck = 0.0
			a.back = randf_range(1.5, 2.1)
			a.side = -a.side
			# Erst zum Ziel hin wenden, klappt das nicht, abwechselnd herausschaukeln
			a.tries = a.tries + 1 if a.look_t > 5.0 else 0
	else:
		a.stuck = 0.0
	_shoot(v, game, a, foe, dt)
	if v.turbo > st[3]:
		a.turbo = true
	elif v.turbo < 0.1:
		a.turbo = false
	var ram_charge: bool = st[1] > 0.7 and a.want == "foe" and foe != null and dist < 35.0 and absf(ang) < 0.2
	if not v.convoy and a.get("turbo", false) and absf(ang) < 0.25 and (to.length() > 25.0 or ram_charge or v.carrier) and avoid == 0.0 and a.back <= 0.0:
		v.bits |= 32
	if absf(ang) > 0.9 and absf(ang) < 2.2 and v.speed_fwd() > 12.0 and avoid == 0.0:
		v.bits |= 1
	# Eine Rakete im Nacken: mit Turbo davonziehen, wenn die Bahn frei ist
	if a.chased and v.turbo > 0.15 and avoid == 0.0 and absf(ang) < 0.6 and a.back <= 0.0:
		v.bits |= 32


## Lenkraketen durch Schlangenlinien abschütteln und Minen umfahren. Ob ein Fahrer die Gefahr überhaupt bemerkt, hängt von der Schwierigkeit ab.
static func _dodge(v: Vehicle, game: Node3D, a: Dictionary, f: Vector3) -> float:
	var out := 0.0
	var seen: Dictionary = a.get_or_add("seen", {})
	a.chased = false
	for id in game.arms.shots:
		var s: Dictionary = game.arms.shots[id]
		if s.team == v.team or s.stuck:
			continue
		var trap: bool = s.w in [Data.MINE, Data.KRAEHE]
		if not trap and s.target != v.vid:
			continue
		var d: Vector3 = s.pos - v.global_position
		d.y = 0.0
		var far := d.length()
		if far > (16.0 if trap else 34.0):
			continue
		if not seen.has(id):
			if seen.size() > 60:
				seen.clear()
			seen[id] = randf() < [0.2, 0.55, 0.9][game.difficulty]
		if not seen[id]:
			continue
		if not trap:
			a.chased = true
			out += sin(a.wob * 4.2) * 0.75
		elif v.speed_fwd() > 3.0:
			var side := f.signed_angle_to(d.normalized(), Vector3.UP)
			if absf(side) < 0.45:
				# Positiver Winkel heißt links vom Bug: dann nach rechts
				out += (1.0 if side > 0.0 else -1.0) * 0.8
	return clampf(out, -0.9, 0.9)


## Dem Konvoi den Weg abschneiden: der früheste Punkt seiner Strecke, an dem man vor ihm oder mit ihm ankommt.
static func _meet(v: Vehicle, cv: Vehicle, game: Node3D) -> Vector3:
	var at := cv.global_position
	if v.global_position.distance_to(at) < 32.0:
		return at + cv.linear_velocity * 0.4
	var route: Array = game.convoy_route()
	var next: int = int(cv.ai.get("wp", 0)) % route.size()
	var gone := 0.0
	while gone < 260.0:
		var to: Vector3 = route[next]
		to.y = at.y
		var leg := at.distance_to(to)
		if leg < 10.0:
			at = to
			next = (next + 1) % route.size()
			gone += leg
			continue
		at = at.move_toward(to, 10.0)
		gone += 10.0
		# Gemessen, Umwege und Kurven eingerechnet: Fahrer schaffen 10 Meter je Sekunde, der Laster gut 6
		if Vector2(v.global_position.x - at.x, v.global_position.z - at.z).length() / 10.0 <= gone / 6.5:
			break
	return at


## Freie Richtung suchen: der längste freie Weg ringsum, bei Gleichstand eher zur Mitte.
static func _way_out(v: Vehicle) -> Vector3:
	var space := v.get_world_3d().direct_space_state
	var from := v.global_position + Vector3(0, 0.8, 0)
	var home := (Vector3(0, from.y, 0) - from).normalized()
	var best := -INF
	var out := v.global_position
	for i in 12:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12.0)
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 40.0 + Vector3.UP * 2.0, 3)
		q.exclude = [v.get_rid()]
		var hit := space.intersect_ray(q)
		var far := 40.0 if hit.is_empty() else from.distance_to(hit.position)
		if far + dir.dot(home) * 14.0 > best:
			best = far + dir.dot(home) * 14.0
			out = v.global_position + dir * maxf(far - 4.0, 6.0)
	return out


static func _decide(v: Vehicle, game: Node3D, a: Dictionary) -> void:
	var best := INF
	a.foe = -1
	for o: Vehicle in game.vehicles.values():
		if o == v or o.team == v.team or o.state == Vehicle.DEAD or o.fog_t > 0.0:
			continue
		var d := v.global_position.distance_to(o.global_position)
		d *= 0.75 if o.vid == v.ai.get("last", -1) else 1.0
		if o.state == Vehicle.WRECK:
			d *= 0.8 if not v.slots.is_empty() else 3.0
		if not game.mode in ["gefecht", "leiter", "kopfgeld"]:
			d *= _pressure(v, o, game)
		if game.mode == "kopfgeld" and o.vid == game.bounty_target:
			d *= 0.4
		if game.mode == "kanister" and o.carrier:
			d *= 0.35
		if o.convoy:
			d *= 0.12  # Die Eskorte lenkt nur ab, gewonnen wird am Laster
		elif o.boss:
			d *= 0.45
		if d < best:
			best = d
			a.foe = o.vid
	a.last = a.foe
	if a.want == "loop":
		a.want = "foe"
		return
	a.want = "foe"
	var was: int = a.item
	a.item = -1
	# Was nach acht Sekunden nicht erreicht ist, liegt ungünstig: eine Weile ignorieren
	if was >= 0 and a.chase > 8.0:
		a.skip[was] = game.time + 25.0
	# Zu zweit auf denselben: der eine frontal, der andere von der Seite
	a.mate = -1
	for m: Vehicle in game.vehicles.values():
		if m != v and m.team == v.team and m.state == Vehicle.ALIVE and (m.ai.get("last", -1) == a.foe or m.target == a.foe) and m.vid < v.vid:
			a.mate = m.vid
			break
	# Nur wer eine Reparatur in Reichweite hat, weicht dem Kampf aus
	var st: Array = STYLE[clampi(v.kind, 0, STYLE.size() - 1)]
	var need_fix := false
	if v.armor < v.armor_max * (0.6 if v.bare >= 0 else float(st[2])):
		for id in game.pickups:
			var p: Dictionary = game.pickups[id]
			if p.type in FIX and a.skip.get(id, 0.0) <= game.time and v.global_position.distance_to(p.pos) < 70.0:
				need_fix = true
				break
	# Im Konvoi-Modus schützen Verteidiger (Team 1) den Konvoi, Angreifer (Team 0) jagen ihn
	if not need_fix and game.mode == "konvoi" and not v.convoy:
		var cv: Vehicle = game.active_convoy()
		if cv and v.team == cv.team and v.global_position.distance_to(cv.global_position) > 38.0:
			a.want = "roam"
			a.goal = _meet(v, cv, game) + cv.global_basis.x * (12.0 if v.vid % 2 else -12.0)
			return
	# Zielmodi: Zone erobern oder Kanister schnappen / verteidigen
	if not need_fix and game.mode == "zone":
		var zd := Vector2(v.global_position.x - game.zone_pos.x, v.global_position.z - game.zone_pos.z).length()
		if zd > game.ZONE_R * 0.75 or game.zone_owner != v.team:
			a.want = "roam"
			a.goal = game.zone_pos + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
			return
	elif not need_fix and game.mode == "kanister":
		if v.carrier:
			a.want = "roam"
			a.goal = game.nav.random_spot() if game.nav else Vector3(randf_range(-75, 75), 0, randf_range(-75, 75))
			return
		elif game.canister_by < 0:
			a.want = "roam"
			a.goal = game.canister_pos
			return
	if need_fix or a.foe == -1 or game.mode != "leiter" and ((v.slots.is_empty() and best > 22.0) or (v.slots.size() < 2 and best > 32.0)):
		var pick := INF
		for id in game.pickups:
			var p: Dictionary = game.pickups[id]
			if a.skip.get(id, 0.0) > game.time:
				continue
			var t: int = p.type
			var w := 1.0
			if need_fix:
				if not t in FIX or _weaker_mate(v, p.pos, game):
					continue
			var pos: Vector3 = p.pos
			# Auch leicht erhöhte Rampen/Plateaus einbeziehen
			if absf(pos.y - v.global_position.y) > 7.5 or maxf(absf(pos.x), absf(pos.z)) > EDGE + 3.0:
				continue
			var d := v.global_position.distance_to(pos) * w
			if d < pick:
				pick = d
				a.goal = pos
				a.want = "item"
				a.item = id
		if a.item != was:
			a.chase = 0.0
	if a.want == "foe" and a.foe == -1:
		a.want = "roam"
		a.goal = game.nav.random_spot() if game.nav else Vector3(randf_range(-80, 80), 0, randf_range(-80, 80))
		# Zwischen den Wellen bei den Mitspielern bleiben
		for m: Vehicle in game.vehicles.values():
			if m != v and m.team == v.team and m.peer != 0 and m.state == Vehicle.ALIVE and not game.mode in ["gefecht", "leiter", "kopfgeld"]:
				a.goal = m.global_position + m.global_basis.x * (14.0 if v.vid % 2 else -14.0)
				break


## Absprache in der Bande: Wen schon jemand angreift oder wer einen Angeschlagenen jagt, ist das bessere Ziel.
static func _pressure(v: Vehicle, o: Vehicle, game: Node3D) -> float:
	var k := 1.0
	for m: Vehicle in game.vehicles.values():
		if m == v or m.team != v.team or m.state != Vehicle.ALIVE:
			continue
		if m.target == o.vid or m.ai.get("last", -1) == o.vid:
			k = minf(k, 0.72 if m.peer == 0 else 0.6)
		if m.armor < m.armor_max * 0.4 and m.global_position.distance_to(o.global_position) < 30.0:
			k *= 0.7
	return k


## Eine Reparatur bleibt liegen, wenn ein Kamerad in der Nähe sie nötiger hat.
static func _weaker_mate(v: Vehicle, pos: Vector3, game: Node3D) -> bool:
	if game.mode in ["gefecht", "leiter", "kopfgeld"]:
		return false
	for m: Vehicle in game.vehicles.values():
		if m != v and m.team == v.team and m.state == Vehicle.ALIVE and m.armor / m.armor_max < v.armor / v.armor_max - 0.08 and m.global_position.distance_to(pos) < 35.0:
			return true
	return false


static func _avoid(v: Vehicle, f: Vector3, foe: Vehicle, detour: bool) -> float:
	var space := v.get_world_3d().direct_space_state
	# Auf einem geplanten Umweg nur auf das unmittelbar Nächste achten, sonst zuckt der Wagen an jeder Ecke
	var reach := clampf(absf(v.speed_fwd()) * 0.7, 5.0, 13.0) if detour else clampf(absf(v.speed_fwd()) * 1.1, 7.0, 22.0)
	var free: Array[float] = []
	for deg in [-38.0, -14.0, 0.0, 14.0, 38.0]:
		var dir := f.rotated(Vector3.UP, deg_to_rad(-deg))
		var clear := 1.0
		# Zwei Höhen: Der tiefe Fühler liegt an der Neigung des Wagens und findet Felsen und Kisten unter der Haube
		for low in 2:
			var from := v.global_position + Vector3(0, 0.6 - 0.65 * low, 0)
			var rise := dir * reach + Vector3(0, reach * 0.12, 0)
			if low:
				rise = (dir - v.global_basis.y * dir.dot(v.global_basis.y)).normalized() * reach
			var q := PhysicsRayQueryParameters3D.create(from, from + rise, 3)
			q.exclude = [v.get_rid()] if foe == null else [v.get_rid(), foe.get_rid()]
			var hit := space.intersect_ray(q)
			# Befahrbare Hänge sind kein Hindernis
			if not hit.is_empty() and hit.normal.y < (0.6 if low else 0.78) and not (hit.collider.has_meta("prop") and v.speed_fwd() > 9.0):
				clear = minf(clear, from.distance_to(hit.position) / reach)
		free.append(clear)
	v.ai.near = 99.0
	if minf(free[1], minf(free[2], free[3])) > 0.95:
		return 0.0
	v.ai.near = minf(free[2], minf(free[1], free[3])) * reach
	var left := free[0] + free[1]
	var right := free[3] + free[4]
	return -1.0 if left > right else 1.0


static func _shoot(v: Vehicle, game: Node3D, a: Dictionary, foe: Vehicle, dt: float) -> void:
	v.bits = 0
	if v.kind == 10 and v.cd_wpn <= 0.0:
		_oil(v, game)
	if v.kind in [12, 13] and v.cd_wpn <= 0.0 and v.special > 0 and randf() < 0.03:
		_around(v, game)
	if foe == null:
		a.react = 0.0
		return
	var to := foe.global_position - v.global_position
	var dist := to.length()
	var ang := v.forward().angle_to(to.normalized())
	var behind := v.forward().dot(to.normalized()) < -0.8
	if ang < 0.38 and dist < 72.0:
		a.react += dt
	else:
		a.react = 0.0
	var skill: float = [0.35, 0.65, 1.0][game.difficulty]
	if a.react > 0.7 - 0.5 * skill:
		if fmod(a.wob, 2.2) < 0.9 + 1.3 * skill:
			v.bits |= 2
		if v.special > 0 and v.cd_wpn <= 0.0 and randf() < 0.02 + 0.05 * skill:
			var reach_of: float = [60.0, 35.0, 21.0, 17.0, 24.0, 40.0, 42.0, 26.0, 28.0, 38.0, 0.0, 26.0, 0.0, 0.0][v.kind]
			if dist < reach_of:
				v.bits |= 16
	if v.slots.is_empty() or v.cd_wpn > 0.0 or _mate_ahead(v, dist, game):
		return
	var w: int = v.slots[v.slot][0]
	var use: Array = USE.get(w, [0.3, 0.0, 60.0])
	var good: bool = dist > use[1] and dist < use[2]
	if use[0] < 0.0:
		good = good and behind
	else:
		good = good and ang < use[0] and (a.react > 0.2 or dist < 20.0)
	if Data.WEAPONS[w].get("hold", false):
		# Dauerfeuer halten, solange das Ziel in der Reichweite bleibt
		if good:
			v.bits |= 4
		elif v.slots.size() > 1 and randf() < 0.015:
			v.swaps += 1
		return
	if good and randf() < 0.05 + 0.1 * skill:
		v.bits |= 8 if (Data.WEAPONS[w].alt != "" and v.slots[v.slot][1] >= Data.WEAPONS[w].cost and randf() < 0.3 * skill) else 4
	elif not good and v.slots.size() > 1 and randf() < 0.015:
		v.swaps += 1


## Geier und Maulwurf müssen nicht zielen: Es zählt nur, wer in Reichweite ist.
static func _around(v: Vehicle, game: Node3D) -> void:
	if v.kind == 12 and game.arms.has_drone(v.vid):
		return
	for o: Vehicle in game.vehicles.values():
		if o.team != v.team and o.state == Vehicle.ALIVE and o.fog_t <= 0.0 and o.global_position.distance_to(v.global_position) < (45.0 if v.kind == 12 else 12.0):
			v.bits |= 16
			return


## Witwe: Öl legen, wenn jemand dicht folgt, und zünden, sobald ein Gegner darin steht.
static func _oil(v: Vehicle, game: Node3D) -> void:
	if game.arms.has_oil(v.vid):
		if randf() < 0.08 and game.arms.oil_victims(v.vid):
			v.bits |= 16
		return
	if v.special <= 0 or v.speed_fwd() < 7.0 or randf() > 0.06:
		return
	for o: Vehicle in game.vehicles.values():
		if o.team != v.team and o.state == Vehicle.ALIVE:
			var to := o.global_position - v.global_position
			if to.length() < 26.0 and v.forward().dot(to.normalized()) < -0.5:
				v.bits |= 16
				return


## Steht ein Kamerad in der Schusslinie, wird keine Rakete verschwendet.
static func _mate_ahead(v: Vehicle, dist: float, game: Node3D) -> bool:
	if game.mode in ["gefecht", "leiter", "kopfgeld"]:
		return false
	for m: Vehicle in game.vehicles.values():
		if m == v or m.team != v.team or m.state == Vehicle.DEAD:
			continue
		var to := m.global_position - v.global_position
		if to.length() < dist and v.forward().angle_to(to.normalized()) < 2.2 / maxf(to.length(), 3.0):
			return true
	return false
