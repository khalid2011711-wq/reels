extends RefCounted

signal rooms_changed(rooms: Array)

const DISCOVERY_PORT: int = 7778
const PROTOCOL: String = "OASIS_LANTERNS_1"
const BROADCAST_ADDRESS: String = "255.255.255.255"
const ADVERTISEMENT_INTERVAL: float = 1.0
const REQUEST_INTERVAL: float = 1.0
const ROOM_TIMEOUT: float = 4.0

var peer: PacketPeerUDP = null
var hosting: bool = false
var room_info: Dictionary = {}
var rooms: Dictionary = {}
var advertisement_clock: float = 0.0
var request_clock: float = 0.0
var last_rooms_signature: String = ""


func start_host(info: Dictionary) -> Error:
	stop()
	hosting = true
	room_info = info.duplicate(true)
	peer = PacketPeerUDP.new()
	peer.set_broadcast_enabled(true)
	var error: Error = peer.bind(DISCOVERY_PORT, "0.0.0.0")
	if error != OK:
		peer.close()
		peer = null
		hosting = false
		room_info.clear()
		return error
	advertisement_clock = 0.0
	_broadcast_room()
	return OK


func start_client() -> Error:
	stop()
	hosting = false
	peer = PacketPeerUDP.new()
	peer.set_broadcast_enabled(true)
	var error: Error = peer.bind(DISCOVERY_PORT, "0.0.0.0")
	if error != OK:
		peer.close()
		peer = null
		_emit_rooms_if_changed()
		return error
	request_clock = 0.0
	_send_query()
	_emit_rooms_if_changed()
	return OK


func stop() -> void:
	if peer != null:
		peer.close()
		peer = null
	hosting = false
	room_info.clear()
	rooms.clear()
	advertisement_clock = 0.0
	request_clock = 0.0
	last_rooms_signature = ""


func update(delta: float) -> void:
	if peer == null or not peer.is_bound():
		return
	_read_packets()
	if hosting:
		advertisement_clock += delta
		if advertisement_clock >= ADVERTISEMENT_INTERVAL:
			advertisement_clock = 0.0
			_broadcast_room()
	else:
		request_clock += delta
		if request_clock >= REQUEST_INTERVAL:
			request_clock = 0.0
			_send_query()
		_expire_rooms()


func update_room(info: Dictionary) -> void:
	room_info = info.duplicate(true)


func request_rooms() -> void:
	if peer == null or hosting:
		return
	request_clock = 0.0
	_send_query()


func get_rooms() -> Array:
	var result: Array = []
	for key in rooms.keys():
		result.append(_public_room(rooms[key]))
	return result


func _read_packets() -> void:
	var count: int = peer.get_available_packet_count()
	if count <= 0:
		return
	for _index in range(count):
		var packet: PackedByteArray = peer.get_packet()
		if packet.is_empty():
			continue
		var source_ip: String = peer.get_packet_ip()
		var source_port: int = peer.get_packet_port()
		var parsed = JSON.parse_string(packet.get_string_from_utf8())
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		var message: Dictionary = parsed
		if str(message.get("protocol", "")) != PROTOCOL:
			continue
		var message_type: String = str(message.get("type", ""))
		if hosting and message_type == "query":
			_send_room_reply(source_ip, source_port)
		elif not hosting and (message_type == "room" or message_type == "room_reply"):
			_accept_room(message.get("room", {}), source_ip)


func _accept_room(data, source_ip: String) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	var room: Dictionary = data.duplicate(true)
	var ip: String = str(room.get("ip", "")).strip_edges()
	if not source_ip.is_empty() and source_ip != "0.0.0.0":
		ip = source_ip
	if ip.is_empty():
		return
	room["ip"] = ip
	room["last_seen_ms"] = Time.get_ticks_msec()
	rooms[ip] = room
	_emit_rooms_if_changed()


func _expire_rooms() -> void:
	var now: int = Time.get_ticks_msec()
	var changed: bool = false
	for key in rooms.keys():
		var room: Dictionary = rooms[key]
		var last_seen: int = int(room.get("last_seen_ms", now))
		if now - last_seen > int(ROOM_TIMEOUT * 1000.0):
			rooms.erase(key)
			changed = true
	if changed:
		_emit_rooms_if_changed()


func _broadcast_room() -> void:
	if room_info.is_empty():
		return
	var message: Dictionary = {
		"protocol": PROTOCOL,
		"type": "room",
		"room": room_info,
	}
	_send_to(BROADCAST_ADDRESS, DISCOVERY_PORT, message)


func _send_query() -> void:
	var message: Dictionary = {
		"protocol": PROTOCOL,
		"type": "query",
	}
	_send_to(BROADCAST_ADDRESS, DISCOVERY_PORT, message)


func _send_room_reply(address: String, port: int) -> void:
	if room_info.is_empty() or address.is_empty():
		return
	var message: Dictionary = {
		"protocol": PROTOCOL,
		"type": "room_reply",
		"room": room_info,
	}
	_send_to(address, port, message)


func _send_to(address: String, port: int, message: Dictionary) -> void:
	if peer == null:
		return
	var error: Error = peer.set_dest_address(address, port)
	if error != OK:
		return
	var packet: PackedByteArray = JSON.stringify(message).to_utf8_buffer()
	peer.put_packet(packet)


func _public_room(room: Dictionary) -> Dictionary:
	return {
		"name": str(room.get("name", "Wadi Room")),
		"ip": str(room.get("ip", "")),
		"players": int(room.get("players", 0)),
		"max_players": int(room.get("max_players", 4)),
		"bots": int(room.get("bots", 0)),
		"phase": str(room.get("phase", "playing")),
		"collected": int(room.get("collected", 0)),
		"total": int(room.get("total", 8)),
	}


func _emit_rooms_if_changed() -> void:
	var current_rooms: Array = get_rooms()
	var signature: String = JSON.stringify(current_rooms)
	if signature == last_rooms_signature:
		return
	last_rooms_signature = signature
	rooms_changed.emit(current_rooms)
