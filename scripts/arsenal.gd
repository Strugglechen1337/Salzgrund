class_name Arsenal
extends Node3D
## Waffen, Geschosse, Brandflächen, Selbstschussanlagen und Luftschläge.
## Entscheidungen trifft nur der Gastgeber, die e_-Funktionen laufen auf jedem Gerät.

const GRAVITY := 18.0
const BALLISTIC := [Data.MOERSER, Data.FLAMME, Data.HAGEL, Data.HAFT]
const RAM := 90
const BURN := 91
const AROUND := 92
const WALL := 93
const BOLT := 94
const AIR := 95

static var _meshes := {}

var game: Node3D
var shots := {}
var fields := {}
var oils := {}
var turrets := {}
var drones := {}  # Angriffsdrohnen: id -> Zustand
var ropes: Array[Dictionary] = []
var later: Array[Dictionary] = []


func after(seconds: float, what: Callable) -> void:
	later.append({"t": seconds, "f": what})


## Für verzögerte Aktionen: der Wagen, falls er dann noch fährt.
func _living(vid: int) -> Vehicle:
	var v: Vehicle = game.vehicles.get(vid)
	return v if v and v.state == Vehicle.ALIVE else null


func ray(a: Vector3, b: Vector3, mask := 3, skip: Array[RID] = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, mask)
	q.exclude = skip
	return get_world_3d().direct_space_state.intersect_ray(q)


## Boden unter einem Punkt, auch auf Brücke und Highway.
func floor_at(p: Vector3) -> Vector3:
	var hit := ray(p + Vector3.UP * 2.0, p + Vector3.DOWN * 40.0, 1)
	return hit.position if not hit.is_empty() else Vector3(p.x, game.arena.height(p.x, p.z), p.z)


func sees(a: Vector3, b: Vector3) -> bool:
	return ray(a, b, 1).is_empty()


func find_target(v: Vehicle) -> int:
	var best := 0.42
	var id := -1
	for o: Vehicle in game.vehicles.values():
		if o == v or o.team == v.team or o.state == Vehicle.DEAD or o.fog_t > 0.0:
			continue
		var to := o.global_position - v.global_position
		if to.length() > 80.0:
			continue
		var a := v.forward().angle_to(to.normalized()) + (0.12 if o.state == Vehicle.WRECK else 0.0)
		if a < best and sees(v.global_position + Vector3.UP, o.global_position + Vector3.UP * 0.5):
			best = a
			id = o.vid
	return id


func in_cone(v: Vehicle, dist: float, angle: float) -> Array[Vehicle]:
	var out: Array[Vehicle] = []
	for o: Vehicle in game.vehicles.values():
		if o == v or o.team == v.team or o.state == Vehicle.DEAD:
			continue
		var to := o.global_position - v.global_position
		if to.length() < dist and (v.forward().angle_to(to.normalized()) < angle or to.length() < 4.5 and angle > 0.6) and sees(v.global_position + Vector3.UP, o.global_position + Vector3.UP * 0.6):
			out.append(o)
	return out


func hit_thing(c: Object, dmg: float, by: int, weapon: int, impulse := Vector3.ZERO, from := Vector3.INF) -> void:
	if c is Vehicle:
		game.damage(c, dmg, by, weapon, impulse, from)
	elif c and c.has_meta("prop"):
		game.damage_prop(c.get_meta("prop"), dmg, by)
	elif c and c.has_meta("turm"):
		hurt_turret(c.get_meta("turm"), dmg, by)


# --- Abfeuern (nur Gastgeber) ------------------------------------------------

func drive(v: Vehicle, dt: float) -> void:
	if v.state == Vehicle.DEAD:
		return
	if v.burn_t > 0.0:
		v.burn_t -= dt
		game.damage(v, 5.0 * dt, v.burn_by, BURN)
	if v.pull_t > 0.0 and game.vehicles.has(v.pull_by):
		var p: Vehicle = game.vehicles[v.pull_by]
		var d := p.global_position - v.global_position
		if d.length() > 5.0:
			v.apply_central_force((d.normalized() * 24.0 + Vector3.UP * 5.0) * v.mass)
	if v.state != Vehicle.ALIVE or not game.running:
		return
	if v.drone_t > 0.0:
		v.mend(0.055 * dt)
	if Engine.get_physics_frames() % 6 == v.vid % 6:
		v.target = find_target(v)
	while v.swaps_done < v.swaps:
		v.swaps_done += 1
		if v.slots.size() > 1:
			v.slot = (v.slot + 1) % v.slots.size()
	if v.plow_t > 0.0:
		_plow(v)
	if v.beam_t > 0.0:
		_flames(v, 24.0, 0.34, 34.0 * dt, Data.SPEZIAL)
	_towed(v, dt)
	if v.stun_t > 0.0:
		return
	var haste := 0.55 if v.rapid_t > 0.0 else 1.0
	# Auf der Waffenleiter gibt es kein Bord-MG: Beide Feuerknöpfe bedienen die eine Waffe
	if game.mode == "leiter":
		v.bits = v.bits & ~18 | (4 if v.bits & 2 else 0)
	if v.bits & 2 and v.cd_gun <= 0.0:
		v.cd_gun = Data.WEAPONS[0].cd * haste
		_bullet(v, Data.MG, 0.016)
	# Ist eine Waffe leer, erst loslassen, bevor die nächste feuert
	if not v.bits & 12:
		v.latch = false
	# Zweiter Druck auf die Spezialtaste zündet das eigene Öl, das kostet keine Ladung
	if not v.bits & 16:
		v.spec_held = false
	elif not v.spec_held and v.kind == 10 and has_oil(v.vid):
		v.spec_held = true
		light_oil(v.vid)
	if v.cd_wpn > 0.0:
		return
	if v.bits & 16 and v.special > 0 and not (v.kind == 10 and v.spec_held):
		v.spec_held = true
		v.special -= 1
		v.cd_wpn = Data.WEAPONS[Data.SPEZIAL].cd * haste
		_special(v)
	elif v.bits & 12 and not v.slots.is_empty() and not v.latch:
		var w: int = v.slots[v.slot][0]
		var d: Dictionary = Data.WEAPONS[w]
		var alt: bool = v.bits & 8 != 0 and d.alt != "" and v.slots[v.slot][1] >= d.cost
		v.cd_wpn = d.cd * (1.5 if alt else 1.0) * haste
		var had := v.slots.size()
		v.use_ammo(d.cost if alt else 1)
		v.latch = v.slots.size() < had
		_fire(v, w, alt)


func _bullet(v: Vehicle, w: int, spread: float) -> void:
	v.gun_side = -v.gun_side
	var from := v.muzzle(v.gun_side)
	var dir := v.aim_dir(game.vehicles.get(v.target), 0.38, 300.0)
	dir = (dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spread).normalized()
	var hit := ray(from, from + dir * 85.0, 3, [v.get_rid()])
	var to: Vector3 = hit.position if not hit.is_empty() else from + dir * 85.0
	if not hit.is_empty():
		hit_thing(hit.collider, Data.WEAPONS[w].dmg, v.vid, w, dir * 60.0, from)
	game.shot_line(v.vid, w, from, to, 0 if hit.is_empty() else (2 if hit.collider is Vehicle else 1))


