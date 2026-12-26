class_name Ai
## KI-Fahrer: Ziel wählen, Fundstücke holen, ausweichen, schießen. Läuft nur beim Gastgeber.

## Wann eine Waffe lohnt: größter Winkel (negativ: Gegner muss dahinter sein), kleinster und größter Abstand
const FIX := [Data.P_FLICK, Data.P_VOLL, Data.P_SCHILD, Data.P_DROHNE, Data.P_ZAPFER]
const USE := {
	Data.MOERSER: [0.4, 14.0, 55.0], Data.MINE: [-1.0, 0.0, 26.0], Data.KRAEHE: [-1.0, 0.0, 30.0], Data.SCHROT: [0.25, 0.0, 19.0], Data.FLAMME: [0.3, 0.0, 16.0],
	Data.SAEGE: [0.25, 0.0, 45.0], Data.BLITZ: [0.45, 0.0, 34.0], Data.DREH: [0.3, 0.0, 60.0], Data.HARPUNE: [0.18, 6.0, 48.0], Data.HAGEL: [0.4, 18.0, 70.0],
	Data.SCHIENE: [0.18, 0.0, 78.0], Data.TURM: [3.2, 0.0, 30.0], Data.HAFT: [0.3, 5.0, 42.0], Data.ROHR: [0.25, 0.0, 55.0], Data.SPUER: [0.35, 8.0, 70.0],
}


static func think(v: Vehicle, game: Node3D, dt: float) -> void:
	var a: Dictionary = v.ai
	if a.is_empty():
		a.merge({"t": 0.0, "goal": Vector3.ZERO, "foe": -1, "stuck": 0.0, "back": 0.0, "side": 1.0, "wob": randf() * TAU, "want": "foe", "react": 0.0, "item": -1, "chase": 0.0, "skip": {}})
	a.wob += dt
	a.t -= dt
	a.chase += dt
	if a.t <= 0.0:
		a.t = randf_range(0.5, 0.9)
		_decide(v, game, a)
	var foe: Vehicle = game.vehicles.get(a.foe)
	if foe != null and (foe.state == Vehicle.DEAD or foe.fog_t > 0.0):
		foe = null
	var goal: Vector3 = a.goal
	if a.want == "foe" and foe != null:
		goal = foe.global_position + foe.linear_velocity * 0.4
	var to := goal - v.global_position
	to.y = 0
	var dist := to.length()
	var f := v.forward()
	f.y = 0
	f = f.normalized()
	var ang := f.signed_angle_to(to.normalized(), Vector3.UP) if dist > 0.5 else 0.0
	# Nach nahem Vorbeifahren erst Abstand gewinnen
	if a.want == "foe" and dist < 9.0 and absf(ang) > 1.0:
		a.want = "loop"
		a.t = 1.6
		a.goal = v.global_position + f.rotated(Vector3.UP, a.side * 0.5) * 40.0
	var avoid := _avoid(v, f, foe)
	var steer := clampf(-ang * 1.8, -1.0, 1.0)
	if avoid != 0.0:
		steer = clampf(steer * 0.35 + avoid, -1.0, 1.0)
	v.steer = clampf(steer + sin(a.wob * 1.3) * 0.08, -1.0, 1.0)
	v.throttle = 1.0
	if absf(ang) > 1.3 and v.speed_fwd() > 14.0:
		v.throttle = 0.35
	# Festgefahren: zurücksetzen und andersherum einschlagen
	if a.back > 0.0:
		a.back -= dt
		v.throttle = -1.0
		v.steer = a.side
	elif absf(v.speed_fwd()) < 2.0 and v.stun_t <= 0.0:
		a.stuck += dt
		if a.stuck > 0.45:
			a.stuck = 0.0
			a.back = randf_range(0.6, 1.0)
			a.side = -a.side
	else:
		a.stuck = 0.0
	_shoot(v, game, a, foe, dt)
	if v.turbo > 0.55:
		a.turbo = true
	elif v.turbo < 0.1:
		a.turbo = false
	if a.get("turbo", false) and absf(ang) < 0.25 and dist > 25.0 and avoid == 0.0 and a.back <= 0.0:
		v.bits |= 32
	if absf(ang) > 0.9 and absf(ang) < 2.2 and v.speed_fwd() > 17.0 and avoid == 0.0:
		v.bits |= 1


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
	# Nur wer eine Reparatur in Reichweite hat, weicht dem Kampf aus
	var need_fix := false
	if v.armor < v.armor_max * 0.35:
		for id in game.pickups:
			var p: Dictionary = game.pickups[id]
			if p.type in FIX and a.skip.get(id, 0.0) <= game.time and v.global_position.distance_to(p.pos) < 70.0:
				need_fix = true
				break
	if need_fix or a.foe == -1 or (v.slots.is_empty() and best > 22.0) or (v.slots.size() < 2 and best > 32.0):
		var pick := INF
		for id in game.pickups:
			var p: Dictionary = game.pickups[id]
			if a.skip.get(id, 0.0) > game.time:
				continue
			var t: int = p.type
			var w := 1.0
			if need_fix:
				if not t in FIX:
					continue
			var pos: Vector3 = p.pos
			# Was auf dem Highway oder in der Schlucht liegt, ist nur auf gleicher Höhe erreichbar
			if absf(pos.y - v.global_position.y) > 4.5:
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
		a.goal = Vector3(randf_range(-80, 80), 0, randf_range(-80, 80))


static func _avoid(v: Vehicle, f: Vector3, foe: Vehicle) -> float:
	var space := v.get_world_3d().direct_space_state
	var reach := clampf(absf(v.speed_fwd()) * 0.75, 7.0, 22.0)
	var free: Array[float] = []
	for deg in [-38.0, -14.0, 0.0, 14.0, 38.0]:
		var dir := f.rotated(Vector3.UP, deg_to_rad(-deg))
		var from := v.global_position + Vector3(0, 0.6, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach + Vector3(0, reach * 0.12, 0), 3)
		q.exclude = [v.get_rid()] if foe == null else [v.get_rid(), foe.get_rid()]
		var hit := space.intersect_ray(q)
		# Befahrbare Hänge sind kein Hindernis
		if hit.is_empty() or hit.normal.y > 0.78 or (hit.collider.has_meta("prop") and v.speed_fwd() > 12.5):
			free.append(1.0)
		else:
			free.append(from.distance_to(hit.position) / reach)
	if minf(free[1], minf(free[2], free[3])) > 0.95:
		return 0.0
	var left := free[0] + free[1]
	var right := free[3] + free[4]
	return -1.0 if left > right else 1.0


static func _shoot(v: Vehicle, game: Node3D, a: Dictionary, foe: Vehicle, dt: float) -> void:
	v.bits = 0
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
			var reach_of: float = [60.0, 35.0, 21.0, 17.0, 24.0, 40.0][v.kind]
			if dist < reach_of:
				v.bits |= 16
	if v.slots.is_empty() or v.cd_wpn > 0.0:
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
