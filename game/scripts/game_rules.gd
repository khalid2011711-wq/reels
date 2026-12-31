extends RefCounted

const PLAYER_RADIUS: float = 0.45
const MOVE_SPEED: float = 4.2
const INTERACT_RADIUS: float = 2.2
const ACTION_COOLDOWN: float = 0.35

var bounds: Rect2
var obstacles: Array = []
var spawn_points: Array = []
var lantern_positions: Array = []
var players: Dictionary = {}
var player_stats: Dictionary = {}
var lanterns: Array = []
var action_cooldowns: Dictionary = {}
var complete: bool = false
var elapsed_time: float = 0.0
var finish_time: float = 0.0


func _init(
		lantern_data: Array,
		obstacle_data: Array,
		spawn_data: Array,
		map_bounds: Rect2
) -> void:
	lantern_positions = lantern_data.duplicate(true)
	obstacles = obstacle_data.duplicate(true)
	spawn_points = spawn_data.duplicate(true)
	bounds = map_bounds
	reset()


func reset() -> void:
	players.clear()
	player_stats.clear()
	action_cooldowns.clear()
	elapsed_time = 0.0
	finish_time = 0.0
	complete = false
	_reset_lanterns()


func restart() -> void:
	action_cooldowns.clear()
	elapsed_time = 0.0
	finish_time = 0.0
	complete = false
	_reset_lanterns()
	for player_id in players.keys():
		var player: Dictionary = players[player_id]
		var slot: int = int(player["slot"])
		var spawn_index: int = clampi(slot - 1, 0, spawn_points.size() - 1)
		var spawn_position := Vector3.ZERO
		if spawn_index >= 0 and spawn_index < spawn_points.size():
			spawn_position = spawn_points[spawn_index]
		player["position"] = spawn_position
		players[player_id] = player
		action_cooldowns[player_id] = 0.0
	for player_id in player_stats.keys():
		var stats: Dictionary = player_stats[player_id]
		stats["lanterns"] = 0
		stats["connected"] = players.has(int(player_id))
		player_stats[player_id] = stats


func _reset_lanterns() -> void:
	lanterns.clear()
	for index in range(lantern_positions.size()):
		lanterns.append({
			"id": index,
			"position": lantern_positions[index],
			"collected": false,
			"collected_by": 0,
		})


func add_player(
		player_id: int,
		slot: int,
		display_name: String = "",
		is_bot: bool = false
) -> void:
	var safe_slot: int = clampi(slot, 1, 4)
	var spawn_index: int = clampi(safe_slot - 1, 0, spawn_points.size() - 1)
	var spawn_position := Vector3.ZERO
	if spawn_index >= 0 and spawn_index < spawn_points.size():
		spawn_position = spawn_points[spawn_index]
	var safe_name: String = display_name.strip_edges()
	if safe_name.is_empty():
		safe_name = "Player %d" % player_id
	var old_stats: Dictionary = player_stats.get(player_id, {})
	var old_count: int = int(old_stats.get("lanterns", 0))
	players[player_id] = {
		"id": player_id,
		"slot": safe_slot,
		"position": spawn_position,
	}
	player_stats[player_id] = {
		"id": player_id,
		"slot": safe_slot,
		"name": safe_name,
		"is_bot": is_bot,
		"connected": true,
		"lanterns": old_count,
	}
	action_cooldowns[player_id] = 0.0


func remove_player(player_id: int) -> void:
	players.erase(player_id)
	action_cooldowns.erase(player_id)
	if player_stats.has(player_id):
		var stats: Dictionary = player_stats[player_id]
		stats["connected"] = false
		player_stats[player_id] = stats


func tick(delta: float) -> void:
	if not complete:
		elapsed_time += delta
	for player_id in action_cooldowns.keys():
		var remaining: float = float(action_cooldowns[player_id]) - delta
		action_cooldowns[player_id] = maxf(remaining, 0.0)


func move_player(player_id: int, input_vector: Vector2, delta: float) -> void:
	if not players.has(player_id) or complete:
		return
	var player: Dictionary = players[player_id]
	var current_position: Vector3 = player["position"]
	var direction := Vector3(input_vector.x, 0.0, input_vector.y).limit_length(1.0)
	var step: float = minf(delta, 0.1)
	var next_position: Vector3 = current_position + direction * MOVE_SPEED * step
	next_position = _resolve_position(next_position)
	player["position"] = next_position
	players[player_id] = player