func _fire(v: Vehicle, w: int, alt: bool) -> void:
	var d: Dictionary = Data.WEAPONS[w]
	var t: Vehicle = game.vehicles.get(v.target)
	var up := Vector3.UP
	var fan: Array = [-0.12, 0.0, 0.12] if alt else [0.0]
	var back: float = Data.VEHICLES[v.kind].size.z * 0.5 + 1.6
	match w:
		Data.ROHR:
			for i in fan:
				_shot(w, v, v.muzzle(0.0), v.aim_dir(t, 0.25, d.speed).rotated(up, i) * d.speed, -1)
		Data.SPUER:
			for i in fan:
				_shot(w, v, v.muzzle(0.0) + up * 0.6, (v.aim_dir(t).rotated(up, i * 4.0) + up * 0.22).normalized() * d.speed, v.target)
		Data.MOERSER:
			for i in fan.size():
				_lob(w, v, _mark(v, 34.0) + (_scatter(6.0) if i > 0 else Vector3.ZERO), d.speed, 0.9)
		Data.MINE, Data.KRAEHE:
			for i in ([-0.6, 0.0, 0.6] if alt or w == Data.KRAEHE else [0.0]):
				var p := v.to_global(Vector3(0, 0, back)) - v.forward().rotated(up, i) * (3.6 if alt or w == Data.KRAEHE else 0.4)
				_shot(w, v, floor_at(p) + up * 0.12, Vector3.ZERO, -1)
		Data.SCHROT:
			game.ev("cone", [v.vid, alt])
			for o in in_cone(v, 22.0, 0.32):
				var fall := 1.0 - 0.55 * v.global_position.distance_to(o.global_position) / 22.0
				var dir := (o.global_position - v.global_position).normalized()
				game.damage(o, d.dmg * fall, v.vid, w, (dir + up * 0.4) * o.mass * (22.0 if alt else 5.0), v.global_position)
			if alt:
				v.apply_central_impulse(-v.forward() * v.mass * 7.0)
			_front(v, 18.0, d.dmg, w)
		Data.FLAMME:
			if alt:
				v.cd_wpn = 1.1
				_lob(w, v, _mark(v, 26.0), 24.0, 0.8)
			else:
				_flames(v, 17.0, 0.3, d.dmg, w)
		Data.SAEGE:
			for i in fan:
				_shot(w, v, floor_at(v.muzzle(0.0) + v.forward()) + up * 0.55, v.aim_dir(t, 0.3, d.speed).rotated(up, i * 1.6) * d.speed, -1)
		Data.BLITZ:
			_lightning(v, d.dmg, alt)
		Data.DREH:
			_bullet(v, w, 0.03)
		Data.HARPUNE:
			_shot(w, v, v.muzzle(0.0), v.aim_dir(t, 0.22, d.speed) * d.speed, -1)
		Data.HAGEL:
			var goal := _mark(v, 42.0)
			var vid := v.vid
			for i in 8:
				after(i * 0.1, func() -> void:
					var me := _living(vid)
					if me:
						_lob(w, me, goal + _scatter(7.5), d.speed, 1.35))
		Data.SCHIENE:
			_rail(v, d.dmg)
		Data.TURM:
			game.next_id += 1
			game.ev("turret", [game.next_id, v.vid, v.team, floor_at(v.to_global(Vector3(0, 0, back + 0.4)))])
		Data.HAFT:
			for i in ([-0.09, 0.09] if alt else [0.0]):
				_shot(w, v, v.muzzle(0.0) + up * 0.4, (v.aim_dir(t, 0.4, d.speed).rotated(up, i) + up * 0.1) * d.speed, -1)


func _scatter(r: float) -> Vector3:
	return Vector3(randf_range(-r, r), 0, randf_range(-r, r))


## Zielpunkt für Wurfwaffen: das erfasste Ziel mit Vorhalt, sonst ein Punkt voraus.
func _mark(v: Vehicle, dist: float) -> Vector3:
	var t: Vehicle = game.vehicles.get(v.target)
	if t:
		return t.global_position + t.linear_velocity * 0.9
	return floor_at(v.global_position + v.forward() * dist)


func _lob(w: int, v: Vehicle, goal: Vector3, speed: float, least: float) -> void:
	var from := v.muzzle(0.0) + Vector3.UP * 0.9
	var tt := clampf(from.distance_to(goal) / speed, least, 2.8)
	_shot(w, v, from, (goal - from) / tt + Vector3.UP * 0.5 * GRAVITY * tt, -1)


## Trifft, was an Sprengbarem oder Aufgebautem direkt vor dem Wagen steht.
func _front(v: Vehicle, reach: float, dmg: float, w: int) -> void:
	var hit := ray(v.muzzle(0.0), v.muzzle(0.0) + v.forward() * reach, 3, [v.get_rid()])
	if not hit.is_empty() and not hit.collider is Vehicle:
		hit_thing(hit.collider, dmg, v.vid, w)


func _flames(v: Vehicle, reach: float, angle: float, dmg: float, w: int) -> void:
	v.flame_t = 0.16
	for o in in_cone(v, reach, angle):
		o.burn_t = maxf(o.burn_t, 2.2)
		o.burn_by = v.vid
		game.damage(o, dmg, v.vid, w, Vector3.ZERO, v.global_position)
	_front(v, reach, dmg, w)


func _lightning(v: Vehicle, dmg: float, around: bool) -> void:
	var from := v.global_position + Vector3.UP * 1.4
	var struck: Array[Vehicle] = []
	var pts := PackedVector3Array()
	if around:
		v.cd_wpn = 1.3
		for o: Vehicle in game.vehicles.values():
			if o.team != v.team and o.state != Vehicle.DEAD and o.global_position.distance_to(v.global_position) < 16.0:
				struck.append(o)
				pts.append_array([from, o.global_position])
	else:
		var near: Array[Vehicle] = in_cone(v, 36.0, 0.5)
		near.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return a.global_position.distance_to(from) < b.global_position.distance_to(from))
		var at := from
		if near.is_empty():
			pts.append_array([v.muzzle(0.0), v.muzzle(0.0) + v.forward() * 20.0])
		else:
			var next: Vehicle = near[0]
			while next and struck.size() < 3:
				struck.append(next)
				pts.append_array([at, next.global_position + Vector3.UP * 0.4])
				at = next.global_position
				next = null
				for o: Vehicle in game.vehicles.values():
					if o.team != v.team and o.state != Vehicle.DEAD and o not in struck and o.global_position.distance_to(at) < 17.0:
						next = o
						break
	game.ev("bolt", [v.vid, pts, around])
	var f := 1.0 if not around else 1.25
	for o in struck:
		o.stun_t = maxf(o.stun_t, 0.35)
		game.damage(o, dmg * f, v.vid, Data.BLITZ, Vector3.UP * o.mass * 1.5, from)
		if not around:
			f *= 0.7
	_front(v, 20.0, dmg, Data.BLITZ)


func _rail(v: Vehicle, dmg: float) -> void:
	var from := v.muzzle(0.0) + Vector3.UP * 0.3
	var dir := v.aim_dir(game.vehicles.get(v.target), 0.2, 400.0)
	var end := from + dir * 120.0
	var skip: Array[RID] = [v.get_rid()]
	for i in 6:
		var hit := ray(from, end, 3, skip)
		if hit.is_empty():
			break
		hit_thing(hit.collider, dmg, v.vid, Data.SCHIENE, dir * 9.0 * (hit.collider.mass if hit.collider is Vehicle else 1.0), from)
		if not hit.collider is Vehicle and not hit.collider.has_meta("prop"):
			end = hit.position
			break
		skip.append(hit.rid)
	game.ev("rail", [v.vid, from, end])
	v.apply_central_impulse(-dir * v.mass * 4.0)


## Am Seil: Die Winde holt ein, der Wagen wird hinterhergeschleift. Zu weit weg, und das Seil reißt.
func _towed(v: Vehicle, dt: float) -> void:
	if v.tow_t <= 0.0:
		return
	var p: Vehicle = game.vehicles.get(v.tow_by)
	if p == null or p.state != Vehicle.ALIVE:
		v.tow_t = 0.0
		return
	var d := p.global_position - v.global_position
	var far := d.length()
	if far > 60.0:
		v.tow_t = 0.0
		return
	if far > 7.0:
		var dir := d / far
		var pace := (v.linear_velocity - p.linear_velocity).dot(dir)
		v.apply_central_force((dir * clampf((far - 7.0) * 5.0 - pace * 1.6, 0.0, 42.0) + Vector3.UP * 2.0) * v.mass)
		p.apply_central_force(-dir * 3.0 * minf(v.mass, p.mass))
		# Quer über den Boden geschleift zu werden kostet Blech
		if absf(v.linear_velocity.dot(v.global_basis.x)) > 3.0:
			game.damage(v, 6.0 * dt, v.tow_by, Data.SPEZIAL)


func has_oil(vid: int) -> bool:
	for o in oils.values():
		if o.by == vid and o.age > 0.5:
			return true
	return false


func oil_victims(vid: int) -> bool:
	for o in oils.values():
		if o.by == vid:
			for v: Vehicle in game.vehicles.values():
				if v.team != o.team and v.state == Vehicle.ALIVE and v.global_position.distance_to(o.pos) < o.r:
					return true
	return false


## Das Feuer läuft vom jüngsten Fleck zum ältesten durch die Spur.
func light_oil(vid: int) -> void:
	var list := oils.keys().filter(func(id: int) -> bool: return oils[id].by == vid)
	list.reverse()
	for i in list.size():
		after(i * 0.12, _light.bind(list[i]))


