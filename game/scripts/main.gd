extends Node3D

const PlayerScript = preload("res://scripts/player.gd")
const JoystickScript = preload("res://scripts/touch_joystick.gd")
const WadiMapScript = preload("res://scripts/wadi_map.gd")
const GameRulesScript = preload("res://scripts/game_rules.gd")
const RoomDirectoryScript = preload("res://scripts/room_directory.gd")
const BotBrainScript = preload("res://scripts/bot_brain.gd")
const GameUIScript = preload("res://scripts/game_ui.gd")
const PORT: int = 7777
const MAX_PLAYERS: int = 4
const MAX_BOTS: int = 3
const TOTAL_LANTERNS: int = 8
const BOT_ID_START: int = 1001
const SNAPSHOT_INTERVAL: float = 0.05
const INPUT_INTERVAL: float = 0.05
const DEFAULT_ROOM_NAME: String = "Wadi Room"

var players: Dictionary = {}
var inputs: Dictionary = {}
var bot_brains: Dictionary = {}
var rules = null
var map = null
var room_directory = null
var ui = null
var active_peer: ENetMultiplayerPeer = null
var is_host: bool = false
var network_active: bool = false
var room_joined: bool = false
var input_enabled: bool = false
var connecting: bool = false
var connection_clock: float = 0.0
var resetting_network: bool = false
var local_player_id: int = 0
var local_slot: int = 1
var snapshot_clock: float = 0.0
var input_clock: float = 0.0
var last_sent_input: Vector2 = Vector2.ZERO
var touch_size: float = 80.0
var current_state: Dictionary = {}
var room_name: String = DEFAULT_ROOM_NAME
var bot_count: int = 0
var results_visible: bool = false

var menu_panel: PanelContainer
var status_label: Label
var objective_label: Label
var ip_label: Label
var ip_edit: LineEdit
var leave_button: Button
var hud_hint: Label
var action_button: Button
var joystick = null
var room_name_edit: LineEdit
var bot_count_slider: HSlider
var bot_count_label: Label
var room_list: VBoxContainer
var refresh_rooms_button: Button
var results_panel: PanelContainer
var results_title: Label
var results_time_label: Label
var results_list: VBoxContainer
var results_hint: Label
var results_restart_button: Button
var results_leave_button: Button


func _ready() -> void:
	_build_world()
	_build_ui()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	room_directory = RoomDirectoryScript.new()
	room_directory.rooms_changed.connect(_on_rooms_changed)
	_refresh_local_addresses()
	_reset_game_state()
	_show_menu()
	_set_status("Choose a room or join by IP")
	_start_room_discovery()


func _process(delta: float) -> void:
	if room_directory != null:
		room_directory.update(delta)


func _build_world() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.53, 0.78, 0.9)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.8, 0.88, 1.0)
	environment.ambient_light_energy = 0.7
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = false
	add_child(sun)

	map = WadiMapScript.new()
	map.name = "WadiOfEchoes"
	add_child(map)
	rules = GameRulesScript.new(
		map.lantern_positions,
		map.obstacles,
		map.spawn_points,
		map.bounds
	)

	var camera := Camera3D.new()
	camera.fov = 55.0
	add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 15.0, 17.0), Vector3.ZERO, Vector3.UP)
	camera.current = true


func _build_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	ui = GameUIScript.new()
	ui.host_requested.connect(_on_host_pressed)
	ui.play_bots_requested.connect(_on_play_bots_pressed)
	ui.join_ip_requested.connect(_on_join_pressed)
	ui.join_room_requested.connect(_on_join_room_pressed)
	ui.refresh_requested.connect(_on_refresh_rooms_pressed)
	ui.touch_size_changed.connect(_on_touch_size_changed)
	ui.bot_count_changed.connect(_on_bot_count_changed)
	canvas.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	joystick = ui.joystick
	status_label = ui.status_label
	objective_label = ui.objective_label
	ip_label = ui.ip_label
	ip_edit = ui.ip_edit
	leave_button = ui.leave_button
	hud_hint = ui.hud_hint
	action_button = ui.action_button
	menu_panel = ui.menu_panel
	room_name_edit = ui.room_name_edit
	bot_count_slider = ui.bot_count_slider
	bot_count_label = ui.bot_count_label
	room_list = ui.room_list
	refresh_rooms_button = ui.refresh_rooms_button
	results_panel = ui.results_panel
	results_title = ui.results_title
	results_time_label = ui.results_time_label
	results_list = ui.results_list
	results_hint = ui.results_hint
	results_restart_button = ui.results_restart_button
	results_leave_button = ui.results_leave_button
	_on_bot_count_changed(0.0)
	_on_touch_size_changed(touch_size)


