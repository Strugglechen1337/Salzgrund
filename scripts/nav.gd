class_name Nav
extends RefCounted
## Wegekarte für die KI: ein Raster über der Arena, das Hindernisse, Hänge und Gefahrenstellen kennt. Nur beim Gastgeber.

const CELL := 3.0
const N := 72

var grid := AStarGrid2D.new()
var arena: Arena
var space: PhysicsDirectSpaceState3D
var probe := PhysicsShapeQueryParameters3D.new()


func build(a: Arena) -> void:
	arena = a
	space = a.get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(CELL * 0.95, 1.5, CELL * 0.95)
	probe.shape = box
	probe.collision_mask = 1
	probe.exclude = [a.soil.get_rid()]
	grid.region = Rect2i(0, 0, N, N)
	grid.cell_size = Vector2(CELL, CELL)
	grid.offset = Vector2.ONE * (0.5 - N * 0.5) * CELL
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for j in N:
		for i in N:
			_test(Vector2i(i, j))
	for j in N:
		for i in N:
			_weigh(Vector2i(i, j))


func _test(c: Vector2i) -> void:
	var p := grid.get_point_position(c)
	probe.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, arena.height(p.x, p.y) + 1.35, p.y))
	grid.set_point_solid(c, Arena.rim_of(p.x, p.y) > Arena.WALL - 5.0 or not space.intersect_shape(probe, 1).is_empty())


## Umwege sind billiger als enge Stellen, steile Hänge und Fallen.
func _weigh(c: Vector2i) -> void:
	var p := grid.get_point_position(c)
	var slope := Vector2(arena.height(p.x + 1.5, p.y) - arena.height(p.x - 1.5, p.y), arena.height(p.x, p.y + 1.5) - arena.height(p.x, p.y - 1.5)).length() / 3.0
	var w := 1.0 + 7.0 * maxf(0.0, slope - 0.3)
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		if not grid.is_in_boundsv(c + d) or grid.is_point_solid(c + d):
			w += 0.6
	for t in arena.danger:
		if Vector2(p.x - t.x, p.y - t.y).length() < t.z:
			w += 7.0
	grid.set_point_weight_scale(c, w)


## Nach einer Zerstörung den Umkreis neu prüfen.
func refresh(p: Vector3, reach := 6.0) -> void:
	var mid := cell(p)
	var r := ceili(reach / CELL)
	for pass_ in 2:
		for j in range(-r, r + 1):
			for i in range(-r, r + 1):
				var c := mid + Vector2i(i, j)
				if grid.is_in_boundsv(c):
					if pass_ == 0:
						_test(c)
					else:
						_weigh(c)


func cell(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori(p.x / CELL + N * 0.5), 0, N - 1), clampi(floori(p.z / CELL + N * 0.5), 0, N - 1))


## Nächste freie Zelle, falls der Punkt selbst verbaut ist.
func open_cell(p: Vector3) -> Vector2i:
	var c := cell(p)
	if not grid.is_point_solid(c):
		return c
	for r in range(1, 6):
		var best := Vector2i(-1, -1)
		var near := INF
		for j in range(-r, r + 1):
			for i in range(-r, r + 1):
				var q := c + Vector2i(i, j)
				if maxi(absi(i), absi(j)) == r and grid.is_in_boundsv(q) and not grid.is_point_solid(q):
					var d := grid.get_point_position(q).distance_squared_to(Vector2(p.x, p.z))
					if d < near:
						near = d
						best = q
		if best.x >= 0:
			return best
	return c


## Freie Bahn ohne Hindernis, Falle und Steilhang?
func clear(a: Vector3, b: Vector3) -> bool:
	var n := ceili(Vector2(b.x - a.x, b.z - a.z).length() / 1.5)
	for i in range(1, n + 1):
		var c := cell(a.lerp(b, i / float(n)))
		if grid.is_point_solid(c) or grid.get_point_weight_scale(c) > 5.0:
			return false
	return true


## Nächster Punkt, auf den man auf dem Weg nach to zufahren sollte.
func aim(from: Vector3, to: Vector3) -> Vector3:
	if clear(from, to):
		return to
	var path := grid.get_point_path(open_cell(from), open_cell(to), true)
	if path.size() < 2:
		return to
	var best := Vector3(path[1].x, from.y, path[1].y)
	for i in range(2, mini(path.size(), 12)):
		var p := Vector3(path[i].x, from.y, path[i].y)
		if not clear(from, p):
			break
		best = p
	return best


func random_spot() -> Vector3:
	for i in 20:
		var c := Vector2i(randi_range(6, N - 7), randi_range(6, N - 7))
		if not grid.is_point_solid(c) and grid.get_point_weight_scale(c) < 3.0:
			var p := grid.get_point_position(c)
			return Vector3(p.x, 0, p.y)
	return Vector3.ZERO