func _light(id: int) -> void:
	if not oils.has(id):
		return
	var o: Dictionary = oils[id]
	game.ev("oil_gone", [id])
	game.next_id += 1
	game.ev("field", [game.next_id, o.pos, o.r, 5.5, o.by, o.team])
	game.ev("strike", [o.pos, 2.6, BURN])
	blast(o.pos, o.r, 20.0, o.by, Data.SPEZIAL)


func _special(v: Vehicle) -> void:
	game.ev("special", [v.vid])
	var t: Vehicle = game.vehicles.get(v.target)
	match v.kind:
		0:
			var foes: Array[int] = []
			for o: Vehicle in game.vehicles.values():
				if o.team != v.team and o.state == Vehicle.ALIVE and o.fog_t <= 0.0 and o.global_position.distance_to(v.global_position) < 75.0:
					foes.append(o.vid)
			if t:
				foes.erase(t.vid)
				foes.push_front(t.vid)
			var vid := v.vid
			for i in 6:
				var aim: int = foes[i % foes.size()] if not foes.is_empty() else -1
				after(i * 0.09, func() -> void:
					var me := _living(vid)
					if me:
						var side := -1.0 if i % 2 == 0 else 1.0
						_shot(Data.SPEZIAL, me, me.global_position + Vector3.UP * 1.3, (me.forward() * 0.7 + me.global_basis.x * side * 0.55 + Vector3.UP * 0.6).normalized() * 34.0, aim))
		1:
			_shot(Data.SPEZIAL, v, v.muzzle(0.0), v.aim_dir(t, 0.4, 50.0) * 50.0, v.target)
		2:
			v.beam_t = 2.6
		3:
			for o in in_cone(v, 20.0, 0.75):
				var dir := (o.global_position - v.global_position).normalized()
				game.damage(o, 32.0, v.vid, Data.SPEZIAL, (dir * 17.0 + Vector3.UP * 11.0) * o.mass, v.global_position)
				o.angular_velocity += Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
			for i in game.arena.props.size():
				var p: Dictionary = game.arena.props[i]
				if p.hp > 0.0 and p.pos.distance_to(v.global_position + v.forward() * 8.0) < 10.0:
					game.damage_prop(i, 60.0, v.vid)
		4:
			v.dash_t = 1.0
			v.linear_velocity = v.aim_dir(t, 0.5) * 48.0 + Vector3.UP * 3.0
		5:
			_shot(Data.SPEZIAL, v, v.muzzle(0.0), v.aim_dir(t, 0.4, 56.0) * 56.0, -1)
		9:
			_shot(Data.SPEZIAL, v, v.muzzle(0.0), v.aim_dir(t, 0.4, 62.0) * 62.0, -1)
		10:
			var vid := v.vid
			for i in 6:
				after(i * 0.24, func() -> void:
					var me := _living(vid)
					if me:
						game.next_id += 1
						game.ev("oil", [game.next_id, floor_at(me.global_position - me.forward() * 2.6), 3.6, 16.0, me.vid, me.team]))
		11:
			v.plow_t = 6.0
			v.plowed.clear()
		12:
			game.next_id += 1
			game.ev("drone", [game.next_id, v.vid, v.team, v.to_global(Vector3(0, 0.9, 1.2))])
		13:
			var vid := v.vid
			for i in 3:
				after(0.12 + i * 0.34, func() -> void:
					var me := _living(vid)
					if me:
						_quake(me, i))
		6:
			var vid := v.vid
			var aim := v.target
			for i in 5:
				after(i * 0.13, func() -> void:
					var me := _living(vid)
					if me:
						_shot(Data.SPEZIAL, me, me.muzzle(-1.0 if i % 2 == 0 else 1.0), me.aim_dir(game.vehicles.get(aim), 0.4, 86.0) * 86.0, -1)
						me.apply_central_impulse(-me.forward() * me.mass * 0.9))
		7:
			# Bison: Schutzschild-Kuppel + Abstoß-Druckwelle ringsum
			v.shield_t = maxf(v.shield_t, 5.2)
			for o: Vehicle in game.vehicles.values():
				if o.team != v.team and o.state == Vehicle.ALIVE:
					var d := o.global_position - v.global_position
					if d.length() < 16.0:
						game.damage(o, 24.0, v.vid, Data.SPEZIAL, (d.normalized() * 14.0 + Vector3.UP * 8.0) * o.mass, v.global_position)
		8:
			# Skorpion: Brandspur – heftiger Schub und vier brennende Feuerlachen hinterher
			v.linear_velocity = v.forward() * 44.0 + Vector3.UP * 1.5
			v.turbo = minf(1.0, v.turbo + 0.45)
			var vid := v.vid
			for i in 4:
				after(i * 0.28, func() -> void:
					var me := _living(vid)
					if me:
						game.next_id += 1
						game.ev("field", [game.next_id, floor_at(me.global_position - me.forward() * 3.0), 4.6, 7.0, me.vid, me.team]))


## Räumschild: Wer vor die Schaufel gerät, wird beiseite geworfen, Aufbauten brechen.
func _plow(v: Vehicle) -> void:
	var s: Vector3 = Data.VEHICLES[v.kind].size
	for o: Vehicle in game.vehicles.values():
		if o.team == v.team or o.state == Vehicle.DEAD or game.time - v.plowed.get(o.vid, -9.0) < 0.7:
			continue
		var at := v.to_local(o.global_position)
		var reach: float = s.z * 0.5 + 1.2 + Data.VEHICLES[o.kind].size.z * 0.5
		if absf(at.x) < s.x * 0.5 + 1.3 and at.z < -s.z * 0.3 and at.z > -reach and absf(at.y) < 2.2 and v.speed_fwd() > 2.0:
			v.plowed[o.vid] = game.time
			var side := v.global_basis.x * (1.0 if at.x > 0.0 else -1.0)
			var power := clampf(v.speed_fwd() / 12.0, 0.5, 1.4)
			game.ev("crash", [v.vid, v.global_position.lerp(o.global_position, 0.6), 14.0 * power])
			game.damage(o, 30.0 * power, v.vid, Data.SPEZIAL, (v.forward() * 11.0 + side * 6.0 + Vector3.UP * 6.0) * o.mass * power, v.global_position)
	if Engine.get_physics_frames() % 6 == v.vid % 6:
		var nose := v.global_position + v.forward() * (s.z * 0.5 + 0.8)
		for i in game.arena.props.size():
			var p: Dictionary = game.arena.props[i]
			if p.hp > 0.0 and p.pos.distance_to(nose) < 2.8:
				game.damage_prop(i, 60.0, v.vid)


## Bodenstoß: Eine Welle erfasst alles, was auf dem Boden steht. Wer gerade springt, kommt davon.
func _quake(v: Vehicle, step: int) -> void:
	var r: float = [7.0, 12.5, 18.0][step]
	game.ev("quake", [v.vid, step])
	v.apply_central_impulse(Vector3.UP * v.mass * 2.2)
	for o: Vehicle in game.vehicles.values():
		if o.team == v.team or o.state == Vehicle.DEAD or o.grounded == 0:
			continue
		var d := o.global_position - v.global_position
		var far := Vector2(d.x, d.z).length()
		if far < r + 1.0 and far > r - 6.5 and absf(d.y) < 4.0:
			d.y = 0.0
			game.damage(o, [30.0, 24.0, 18.0][step], v.vid, Data.SPEZIAL, (d.normalized() * 5.0 + Vector3.UP * (10.5 - 1.5 * step)) * o.mass, v.global_position)
			o.angular_velocity += Vector3(randf_range(-2, 2), randf_range(-2, 2), randf_range(-2, 2))
			o.stun_t = maxf(o.stun_t, 0.5)
	for i in game.arena.props.size():
		var p: Dictionary = game.arena.props[i]
		var far: float = p.pos.distance_to(v.global_position)
		if p.hp > 0.0 and far < r + 1.0 and far > r - 6.5:
			game.damage_prop(i, 50.0, v.vid)
	for id in turrets.keys():
		var far: float = turrets[id].pos.distance_to(v.global_position)
		if turrets[id].team != v.team and far < r + 1.0 and far > r - 6.5:
			hurt_turret(id, 40.0, v.vid)


func _shot(w: int, v: Vehicle, pos: Vector3, vel: Vector3, target: int) -> void:
	game.next_id += 1
	game.ev("shot", [game.next_id, w, v.vid, pos, vel, target])