func _refresh_local_addresses() -> void:
	var addresses := IP.get_local_addresses()
	var fallback := ""
	for address in addresses:
		var text := str(address)
		if text.is_empty() or text.begins_with("127.") or text == "0.0.0.0":
			continue
		if text.contains("."):
			ip_label.text = "Local IP: " + text
			return
		if fallback.is_empty():
			fallback = text
	if not fallback.is_empty():
		ip_label.text = "Local IP: " + fallback
	else:
		ip_label.text = "Local IP: unavailable"


func _local_ipv4() -> String:
	for address in IP.get_local_addresses():
		var text := str(address)
		if text.contains(".") and not text.begins_with("127.") and text != "0.0.0.0":
			return text
	return ""


func _on_bot_count_changed(value: float) -> void:
	bot_count = int(value)
	if bot_count_label != null:
		bot_count_label.text = "Bots: %d" % bot_count


func _on_play_bots_pressed() -> void:
	bot_count_slider.value = 3.0
	_on_bot_count_changed(3.0)
	_on_host_pressed()


func _on_refresh_rooms_pressed() -> void:
	if room_directory != null:
		room_directory.request_rooms()
		_set_status("Looking for rooms on this hotspot...")


func _on_rooms_changed(_rooms: Array) -> void:
	if room_directory != null:
		ui.rebuild_room_list(room_directory.get_rooms())


func _on_host_pressed() -> void:
	if network_active or connecting:
		return
	_reset_network()
	room_name = _clean_room_name(room_name_edit.text)
	bot_count = int(bot_count_slider.value)
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(PORT, MAX_PLAYERS - 1)
	if error != OK:
		peer.close()
		_set_status("Could not create the server")
		return
	active_peer = peer
	multiplayer.multiplayer_peer = peer
	is_host = true
	network_active = true
	room_joined = true
	input_enabled = true
	local_player_id = 1
	local_slot = 1
	_add_host_player(1, 1, _character_name(1), false)
	_add_bots(bot_count)
	_show_game()
	_refresh_local_addresses()
	var discovery_error: Error = _start_host_discovery()
	_set_status("Room '%s' is open on port %d" % [room_name, PORT])
	if discovery_error != OK:
		_set_status("Room is open; UDP discovery is unavailable. Share the IP.")
	_publish_state()


func _on_join_pressed() -> void:
	var address := ip_edit.text.strip_edges()
	if address.is_empty():
		_set_status("Enter the host IP first")
		return
	_connect_to_address(address)


func _on_join_room_pressed(room: Dictionary) -> void:
	var address := str(room.get("ip", "")).strip_edges()
	if address.is_empty():
		_set_status("This room has no usable IP")
		return
	_connect_to_address(address)


func _connect_to_address(address: String) -> void:
	if network_active or connecting:
		return
	_reset_network()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(address, PORT)
	if error != OK:
		peer.close()
		_set_status("Could not create the client")
		_start_room_discovery()
		return
	active_peer = peer
	multiplayer.multiplayer_peer = peer
	is_host = false
	network_active = true
	room_joined = false
	connecting = true
	connection_clock = 0.0
	input_enabled = false
	_set_status("Connecting to " + address)


func _on_connected_to_server() -> void:
	if is_host or resetting_network:
		return
	_set_status("Connected. Waiting for the host...")


func _on_connection_failed() -> void:
	if is_host or resetting_network:
		return
	_reset_network()
	_show_menu()
	_start_room_discovery()
	_set_status("Could not connect. Check the IP and hotspot.")


func _on_server_disconnected() -> void:
	if is_host or resetting_network:
		return
	_reset_network()
	_show_menu()
	_start_room_discovery()
	_set_status("Host disconnected.")


func _on_peer_connected(id: int) -> void:
	if not is_host or resetting_network or id == 1:
		return
	var slot := _first_free_slot()
	if players.size() >= MAX_PLAYERS or slot == 0:
		rpc_id(id, "receive_room_full")
		if active_peer != null:
			active_peer.disconnect_peer(id)
		return
	_add_host_player(id, slot, _character_name(slot), false)
	rpc_id(id, "receive_welcome", id, slot, _make_state())
	_publish_state()
	_refresh_room_info()
	_set_status("Hosting: %d player(s)" % players.size())


