extends RefCounted

const CELL_SIZE: float = 1.0
const REPATH_INTERVAL: float = 0.65
const PLAYER_RADIUS: float = 0.45
const INTERACT_DISTANCE: float = 1.9

var rules = null
var bot_id: int = 0
var target_id: int = -1
var path: Array = []
var path_index: int = 0
var path_dirty: bool = true
var repath_clock: float = 0.0
var last_position: Vector2 = Vector2.ZERO
var stuck_clock: float = 0.0
var grid_min: Vector2 = Vector2.ZERO
var grid_columns: int = 0
var grid_rows: int = 0


func setup(rules_ref, id: int) -> void:
	rules = rules_ref
	bot_id = id
	target_id = -1
	path.clear()
	path_index = 0
	path_dirty = true
	repath_clock = 0.0
	stuck_clock = 0.0
	if rules != null and rules.players.has(bot_id):
		var position: Vector3 = rules.get_player_position(bot_id)
		last_position = Vector2(position.x, position.z)


func update(delta: float) -> Dictionary:
	var command: Dictionary = {
		"input": Vector2.ZERO,
		"action": false,
	}
	if rules == null or rules.complete or not rules.players.has(bot_id):
		return command
	var position: Vector3 = rules.get_player_position(bot_id)
	var flat_position := Vector2(position.x, position.z)
	var old_target: int = target_id
	target_id = _choose_target()
	if target_id < 0:
		path.clear()
		return command
	if target_id != old_target:
		path_dirty = true
	var target_position: Vector3 = rules.lantern_positions[target_id]
	var flat_target := Vector2(target_position.x, target_position.z)
	if flat_position.distance_to(flat_target) <= INTERACT_DISTANCE:
		command["action"] = true
		return command
	repath_clock += delta
	if path_dirty or repath_clock >= REPATH_INTERVAL:
		path = _find_path(flat_position, flat_target)
		path_index = 0
		path_dirty = false
		repath_clock = 0.0
	var waypoint: Vector2 = flat_target
	if not path.is_empty():
		while path_index < path.size():
			var point: Vector2 = path[path_index]
			if flat_position.distance_to(point) >= 0.42:
				break
			path_index += 1
		if path_index < path.size():
			waypoint = path[path_index]
	var direction: Vector2 = waypoint - flat_position
	if direction.length() < 0.05:
		direction = flat_target - flat_position
	if direction.length_squared() > 0.0001:
		direction = direction.normalized()
		if path.is_empty():
			direction = _avoid_obstacles(flat_position, direction)
		command["input"] = direction.limit_length(1.0)
	_update_stuck_detection(delta, flat_position, direction)
	last_position = flat_position
	return command


func _choose_target() -> int:
	if target_id >= 0 and target_id < rules.lanterns.size():
		var current: Dictionary = rules.lanterns[target_id]
		if int(current["id"]) == target_id and not bool(current["collected"]):
			return target_id
	var best_id: int = -1
	var best_score: float = 1000000.0
	var position: Vector3 = rules.get_player_position(bot_id)
	var flat_position := Vector2(position.x, position.z)
	for lantern in rules.lanterns:
		if bool(lantern["collected"]):
			continue
		var lantern_id: int = int(lantern["id"])
		var lantern_position: Vector3 = lantern["position"]
		var flat_lantern := Vector2(lantern_position.x, lantern_position.z)
		# A small deterministic offset spreads bots without making them random.
		var score: float = flat_position.distance_to(flat_lantern)
		score += float((lantern_id + bot_id) % 3) * 0.2
		if score < best_score:
			best_score = score
			best_id = lantern_id
	return best_id


func _update_stuck_detection(delta: float, flat_position: Vector2, direction: Vector2) -> void:
	if flat_position.distance_to(last_position) < 0.004 and direction.length_squared() > 0.01:
		stuck_clock += delta
	else:
		stuck_clock = 0.0
	if stuck_clock >= 0.8:
		var rotated: Vector2 = direction.rotated(PI * 0.5)
		if rotated.length_squared() > 0.0001:
			# The next path calculation will choose a new route around the obstacle.
			path_dirty = true
		stuck_clock = 0.0


func _avoid_obstacles(flat_position: Vector2, direction: Vector2) -> Vector2:
	var avoidance := Vector2.ZERO
	for obstacle in rules.obstacles:
		var center: Vector2 = obstacle["position"]
		var radius: float = float(obstacle["radius"]) + PLAYER_RADIUS + 0.8
		var to_center: Vector2 = center - flat_position
		var distance: float = to_center.length()
		if distance >= radius or distance < 0.001:
			continue
		if direction.dot(to_center.normalized()) <= 0.0:
			continue
		var tangent := Vector2(-to_center.y, to_center.x).normalized()
		if tangent.dot(direction) < 0.0:
			tangent = -tangent
		avoidance += tangent * (1.0 - distance / radius)
	if avoidance.length_squared() > 0.0001:
		return (direction * 0.35 + avoidance.normalized()).normalized()
	return direction