# --- Fundstücke mit Wirkung nach außen ---------------------------------------

func emp(v: Vehicle) -> void:
	game.ev("emp", [v.global_position])
	for o: Vehicle in game.vehicles.values():
		if o.team != v.team and o.state == Vehicle.ALIVE and o.global_position.distance_to(v.global_position) < 24.0:
			o.stun_t = 2.2
			o.shield_t = 0.0
			game.damage(o, 8.0, v.vid, Data.BLITZ, Vector3.ZERO, v.global_position)
	for id in drones.keys():
		if drones[id].team != v.team and drones[id].pos.distance_to(v.global_position) < 30.0:
			game.ev("drone_end", [id, drones[id].pos])
	for id in shots:
		if shots[id].team != v.team and shots[id].target >= 0 and shots[id].pos.distance_to(v.global_position) < 30.0:
			shots[id].life = 0.0


func air_strike(v: Vehicle) -> void:
	game.ev("say", ["%s ruft einen Luftschlag!" % v.pname])
	var foes := []
	for o: Vehicle in game.vehicles.values():
		if o.team != v.team and o.state == Vehicle.ALIVE:
			foes.append(o)
	foes.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return a.global_position.distance_to(v.global_position) < b.global_position.distance_to(v.global_position))
	for k in mini(3, foes.size()):
		var foe: int = foes[k].vid
		var by := v.vid
		for i in 5:
			after(0.5 + k * 0.7 + i * 0.22, func() -> void:
				var o := _living(foe)
				if o:
					strike(floor_at(o.global_position + o.linear_velocity * (0.6 + 0.2 * i) + _scatter(3.0)), 5.5, 1.1, 26.0, by, AIR))


## Einschlag mit Vorwarnung am Boden: Luftschlag oder Blitz im Sandsturm.
func strike(pos: Vector3, radius: float, delay: float, dmg: float, by: int, w: int) -> void:
	game.ev("warn", [pos, radius, delay, w])
	after(delay, func() -> void:
		game.ev("strike", [pos, radius, w])
		blast(pos, radius, dmg, by, w))


# --- Takt --------------------------------------------------------------------

func tick(dt: float) -> void:
	for l in later.duplicate():
		l.t -= dt
		if l.t <= 0.0:
			later.erase(l)
			l.f.call()
	for id in shots.keys():
		if shots.has(id):
			_shot_tick(id, shots[id], dt)
	for id in fields.keys():
		var f: Dictionary = fields[id]
		f.t -= dt
		if game.host():
			for o: Vehicle in game.vehicles.values():
				if o.team != f.team and o.state != Vehicle.DEAD and absf(o.global_position.y - f.pos.y) < 3.0 and o.global_position.distance_to(f.pos) < f.r:
					o.burn_t = maxf(o.burn_t, 1.6)
					o.burn_by = f.by
					game.damage(o, 11.0 * dt, f.by, BURN)
		if f.t <= 0.0:
			f.node.queue_free()
			fields.erase(id)
	for id in oils.keys():
		var o: Dictionary = oils[id]
		o.t -= dt
		o.age += dt
		if game.host():
			for v: Vehicle in game.vehicles.values():
				if v.team != o.team and v.state == Vehicle.ALIVE and v.grounded > 0 and v.global_position.distance_to(o.pos) < o.r:
					v.slick_t = 0.45
			# Offenes Feuer zündet Öl auch ohne die Fahrerin
			if o.age > 0.4 and Engine.get_physics_frames() % 12 == id % 12:
				for f in fields.values():
					if f.pos.distance_to(o.pos) < f.r * 0.5 + o.r:
						_light(id)
						break
		if o.t <= 0.0:
			e_oil_gone(id)
	for id in turrets.keys():
		if turrets.has(id):
			_turret_tick(id, turrets[id], dt)
	for id in drones.keys():
		_drone_tick(id, drones[id], dt)


func _shot_tick(id: int, s: Dictionary, dt: float) -> void:
	s.life -= dt
	s.age += dt
	var n: Node3D = s.node
	var host: bool = game.host()
	if s.w == Data.MINE or s.w == Data.KRAEHE:
		if host and s.age > 0.7:
			for o: Vehicle in game.vehicles.values():
				if o.team != s.team and o.state != Vehicle.DEAD and o.global_position.distance_to(s.pos) < 3.4:
					if s.w == Data.MINE:
						_explode(id, s, o)
					else:
						o.flat_t = 5.0
						game.damage(o, Data.WEAPONS[s.w].dmg, s.by, s.w)
						game.ev("thud", [id, s.pos])
						game.ev("say", ["%s hat platte Reifen." % o.pname])
					return
	elif s.stuck:
		var o: Vehicle = game.vehicles.get(s.on)
		if o and o.state != Vehicle.DEAD:
			s.pos = o.to_global(s.off)
			n.global_position = s.pos
		n.scale = Vector3.ONE * (1.0 + 0.3 * absf(sin(s.life * s.life * 9.0)))
		if host and s.life <= 0.0:
			_explode(id, s, o)
			return
	else:
		if s.w in BALLISTIC:
			s.vel += Vector3.DOWN * GRAVITY * dt * (0.35 if s.w == Data.HAFT else 1.0)
		elif (s.w == Data.SPUER or s.w == Data.SPEZIAL and s.kind == 0) and game.vehicles.has(s.target) and s.age > 0.12:
			var t: Vehicle = game.vehicles[s.target]
			if t.state != Vehicle.DEAD and t.fog_t <= 0.0:
				var want: Vector3 = (t.global_position + Vector3.UP * 0.4 - s.pos).normalized()
				var dir: Vector3 = s.vel.normalized()
				var ang := dir.angle_to(want)
				if ang > 0.001:
					dir = dir.slerp(want, minf(1.0, (2.7 if s.w == Data.SPUER else 4.2) * dt / ang))
				s.vel = dir * (Data.WEAPONS[s.w].speed if s.w == Data.SPUER else 40.0)
		var next: Vector3 = s.pos + s.vel * dt
		if s.w == Data.SAEGE:
			var wall := ray(s.pos, s.pos + s.vel.normalized() * (s.vel.length() * dt + 0.6), 1)
			if not wall.is_empty() and absf(wall.normal.y) < 0.65:
				if host:
					hit_thing(wall.collider, Data.WEAPONS[s.w].dmg, s.by, s.w)
				var flat := Vector3(wall.normal.x, 0, wall.normal.z).normalized()
				s.vel = s.vel.bounce(flat)
				Fx.sparks(game.fx, wall.position, Color("ffd27a"), 8)
				Sfx.at("kling", s.pos, -2.0)
				next = s.pos + s.vel * dt
			next.y = floor_at(next).y + 0.55
		if host:
			var own: Vehicle = game.vehicles.get(s.by)
			var skip: Array[RID] = []
			if own:
				skip.append(own.get_rid())
			var hit := ray(s.pos, next, 3 if s.w != Data.SAEGE else 2, skip)
			var near: Vehicle = null
			for o: Vehicle in game.vehicles.values():
				if o.vid != s.by and o.team != s.team and o.state != Vehicle.DEAD and o.global_position.distance_to(next) < 2.0:
					near = o
			if not hit.is_empty() or near:
				s.pos = hit.position if not hit.is_empty() else next
				var c: Object = near if near else hit.collider
				if s.w == Data.HAFT:
					game.ev("stick", [id, c.vid if c is Vehicle else -1, c.to_local(s.pos) if c is Vehicle else s.pos])
				else:
					_explode(id, s, c)
				return
		s.pos = next
		n.global_position = next
		if s.vel.length() > 0.1 and absf(s.vel.normalized().y) < 0.98:
			n.look_at(next + s.vel)
	if s.life <= (0.0 if host else -1.0):
		if host and s.w == Data.SPUER:
			_explode(id, s, null)
			return
		n.queue_free()
		shots.erase(id)