func _on_peer_disconnected(id: int) -> void:
	if not is_host or resetting_network:
		return
	_remove_player(id)
	_publish_state()
	_refresh_room_info()
	_set_status("Hosting: %d player(s)" % players.size())


func _on_leave_pressed() -> void:
	_reset_network()
	_show_menu()
	_start_room_discovery()
	_set_status("Left the room.")


func _on_restart_pressed() -> void:
	if not is_host or not room_joined or rules == null or not rules.complete:
		return
	rules.restart()
	_setup_bot_brains()
	input_enabled = true
	results_visible = false
	_show_game()
	_refresh_room_info()
	_set_status("New round started")
	_publish_state()


func _clean_room_name(value: String) -> String:
	var cleaned: String = value.strip_edges()
	if cleaned.is_empty():
		return DEFAULT_ROOM_NAME
	if cleaned.length() > 24:
		return cleaned.substr(0, 24)
	return cleaned


func _on_touch_size_changed(value: float) -> void:
	touch_size = value
	if joystick != null:
		joystick.set_button_size(value)
		joystick.position = Vector2(24.0, 690.0 - joystick.size.y)
	if action_button != null:
		var button_size: float = value * 1.35
		action_button.size = Vector2(button_size, button_size)


func _request_action() -> void:
	if not network_active or not input_enabled or resetting_network:
		return
	if is_host:
		_host_action(local_player_id)
	else:
		rpc_id(1, "receive_action")


func _host_action(player_id: int, publish: bool = true) -> Dictionary:
	if not is_host or rules == null:
		return {"ok": false}
	var result: Dictionary = rules.try_collect(player_id)
	if bool(result.get("ok", false)):
		if bool(result.get("complete", false)):
			_set_status("All lanterns lit! Wadi of Echoes is safe.")
		else:
			_set_status("Lantern collected!")
	else:
		_set_status(str(result.get("reason", "Try again.")))
	if publish:
		_publish_state()
	return result


func _physics_process(delta: float) -> void:
	if not network_active or resetting_network:
		return
	if connecting:
		connection_clock += delta
		if connection_clock >= 10.0:
			_reset_network()
			_show_menu()
			_start_room_discovery()
			_set_status("Connection timed out. Check the IP and hotspot.")
		return
	if is_host:
		if rules.complete:
			return
		rules.tick(delta)
		inputs[local_player_id] = _read_local_input() if input_enabled else Vector2.ZERO
		var completed_by_bot: bool = false
		for bot_id in bot_brains.keys():
			var brain = bot_brains[bot_id]
			var command: Dictionary = brain.update(delta)
			inputs[int(bot_id)] = command.get("input", Vector2.ZERO)
			if bool(command.get("action", false)):
				var result: Dictionary = _host_action(int(bot_id), false)
				if bool(result.get("complete", false)):
					completed_by_bot = true
		for player_id in rules.players.keys():
			var input_vector: Vector2 = inputs.get(player_id, Vector2.ZERO)
			rules.move_player(int(player_id), input_vector, delta)
		snapshot_clock += delta
		if completed_by_bot or snapshot_clock >= SNAPSHOT_INTERVAL:
			snapshot_clock = 0.0
			for player_id in rules.players.keys():
				if players.has(int(player_id)):
					players[int(player_id)].snap_to(rules.get_player_position(int(player_id)))
			_publish_state()
	elif input_enabled:
		input_clock += delta
		var input_vector := _read_local_input()
		if input_vector != last_sent_input or input_clock >= INPUT_INTERVAL:
			rpc_id(1, "receive_input", input_vector)
			last_sent_input = input_vector
			input_clock = 0.0


func _input(event: InputEvent) -> void:
	if resetting_network:
		return
	if results_panel != null and results_panel.visible:
		_handle_results_input(event)
		return
	if not input_enabled:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed:
			return
		if _handle_game_button(action_button, touch.position):
			get_viewport().set_input_as_handled()
		elif _handle_game_button(leave_button, touch.position):
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index != MOUSE_BUTTON_LEFT or not mouse_button.pressed:
			return
		if mouse_button.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _handle_game_button(action_button, mouse_button.position):
			get_viewport().set_input_as_handled()
		elif _handle_game_button(leave_button, mouse_button.position):
			get_viewport().set_input_as_handled()