func try_collect(player_id: int) -> Dictionary:
	if not players.has(player_id):
		return {"ok": false, "reason": "Player is not in the room."}
	if complete:
		return {"ok": false, "reason": "The lanterns are already safe."}
	if float(action_cooldowns.get(player_id, 0.0)) > 0.0:
		return {"ok": false, "reason": "Wait a moment before trying again."}
	var player: Dictionary = players[player_id]
	var actor_position: Vector3 = player["position"]
	var nearest_index: int = -1
	var nearest_distance: float = INTERACT_RADIUS
	for index in range(lanterns.size()):
		var lantern: Dictionary = lanterns[index]
		if bool(lantern["collected"]):
			continue
		var lantern_position: Vector3 = lantern["position"]
		var distance := Vector2(
			actor_position.x - lantern_position.x,
			actor_position.z - lantern_position.z
		).length()
		if distance <= nearest_distance:
			nearest_distance = distance
			nearest_index = index
	if nearest_index < 0:
		return {"ok": false, "reason": "Move closer to a lantern, then press LIGHT."}
	var selected: Dictionary = lanterns[nearest_index]
	selected["collected"] = true
	selected["collected_by"] = player_id
	lanterns[nearest_index] = selected
	if not player_stats.has(player_id):
		var player_data: Dictionary = player
		player_stats[player_id] = {
			"id": player_id,
			"slot": int(player_data.get("slot", 1)),
			"name": "Player %d" % player_id,
			"is_bot": false,
			"connected": true,
			"lanterns": 0,
		}
	var stats: Dictionary = player_stats[player_id]
	stats["lanterns"] = int(stats.get("lanterns", 0)) + 1
	player_stats[player_id] = stats
	action_cooldowns[player_id] = ACTION_COOLDOWN
	complete = get_collected_count() == lanterns.size()
	if complete:
		finish_time = elapsed_time
	return {
		"ok": true,
		"lantern_id": nearest_index,
		"collected_count": get_collected_count(),
		"complete": complete,
	}


func get_player_position(player_id: int) -> Vector3:
	if not players.has(player_id):
		return Vector3.ZERO
	var player: Dictionary = players[player_id]
	return player["position"]


func get_collected_count() -> int:
	var count: int = 0
	for lantern in lanterns:
		if bool(lantern["collected"]):
			count += 1
	return count


func get_results() -> Array:
	var result: Array = []
	for player_id in player_stats.keys():
		var stats: Dictionary = player_stats[player_id]
		result.append({
			"id": int(player_id),
			"slot": int(stats.get("slot", 1)),
			"name": str(stats.get("name", "Player")),
			"is_bot": bool(stats.get("is_bot", false)),
			"connected": bool(stats.get("connected", false)),
			"lanterns": int(stats.get("lanterns", 0)),
		})
	return result


func get_snapshot() -> Dictionary:
	var player_data: Array = []
	for player_id in players.keys():
		var player: Dictionary = players[player_id]
		var position: Vector3 = player["position"]
		var stats: Dictionary = player_stats.get(player_id, {})
		player_data.append({
			"id": int(player_id),
			"slot": int(player["slot"]),
			"position": [position.x, position.y, position.z],
			"name": str(stats.get("name", "Player")),
			"is_bot": bool(stats.get("is_bot", false)),
		})
	var lantern_data: Array = []
	for lantern in lanterns:
		lantern_data.append({
			"id": int(lantern["id"]),
			"collected": bool(lantern["collected"]),
		})
	return {
		"players": player_data,
		"lanterns": lantern_data,
		"collected_count": get_collected_count(),
		"total_lanterns": lanterns.size(),
		"complete": complete,
		"phase": "results" if complete else "playing",
		"elapsed": elapsed_time,
		"finish_time": finish_time,
		"results": get_results() if complete else [],
	}


func _resolve_position(position: Vector3) -> Vector3:
	var resolved := position
	resolved.y = 0.0
	for _pass_index in range(2):
		resolved.x = clampf(
			resolved.x,
			bounds.position.x + PLAYER_RADIUS,
			bounds.end.x - PLAYER_RADIUS
		)
		resolved.z = clampf(
			resolved.z,
			bounds.position.y + PLAYER_RADIUS,
			bounds.end.y - PLAYER_RADIUS
		)
		for obstacle in obstacles:
			var center: Vector2 = obstacle["position"]
			var radius: float = float(obstacle["radius"]) + PLAYER_RADIUS
			var offset := Vector2(resolved.x, resolved.z) - center
			if offset.length() >= radius:
				continue
			if offset.length_squared() < 0.0001:
				offset = Vector2.RIGHT
			offset = offset.normalized()
			resolved.x = center.x + offset.x * radius
			resolved.z = center.y + offset.y * radius
	resolved.x = clampf(
		resolved.x,
		bounds.position.x + PLAYER_RADIUS,
		bounds.end.x - PLAYER_RADIUS
	)
	resolved.z = clampf(
		resolved.z,
		bounds.position.y + PLAYER_RADIUS,
		bounds.end.y - PLAYER_RADIUS
	)
	return resolved