func _explode(id: int, s: Dictionary, direct: Object) -> void:
	var d: Dictionary = Data.WEAPONS[s.w]
	var v: Vehicle = direct as Vehicle
	if s.w == Data.HARPUNE or s.w == Data.SPEZIAL and not s.kind in [0, 6]:
		game.ev("thud", [id, s.pos])
		var hook: bool = s.w == Data.HARPUNE or s.kind == 5
		if s.w == Data.SPEZIAL and s.kind == 9:
			if v:
				v.tow_t = 5.0
				v.tow_by = s.by
				game.ev("rope", [s.by, v.vid, 5.0])
				game.ev("say", ["%s hängt am Seil." % v.pname])
				game.damage(v, 26.0, s.by, s.w, Vector3.ZERO, s.pos)
			else:
				hit_thing(direct, 26.0, s.by, s.w)
			return
		var dmg: float = d.dmg if s.w == Data.HARPUNE else (40.0 if hook else 22.0)
		if v:
			if hook:
				v.pull_t = 0.8 if s.w == Data.HARPUNE else 1.3
				v.pull_by = s.by
				game.ev("rope", [s.by, v.vid, v.pull_t])
			else:
				v.snare_t = 4.0
			game.damage(v, dmg, s.by, s.w, Vector3.ZERO, s.pos)
		else:
			hit_thing(direct, dmg, s.by, s.w)
		return
	var radius: float = (3.2 if s.kind == 6 else 2.4) if s.w == Data.SPEZIAL else d.radius
	if s.w == Data.FLAMME:
		radius = 3.5
		game.next_id += 1
		game.ev("field", [game.next_id, floor_at(s.pos), 5.0, 6.5, s.by, s.team])
	game.ev("boom", [id, s.pos, radius])
	blast(s.pos, radius, (15.0 if s.kind == 6 else 13.0) if s.w == Data.SPEZIAL else (14.0 if s.w == Data.FLAMME else d.dmg), s.by, s.w, direct)


func blast(pos: Vector3, radius: float, dmg: float, by: int, w: int, direct: Object = null) -> void:
	for o: Vehicle in game.vehicles.values():
		if o.state == Vehicle.DEAD or (o.vid == by and o != direct):
			continue
		var dist := o.global_position.distance_to(pos)
		if o == direct or dist < radius + 1.0:
			var f := 1.0 if o == direct else clampf(1.0 - 0.6 * dist / (radius + 1.0), 0.0, 1.0)
			var dir := (o.global_position - pos).normalized()
			game.damage(o, dmg * f, by, w, (dir * 3.0 + Vector3.UP * 3.5) * o.mass * f * clampf(dmg / 24.0, 0.4, 1.5), pos)
	for i in game.arena.props.size():
		var p: Dictionary = game.arena.props[i]
		if p.hp > 0.0 and p.pos.distance_to(pos) < radius + 2.2:
			game.damage_prop(i, dmg, by)
	for id in turrets.keys():
		if turrets[id].pos.distance_to(pos) < radius + 1.0:
			hurt_turret(id, dmg, by)
	for id in oils.keys():
		if oils[id].age > 0.4 and oils[id].pos.distance_to(pos) < radius + oils[id].r * 0.6:
			after(0.1, _light.bind(id))


# --- Angriffsdrohne des Geiers -----------------------------------------------

static var _drone_mat: ShaderMaterial


func has_drone(vid: int) -> bool:
	for d in drones.values():
		if d.by == vid:
			return true
	return false


static func drone_node() -> Node3D:
	if _drone_mat == null:
		_drone_mat = Models.material(Models.PAINT[12])
	var n := Node3D.new()
	for p in Models.parts("drohne"):
		var mi := MeshInstance3D.new()
		mi.name = p[0]
		mi.mesh = p[1]
		mi.material_override = _drone_mat
		n.add_child(mi)
	n.scale = Vector3.ONE * 1.35
	return n


## Sie sucht sich den nächsten Gegner, kreist über ihm, schießt und stürzt sich am Ende auf ihn. Jedes Gerät rechnet den Flug selbst,
## Treffer zählen nur beim Gastgeber.
func _drone_tick(id: int, d: Dictionary, dt: float) -> void:
	d.t -= dt
	d.cd -= dt
	var owner: Vehicle = game.vehicles.get(d.by)
	var foe: Vehicle = game.vehicles.get(d.on)
	if foe == null or foe.state != Vehicle.ALIVE or foe.fog_t > 0.0 or foe.global_position.distance_to(d.pos) > 60.0:
		foe = null
		d.on = -1
		var best := 55.0
		for o: Vehicle in game.vehicles.values():
			if o.team != d.team and o.state == Vehicle.ALIVE and o.fog_t <= 0.0 and o.global_position.distance_to(d.pos) < best:
				best = o.global_position.distance_to(d.pos)
				foe = o
				d.on = o.vid
	var dive: bool = d.t < 1.3 and foe != null
	var mid: Vector3 = foe.global_position if foe else (owner.global_position if owner else d.pos)
	var a: float = d.t * 1.5 + id
	var goal := mid + (Vector3.UP * 0.4 if dive else Vector3(cos(a) * 5.5, 5.2, sin(a) * 5.5))
	if not dive:
		goal.y = maxf(goal.y, floor_at(d.pos).y + 2.6)
	var want: Vector3 = ((goal - d.pos) * 3.0).limit_length(27.0) + (foe.linear_velocity if foe and foe.sim else (foe.net_vel if foe else Vector3.ZERO)) * 0.8
	if dive:
		want = (goal - d.pos).normalized() * 34.0
	d.vel = d.vel.lerp(want, 1.0 - exp(-(9.0 if dive else 3.6) * dt))
	d.pos += d.vel * dt
	var n: Node3D = d.node
	n.global_position = d.pos
	var look: Vector3 = (mid + Vector3.UP * 0.3 - d.pos).normalized()
	if absf(look.y) < 0.97:
		n.global_basis = n.global_basis.orthonormalized().slerp(Basis.looking_at(look), 1.0 - exp(-8.0 * dt)).scaled(Vector3.ONE * 1.35)
	n.get_node("rotor").visible = true
	if not game.host():
		if d.t < -1.0:
			_drone_gone(id)
		return
	if foe and not dive and d.cd <= 0.0 and game.running and d.pos.distance_to(foe.global_position) < 26.0:
		d.cd = 0.2
		var dir: Vector3 = (foe.global_position + Vector3.UP * 0.3 - d.pos).normalized()
		dir = (dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.05).normalized()
		var skip: Array[RID] = []
		if owner:
			skip.append(owner.get_rid())
		var hit := ray(d.pos, d.pos + dir * 32.0, 3, skip)
		if not hit.is_empty():
			hit_thing(hit.collider, 1.8, d.by, Data.SPEZIAL, Vector3.ZERO, d.pos)
			game.shot_line(d.by, Data.TURM, d.pos, hit.position, 2 if hit.collider is Vehicle else 1)
	var solid: Dictionary = ray(d.pos, d.pos + d.vel * dt * 1.5, 1) if dive else {}
	if d.t <= 0.0 or dive and (d.pos.distance_to(foe.global_position) < 1.9 or not solid.is_empty()):
		var at: Vector3 = d.pos
		game.ev("drone_end", [id, at])
		blast(at, 4.0, 26.0, d.by, Data.SPEZIAL, foe if foe and at.distance_to(foe.global_position) < 2.4 else null)


func e_drone(id: int, by: int, team: int, pos: Vector3) -> void:
	var n := drone_node()
	add_child(n)
	n.global_position = pos
	drones[id] = {"node": n, "by": by, "team": team, "pos": pos, "vel": Vector3.UP * 9.0, "t": 11.0, "cd": 0.7, "on": -1}
	Fx.muzzle(game.fx, pos, Vector3.UP, 1.6)
	Sfx.at("sprung", pos, 2.0, 1.5)


func e_drone_end(id: int, pos: Vector3) -> void:
	if drones.has(id):
		_drone_gone(id)
		game.boom(pos, 3.6)


func _drone_gone(id: int) -> void:
	drones[id].node.queue_free()
	drones.erase(id)


func e_quake(vid: int, step: int) -> void:
	var v: Vehicle = game.vehicles.get(vid)
	if v == null:
		return
	var r: float = [7.0, 12.5, 18.0][step]
	var p := floor_at(v.global_position) + Vector3.UP * 0.25
	v.stomp = 1.0
	Fx.wave(game.fx, p, r, Color(0.95, 0.78, 0.52, 0.75), 0.42)
	Fx.ring(game.fx, p, r, Color(1.0, 0.72, 0.36, 0.7), 0.4)
	var n := 5 if game.arena.mobile else 8
	for i in n:
		var a := TAU * (i + step * 0.4) / n
		var at := floor_at(p + Vector3(cos(a), 0, sin(a)) * (r - 2.5))
		Fx.debris(game.fx, at, 3, Models._earth.darkened(0.25), 6.5, true)
	if v.global_position.distance_to(game.cam.global_position) < 45.0:
		game.shake = maxf(game.shake, 0.55 - 0.12 * step)
	Sfx.at("welle", p, 4.0, 0.7 + 0.08 * step)
	Sfx.at("fels", p, 2.0, 0.8)


