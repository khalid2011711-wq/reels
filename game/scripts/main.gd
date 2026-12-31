extends Node3D

const PlayerScript = preload("res://scripts/player.gd")
const JoystickScript = preload("res://scripts/touch_joystick.gd")
const WadiMapScript = preload("res://scripts/wadi_map.gd")
const GameRulesScript = preload("res://scripts/game_rules.gd")
const PORT: int = 7777
const MAX_PLAYERS: int = 4
const TOTAL_LANTERNS: int = 8
const SNAPSHOT_INTERVAL: float = 0.05
const INPUT_INTERVAL: float = 0.05

var players: Dictionary = {}
var inputs: Dictionary = {}
var rules = null
var map = null
var active_peer: ENetMultiplayerPeer = null
var is_host: bool = false
var network_active: bool = false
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

var menu_panel: PanelContainer
var status_label: Label
var objective_label: Label
var ip_label: Label
var ip_edit: LineEdit
var leave_button: Button
var hud_hint: Label
var action_button: Button
var joystick = null


func _ready() -> void:
	_build_world()
	_build_ui()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_refresh_local_addresses()
	_reset_game_state()
	_show_menu()
	_set_status("Choose Host or Join")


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
	var root := Control.new()
	canvas.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS

	joystick = JoystickScript.new()
	joystick.position = Vector2(24.0, 450.0)
	joystick.size = Vector2(240.0, 240.0)
	joystick.base_radius = 80.0
	joystick.knob_radius = 34.0
	root.add_child(joystick)
	joystick.visible = false

	status_label = _make_label("Not connected", 18)
	status_label.position = Vector2(20.0, 16.0)
	status_label.size = Vector2(700.0, 36.0)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	root.add_child(status_label)

	ip_label = _make_label("", 16)
	ip_label.position = Vector2(850.0, 16.0)
	ip_label.size = Vector2(410.0, 36.0)
	ip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(ip_label)

	objective_label = _make_label("Wadi of Echoes - Lanterns: 0 / 8", 20)
	objective_label.position = Vector2(350.0, 56.0)
	objective_label.size = Vector2(580.0, 38.0)
	root.add_child(objective_label)
	objective_label.visible = false

	leave_button = Button.new()
	leave_button.text = "Leave room"
	leave_button.position = Vector2(1110.0, 104.0)
	leave_button.size = Vector2(150.0, 42.0)
	leave_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	leave_button.focus_mode = Control.FOCUS_NONE
	root.add_child(leave_button)
	leave_button.visible = false

	action_button = Button.new()
	action_button.text = "LIGHT"
	action_button.position = Vector2(1120.0, 540.0)
	action_button.size = Vector2(120.0, 120.0)
	action_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_button.focus_mode = Control.FOCUS_NONE
	root.add_child(action_button)
	action_button.visible = false

	hud_hint = _make_label("Move near a lantern. Press LIGHT or Space.", 17)
	hud_hint.position = Vector2(300.0, 650.0)
	hud_hint.size = Vector2(680.0, 50.0)
	root.add_child(hud_hint)
	hud_hint.visible = false

	menu_panel = PanelContainer.new()
	menu_panel.anchor_left = 0.5
	menu_panel.anchor_right = 0.5
	menu_panel.anchor_top = 0.5
	menu_panel.anchor_bottom = 0.5
	menu_panel.offset_left = -320.0
	menu_panel.offset_right = 320.0
	menu_panel.offset_top = -270.0
	menu_panel.offset_bottom = 270.0
	root.add_child(menu_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	menu_panel.add_child(vbox)

	vbox.add_child(_make_label("OASIS LANTERNS", 32))
	vbox.add_child(_make_label("Stage 2 - Wadi of Echoes", 18))
	var instructions := _make_label(
		"Collect all 8 echo lanterns together. Host and Join use the same hotspot.",
		16
	)
	instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	instructions.custom_minimum_size = Vector2(580.0, 46.0)
	vbox.add_child(instructions)

	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "Host IP, for example 192.168.43.1"
	ip_edit.custom_minimum_size = Vector2(580.0, 42.0)
	vbox.add_child(ip_edit)

	var host_button := Button.new()
	host_button.text = "Host a room"
	host_button.custom_minimum_size = Vector2(580.0, 42.0)
	host_button.pressed.connect(_on_host_pressed)
	vbox.add_child(host_button)

	var join_button := Button.new()
	join_button.text = "Join by IP"
	join_button.custom_minimum_size = Vector2(580.0, 42.0)
	join_button.pressed.connect(_on_join_pressed)
	vbox.add_child(join_button)

	vbox.add_child(_make_label("Touch size", 16))
	var touch_size_slider := HSlider.new()
	touch_size_slider.min_value = 60.0
	touch_size_slider.max_value = 100.0
	touch_size_slider.step = 5.0
	touch_size_slider.value = touch_size
	touch_size_slider.custom_minimum_size = Vector2(580.0, 28.0)
	touch_size_slider.value_changed.connect(_on_touch_size_changed)
	vbox.add_child(touch_size_slider)

	var note := _make_label(
		"No internet is needed. Both phones must use the same hotspot.",
		14
	)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(580.0, 38.0)
	vbox.add_child(note)
	_on_touch_size_changed(touch_size)


func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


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


func _on_host_pressed() -> void:
	if network_active or connecting:
		return
	_reset_network()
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
	input_enabled = true
	local_player_id = 1
	local_slot = 1
	_add_host_player(1, 1)
	_show_game()
	_refresh_local_addresses()
	_set_status("Hosting on port %d" % PORT)
	_publish_state()


func _on_join_pressed() -> void:
	if network_active or connecting:
		return
	var address := ip_edit.text.strip_edges()
	if address.is_empty():
		_set_status("Enter the host IP first")
		return
	_reset_network()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(address, PORT)
	if error != OK:
		peer.close()
		_set_status("Could not create the client")
		return
	active_peer = peer
	multiplayer.multiplayer_peer = peer
	is_host = false
	network_active = true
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
	_set_status("Could not connect. Check the IP and hotspot.")


func _on_server_disconnected() -> void:
	if is_host or resetting_network:
		return
	_reset_network()
	_show_menu()
	_set_status("Host disconnected.")


func _on_peer_connected(id: int) -> void:
	if not is_host or resetting_network or id == 1:
		return
	if players.size() >= MAX_PLAYERS:
		rpc_id(id, "receive_room_full")
		if active_peer != null:
			active_peer.disconnect_peer(id)
		return
	var slot := _first_free_slot()
	if slot == 0:
		rpc_id(id, "receive_room_full")
		return
	_add_host_player(id, slot)
	rpc_id(id, "receive_welcome", id, slot, rules.get_snapshot())
	_publish_state()
	_set_status("Hosting: %d player(s)" % players.size())


func _on_peer_disconnected(id: int) -> void:
	if not is_host or resetting_network:
		return
	_remove_player(id)
	_publish_state()
	_set_status("Hosting: %d player(s)" % players.size())


func _on_leave_pressed() -> void:
	_reset_network()
	_show_menu()
	_set_status("Left the room.")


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


func _host_action(player_id: int) -> void:
	if not is_host or rules == null:
		return
	var result: Dictionary = rules.try_collect(player_id)
	if bool(result.get("ok", false)):
		if bool(result.get("complete", false)):
			_set_status("All lanterns lit! Wadi of Echoes is safe.")
		else:
			_set_status("Lantern collected!")
	else:
		_set_status(str(result.get("reason", "Try again.")))
	_publish_state()


func _physics_process(delta: float) -> void:
	if not network_active or resetting_network:
		return
	if connecting:
		connection_clock += delta
		if connection_clock >= 10.0:
			_reset_network()
			_show_menu()
			_set_status("Connection timed out. Check the IP and hotspot.")
		return
	if is_host:
		rules.tick(delta)
		inputs[local_player_id] = _read_local_input()
		for player_id in rules.players.keys():
			var input_vector: Vector2 = inputs.get(player_id, Vector2.ZERO)
			rules.move_player(int(player_id), input_vector, delta)
			if players.has(int(player_id)):
				players[int(player_id)].snap_to(rules.get_player_position(int(player_id)))
		snapshot_clock += delta
		if snapshot_clock >= SNAPSHOT_INTERVAL:
			snapshot_clock = 0.0
			_publish_state()
	elif input_enabled:
		input_clock += delta
		var input_vector := _read_local_input()
		if input_vector != last_sent_input or input_clock >= INPUT_INTERVAL:
			rpc_id(1, "receive_input", input_vector)
			last_sent_input = input_vector
			input_clock = 0.0


func _input(event: InputEvent) -> void:
	if not input_enabled or resetting_network:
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
		# Touch emulation sends a mouse event before the original touch event.
		# Ignore that copy so one tap cannot produce two actions.
		if mouse_button.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _handle_game_button(action_button, mouse_button.position):
			get_viewport().set_input_as_handled()
		elif _handle_game_button(leave_button, mouse_button.position):
			get_viewport().set_input_as_handled()


func _handle_game_button(button: Button, point: Vector2) -> bool:
	if button == null or not button.is_visible_in_tree():
		return false
	var local_point := button.get_global_transform_with_canvas().affine_inverse().xform(point)
	if not Rect2(Vector2.ZERO, button.size).has_point(local_point):
		return false
	if button == leave_button:
		_on_leave_pressed()
	else:
		_request_action()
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


func _create_player(player_id: int, slot: int) -> void:
	if players.has(player_id):
		return
	var actor = PlayerScript.new()
	actor.player_id = player_id
	actor.slot = slot
	actor.character_name = _character_name(slot)
	actor.actor_color = _player_color(slot)
	actor.name = "Player_%d" % player_id
	add_child(actor)
	actor.snap_to(_spawn_position(slot))
	players[player_id] = actor
	inputs[player_id] = Vector2.ZERO


func _add_host_player(player_id: int, slot: int) -> void:
	rules.add_player(player_id, slot)
	_create_player(player_id, slot)
	players[player_id].snap_to(rules.get_player_position(player_id))


func _remove_player(player_id: int) -> void:
	if players.has(player_id):
		var actor = players[player_id]
		players.erase(player_id)
		actor.queue_free()
	inputs.erase(player_id)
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


func _player_color(slot: int) -> Color:
	match slot:
		1:
			return Color(0.2, 0.8, 1.0)
		2:
			return Color(1.0, 0.35, 0.35)
		3:
			return Color(0.45, 1.0, 0.45)
		_:
			return Color(0.85, 0.45, 1.0)


func _publish_state() -> void:
	if rules == null:
		return
	var state: Dictionary = rules.get_snapshot()
	_apply_state(state)
	if not is_host or not network_active:
		return
	for player_id in rules.players.keys():
		if int(player_id) != 1:
			rpc_id(int(player_id), "receive_state", state)


func _apply_state(state: Dictionary) -> void:
	if typeof(state) != TYPE_DICTIONARY:
		return
	current_state = state.duplicate(true)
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
		if not players.has(player_id):
			_create_player(player_id, slot)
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


func _reset_game_state() -> void:
	current_state = {}
	if rules != null:
		rules.reset()
	if map != null:
		map.reset_visuals()
	_update_objective(0, TOTAL_LANTERNS, false)


func _reset_network() -> void:
	if resetting_network:
		return
	resetting_network = true
	input_enabled = false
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
	if active_peer != null:
		active_peer.close()
		active_peer = null
	multiplayer.multiplayer_peer = null
	_reset_game_state()
	resetting_network = false


func _show_menu() -> void:
	if joystick != null:
		joystick.set_button_size(touch_size)
		joystick.position = Vector2(24.0, 690.0 - joystick.size.y)
	menu_panel.visible = true
	joystick.visible = false
	action_button.visible = false
	leave_button.visible = false
	hud_hint.visible = false
	objective_label.visible = false


func _show_game() -> void:
	if joystick != null:
		joystick.set_button_size(touch_size)
		joystick.position = Vector2(24.0, 690.0 - joystick.size.y)
	menu_panel.visible = false
	joystick.visible = input_enabled
	action_button.visible = input_enabled
	leave_button.visible = true
	hud_hint.visible = true
	objective_label.visible = true


func _set_status(text: String) -> void:
	if status_label != null:
		status_label.text = text


@rpc("any_peer", "call_remote", "unreliable_ordered")
func receive_input(input_vector: Vector2) -> void:
	if not multiplayer.is_server() or resetting_network:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 1 or not players.has(sender_id):
		return
	inputs[sender_id] = input_vector.limit_length(1.0)


@rpc("any_peer", "call_remote", "reliable")
func receive_action() -> void:
	if not multiplayer.is_server() or resetting_network:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id == 1 or not players.has(sender_id):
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
	input_enabled = true
	connecting = false
	network_active = true
	_apply_state(state)
	_show_game()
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
	_set_status("Room is full. Maximum is 4 players.")


func _exit_tree() -> void:
	if active_peer != null:
		active_peer.close()
