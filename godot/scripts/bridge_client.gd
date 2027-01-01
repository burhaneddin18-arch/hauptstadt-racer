class_name BridgeClient
extends Node

## UDP-Brücke zum Python HTTPS/WSS-Server (Samsung Note 20 Lenkrad, QR-Codes & Audio).

const LISTEN_PORT := 8766
const SEND_HOST := "127.0.0.1"
const SEND_PORT := 8767

var _udp_in := PacketPeerUDP.new()
var _udp_out := PacketPeerUDP.new()

var connected_to_bridge := false
var last_packet_time := 0.0
var latest_state: Dictionary = {}
var pending_commands: Array = []
var urls: Dictionary = {}
var qr_paths: Dictionary = {}

func _ready() -> void:
	var err := _udp_in.bind(LISTEN_PORT, "127.0.0.1")
	if err != OK:
		push_warning("BridgeClient konnte Port %d nicht binden (err=%d)" % [LISTEN_PORT, err])
	_udp_out.set_dest_address(SEND_HOST, SEND_PORT)

func _process(_delta: float) -> void:
	var got_any := false
	while _udp_in.get_available_packet_count() > 0:
		var pkt := _udp_in.get_packet()
		var txt := pkt.get_string_from_utf8()
		var parsed = JSON.parse_string(txt)
		if typeof(parsed) == TYPE_DICTIONARY and parsed.get("type") == "bridge_state":
			latest_state = parsed
			urls = parsed.get("urls", {})
			qr_paths = parsed.get("qr_paths", {})
			var cmds = parsed.get("commands", [])
			if typeof(cmds) == TYPE_ARRAY and cmds.size() > 0:
				for c in cmds:
					pending_commands.append(c)
			last_packet_time = Time.get_ticks_msec() / 1000.0
			got_any = true
	if got_any:
		connected_to_bridge = true
	elif connected_to_bridge and (Time.get_ticks_msec() / 1000.0 - last_packet_time) > 3.0:
		connected_to_bridge = false

func get_player(pid: int) -> Dictionary:
	var players: Dictionary = latest_state.get("players", {})
	var key := str(pid)
	if players.has(key):
		return players[key]
	return {
		"connected": false,
		"name": "Spieler %d" % pid,
		"steering": 0.0,
		"throttle": 0.0,
		"brake": 0.0,
		"camera_pitch": 0.0,
		"horn": false,
		"headlights_auto": false,
		"mouth_level": 0.0,
		"speaking": false,
		"boost_timer": 0.0,
		"score": 0,
	}

func get_status() -> Dictionary:
	return latest_state.get("status", {})

func pop_commands() -> Array:
	var out := pending_commands.duplicate()
	pending_commands.clear()
	return out

func send_json(payload: Dictionary) -> void:
	var raw := JSON.stringify(payload).to_utf8_buffer()
	_udp_out.put_packet(raw)

func send_telemetry(p1_kmh: float, p1_lap: int, p2_kmh: float, p2_lap: int, engine_ratio: float, drifting: bool, race_status: String, winner_name: String, rules_msg: String) -> void:
	send_json({
		"type": "telemetry",
		"players": {
			"1": {"speed_kmh": p1_kmh, "lap": p1_lap},
			"2": {"speed_kmh": p2_kmh, "lap": p2_lap},
		},
		"engine_ratio": engine_ratio,
		"drifting": drifting,
		"race_status": race_status,
		"winner_name": winner_name,
		"rules_message": rules_msg,
	})

func send_haptic(player_id: int, kind: String, duration_ms: int = 120) -> void:
	send_json({
		"type": "haptic",
		"player_id": player_id,
		"kind": kind,
		"duration_ms": duration_ms,
	})

func send_sfx(name: String) -> void:
	send_json({"type": "sfx", "name": name})

func request_math(target_player: int = 1, difficulty: String = "easy") -> void:
	send_json({"type": "request_math", "target_player": target_player, "difficulty": difficulty})

func apply_settings(cfg: Dictionary) -> void:
	var msg := cfg.duplicate()
	msg["type"] = "apply_settings"
	send_json(msg)

func load_qr_texture(key: String) -> Texture2D:
	var path := str(qr_paths.get(key, ""))
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)

func _exit_tree() -> void:
	send_json({"type": "shutdown"})
	_udp_in.close()
	_udp_out.close()