# --- Selbstschussanlage ------------------------------------------------------

func _turret_tick(id: int, t: Dictionary, dt: float) -> void:
	t.t -= dt
	t.cd -= dt
	var best := 38.0
	var foe: Vehicle = null
	for o: Vehicle in game.vehicles.values():
		if o.team != t.team and o.state == Vehicle.ALIVE and o.fog_t <= 0.0:
			var d := o.global_position.distance_to(t.pos)
			if d < best:
				best = d
				foe = o
	var head: Node3D = t.head
	if foe:
		var to := foe.global_position + Vector3.UP * 0.2 - head.global_position
		if to.length() > 1.0:
			head.global_basis = head.global_basis.slerp(Basis.looking_at(to.normalized()), 1.0 - exp(-9.0 * dt)).orthonormalized()
		if game.host() and t.cd <= 0.0 and game.running:
			t.cd = 0.17
			var from := head.global_position - head.global_basis.z * 0.9
			var dir := (-head.global_basis.z + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.025).normalized()
			var hit := ray(from, from + dir * 45.0, 3, [t.node.get_rid()])
			if not hit.is_empty() and (hit.collider is Vehicle or best < 20.0):
				hit_thing(hit.collider, Data.WEAPONS[Data.TURM].dmg, t.by, Data.TURM, Vector3.ZERO, from)
				game.shot_line(t.by, Data.TURM, from, hit.position, 2 if hit.collider is Vehicle else 1)
	if game.host() and t.t <= 0.0:
		game.ev("turret_del", [id])


func hurt_turret(id: int, dmg: float, _by := -1) -> void:
	if not turrets.has(id) or not game.host():
		return
	turrets[id].hp -= dmg
	if turrets[id].hp <= 0.0:
		game.ev("turret_del", [id])


# --- Ereignisse (laufen auf jedem Gerät) -------------------------------------

func e_shot(id: int, w: int, by: int, pos: Vector3, vel: Vector3, target: int) -> void:
	var v: Vehicle = game.vehicles.get(by)
	var kind := v.kind if v else 0
	var n := _shot_node(w, kind)
	add_child(n)
	n.global_position = pos
	var life: float = {Data.MINE: 50.0, Data.KRAEHE: 32.0, Data.SPUER: 4.5, Data.SAEGE: 3.6}.get(w, 3.4)
	shots[id] = {"w": w, "by": by, "team": v.team if v else -1, "kind": kind, "pos": pos, "vel": vel, "target": target, "life": life, "age": 0.0, "node": n, "stuck": false, "on": -1, "off": Vector3.ZERO}
	var sound: String = {Data.MINE: "ablegen", Data.KRAEHE: "ablegen", Data.MOERSER: "moerser", Data.FLAMME: "moerser", Data.HAFT: "moerser", Data.SAEGE: "saege", Data.HARPUNE: "harpune", Data.HAGEL: "rakete"}.get(w, "rakete")
	if w == Data.SPEZIAL and kind in [1, 5, 9]:
		sound = "harpune"
	elif w == Data.SPEZIAL and kind == 6:
		sound = "schrot"
	Sfx.at(sound, pos, 0.0, 1.25 if w == Data.SPEZIAL and kind == 0 else 1.0)
	if vel.length() > 5.0 and w != Data.SAEGE:
		Fx.muzzle(game.fx, pos, vel.normalized(), 1.5)


func e_stick(id: int, vid: int, off: Vector3) -> void:
	if not shots.has(id):
		return
	var s: Dictionary = shots[id]
	s.stuck = true
	s.on = vid
	s.off = off
	s.life = 2.2
	if vid < 0:
		s.pos = off
		s.node.global_position = off
	Sfx.at("zuender", s.pos, 0.0)


func e_boom(id: int, pos: Vector3, size: float) -> void:
	# Mörser und Minen werfen Sand auf, alles andere ist reines Feuer
	var dirt: bool = shots.has(id) and shots[id].w in [Data.MOERSER, Data.MINE]
	_drop(id)
	game.boom(pos, size, dirt)


func e_thud(id: int, pos: Vector3) -> void:
	_drop(id)
	Fx.sparks(game.fx, pos, Color("ffd27a"), 14)
	Sfx.at("blech", pos)


func _drop(id: int) -> void:
	if shots.has(id):
		shots[id].node.queue_free()
		shots.erase(id)


func e_cone(vid: int, alt: bool) -> void:
	var v: Vehicle = game.vehicles.get(vid)
	if v == null:
		return
	var m := v.muzzle(0.0)
	for i in 12:
		var d := v.forward().rotated(Vector3.UP, randf_range(-0.24, 0.24)).rotated(v.global_basis.x, randf_range(-0.08, 0.08))
		Fx.line(game.fx, m, m + d * randf_range(12, 21), Color(1.0, 0.82, 0.45, 0.8), 0.07, 0.09)
	Fx.muzzle(game.fx, m, v.forward(), 3.4 if alt else 2.6)
	Fx.casing(game.fx, v.global_position + Vector3.UP * 0.8, v.global_basis.x, v.linear_velocity)
	Sfx.at("schrot", m, 3.0, 0.85 if alt else 1.0)


func e_bolt(vid: int, pts: PackedVector3Array, around: bool) -> void:
	for i in range(0, pts.size() - 1, 2):
		Fx.bolt(game.fx, pts[i], pts[i + 1], Color(0.45, 0.75, 1.0, 0.95), 0.13)
		Fx.sparks(game.fx, pts[i + 1], Color("8fd4ff"), 10)
	var v: Vehicle = game.vehicles.get(vid)
	if v:
		if around:
			Fx.ring(game.fx, v.global_position, 16.0, Color(0.45, 0.75, 1.0, 0.8), 0.4)
		Sfx.at("blitz", v.global_position, 2.0)


func e_rail(_vid: int, from: Vector3, to: Vector3) -> void:
	Fx.line(game.fx, from, to, Color(0.72, 0.6, 1.0, 1.0), 0.22, 0.5)
	Fx.line(game.fx, from, to, Color(1, 1, 1, 1.0), 0.08, 0.3)
	Fx.muzzle(game.fx, from, (to - from).normalized(), 2.4)
	Fx.sparks(game.fx, to, Color("cbb6ff"), 16)
	Sfx.at("schiene", from, 3.0)


func rope_node() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.045
	c.bottom_radius = 0.045
	c.height = 1.0
	c.radial_segments = 6
	c.rings = 0
	if _rope_mat == null:
		_rope_mat = StandardMaterial3D.new()
		_rope_mat.albedo_color = Color("3a3632")
		_rope_mat.metallic = 0.7
		_rope_mat.roughness = 0.4
	c.material = _rope_mat
	mi.mesh = c
	return mi


func e_rope(a: int, b: int, t: float) -> void:
	var mi := rope_node()
	add_child(mi)
	ropes.append({"a": a, "b": b, "t": t, "node": mi, "tow": t > 4.0})
	Sfx.at("kette", game.vehicles[b].global_position if game.vehicles.has(b) else Vector3.ZERO)


func e_field(id: int, pos: Vector3, r: float, t: float, by: int, team: int) -> void:
	var n := Node3D.new()
	add_child(n)
	n.global_position = pos
	for i in 5:
		var f := Fx.flame(1.5, 12)
		f.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		f.emission_box_extents = Vector3(r * 0.36, 0.1, r * 0.36)
		f.position = Vector3(cos(TAU * i / 5.0), 0, sin(TAU * i / 5.0)) * r * 0.5
		n.add_child(f)
	var l := OmniLight3D.new()
	l.light_color = Color("ff7a2a")
	l.omni_range = r * 2.4
	l.light_energy = 3.0
	l.position.y = 1.6
	n.add_child(l)
	fields[id] = {"pos": pos, "r": r, "t": t, "by": by, "team": team, "node": n}
	Sfx.at("feuer", pos)


static var _oil_mat: StandardMaterial3D
static var _rope_mat: StandardMaterial3D