func _handle_results_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed:
			return
		if _handle_results_button(results_restart_button, touch.position):
			get_viewport().set_input_as_handled()
		elif _handle_results_button(results_leave_button, touch.position):
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index != MOUSE_BUTTON_LEFT or not mouse_button.pressed:
			return
		if mouse_button.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _handle_results_button(results_restart_button, mouse_button.position):
			get_viewport().set_input_as_handled()
		elif _handle_results_button(results_leave_button, mouse_button.position):
			get_viewport().set_input_as_handled()


func _button_contains(button: Button, point: Vector2) -> bool:
	if button == null or not button.is_visible_in_tree():
		return false
	var local_point: Vector2 = button.get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, button.size).has_point(local_point)


func _handle_game_button(button: Button, point: Vector2) -> bool:
	if not _button_contains(button, point):
		return false
	if button == leave_button:
		_on_leave_pressed()
	else:
		_request_action()
	return true


func _handle_results_button(button: Button, point: Vector2) -> bool:
	if not _button_contains(button, point):
		return false
	if button == results_restart_button:
		_on_restart_pressed()
	else:
		_on_leave_pressed()
	return true


func _unhandled_key_input(event: InputEvent) -> void:
	if not input_enabled or not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if key_event.pressed and not key_event.echo:
		if key_event.keycode == KEY_SPACE or key_event.keycode == KEY_E:
			_request_action()
			get_viewport().set_input_as_handled()


func _read_local_input() -> Vector2:
	var keyboard := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		keyboard.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		keyboard.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		keyboard.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		keyboard.y += 1.0
	var touch_vector := Vector2.ZERO
	if joystick != null and joystick.visible:
		touch_vector = joystick.get_vector()
	if touch_vector.length() > 0.01:
		return touch_vector.limit_length(1.0)
	return keyboard.limit_length(1.0)


func _is_bot_id(player_id: int) -> bool:
	return player_id >= BOT_ID_START and player_id < BOT_ID_START + MAX_BOTS


func _bot_name(bot_index: int) -> String:
	match bot_index:
		0:
			return "Pip"
		1:
			return "Moss"
		2:
			return "Pebble"
		_:
			return "Bot"


func _create_player(
		player_id: int,
		slot: int,
		display_name: String = "",
		is_bot: bool = false
) -> void:
	if players.has(player_id):
		return
	var safe_name: String = display_name
	if safe_name.is_empty():
		safe_name = _bot_name(player_id - BOT_ID_START) if is_bot else _character_name(slot)
	var actor = PlayerScript.new()
	actor.player_id = player_id
	actor.slot = slot
	actor.character_name = safe_name
	actor.actor_color = _player_color(slot, player_id, is_bot)
	actor.name = "Player_%d" % player_id
	add_child(actor)
	actor.snap_to(_spawn_position(slot))
	players[player_id] = actor
	inputs[player_id] = Vector2.ZERO


func _add_host_player(
		player_id: int,
		slot: int,
		display_name: String = "",
		is_bot: bool = false
) -> void:
	var safe_name: String = display_name
	if safe_name.is_empty():
		safe_name = _bot_name(player_id - BOT_ID_START) if is_bot else _character_name(slot)
	rules.add_player(player_id, slot, safe_name, is_bot)
	_create_player(player_id, slot, safe_name, is_bot)
	players[player_id].snap_to(rules.get_player_position(player_id))
	inputs[player_id] = Vector2.ZERO


func _add_bots(requested_count: int) -> void:
	for bot_id in bot_brains.keys():
		_remove_player(int(bot_id))
	var desired: int = clampi(requested_count, 0, MAX_BOTS)
	for index in range(desired):
		var slot := _first_free_slot()
		if slot == 0:
			break
		var bot_id: int = BOT_ID_START + index
		_add_host_player(bot_id, slot, _bot_name(index), true)
		var brain = BotBrainScript.new()
		brain.setup(rules, bot_id)
		bot_brains[bot_id] = brain
	bot_count = bot_brains.size()


func _setup_bot_brains() -> void:
	bot_brains.clear()
	if not is_host or rules == null:
		return
	for player_id in rules.players.keys():
		if not _is_bot_id(int(player_id)):
			continue
		var brain = BotBrainScript.new()
		brain.setup(rules, int(player_id))
		bot_brains[int(player_id)] = brain
	bot_count = bot_brains.size()


