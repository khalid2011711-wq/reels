extends Control

signal host_requested
signal play_bots_requested
signal join_ip_requested
signal join_room_requested(room: Dictionary)
signal refresh_requested
signal touch_size_changed(value: float)
signal bot_count_changed(value: float)

const DEFAULT_ROOM_NAME: String = "Wadi Room"
const JoystickScript = preload("res://scripts/touch_joystick.gd")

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
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_game_controls()
	_build_menu()
	_build_results()
	_rebuild_room_list([])


func _build_game_controls() -> void:
	joystick = JoystickScript.new()
	joystick.position = Vector2(24.0, 450.0)
	joystick.size = Vector2(240.0, 240.0)
	joystick.base_radius = 80.0
	joystick.knob_radius = 34.0
	add_child(joystick)
	joystick.visible = false

	status_label = _make_label("Not connected", 18)
	status_label.position = Vector2(20.0, 16.0)
	status_label.size = Vector2(700.0, 36.0)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(status_label)

	ip_label = _make_label("", 16)
	ip_label.position = Vector2(850.0, 16.0)
	ip_label.size = Vector2(410.0, 36.0)
	ip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(ip_label)

	objective_label = _make_label("Wadi of Echoes - Lanterns: 0 / 8", 20)
	objective_label.position = Vector2(350.0, 56.0)
	objective_label.size = Vector2(580.0, 38.0)
	add_child(objective_label)
	objective_label.visible = false

	leave_button = Button.new()
	leave_button.text = "Leave room"
	leave_button.position = Vector2(1110.0, 104.0)
	leave_button.size = Vector2(150.0, 42.0)
	leave_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	leave_button.focus_mode = Control.FOCUS_NONE
	add_child(leave_button)
	leave_button.visible = false

	action_button = Button.new()
	action_button.text = "LIGHT"
	action_button.position = Vector2(1120.0, 540.0)
	action_button.size = Vector2(120.0, 120.0)
	action_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_button.focus_mode = Control.FOCUS_NONE
	add_child(action_button)
	action_button.visible = false

	hud_hint = _make_label("Move near a lantern. Press LIGHT or Space.", 17)
	hud_hint.position = Vector2(300.0, 650.0)
	hud_hint.size = Vector2(680.0, 50.0)
	add_child(hud_hint)
	hud_hint.visible = false