func _find_path(start: Vector2, goal: Vector2) -> Array:
	if rules == null:
		return []
	grid_min = Vector2(
		rules.bounds.position.x + PLAYER_RADIUS + CELL_SIZE * 0.5,
		rules.bounds.position.y + PLAYER_RADIUS + CELL_SIZE * 0.5
	)
	var grid_max := Vector2(
		rules.bounds.end.x - PLAYER_RADIUS - CELL_SIZE * 0.5,
		rules.bounds.end.y - PLAYER_RADIUS - CELL_SIZE * 0.5
	)
	grid_columns = int(floor((grid_max.x - grid_min.x) / CELL_SIZE)) + 1
	grid_rows = int(floor((grid_max.y - grid_min.y) / CELL_SIZE)) + 1
	if grid_columns <= 0 or grid_rows <= 0:
		return []
	var start_cell: Vector2i = _nearest_free_cell(_world_to_cell(start))
	var goal_cell: Vector2i = _nearest_free_cell(_world_to_cell(goal))
	if start_cell.x == -9999 or goal_cell.x == -9999:
		return []
	if start_cell == goal_cell:
		return [_cell_to_world(start_cell)]
	var open_points: Array = [start_cell]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start_cell: 0.0}
	var f_score: Dictionary = {start_cell: _heuristic(start_cell, goal_cell)}
	var closed: Dictionary = {}
	var directions: Array = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
	]
	while not open_points.is_empty():
		var current: Vector2i = open_points[0]
		var current_f: float = float(f_score.get(current, 1000000.0))
		for candidate in open_points:
			var candidate_f: float = float(f_score.get(candidate, 1000000.0))
			if candidate_f < current_f:
				current = candidate
				current_f = candidate_f
		open_points.erase(current)
		if current == goal_cell:
			return _reconstruct_path(came_from, start_cell, goal_cell)
		closed[current] = true
		for offset in directions:
			var neighbor: Vector2i = current + offset
			if closed.has(neighbor) or not _is_free(neighbor):
				continue
			if offset.x != 0 and offset.y != 0:
				var side_x := current + Vector2i(offset.x, 0)
				var side_y := current + Vector2i(0, offset.y)
				if not _is_free(side_x) or not _is_free(side_y):
					continue
			var move_cost: float = 1.0
			if offset.x != 0 and offset.y != 0:
				move_cost = sqrt(2.0)
			var tentative: float = float(g_score.get(current, 1000000.0)) + move_cost
			if tentative >= float(g_score.get(neighbor, 1000000.0)):
				continue
			came_from[neighbor] = current
			g_score[neighbor] = tentative
			f_score[neighbor] = tentative + _heuristic(neighbor, goal_cell)
			if not open_points.has(neighbor):
				open_points.append(neighbor)
	return []


func _reconstruct_path(came_from: Dictionary, start_cell: Vector2i, goal_cell: Vector2i) -> Array:
	var reverse_path: Array = [goal_cell]
	var cursor: Vector2i = goal_cell
	while cursor != start_cell:
		if not came_from.has(cursor):
			return []
		cursor = came_from[cursor]
		reverse_path.append(cursor)
	reverse_path.reverse()
	var world_path: Array = []
	for cell in reverse_path:
		world_path.append(_cell_to_world(cell))
	return world_path


func _world_to_cell(point: Vector2) -> Vector2i:
	var x: int = int(round((point.x - grid_min.x) / CELL_SIZE))
	var y: int = int(round((point.y - grid_min.y) / CELL_SIZE))
	x = clampi(x, 0, grid_columns - 1)
	y = clampi(y, 0, grid_rows - 1)
	return Vector2i(x, y)


func _cell_to_world(cell: Vector2i) -> Vector2:
	return grid_min + Vector2(float(cell.x) * CELL_SIZE, float(cell.y) * CELL_SIZE)


func _nearest_free_cell(cell: Vector2i) -> Vector2i:
	if _is_free(cell):
		return cell
	for radius in range(1, 6):
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if dx != -radius and dx != radius and dy != -radius and dy != radius:
					continue
				var candidate: Vector2i = cell + Vector2i(dx, dy)
				if _is_free(candidate):
					return candidate
	return Vector2i(-9999, -9999)


func _is_free(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= grid_columns or cell.y >= grid_rows:
		return false
	var point: Vector2 = _cell_to_world(cell)
	for obstacle in rules.obstacles:
		var center: Vector2 = obstacle["position"]
		var radius: float = float(obstacle["radius"]) + PLAYER_RADIUS + 0.15
		if point.distance_to(center) < radius:
			return false
	return true


func _heuristic(a: Vector2i, b: Vector2i) -> float:
	var dx: int = absi(a.x - b.x)
	var dy: int = absi(a.y - b.y)
	return float(maxi(dx, dy)) + 0.41421356 * float(mini(dx, dy))