func _remove_player(player_id: int) -> void:
	if players.has(player_id):
		var actor = players[player_id]
		players.erase(player_id)
		actor.queue_free()
	inputs.erase(player_id)
	bot_brains.erase(player_id)
	if is_host and rules != null:
		rules.remove_player(player_id)


func _spawn_position(slot: int) -> Vector3:
	if map == null or map.spawn_points.is_empty():
		return Vector3.ZERO
	var index: int = clampi(slot - 1, 0, map.spawn_points.size() - 1)
	return map.spawn_points[index]


func _first_free_slot() -> int:
	for slot in range(1, MAX_PLAYERS + 1):
		var used: bool = false
		for player_id in players.keys():
			if int(players[player_id].slot) == slot:
				used = true
				break
		if not used:
			return slot
	return 0


func _character_name(slot: int) -> String:
	match slot:
		1:
			return "Nour"
		2:
			return "Sami"
		3:
			return "Lina"
		4:
			return "Tariq"
		_:
			return "Nour"


func _player_color(slot: int, player_id: int = 0, is_bot: bool = false) -> Color:
	var bot_colors: Array = [
		Color(1.0, 0.65, 0.2),
		Color(0.7, 0.45, 1.0),
		Color(0.2, 0.9, 0.7),
	]
	if is_bot:
		var bot_index: int = (player_id - BOT_ID_START) % 3
		return bot_colors[bot_index]
	var human_colors: Array = [
		Color(0.2, 0.8, 1.0),
		Color(1.0, 0.35, 0.35),
		Color(0.45, 1.0, 0.45),
		Color(0.85, 0.45, 1.0),
	]
	return human_colors[clampi(slot - 1, 0, 3)]


func _make_state() -> Dictionary:
	var state: Dictionary = rules.get_snapshot()
	state["room_name"] = room_name
	state["bot_count"] = bot_brains.size() if is_host else int(state.get("bot_count", 0))
	return state


func _publish_state() -> void:
	if rules == null:
		return
	if is_host:
		_refresh_room_info()
	var state: Dictionary = _make_state()
	_apply_state(state)
	if not is_host or not network_active:
		return
	for player_id in rules.players.keys():
		var id: int = int(player_id)
		if id == 1 or _is_bot_id(id):
			continue
		rpc_id(id, "receive_state", state)


func _apply_state(state: Dictionary) -> void:
	if typeof(state) != TYPE_DICTIONARY:
		return
	var was_complete: bool = results_visible
	current_state = state.duplicate(true)
	if not str(state.get("room_name", "")).is_empty():
		room_name = str(state["room_name"])
	var seen: Dictionary = {}
	var player_data: Array = state.get("players", [])
	for item in player_data:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = item
		var player_id := int(data.get("id", 0))
		var slot := int(data.get("slot", 1))
		if player_id <= 0:
			continue
		seen[player_id] = true
		var display_name: String = str(data.get("name", ""))
		var is_bot: bool = bool(data.get("is_bot", false))
		if not players.has(player_id):
			_create_player(player_id, slot, display_name, is_bot)
		var position_data: Array = data.get("position", [0.0, 0.0, 0.0])
		if position_data.size() >= 3:
			var target := Vector3(
				float(position_data[0]),
				float(position_data[1]),
				float(position_data[2])
			)
			if is_host:
				players[player_id].snap_to(target)
			else:
				players[player_id].set_target_position(target)
	for player_id in players.keys():
		if not seen.has(player_id):
			_remove_player(int(player_id))
	var lantern_data: Array = state.get("lanterns", [])
	for item in lantern_data:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var lantern: Dictionary = item
		if map != null:
			map.set_lantern_collected(
				int(lantern.get("id", -1)),
				bool(lantern.get("collected", false))
			)
	var collected_count := int(state.get("collected_count", 0))
	var total_lanterns := int(state.get("total_lanterns", TOTAL_LANTERNS))
	var is_complete := bool(state.get("complete", false))
	if map != null:
		map.set_game_complete(is_complete)
	_update_objective(collected_count, total_lanterns, is_complete)
	if is_complete:
		_show_results(state)
	elif was_complete:
		_resume_game()


func _update_objective(collected_count: int, total_lanterns: int, is_complete: bool) -> void:
	if objective_label == null:
		return
	if is_complete:
		objective_label.text = "All lanterns lit! Wadi of Echoes is safe."
	else:
		objective_label.text = "Wadi of Echoes - Lanterns: %d / %d" % [
			collected_count,
			total_lanterns,
		]