func _build_menu() -> void:
	menu_panel = PanelContainer.new()
	menu_panel.anchor_left = 0.5
	menu_panel.anchor_right = 0.5
	menu_panel.anchor_top = 0.5
	menu_panel.anchor_bottom = 0.5
	menu_panel.offset_left = -560.0
	menu_panel.offset_right = 560.0
	menu_panel.offset_top = -325.0
	menu_panel.offset_bottom = 325.0
	add_child(menu_panel)
	var scroll := ScrollContainer.new()
	menu_panel.add_child(scroll)
	var columns := HBoxContainer.new()
	columns.custom_minimum_size = Vector2(1060.0, 0.0)
	columns.add_theme_constant_override("separation", 20)
	scroll.add_child(columns)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(510.0, 0.0)
	left.add_theme_constant_override("separation", 6)
	columns.add_child(left)
	left.add_child(_make_label("OASIS LANTERNS", 30))
	left.add_child(_make_label("Stage 3 - Rooms, Bots and Results", 16))
	var instructions := _make_label(
		"Create a room, discover rooms on this hotspot, or join by IP. Collect all 8 lanterns.",
		14
	)
	instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	instructions.custom_minimum_size = Vector2(500.0, 38.0)
	left.add_child(instructions)

	room_name_edit = LineEdit.new()
	room_name_edit.text = DEFAULT_ROOM_NAME
	room_name_edit.placeholder_text = "Room name"
	room_name_edit.max_length = 24
	room_name_edit.custom_minimum_size = Vector2(500.0, 36.0)
	left.add_child(room_name_edit)

	bot_count_label = _make_label("Bots: 0", 15)
	left.add_child(bot_count_label)
	bot_count_slider = HSlider.new()
	bot_count_slider.min_value = 0.0
	bot_count_slider.max_value = 3.0
	bot_count_slider.step = 1.0
	bot_count_slider.value = 0.0
	bot_count_slider.custom_minimum_size = Vector2(500.0, 24.0)
	bot_count_slider.value_changed.connect(_on_bot_count_changed)
	left.add_child(bot_count_slider)

	var host_button := Button.new()
	host_button.text = "Create room"
	host_button.custom_minimum_size = Vector2(500.0, 36.0)
	host_button.pressed.connect(_on_host_pressed)
	left.add_child(host_button)
	var play_bots_button := Button.new()
	play_bots_button.text = "Play alone with 3 bots"
	play_bots_button.custom_minimum_size = Vector2(500.0, 36.0)
	play_bots_button.pressed.connect(_on_play_bots_pressed)
	left.add_child(play_bots_button)

	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "Host IP fallback, for example 192.168.43.1"
	ip_edit.custom_minimum_size = Vector2(500.0, 36.0)
	left.add_child(ip_edit)
	var join_button := Button.new()
	join_button.text = "Join by IP"
	join_button.custom_minimum_size = Vector2(500.0, 36.0)
	join_button.pressed.connect(_on_join_pressed)
	left.add_child(join_button)

	left.add_child(_make_label("Touch size", 14))
	var touch_size_slider := HSlider.new()
	touch_size_slider.min_value = 60.0
	touch_size_slider.max_value = 100.0
	touch_size_slider.step = 5.0
	touch_size_slider.value = 80.0
	touch_size_slider.custom_minimum_size = Vector2(500.0, 24.0)
	touch_size_slider.value_changed.connect(_on_touch_size_changed)
	left.add_child(touch_size_slider)
	var note := _make_label(
		"No internet is needed. UDP discovery can vary by Android hotspot; IP always works.",
		13
	)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(500.0, 34.0)
	left.add_child(note)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(500.0, 0.0)
	right.add_theme_constant_override("separation", 8)
	columns.add_child(right)
	right.add_child(_make_label("Discovered rooms", 20))
	var rooms_scroll := ScrollContainer.new()
	rooms_scroll.custom_minimum_size = Vector2(500.0, 410.0)
	right.add_child(rooms_scroll)
	room_list = VBoxContainer.new()
	room_list.custom_minimum_size = Vector2(480.0, 0.0)
	room_list.add_theme_constant_override("separation", 8)
	rooms_scroll.add_child(room_list)
	refresh_rooms_button = Button.new()
	refresh_rooms_button.text = "Refresh rooms"
	refresh_rooms_button.custom_minimum_size = Vector2(500.0, 38.0)
	refresh_rooms_button.pressed.connect(_on_refresh_pressed)
	right.add_child(refresh_rooms_button)
	var rooms_note := _make_label(
		"Select Join beside a room. The host's IP is shown below each room.",
		13
	)
	rooms_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rooms_note.custom_minimum_size = Vector2(500.0, 34.0)
	right.add_child(rooms_note)