## Ölfleck: ein unregelmäßiger Fladen, der sich dem Boden anschmiegt.
func puddle(id: int, pos: Vector3, r: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rnd := RandomNumberGenerator.new()
	rnd.seed = id
	st.set_normal(Vector3.UP)
	st.set_color(Color.WHITE)
	st.add_vertex(Vector3.UP * 0.05)
	var n := 24
	var edge := range(n).map(func(_i: int) -> float: return rnd.randf_range(0.78, 1.0))
	for ring in 3:
		for i in n:
			var a := TAU * i / n
			var out: float = r * [0.5, edge[i], edge[i] + 0.1][ring]
			var p := floor_at(pos + Vector3(cos(a) * out, 0.6, sin(a) * out))
			if absf(p.y - pos.y) > 1.5:
				p.y = pos.y
			st.set_normal(Vector3.UP)
			st.set_color(Color(1, 1, 1, 0.0 if ring == 2 else 1.0))
			st.add_vertex(p - pos + Vector3.UP * [0.05, 0.035, 0.02][ring])
	for i in n:
		var j := (i + 1) % n
		for k in [0, 1 + i, 1 + j, 1 + i, 1 + n + i, 1 + n + j, 1 + i, 1 + n + j, 1 + j, 1 + n + i, 1 + 2 * n + i, 1 + 2 * n + j, 1 + n + i, 1 + 2 * n + j, 1 + n + j]:
			st.add_index(k)
	if _oil_mat == null:
		_oil_mat = StandardMaterial3D.new()
		_oil_mat.albedo_color = Color(0.022, 0.016, 0.012, 0.985)
		_oil_mat.vertex_color_use_as_albedo = true
		_oil_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_oil_mat.roughness = 0.2
		_oil_mat.metallic_specular = 0.45
		_oil_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(_oil_mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func e_oil(id: int, pos: Vector3, r: float, t: float, by: int, team: int) -> void:
	var mi := puddle(id, pos, r)
	add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3(0.2, 1.0, 0.2)
	mi.create_tween().tween_property(mi, "scale", Vector3.ONE, 0.35).set_ease(Tween.EASE_OUT)
	oils[id] = {"pos": pos, "r": r, "t": t, "age": 0.0, "by": by, "team": team, "node": mi}
	Sfx.at("ablegen", pos, -4.0)


func e_oil_gone(id: int) -> void:
	if oils.has(id):
		oils[id].node.queue_free()
		oils.erase(id)


func e_warn(pos: Vector3, r: float, delay: float, w: int) -> void:
	Fx.marker(game.fx, pos, r, delay, Color(1.0, 0.25, 0.12, 0.95) if w == AIR else Color(0.6, 0.8, 1.0, 0.95))
	if w == AIR:
		Sfx.at("pfeifen", pos, 0.0)


func e_strike(pos: Vector3, r: float, w: int) -> void:
	if w == BOLT:
		Fx.bolt(game.fx, pos + Vector3(randf_range(-9, 9), 55, randf_range(-9, 9)), pos, Color(0.75, 0.85, 1.0, 1.0), 0.5, 0.3)
		game.flash = 1.0
		Sfx.at("donner", pos, 8.0)
	game.boom(pos, r, w == AIR)


func e_turret(id: int, by: int, team: int, pos: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 2
	b.collision_mask = 0
	b.set_meta("turm", id)
	var cs := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = 0.6
	c.height = 1.5
	cs.shape = c
	cs.position.y = 0.75
	b.add_child(cs)
	var k := MeshKit.new()
	var steel := Color("4c5150")
	for i in 3:
		var a := TAU * i / 3.0 + 0.5
		k.rod(Vector3(0, 0.9, 0), Vector3(cos(a) * 0.75, 0.0, sin(a) * 0.75), 0.06, steel)
		k.cyl(0.14, 0.1, 0.07, MeshKit.at(Vector3(cos(a) * 0.75, 0.03, sin(a) * 0.75)), Color("2a2c2c"), 8)
	k.cyl(0.18, 0.14, 0.4, MeshKit.at(Vector3(0, 0.95, 0)), Color("8a4a22"), 10)
	var base := MeshInstance3D.new()
	base.mesh = k.commit()
	b.add_child(base)
	var h := MeshKit.new()
	h.box(Vector3(0.5, 0.34, 0.7), Transform3D.IDENTITY, Color("6c5a34"), Vector2(0.85, 0.85))
	h.box(Vector3(0.62, 0.06, 0.8), MeshKit.at(Vector3(0, 0.22, 0)), Color("3a2c22"))
	for x in [-0.12, 0.12]:
		h.rod(Vector3(x, 0, -0.3), Vector3(x, 0, -1.05), 0.045, Color("1d2022"), 8)
	h.cyl(0.2, 0.2, 0.3, MeshKit.at(Vector3(0.36, -0.05, 0.05), Vector3(0, 0, 90)), Color("2e3230"), 12)
	var head := MeshInstance3D.new()
	head.mesh = h.commit()
	head.position.y = 1.3
	b.add_child(head)
	add_child(b)
	b.global_position = pos
	turrets[id] = {"node": b, "head": head, "hp": 40.0, "by": by, "team": team, "pos": pos + Vector3.UP * 0.8, "t": 24.0, "cd": 0.8}
	Sfx.at("ablegen", pos, 2.0, 0.8)


func e_turret_del(id: int) -> void:
	if turrets.has(id):
		game.boom(turrets[id].pos, 2.2)
		turrets[id].node.queue_free()
		turrets.erase(id)


func e_emp(pos: Vector3) -> void:
	for r in [10.0, 17.0, 24.0]:
		Fx.ring(game.fx, pos, r, Color(0.6, 0.55, 1.0, 0.9), 0.35 + r * 0.02)
	for i in 7:
		var a := TAU * i / 7.0
		Fx.bolt(game.fx, pos + Vector3.UP, pos + Vector3(cos(a), 0.05, sin(a)) * 12.0, Color(0.6, 0.6, 1.0, 0.9), 0.08, 0.25)
	Sfx.at("impuls", pos, 5.0)


func e_special(vid: int) -> void:
	var v: Vehicle = game.vehicles.get(vid)
	if v == null:
		return
	var p := v.global_position
	match v.kind:
		3:
			for i in 5:
				var from := p + v.forward() * (2.0 + i * 1.4)
				Fx.wave(game.fx, from, 2.6 + i * 1.5, Color(1.0, 0.9, 0.72, 0.8), 0.34 + i * 0.07, v.forward(), v.forward() * (5.0 + i * 4.0))
			Fx.muzzle(game.fx, v.muzzle(0.0), v.forward(), 4.0)
			Sfx.at("welle", p, 5.0)
		4:
			Fx.ring(game.fx, p, 5.0, Color(0.5, 0.85, 1.0, 0.8), 0.3)
			Sfx.at("sprung", p, 5.0)
		11:
			Fx.ring(game.fx, p, 6.0, Color(1.0, 0.75, 0.3, 0.8), 0.35)
			Sfx.at("kette", p, 5.0, 0.7)
		7:
			Fx.ring(game.fx, p, 16.0, Color(0.42, 0.78, 1.0, 0.9), 0.45)
			Sfx.at("welle", p, 4.0, 1.2)
		8:
			Fx.ring(game.fx, p, 5.5, Color(1.0, 0.45, 0.12, 0.9), 0.35)
			Sfx.at("sprung", p, 4.0, 1.25)
	# Nur melden, was den eigenen Wagen angeht, sonst läuft die Liste voll
	var m: Vehicle = game.me()
	if m == null or v == m or v.global_position.distance_to(m.global_position) < 45.0:
		game.feed.emit("%s: %s!" % [v.pname, Lang.t(Data.VEHICLES[v.kind].special)], Ui.AMBER)


func _process(_dt: float) -> void:
	for r in ropes.duplicate():
		r.t -= _dt
		var a: Vehicle = game.vehicles.get(r.a)
		var b: Vehicle = game.vehicles.get(r.b)
		if r.t <= 0.0 or a == null or b == null or b.state == Vehicle.DEAD or r.get("tow", false) and r.t < 4.4 and b.tow_t <= 0.0:
			r.node.queue_free()
			ropes.erase(r)
			continue
		var from := a.muzzle(0.0)
		var to := b.global_position
		var d := from.distance_to(to)
		if d > 0.5:
			var y := (to - from) / d
			var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
			r.node.global_transform = Transform3D(Basis(x, y * d, x.cross(y)), (from + to) * 0.5)


# --- Geschossmodelle ---------------------------------------------------------

func _shot_node(w: int, kind: int) -> Node3D:
	var key := w * 100 + (kind if w == Data.SPEZIAL else 0)
	if not _meshes.has(key):
		_meshes[key] = _shot_mesh(w, kind)
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[key]
	n.add_child(mi)
	var col: Color = Data.WEAPONS[w].color
	if w in [Data.ROHR, Data.SPUER, Data.HAGEL] or w == Data.SPEZIAL and kind in [0, 6]:
		var smoke := Fx.parts(24, 0.8, 0.9, [Color(0.5, 0.45, 0.4, 0.0), Color(0.42, 0.38, 0.35, 0.5), Color(0.5, 0.46, 0.43, 0)], false)
		smoke.amount = 30
		smoke.lifetime = 1.3
		smoke.direction = Vector3(0, 0, 1)
		smoke.spread = 8
		smoke.gravity = Vector3(0, 0.8, 0)
		smoke.initial_velocity_max = 1.5
		smoke.scale_amount_curve = Fx.grow()
		smoke.position.z = 0.8
		n.add_child(smoke)
		var jet := Fx.book("blitz", 2, 0.09, Vector2(0.75, 1.9), [Color(1, 1, 1, 0.9), Color(1, 0.8, 0.6, 0.6)], 0.02)
		jet.local_coords = true
		jet.scale_amount_min = 0.7
		jet.scale_amount_max = 1.1
		jet.rotation.x = PI * 0.5
		jet.position.z = 0.5
		n.add_child(jet)
	elif w == Data.FLAMME:
		n.add_child(Fx.burning_tail(1.1))
	elif w == Data.SAEGE:
		var sp := Fx.streaks(14, 0.3, 7.0, Color(1, 0.65, 0.25, 0.9))
		sp.one_shot = false
		sp.explosiveness = 0.0
		sp.position.y = -0.4
		n.add_child(sp)
	elif w == Data.MINE or w == Data.HAFT:
		var g := Fx.parts(2, 0.5, 0.5, [Color(1, 0.2, 0.1, 0.0), Color(1, 0.2, 0.1, 1.0), Color(1, 0.2, 0.1, 0.0)], true)
		g.gravity = Vector3.ZERO
		g.position.y = 0.32
		n.add_child(g)
	elif w != Data.KRAEHE:
		var p := Fx.parts(14, 0.35, 0.4, [Color(col.r, col.g, col.b, 0.5), Color(0.8, 0.75, 0.7, 0)], false)
		p.gravity = Vector3.ZERO
		p.initial_velocity_max = 0.5
		n.add_child(p)
	return n


func _shot_mesh(w: int, kind: int) -> Mesh:
	var k := MeshKit.new()
	var lay := Vector3(-90, 0, 0)
	var col: Color = Data.WEAPONS[w].color
	var steel := Color("5a5e60")
	match w:
		Data.HARPUNE:
			k.cyl(0.06, 0.06, 2.0, MeshKit.at(Vector3.ZERO, lay), steel, 6)
			k.cyl(0.2, 0.0, 0.6, MeshKit.at(Vector3(0, 0, -1.2), lay), col, 6)
			for a in 3:
				k.rod(Vector3(0, 0, -1.2), Vector3(cos(TAU * a / 3.0) * 0.3, sin(TAU * a / 3.0) * 0.3, -0.75), 0.04, steel)
		Data.MOERSER, Data.FLAMME:
			var red := Color("8f2f1c") if w == Data.FLAMME else Color("6d5a3a")
			k.cyl(0.34, 0.34, 0.95, MeshKit.at(Vector3.ZERO, Vector3(0, 0, 90)), red, 14)
			for x in [-0.3, 0.0, 0.3]:
				k.cyl(0.37, 0.37, 0.06, MeshKit.at(Vector3(x, 0, 0), Vector3(0, 0, 90)), steel, 14)
		Data.MINE:
			k.cyl(0.56, 0.6, 0.12, MeshKit.at(Vector3(0, 0.02, 0)), Color("3a3832"), 18)
			k.ball(Vector3(0.5, 0.34, 0.5), MeshKit.at(Vector3(0, 0.12, 0)), Color("4a3a30"), 7, 14)
			for i in 14:
				var up := 0.12 if i < 9 else 0.62
				var a := TAU * i / 9.0 if i < 9 else TAU * i / 5.0 + 0.3
				var d := Vector3(cos(a) * sqrt(1.0 - up * up), up, sin(a) * sqrt(1.0 - up * up))
				k.cyl(0.07, 0.0, 0.34, Transform3D(Basis(Quaternion(Vector3.UP, d)), Vector3(0, 0.12, 0) + d * Vector3(0.6, 0.44, 0.6)), steel, 6)
		Data.KRAEHE:
			for i in 13:
				var a := i * 2.4
				var c := Vector3(cos(a), 0, sin(a)) * sqrt(i / 13.0) * 1.7 + Vector3.UP * 0.12
				for e in [Vector3(0, 0.26, 0), Vector3(0.2, -0.12, 0.08), Vector3(-0.17, -0.12, 0.13), Vector3(0, -0.12, -0.2)]:
					k.cyl(0.035, 0.0, 0.3, Transform3D(Basis(Quaternion(Vector3.UP, e.normalized())), c + e * 0.5), steel.lightened(0.25), 4)
		Data.SAEGE:
			k.cyl(0.62, 0.62, 0.05, MeshKit.at(Vector3.ZERO, Vector3(0, 0, 90)), Color("aeb4b5"), 26)
			k.cyl(0.2, 0.2, 0.1, MeshKit.at(Vector3.ZERO, Vector3(0, 0, 90)), Color("7a2f1c"), 12)
			for i in 16:
				var a := TAU * i / 16.0
				k.box(Vector3(0.05, 0.2, 0.13), Transform3D(Basis(Vector3.RIGHT, a), Vector3(0, cos(a), sin(a)) * 0.66), Color("d0d5d6"), Vector2(1.0, 0.2))
		Data.HAFT:
			k.cyl(0.3, 0.3, 0.16, Transform3D.IDENTITY, Color("33363a"), 14)
			k.cyl(0.2, 0.16, 0.12, MeshKit.at(Vector3(0, 0.13, 0)), col, 12)
		_:
			if w == Data.SPEZIAL and kind == 1:
				for i in 7:
					k.rod(Vector3(-1.5 + i * 0.5, -1.5, 0), Vector3(-1.5 + i * 0.5, 1.5, 0), 0.03, steel)
					k.rod(Vector3(-1.5, -1.5 + i * 0.5, 0), Vector3(1.5, -1.5 + i * 0.5, 0), 0.03, steel)
				for c in [Vector3(-1.5, -1.5, 0), Vector3(1.5, -1.5, 0), Vector3(-1.5, 1.5, 0), Vector3(1.5, 1.5, 0)]:
					k.ball(Vector3.ONE * 0.18, MeshKit.at(c), Color("2a2c2c"), 5, 8)
			elif w == Data.SPEZIAL and kind in [5, 9]:
				k.rod(Vector3(0, 0, 0.8), Vector3(0, 0, -0.8), 0.09, steel)
				for i in 4:
					var o := Vector3(cos(TAU * i / 4.0), sin(TAU * i / 4.0), 0)
					k.rod(Vector3(0, 0, -0.8), o * 0.55 + Vector3(0, 0, -0.55), 0.07, steel)
					k.rod(o * 0.55 + Vector3(0, 0, -0.55), o * 0.6 + Vector3(0, 0, -0.1), 0.05, steel)
			else:
				var s := 0.6 if w == Data.SPEZIAL else (0.8 if w == Data.HAGEL else 1.0)
				k.cyl(0.16 * s, 0.16 * s, 1.1 * s, MeshKit.at(Vector3.ZERO, lay), Color("5b5d4a"), 12)
				k.cyl(0.165 * s, 0.165 * s, 0.12 * s, MeshKit.at(Vector3(0, 0, -0.4 * s), lay), col, 12)
				k.cyl(0.16 * s, 0.0, 0.42 * s, MeshKit.at(Vector3(0, 0, -0.76 * s), lay), Color("8f2f1c") if w != Data.SPUER else Color("c4c0b0"), 12)
				for i in 4:
					k.box(Vector3(0.03, 0.34, 0.3) * s, Transform3D(Basis(Vector3.BACK, TAU * i / 4.0), Vector3(-sin(TAU * i / 4.0), cos(TAU * i / 4.0), 1.6) * 0.27 * s), steel)
	return k.commit()