func _show_results(state: Dictionary) -> void:
	results_visible = true
	input_enabled = false
	ui.show_results(state, is_host)


func _resume_game() -> void:
	results_visible = false
	input_enabled = room_joined
	_show_game()


func _reset_game_state() -> void:
	current_state = {}
	results_visible = false
	if results_panel != null:
		results_panel.visible = false
	if rules != null:
		rules.reset()
	if map != null:
		map.reset_visuals()
	_update_objective(0, TOTAL_LANTERNS, false)


func _reset_network() -> void:
	if resetting_network:
		return
	resetting_network = true
	_stop_room_discovery()
	input_enabled = false
	room_joined = false
	connecting = false
	connection_clock = 0.0
	is_host = false
	network_active = false
	local_player_id = 0
	local_slot = 1
	last_sent_input = Vector2.ZERO
	snapshot_clock = 0.0
	input_clock = 0.0
	for player_id in players.keys():
		_remove_player(int(player_id))
	inputs.clear()
	bot_brains.clear()
	if active_peer != null:
		active_peer.close()
		active_peer = null
	multiplayer.multiplayer_peer = null
	_reset_game_state()
	resetting_network = false


func _show_menu() -> void:
	input_enabled = false
	results_visible = false
	ui.show_menu()
	if joystick != null:
		joystick.set_button_size(touch_size)
		joystick.position = Vector2(24.0, 690.0 - joystick.size.y)


func _show_game() -> void:
	results_visible = false
	ui.show_game(input_enabled, room_joined)
	if joystick != null:
		joystick.position = Vector2(24.0, 690.0 - joystick.size.y)


func _set_status(text: String) -> void:
	if status_label != null:
		status_label.text = text


func _room_info() -> Dictionary:
	return {
		"name": room_name,
		"ip": _local_ipv4(),
		"port": PORT,
		"players": players.size(),
		"max_players": MAX_PLAYERS,
		"bots": bot_brains.size(),
		"phase": "results" if rules != null and rules.complete else "playing",
		"collected": rules.get_collected_count() if rules != null else 0,
		"total": TOTAL_LANTERNS,
	}


func _refresh_room_info() -> void:
	if room_directory != null and is_host:
		room_directory.update_room(_room_info())


func _start_host_discovery() -> Error:
	if room_directory == null:
		return FAILED
	_refresh_room_info()
	return room_directory.start_host(_room_info())


func _start_room_discovery() -> void:
	if room_directory == null:
		return
	var error: Error = room_directory.start_client()
	if error != OK:
		ui.rebuild_room_list([])
		_set_status("UDP discovery unavailable; use Join by IP")


func _stop_room_discovery() -> void:
	if room_directory != null:
		room_directory.stop()


@rpc("any_peer", "call_remote", "unreliable_ordered")
func receive_input(input_vector: Vector2) -> void:
	if not multiplayer.is_server() or resetting_network or rules.complete:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 1 or not players.has(sender_id) or _is_bot_id(sender_id):
		return
	inputs[sender_id] = input_vector.limit_length(1.0)


@rpc("any_peer", "call_remote", "reliable")
func receive_action() -> void:
	if not multiplayer.is_server() or resetting_network or rules.complete:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 1 or not players.has(sender_id) or _is_bot_id(sender_id):
		return
	_host_action(sender_id)


@rpc("authority", "call_remote", "reliable")
func receive_welcome(player_id: int, slot: int, state: Dictionary) -> void:
	if is_host or resetting_network:
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	local_player_id = player_id
	local_slot = slot
	room_joined = true
	connecting = false
	network_active = true
	input_enabled = not bool(state.get("complete", false))
	_apply_state(state)
	if input_enabled:
		_show_game()
	else:
		_show_results(state)
	_set_status("Connected as %s" % _character_name(slot))


@rpc("authority", "call_remote", "reliable")
func receive_state(state: Dictionary) -> void:
	if is_host or resetting_network:
		return
	if multiplayer.get_remote_sender_id() != 1:
		return
	_apply_state(state)


@rpc("authority", "call_remote", "reliable")
func receive_room_full() -> void:
	if is_host or resetting_network:
		return
	_reset_network()
	_show_menu()
	_start_room_discovery()
	_set_status("Room is full. Maximum is 4 players including bots.")


func _exit_tree() -> void:
	_stop_room_discovery()
	if active_peer != null:
		active_peer.close()