func _build_results() -> void:
	results_panel = PanelContainer.new()
	results_panel.anchor_left = 0.5
	results_panel.anchor_right = 0.5
	results_panel.anchor_top = 0.5
	results_panel.anchor_bottom = 0.5
	results_panel.offset_left = -360.0
	results_panel.offset_right = 360.0
	results_panel.offset_top = -260.0
	results_panel.offset_bottom = 260.0
	add_child(results_panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	results_panel.add_child(vbox)
	results_title = _make_label("Wadi of Echoes is safe!", 28)
	vbox.add_child(results_title)
	results_time_label = _make_label("Time: 00:00", 20)
	vbox.add_child(results_time_label)
	results_hint = _make_label("", 16)
	results_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	results_hint.custom_minimum_size = Vector2(680.0, 42.0)
	vbox.add_child(results_hint)
	var results_scroll := ScrollContainer.new()
	results_scroll.custom_minimum_size = Vector2(680.0, 190.0)
	vbox.add_child(results_scroll)
	results_list = VBoxContainer.new()
	results_list.custom_minimum_size = Vector2(660.0, 0.0)
	results_list.add_theme_constant_override("separation", 6)
	results_scroll.add_child(results_list)
	results_restart_button = Button.new()
	results_restart_button.text = "Play again (Host)"
	results_restart_button.custom_minimum_size = Vector2(680.0, 44.0)
	results_restart_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	results_restart_button.focus_mode = Control.FOCUS_NONE
	vbox.add_child(results_restart_button)
	results_leave_button = Button.new()
	results_leave_button.text = "Leave room"
	results_leave_button.custom_minimum_size = Vector2(680.0, 44.0)
	results_leave_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	results_leave_button.focus_mode = Control.FOCUS_NONE
	vbox.add_child(results_leave_button)
	results_panel.visible = false


func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _on_host_pressed() -> void:
	host_requested.emit()


func _on_play_bots_pressed() -> void:
	play_bots_requested.emit()


func _on_join_pressed() -> void:
	join_ip_requested.emit()


func _on_refresh_pressed() -> void:
	refresh_requested.emit()


func _on_join_room_pressed(room: Dictionary) -> void:
	join_room_requested.emit(room)


func _on_touch_size_changed(value: float) -> void:
	touch_size_changed.emit(value)


func _on_bot_count_changed(value: float) -> void:
	bot_count_label.text = "Bots: %d" % int(value)
	bot_count_changed.emit(value)


func rebuild_room_list(rooms: Array) -> void:
	for child in room_list.get_children():
		room_list.remove_child(child)
		child.queue_free()
	if rooms.is_empty():
		room_list.add_child(_make_label("No rooms found yet. Refresh or use IP.", 15))
		return
	for room in rooms:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var info := _make_label(
			"%s\n%s | %d/%d players | %d bots | %s" % [
				str(room.get("name", "Wadi Room")),
				str(room.get("ip", "")),
				int(room.get("players", 0)),
				int(room.get("max_players", 4)),
				int(room.get("bots", 0)),
				str(room.get("phase", "playing")),
			],
			14
		)
		info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var join_room_button := Button.new()
		join_room_button.text = "Join"
		join_room_button.custom_minimum_size = Vector2(80.0, 42.0)
		join_room_button.pressed.connect(_on_join_room_pressed.bind(room))
		row.add_child(join_room_button)
		room_list.add_child(row)


func show_menu() -> void:
	menu_panel.visible = true
	results_panel.visible = false
	joystick.visible = false
	action_button.visible = false
	leave_button.visible = false
	hud_hint.visible = false
	objective_label.visible = false


func show_game(can_play: bool, joined: bool) -> void:
	menu_panel.visible = false
	results_panel.visible = false
	joystick.visible = can_play
	action_button.visible = can_play
	leave_button.visible = joined
	hud_hint.visible = can_play
	objective_label.visible = joined


func show_results(state: Dictionary, host: bool) -> void:
	menu_panel.visible = false
	results_panel.visible = true
	joystick.visible = false
	action_button.visible = false
	leave_button.visible = false
	hud_hint.visible = false
	objective_label.visible = false
	results_restart_button.visible = host
	if host:
		results_hint.text = "Host can start a new round."
	else:
		results_hint.text = "Waiting for the host to start a new round."
	var finish_time: float = float(state.get("finish_time", state.get("elapsed", 0.0)))
	results_time_label.text = "Time: %s" % _format_time(finish_time)
	for child in results_list.get_children():
		results_list.remove_child(child)
		child.queue_free()
	var results: Array = state.get("results", [])
	for item in results:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var result: Dictionary = item
		var connection_text: String = "" if bool(result.get("connected", true)) else " (left)"
		var bot_text: String = " [Bot]" if bool(result.get("is_bot", false)) else ""
		results_list.add_child(_make_label(
			"%s%s%s: %d lantern(s)" % [
				str(result.get("name", "Player")),
				bot_text,
				connection_text,
				int(result.get("lanterns", 0)),
			],
			18
		))


func _format_time(seconds: float) -> String:
	var whole_seconds: int = maxi(0, int(seconds))
	var minutes: int = floori(float(whole_seconds) / 60.0)
	return "%02d:%02d" % [minutes, whole_seconds % 60]
