extends SceneTree

const GameRulesScript = preload("res://scripts/game_rules.gd")
const WadiMapScript = preload("res://scripts/wadi_map.gd")
const BotBrainScript = preload("res://scripts/bot_brain.gd")
const RoomDirectoryScript = preload("res://scripts/room_directory.gd")
const BOT_ID_START: int = 1001

var failures: Array = []


func _initialize() -> void:
	var map = WadiMapScript.new()
	var rules = GameRulesScript.new(
		map.lantern_positions,
		map.obstacles,
		map.spawn_points,
		map.bounds
	)
	rules.add_player(1, 1, "Nour", false)
	var brains: Dictionary = {}
	for index in range(3):
		var bot_id: int = BOT_ID_START + index
		rules.add_player(bot_id, index + 2, "Bot %d" % index, true)
		var brain = BotBrainScript.new()
		brain.setup(rules, bot_id)
		brains[bot_id] = brain
	var delta: float = 1.0 / 60.0
	for _frame in range(60 * 180):
		if rules.complete:
			break
		rules.tick(delta)
		var commands: Dictionary = {}
		for bot_id in brains.keys():
			var command: Dictionary = brains[bot_id].update(delta)
			commands[bot_id] = command
			if bool(command.get("action", false)):
				rules.try_collect(int(bot_id))
		for bot_id in brains.keys():
			var command: Dictionary = commands[bot_id]
			rules.move_player(int(bot_id), command.get("input", Vector2.ZERO), delta)
	if not rules.complete:
		failures.append("Bots did not collect all lanterns within 180 simulated seconds")
		failures.append("Collected: %d / %d" % [rules.get_collected_count(), rules.lanterns.size()])
	var results: Array = rules.get_results()
	var total_count: int = 0
	for item in results:
		total_count += int(item.get("lanterns", 0))
	if total_count != 8:
		failures.append("Results do not contain eight collected lanterns")
	if results.size() != 4:
		failures.append("Results should contain the host and three bots")
	rules.restart()
	if rules.complete or rules.get_collected_count() != 0:
		failures.append("Restart did not reset the round")
	if rules.players.size() != 4:
		failures.append("Restart did not preserve the four participants")
	for item in rules.get_results():
		if int(item.get("lanterns", -1)) != 0:
			failures.append("Restart did not reset player statistics")
	var directory = RoomDirectoryScript.new()
	var discovery_error: Error = directory.start_host({
		"name": "Test Room",
		"ip": "127.0.0.1",
		"players": 1,
		"max_players": 4,
		"bots": 0,
		"phase": "playing",
		"collected": 0,
		"total": 8,
	})
	if discovery_error != OK:
		failures.append("UDP host discovery could not start")
	else:
		directory.update(0.1)
		directory.stop()
	map.free()
	if failures.is_empty():
		print("STAGE3 TEST OK: bots, results, and restart")
		quit(0)
	else:
		for failure in failures:
			push_error(str(failure))
		quit(1)
